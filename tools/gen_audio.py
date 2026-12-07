#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
gen_audio.py - Procedural BGM + SFX generator for the Reversi (Othello) mobile game.

Everything is synthesised from scratch with numpy: no samples, no third-party audio.
Outputs:
    assets/audio/bgm/bgm_menu.ogg   (72.0 s, 44.1 kHz stereo, Vorbis q4)
    assets/audio/bgm/bgm_game.ogg   (80.0 s, 44.1 kHz stereo, Vorbis q4)
    assets/audio/sfx/sfx_*.wav      (44.1 kHz, 16-bit, mono PCM)
    assets/audio/manifest.json
    docs/audio_waveform.png

Design notes
------------
* Both BGM tracks are *exactly* an integer number of bars (72 s = 24 bars @ 80 BPM,
  80 s = 36 bars @ 108 BPM), so the musical grid wraps perfectly at the loop point.
* All long buffers are processed in the *circular* domain: note tails are added with
  wrap-around, filters are zero-phase frequency-domain filters, and reverb is a
  circular convolution. The result is a mathematically periodic signal, i.e. a truly
  gapless loop - no fade-out is applied anywhere.
* Deterministic: every random generator is seeded. Re-running overwrites the same
  files byte for byte (Vorbis encoding is deterministic for identical input).

Run:
    python tools/gen_audio.py
"""

import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
import zlib

import numpy as np

# --------------------------------------------------------------------------------------
# Paths / constants
# --------------------------------------------------------------------------------------
SR = 44100
SEED = 20261118

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO_DIR = os.path.join(ROOT, "assets", "audio")
BGM_DIR = os.path.join(AUDIO_DIR, "bgm")
SFX_DIR = os.path.join(AUDIO_DIR, "sfx")
DOCS_DIR = os.path.join(ROOT, "docs")
MANIFEST = os.path.join(AUDIO_DIR, "manifest.json")
WAVEFORM_PNG = os.path.join(DOCS_DIR, "audio_waveform.png")

def _find_ffmpeg() -> str:
    """按 环境变量 → PATH → imageio-ffmpeg 的顺序发现编码器，不再依赖作者本机路径。"""
    env = os.environ.get("FFMPEG")
    if env and os.path.isfile(env):
        return env
    found = shutil.which("ffmpeg")
    if found:
        return found
    try:
        import imageio_ffmpeg
        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        pass
    raise SystemExit(
        "找不到 ffmpeg。请安装后加入 PATH，或设置环境变量 FFMPEG=<ffmpeg 可执行文件路径>。"
    )


FFMPEG = _find_ffmpeg()

BGM_PEAK_DB = -1.7      # <= -1.5 dBFS required
BGM_RMS_DB = -18.7      # inside the requested -20 .. -17 dBFS window
SFX_PEAK_DB = -1.3      # <= -1.0 dBFS required

NOTE_OFF = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5,
            "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def hz(name):
    """'D4' / 'F#3' / 'Bb2' -> frequency in Hz (A4 = 440)."""
    m = re.match(r"^([A-G][#b]?)(-?\d+)$", name)
    if not m:
        raise ValueError("bad note name: %r" % (name,))
    midi = 12 * (int(m.group(2)) + 1) + NOTE_OFF[m.group(1)]
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def db(x):
    return 20.0 * math.log10(max(float(x), 1e-12))


def lin(d):
    return 10.0 ** (d / 20.0)


def rms_of(x):
    x = np.asarray(x, dtype=np.float64)
    return float(np.sqrt(np.mean(x * x))) if x.size else 0.0


# --------------------------------------------------------------------------------------
# DSP helpers (circular / zero phase so that loops stay seamless)
# --------------------------------------------------------------------------------------
def _apply_H(x, H):
    """Multiply the spectrum of x (time on axis 0) by H (frequency, axis 0)."""
    X = np.fft.rfft(x, axis=0)
    if X.ndim > 1:
        H = H.reshape(H.shape + (1,) * (X.ndim - 1))
    return np.fft.irfft(X * H, n=x.shape[0], axis=0)


def circ_lowpass(x, fc, order=2, sr=SR):
    """Zero-phase one-pole lowpass applied in the frequency domain (keeps periodicity)."""
    n = x.shape[0]
    w = 2.0 * np.pi * np.fft.rfftfreq(n, 1.0 / sr) / sr     # angular freq (rad/sample)
    a = 1.0 - math.exp(-2.0 * np.pi * fc / sr)
    mag = a / np.sqrt(1.0 + (1.0 - a) ** 2 - 2.0 * (1.0 - a) * np.cos(w))
    H = np.clip(mag, 0.0, 1.0) ** order
    return _apply_H(x, H)


def circ_highpass(x, fc, order=2, sr=SR):
    n = x.shape[0]
    w = 2.0 * np.pi * np.fft.rfftfreq(n, 1.0 / sr) / sr
    a = 1.0 - math.exp(-2.0 * np.pi * fc / sr)
    mag = a / np.sqrt(1.0 + (1.0 - a) ** 2 - 2.0 * (1.0 - a) * np.cos(w))
    H = 1.0 - np.clip(mag, 0.0, 1.0) ** order
    return _apply_H(x, H)


def circ_bandpass(x, lo, hi, order=2):
    return circ_highpass(circ_lowpass(x, hi, order), lo, order)


def circ_smooth(x, sigma_samples, sr=SR):
    """Circular gaussian smoothing via the frequency domain (used by the limiter)."""
    n = x.shape[0]
    w = 2.0 * np.pi * np.fft.rfftfreq(n, 1.0 / sr) / sr     # rad/sample
    H = np.exp(-0.5 * (w * sigma_samples) ** 2)
    return _apply_H(x, H)


def circ_convolve(x, ir):
    """Circular convolution: the result is exactly periodic in x, so loops stay gapless."""
    n = x.size
    H = np.fft.rfft(ir, n=n)
    return np.fft.irfft(np.fft.rfft(x, n=n) * H, n=n)


def circ_shelf(x, fc, gain_db, sr=SR):
    """Zero-phase high shelf (all frequencies above fc tilt towards gain_db)."""
    n = x.shape[0]
    f = np.fft.rfftfreq(n, 1.0 / sr)
    g = lin(gain_db)
    H = 1.0 + (g - 1.0) * (f ** 2) / (f ** 2 + fc ** 2)
    return _apply_H(x, H)


def voice_lowpass(sig, fc, order=1, pad_s=0.08):
    """Lowpass a *short* one-shot buffer without circular wrap-around/pre-echo.

    Zero padding on both sides turns the circular filter into an (almost) linear one,
    so a plucked note does not get its truncated tail folded in front of its attack.
    """
    pad = max(int(pad_s * SR), 16)
    z = np.concatenate([np.zeros(pad), sig, np.zeros(pad)])
    y = circ_lowpass(z, fc, order)
    return y[pad:pad + sig.size]


def voice_bandpass(sig, lo, hi, order=2, pad_s=0.08):
    pad = max(int(pad_s * SR), 16)
    z = np.concatenate([np.zeros(pad), sig, np.zeros(pad)])
    y = circ_bandpass(z, lo, hi, order)
    return y[pad:pad + sig.size]


def add_wrap(buf, start, sig, gain=1.0):
    """Add `sig` into `buf` at sample offset `start`, wrapping around the loop point."""
    n = buf.size
    if sig.size == 0:
        return
    pos = int(start) % n
    end = pos + sig.size
    if end <= n:
        buf[pos:end] += sig * gain
        return
    k = n - pos
    buf[pos:] += sig[:k] * gain
    rest = sig[k:]
    while rest.size > 0:
        take = min(rest.size, n)
        buf[:take] += rest[:take] * gain
        rest = rest[take:]


def note_env(n, attack, release=None, decay=None, sr=SR):
    """Raised-cosine attack, optional exponential decay, optional raised-cosine release."""
    t = np.arange(n) / sr
    env = np.ones(n)
    a = max(int(attack * sr), 2)
    a = min(a, n)
    env[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    if decay is not None:
        env *= np.exp(-t / decay)
    if release is not None:
        r = max(int(release * sr), 2)
        r = min(r, n)
        env[-r:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(r) / r)
    return env


def norm_peak(x, target=1.0):
    p = float(np.max(np.abs(x)))
    return x * (target / p) if p > 0 else x


def set_rms(x, target_db):
    r = rms_of(x)
    if r <= 0:
        return x
    return x * lin(target_db) / r


def stereoize(mono_l, mono_r):
    return np.stack([mono_l, mono_r], axis=1)


# --------------------------------------------------------------------------------------
# Instruments
# --------------------------------------------------------------------------------------
def piano_voice(freq, dur, vel, rng, bright=1.0):
    """Soft felt-piano-ish pluck: harmonic stack, per-partial decay, tiny detune + hammer."""
    n = max(int(dur * SR), 16)
    t = np.arange(n) / SR
    amps = [1.0, 0.58, 0.40, 0.28, 0.20, 0.14, 0.10, 0.070, 0.048, 0.032]
    sig = np.zeros(n)
    for k, a in enumerate(amps, start=1):
        f = freq * k
        if f > 12000.0:
            break
        det = 1.0 + rng.normal(0.0, 0.00045)
        tau = (1.05 / (k ** 0.42)) * (220.0 / freq) ** 0.18
        amp = a * (1.0 if k == 1 else bright)
        sig += amp * np.sin(2.0 * np.pi * f * det * t + rng.uniform(0.0, 2.0 * np.pi)) \
            * np.exp(-t / max(tau, 0.05))
    # soft hammer transient (filtered noise), very quiet
    hn = max(int(0.035 * SR), 8)
    hammer = rng.standard_normal(hn) * np.exp(-np.arange(hn) / (0.006 * SR))
    hammer = voice_lowpass(hammer, 2600.0, order=1, pad_s=0.01)
    sig[:hn] += 0.06 * bright * norm_peak(hammer)
    # 0 -> 0 fade at both ends so the one-shot never leaves a step behind
    sig *= note_env(n, 0.0035, release=0.12)
    sig = voice_lowpass(sig, 5600.0 * bright, order=1, pad_s=0.05)
    sig = np.tanh(1.15 * sig)  # gentle tape-ish saturation
    return norm_peak(sig) * vel


def marimba_voice(freq, dur, vel, rng):
    n = max(int(dur * SR), 16)
    t = np.arange(n) / SR
    parts = [(1.0, 1.0, 0.42), (3.93, 0.30, 0.11), (5.90, 0.13, 0.06), (9.10, 0.075, 0.035)]
    sig = np.zeros(n)
    for ratio, amp, tau in parts:
        f = freq * ratio
        if f > 14000.0:
            continue
        sig += amp * np.sin(2.0 * np.pi * f * t + rng.uniform(0.0, 2.0 * np.pi)) \
            * np.exp(-t / tau)
    # mallet click
    hn = max(int(0.012 * SR), 8)
    click = rng.standard_normal(hn) * np.exp(-np.arange(hn) / (0.0025 * SR))
    click = voice_bandpass(click, 900.0, 5000.0, 2, pad_s=0.01)
    sig[:hn] += 0.10 * norm_peak(click)
    sig *= note_env(n, 0.0022, release=0.10)
    sig = voice_lowpass(sig, 9500.0, order=1, pad_s=0.04)
    return norm_peak(sig) * vel


def pad_chord(freqs, dur, attack=0.5, release=1.0, rng=None, cutoff=1400.0):
    """Warm sustained pad: slightly detuned sines + 2nd/3rd harmonics, slow swell."""
    rng = rng or np.random.default_rng(1)
    n = max(int((dur + release) * SR), 64)
    t = np.arange(n) / SR
    sig = np.zeros(n)
    for f in freqs:
        for cents in (-0.055, 0.0, 0.06):
            ff = f * 2.0 ** (cents / 12.0)
            ph = rng.uniform(0.0, 2.0 * np.pi)
            sig += np.sin(2.0 * np.pi * ff * t + ph)
            sig += 0.16 * np.sin(2.0 * np.pi * 2.0 * ff * t + ph * 0.5)
            sig += 0.055 * np.sin(2.0 * np.pi * 3.0 * ff * t + ph * 1.7)
    sig /= max(len(freqs) * 3.0, 1.0)
    sig *= note_env(n, attack, release=release)
    sig = circ_lowpass(sig, cutoff, order=2)
    return sig


def bass_voice(freq, dur, vel=1.0):
    n = max(int(dur * SR), 16)
    t = np.arange(n) / SR
    sig = np.sin(2.0 * np.pi * freq * t) + 0.40 * np.sin(2.0 * np.pi * 2.0 * freq * t) \
        + 0.16 * np.sin(2.0 * np.pi * 3.0 * freq * t) \
        + 0.07 * np.sin(2.0 * np.pi * 4.0 * freq * t)
    sig *= note_env(n, 0.008, release=0.18, decay=dur * 0.55)
    sig = voice_lowpass(sig, 700.0, order=2)
    return norm_peak(sig) * vel


def kick_voice(rng, dur=0.42, f0=112.0, f1=46.0):
    n = max(int(dur * SR), 16)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.045)
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    sig = np.sin(phase) * np.exp(-t / 0.13)
    sig *= note_env(n, 0.0015, release=0.05)
    sig = np.tanh(1.6 * norm_peak(sig))
    return norm_peak(sig)


def hat_voice(rng, dur=0.09, decay=0.022, lo=7000.0, hi=14000.0):
    n = max(int(dur * SR), 16)
    t = np.arange(n) / SR
    sig = rng.standard_normal(n) * np.exp(-t / decay)
    sig = circ_bandpass(sig, lo, hi, 2)
    sig *= note_env(n, 0.001, release=0.008)
    return norm_peak(sig)


def shaker_voice(rng, dur=0.10):
    n = max(int(dur * SR), 16)
    t = np.arange(n) / SR
    sig = rng.standard_normal(n) * np.exp(-t / 0.035)
    sig = circ_bandpass(sig, 4200.0, 11000.0, 2)
    sig *= note_env(n, 0.010, release=0.012)
    return norm_peak(sig)


# --------------------------------------------------------------------------------------
# Reverb (circular convolution with a synthetic, time-damped impulse response)
# --------------------------------------------------------------------------------------
def make_ir(seed, rt60=2.2, predelay=0.012, damp_from=11000.0, damp_to=900.0, length=2.4):
    rng = np.random.default_rng(seed)
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    env = np.exp(-6.9078 * t / rt60)
    cut = np.clip(damp_from * np.exp(-t / 0.55), damp_to, damp_from)
    a = 1.0 - np.exp(-2.0 * np.pi * cut / SR)
    out = np.empty(n)
    y = 0.0
    for i in range(n):
        y += a[i] * (noise[i] - y)
        out[i] = y
    out *= env
    # early reflections
    for ms, g in ((9.7, 0.5), (14.3, 0.38), (21.1, 0.3), (29.6, 0.22), (41.2, 0.15)):
        k = int(ms * 1e-3 * SR)
        if k < n:
            out[k] += g * rng.standard_normal() * 3.0
    pre = int(predelay * SR)
    out = np.concatenate([np.zeros(pre), out[:n - pre]])
    out /= math.sqrt(float(np.sum(out * out)) + 1e-12)   # unit energy IR
    out = circ_highpass(out, 180.0, 1)
    return out


# --------------------------------------------------------------------------------------
# Mastering
# --------------------------------------------------------------------------------------
def master(stereo, peak_target_db=BGM_PEAK_DB, rms_target_db=BGM_RMS_DB):
    """Hit the requested RMS window; only limit if the peak would exceed the ceiling.

    The peak is *not* forced upwards: a quiet, dense bed is exactly what a BGM should be
    (it has to sit under the SFX). Both filters are circular, so the loop stays gapless.
    """
    x = np.asarray(stereo, dtype=np.float64).copy()
    x = circ_highpass(x, 24.0, order=2)          # rumble/DC removal, zero phase, circular
    x = circ_shelf(x, 1800.0, 2.0)               # gentle presence lift (zero phase)
    ceil = lin(peak_target_db)
    r = rms_of(x)
    if r <= 0:
        raise RuntimeError("empty mix")
    x *= lin(rms_target_db) / r
    # gentle smooth limiter, only if needed, then re-target the RMS
    for _ in range(10):
        p = float(np.max(np.abs(x)))
        if p <= ceil:
            break
        env = circ_smooth(np.max(np.abs(x), axis=1), 0.0025 * SR)
        g = np.minimum(1.0, ceil / np.maximum(env, 1e-12))
        g = circ_smooth(g, 0.0015 * SR)
        x *= g[:, None]
        cur = rms_of(x)
        if db(cur) < rms_target_db - 0.05:
            x *= lin(rms_target_db) / cur
    p = float(np.max(np.abs(x)))
    if p > ceil:
        x *= (ceil * 0.9998) / p
    if not np.all(np.isfinite(x)) or float(np.max(np.abs(x))) < 1e-3:
        raise RuntimeError("mastering produced silent/invalid audio (peak %.3g)" % p)
    return x


def analyze(x, sr=SR):
    """Peak / RMS / duration for an (n,) or (n, ch) float array."""
    a = np.asarray(x, dtype=np.float64)
    peak = float(np.max(np.abs(a))) if a.size else 0.0
    r = rms_of(a)
    return {
        "duration_s": a.shape[0] / float(sr),
        "peak_dbfs": db(peak),
        "rms_dbfs": db(r),
        "peak_linear": peak,
        "rms_linear": r,
        "clipped": bool(peak >= 0.999),
    }


def seam_stats(x, k=441):
    """Loop seam diagnostics: head/tail RMS, wrap step and a click-detection ratio.

    The ratio is `max|2nd difference across the seam| / 99.9th percentile of |2nd diff|
    over the whole track`. A truly periodic buffer lands well below 1.0 (the seam looks
    like any other sample pair); a click shows up as a ratio >> 1.
    """
    a = np.asarray(x, dtype=np.float64)
    head = a[:k]
    tail = a[-k:]
    out = {
        "head_rms_dbfs": db(rms_of(head)),
        "tail_rms_dbfs": db(rms_of(tail)),
        "wrap_step": [abs(a[0, c] - a[-1, c]) for c in range(a.shape[1])],
        "local_max_step": [float(max(np.max(np.abs(np.diff(a[-k:, c]))),
                                    np.max(np.abs(np.diff(a[:k, c])))))
                           for c in range(a.shape[1])],
        "seam_d2": [float(max(abs(a[1, c] - 2 * a[0, c] + a[-1, c]),
                              abs(a[0, c] - 2 * a[-1, c] + a[-2, c])))
                    for c in range(a.shape[1])],
        "d2_p999": [float(np.percentile(np.abs(np.diff(a[:, c], 2)), 99.9))
                    for c in range(a.shape[1])],
    }
    out["click_ratio"] = [d / max(p, 1e-9) for d, p in zip(out["seam_d2"], out["d2_p999"])]
    return out


# --------------------------------------------------------------------------------------
# BGM #1 - menu (80 BPM, 24 bars = 72.0 s, D major / B minor pentatonic, lofi & calm)
# --------------------------------------------------------------------------------------
def gen_menu():
    bpm = 80.0
    beats_per_bar = 4
    bars = 24
    spb = 60.0 / bpm
    bar_s = spb * beats_per_bar                 # 3.0 s
    total = bars * bar_s                        # 72.0 s exactly
    n = int(round(total * SR))
    rng = np.random.default_rng(SEED + 101)

    # 2-bar chord units -> 12 units = 3 cycles of the 8-bar progression
    chords = [
        ("Dmaj9", ["D3", "F#3", "A3", "C#4", "E4"], "D2", ["D4", "E4", "F#4", "A4", "C#5", "E5"]),
        ("Bm7",   ["B2", "F#3", "A3", "D4", "F#4"], "B1", ["B3", "D4", "F#4", "A4", "B4", "D5"]),
        ("Gmaj7", ["G2", "D3", "F#3", "B3", "D4"], "G1", ["G3", "B3", "D4", "F#4", "A4", "B4"]),
        ("A7sus", ["A2", "E3", "G3", "D4", "E4"], "A1", ["A3", "D4", "E4", "G4", "A4", "D5"]),
    ]

    arp = np.zeros(n)
    pad = np.zeros(n)
    bass = np.zeros(n)

    # gentle 16th-note rhythm cell (4 beats); 1 = note
    cell = [1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 0]
    step = spb / 4.0

    for u in range(bars // 2):                 # 12 units of 2 bars
        name, pad_notes, bass_note, pool = chords[u % 4]
        u0 = u * 2 * bar_s
        # pad for the whole 2-bar unit
        p = pad_chord([hz(x) for x in pad_notes], 2 * bar_s, attack=0.55,
                      release=1.15, rng=rng, cutoff=1150.0)
        add_wrap(pad, int(round(u0 * SR)), p, 1.0)
        # bass: root on the first beat of each bar, long and soft
        for b in (0, 1):
            bstart = u0 + b * bar_s
            bv = bass_voice(hz(bass_note), 2.6, 1.0)
            add_wrap(bass, int(round(bstart * SR)), bv, 0.85 if b == 0 else 0.55)
        # arpeggio (16ths, 2 bars = 32 steps)
        idx = 2
        for s in range(32):
            if not cell[s % 16]:
                continue
            if s % 16 == 0:
                idx = rng.integers(0, 3)       # land low on the downbeat
            else:
                idx = int(np.clip(idx + rng.choice([-2, -1, 1, 1, 2, 0]), 0, len(pool) - 1))
            fname = pool[idx]
            vel = 0.52 + 0.30 * rng.random()
            if s % 16 in (0, 8):
                vel = min(0.95, vel + 0.16)
            t0 = u0 + s * step
            dur = 1.10 + 0.25 * rng.random()
            v = piano_voice(hz(fname), dur, vel, rng, bright=0.78)
            add_wrap(arp, int(round(t0 * SR)), v, 1.0)
            # occasional soft octave shimmer, very quiet
            if rng.random() < 0.10 and idx + 3 < len(pool):
                v2 = piano_voice(hz(pool[idx + 3]) * 2.0, 0.95, vel * 0.20, rng, bright=0.50)
                add_wrap(arp, int(round((t0 + step) * SR)), v2, 1.0)

    # balance
    arp = set_rms(arp, -19.3)
    pad = set_rms(pad, -24.2)
    bass = set_rms(bass, -24.6)

    # very quiet "lofi air" bed (band-limited noise, 3 slow swells over the loop)
    t_air = np.arange(n) / float(SR)
    air = circ_bandpass(rng.standard_normal(n), 3000.0, 11000.0, 2)
    air *= 0.55 + 0.45 * np.cos(2.0 * np.pi * 3.0 * t_air / total)
    air = set_rms(air, -44.0)

    irL = make_ir(SEED + 7, rt60=2.5, length=2.6)
    irR = make_ir(SEED + 8, rt60=2.5, length=2.6)
    wet_src = arp * 0.85 + pad * 0.55
    wetL = circ_convolve(wet_src, irL) * 0.34
    wetR = circ_convolve(wet_src, irR) * 0.34

    L = arp + pad + bass + air + wetL
    R = arp + pad + bass + air + wetR
    # a touch of width on the pad/arp only (mid/side light spread)
    side = circ_smooth(R - L, 0.0008 * SR)
    L = L + 0.12 * side
    R = R - 0.12 * side
    out = master(stereoize(L, R))
    return out, {"bpm": bpm, "bars": bars, "bar_s": bar_s,
                 "loop": "24 bars @ 80 BPM = 72.000 s, exact; circular rendering, tails wrap into the head, no fade-out"}


# --------------------------------------------------------------------------------------
# BGM #2 - match (108 BPM, 36 bars = 80.0 s, light groove, marimba + soft kit + pad)
# --------------------------------------------------------------------------------------
def gen_game():
    bpm = 108.0
    beats_per_bar = 4
    bars = 36
    spb = 60.0 / bpm
    bar_s = spb * beats_per_bar                 # 2.2222 s
    total = bars * bar_s                        # 80.0 s exactly
    n = int(round(total * SR))
    rng = np.random.default_rng(SEED + 202)

    chords = [
        ("Dmaj", ["D3", "A3", "C#4", "F#4"], "D2", ["D4", "F#4", "A4", "C#5", "E5"]),
        ("Bm7",  ["B2", "F#3", "A3", "D4"], "B1", ["B3", "D4", "F#4", "A4", "C#5"]),
        ("Gmaj7", ["G2", "D3", "F#3", "B3"], "G1", ["G3", "B3", "D4", "F#4", "A4"]),
        ("A7",   ["A2", "E3", "G3", "C#4"], "A1", ["A3", "C#4", "E4", "G4", "A4"]),
    ]

    mar = np.zeros(n)
    pad = np.zeros(n)
    bass = np.zeros(n)
    kick = np.zeros(n)
    hat = np.zeros(n)
    shk = np.zeros(n)

    step = spb / 4.0
    cell = [1, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 0, 0, 1, 1, 0]

    for b in range(bars):
        name, pad_notes, bass_note, pool = chords[b % 4]
        b0 = b * bar_s
        p = pad_chord([hz(x) for x in pad_notes], bar_s, attack=0.30,
                      release=0.85, rng=rng, cutoff=1120.0)
        add_wrap(pad, int(round(b0 * SR)), p, 1.0)

        # bass: root on beat 1, fifth on beat 3
        add_wrap(bass, int(round(b0 * SR)), bass_voice(hz(bass_note), 1.1, 1.0), 1.0)
        fifth = hz(bass_note) * 1.5 if b % 4 != 1 else hz(bass_note) * 2.0
        add_wrap(bass, int(round((b0 + 2 * spb) * SR)), bass_voice(fifth, 0.95, 0.8), 1.0)

        # marimba / pluck motif, 2-bar cell repeated with seeded variation
        idx = 1
        octave = 12.0 if (b // 8) % 2 == 1 else 0.0
        for s in range(16):
            if not cell[s]:
                continue
            if s == 0:
                idx = 0
            else:
                idx = int(np.clip(idx + rng.choice([-1, 1, 1, 2, -2, 0]), 0, len(pool) - 1))
            f = hz(pool[idx]) * (2.0 ** (octave / 12.0))
            vel = 0.50 + 0.34 * rng.random()
            if s in (0, 8):
                vel = min(0.96, vel + 0.14)
            t0 = b0 + s * step
            add_wrap(mar, int(round(t0 * SR)),
                     marimba_voice(f, 0.62, vel, rng), 1.0)
        # counter pluck every 2 bars (higher, quieter)
        if b % 2 == 0:
            add_wrap(mar, int(round((b0 + 1.5 * spb) * SR)),
                     marimba_voice(hz(pool[-1]) * 2.0, 0.9, 0.30, rng), 1.0)

        # soft kit
        for beat in (0.0, 2.0):
            add_wrap(kick, int(round((b0 + beat * spb) * SR)), kick_voice(rng), 1.0)
        if b % 4 == 3:
            add_wrap(kick, int(round((b0 + 3.5 * spb) * SR)), kick_voice(rng, 0.3, 90.0, 50.0), 0.55)
        for e in range(8):                      # offbeat 8th hats
            if e % 2 == 1:
                add_wrap(hat, int(round((b0 + e * 2 * step) * SR)), hat_voice(rng), 1.0)
        for s in range(0, 16, 2):               # sparse shaker on 8ths
            if rng.random() < 0.55:
                add_wrap(shk, int(round((b0 + s * step) * SR)), shaker_voice(rng), 0.8 + 0.2 * rng.random())

    mar = set_rms(mar, -18.6)
    pad = set_rms(pad, -25.4)
    bass = set_rms(bass, -24.7)
    kick = set_rms(kick, -27.4)
    hat = set_rms(hat, -33.5)
    shk = set_rms(shk, -37.0)

    # very quiet air bed so the top end does not sound dead on phones
    t_air = np.arange(n) / float(SR)
    air = circ_bandpass(rng.standard_normal(n), 3500.0, 13000.0, 2)
    air *= 0.5 + 0.5 * np.cos(2.0 * np.pi * 4.0 * t_air / total)
    air = set_rms(air, -49.5)

    irL = make_ir(SEED + 17, rt60=1.6, length=1.8)
    irR = make_ir(SEED + 18, rt60=1.6, length=1.8)
    wet_src = mar * 0.9 + pad * 0.4
    wetL = circ_convolve(wet_src, irL) * 0.26
    wetR = circ_convolve(wet_src, irR) * 0.26

    kit = kick + hat + shk
    L = mar + pad + bass + kit + air + wetL
    R = mar + pad + bass + kit + air + wetR
    side = circ_smooth(R - L, 0.0008 * SR)
    L = L + 0.10 * side
    R = R - 0.10 * side
    out = master(stereoize(L, R))
    return out, {"bpm": bpm, "bars": bars, "bar_s": bar_s,
                 "loop": "36 bars @ 108 BPM = 80.000 s, exact; circular rendering, tails wrap into the head, no fade-out"}


# --------------------------------------------------------------------------------------
# SFX building blocks
# --------------------------------------------------------------------------------------
def short_reverb(x, seed, rt60=0.45, wet=0.18):
    ir = make_ir(seed, rt60=rt60, length=min(0.6, max(0.12, rt60)), predelay=0.006)
    y = np.convolve(x, ir)[: x.size]
    return x + wet * y


def sfx_finish(x, peak_db=SFX_PEAK_DB, fade_in=0.005, fade_out=0.006, sr=SR):
    x = np.asarray(x, dtype=np.float64).copy()
    n = x.size
    fi = max(int(fade_in * sr), 2)
    fo = max(int(fade_out * sr), 2)
    fi = min(fi, n)
    fo = min(fo, n)
    x[:fi] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(fi) / fi)
    x[-fo:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(fo) / fo)
    x = x - np.mean(x)                      # remove DC
    x = circ_highpass(x, 28.0, order=1)
    x = norm_peak(x, lin(peak_db))
    return x


def onset_times(x, sr=SR, min_gap=0.045, rise=0.12):
    """Rough attack positions in ms (used by the self-check to prove SFX structure).

    Detects *rising edges* of the smoothed envelope, so decaying tails and small
    ripple are ignored and only real note starts are reported.
    """
    a = np.abs(np.asarray(x, dtype=np.float64))
    w = max(int(0.012 * sr), 3)
    env = np.convolve(a, np.ones(w) / w, mode="same")
    m = float(env.max()) + 1e-12
    look = max(int(0.010 * sr), 4)
    padded = np.concatenate([np.zeros(look), env])
    out = []
    last = -1e9
    for i in range(len(env)):
        cur = padded[i + look]
        prev = padded[i]
        if (cur > 0.25 * m
                and (cur - prev) > rise * m
                and (i - last) >= min_gap * sr):
            out.append(round(i * 1000.0 / sr, 1))
            last = i
    return out


def sfx_click(rng):
    n = int(0.078 * SR)
    t = np.arange(n) / SR
    body = 0.7 * np.sin(2 * np.pi * 1350 * t) * np.exp(-t / 0.011) \
        + 0.32 * np.sin(2 * np.pi * 2450 * t) * np.exp(-t / 0.006) \
        + 0.18 * np.sin(2 * np.pi * 380 * t) * np.exp(-t / 0.02)
    noise = rng.standard_normal(n) * np.exp(-t / 0.0022)
    noise = circ_bandpass(noise, 1200.0, 7000.0, 2)
    sig = body + 0.45 * norm_peak(noise)
    sig = circ_lowpass(sig, 6500.0, 1)
    sig *= note_env(n, 0.0012, decay=None)
    sig = np.tanh(1.1 * norm_peak(sig))
    return sfx_finish(sig, peak_db=-2.2)


def sfx_place(rng):
    n = int(0.152 * SR)
    t = np.arange(n) / SR
    f = 105.0 + 150.0 * np.exp(-t / 0.026)         # 255 Hz -> 105 Hz "plop"
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t / 0.042)
    body += 0.35 * np.sin(2 * ph) * np.exp(-t / 0.022)
    body += 0.12 * np.sin(3 * ph) * np.exp(-t / 0.012)
    body = circ_lowpass(body, 1200.0, 2)
    # short wooden "tap" on top of the plop (this is what makes it read as a stone)
    tap = np.zeros(n)
    for f, a, tau in ((1750.0, 0.55, 0.009), (2350.0, 0.30, 0.006)):
        tt = np.arange(min(n, int(0.05 * SR))) / SR
        add_wrap(tap, 0, a * np.sin(2 * np.pi * f * tt) * np.exp(-tt / tau))
    grains = np.zeros(n)
    for start, g0 in ((0.003, 0.42), (0.016, 0.34), (0.032, 0.26), (0.052, 0.18)):
        ln = int(0.014 * SR)
        s0 = int(start * SR)
        g = rng.standard_normal(ln) * np.exp(-np.arange(ln) / (0.004 * SR))
        g = voice_bandpass(g, 2400.0, 7800.0, 2, pad_s=0.01)
        add_wrap(grains, s0, norm_peak(g) * g0)
    sig = norm_peak(body) + 0.30 * norm_peak(tap) + grains
    sig *= note_env(n, 0.0022, decay=0.085)
    sig = short_reverb(sig, SEED + 31, rt60=0.22, wet=0.10)
    return sfx_finish(sig, peak_db=-1.6)


def sfx_flip(rng):
    n = int(0.215 * SR)
    t = np.arange(n) / SR
    f = 640.0 * (1.0 + 1.35 * (1.0 - np.exp(-t / 0.055)))   # upward sweep
    sig = np.zeros(n)
    for ratio, amp, tau in ((1.0, 1.0, 0.11), (2.76, 0.42, 0.07), (5.1, 0.16, 0.035)):
        sig += amp * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / tau)
    sparkle = rng.standard_normal(n) * np.exp(-t / 0.03)
    sparkle = circ_bandpass(sparkle, 5000.0, 12000.0, 2)
    sig += 0.10 * norm_peak(sparkle)
    sig *= note_env(n, 0.003, release=0.02)
    sig = circ_lowpass(sig, 11000.0, 1)
    sig = short_reverb(sig, SEED + 32, rt60=0.25, wet=0.12)
    return sfx_finish(sig, peak_db=-1.4)


def sfx_warn(rng):
    n = int(0.198 * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n)
    for start, f in ((0.000, 880.0), (0.098, 1108.7)):
        ln = int(0.082 * SR)
        s0 = int(start * SR)
        tt = np.arange(ln) / SR
        beep = np.sin(2 * np.pi * f * tt) + 0.22 * np.sin(2 * np.pi * 2 * f * tt) \
            + 0.07 * np.sin(2 * np.pi * 3 * f * tt)
        beep = circ_lowpass(beep, 3400.0, 2)
        beep *= note_env(ln, 0.009, decay=0.055, release=0.012)
        add_wrap(sig, s0, norm_peak(beep))
    return sfx_finish(sig, peak_db=-2.0)


def sfx_tick(rng):
    n = int(0.082 * SR)
    t = np.arange(n) / SR
    sig = np.sin(2 * np.pi * 1568 * t) * np.exp(-t / 0.010) \
        + 0.35 * np.sin(2 * np.pi * 2350 * t) * np.exp(-t / 0.005)
    click = rng.standard_normal(n) * np.exp(-t / 0.0018)
    click = circ_bandpass(click, 2000.0, 9000.0, 2)
    sig += 0.30 * norm_peak(click)
    sig *= note_env(n, 0.0012)
    return sfx_finish(sig, peak_db=-2.4)


def sfx_item(rng):
    n = int(0.350 * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n)
    for i, name in enumerate(("D5", "F#5", "A5", "D6")):
        ln = int(0.30 * SR)
        s0 = int(0.052 * i * SR)
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.34 * np.sin(2 * np.pi * 2.01 * f * tt) \
            + 0.14 * np.sin(2 * np.pi * 3.02 * f * tt)
        v *= note_env(ln, 0.004, decay=0.10, release=0.03)
        add_wrap(sig, s0, norm_peak(v) * (0.95 - 0.08 * i))
    shimmer = rng.standard_normal(n) * np.exp(-np.maximum(t - 0.05, 0) / 0.09)
    shimmer[: int(0.05 * SR)] *= np.linspace(0, 1, int(0.05 * SR))
    shimmer = circ_bandpass(shimmer, 6000.0, 13000.0, 2)
    sig += 0.055 * norm_peak(shimmer)
    sig = short_reverb(sig, SEED + 33, rt60=0.35, wet=0.16)
    return sfx_finish(sig, peak_db=-1.5)


def sfx_hint(rng):
    n = int(0.300 * SR)
    sig = np.zeros(n)
    for i, (name, g) in enumerate((("A5", 0.95), ("D6", 0.85))):
        ln = int(0.30 * SR)
        s0 = int(0.070 * i * SR)
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.30 * np.sin(2 * np.pi * 2.0 * f * tt) \
            + 0.10 * np.sin(2 * np.pi * 3.0 * f * tt)
        v *= note_env(ln, 0.006, decay=0.13, release=0.04)
        add_wrap(sig, s0, norm_peak(v) * g)
    sig = circ_lowpass(sig, 7000.0, 1)
    sig = short_reverb(sig, SEED + 34, rt60=0.3, wet=0.14)
    return sfx_finish(sig, peak_db=-1.6)


def sfx_special(rng):
    n = int(0.400 * SR)
    sig = np.zeros(n)
    for i, name in enumerate(("D6", "F#6", "A6", "D7")):
        ln = int(0.34 * SR)
        s0 = int(0.042 * i * SR)
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.42 * np.sin(2 * np.pi * 2.0 * f * tt) \
            + 0.20 * np.sin(2 * np.pi * 3.0 * f * tt) + 0.09 * np.sin(2 * np.pi * 4.7 * f * tt)
        v *= note_env(ln, 0.003, decay=0.075, release=0.02)
        add_wrap(sig, s0, norm_peak(v) * (0.9 - 0.06 * i))
    # rising airy sparkle
    t = np.arange(n) / SR
    shimmer = rng.standard_normal(n) * np.exp(-np.maximum(t - 0.02, 0) / 0.10)
    shimmer = circ_bandpass(shimmer, 7000.0, 15000.0, 2)
    ramp = np.clip(t / 0.10, 0, 1)
    sig += 0.10 * norm_peak(shimmer) * ramp
    sig = circ_lowpass(sig, 13000.0, 1)
    sig = short_reverb(sig, SEED + 35, rt60=0.35, wet=0.15)
    return sfx_finish(sig, peak_db=-1.3)


def sfx_win(rng):
    n = int(1.20 * SR)
    sig = np.zeros(n)
    # ascending arpeggio D5 F#5 A5 D6
    for i, name in enumerate(("D5", "F#5", "A5", "D6")):
        ln = int(0.85 * SR)
        s0 = int(0.090 * i * SR)
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.38 * np.sin(2 * np.pi * 2.0 * f * tt) \
            + 0.15 * np.sin(2 * np.pi * 3.0 * f * tt)
        v *= note_env(ln, 0.004, decay=0.30, release=0.05)
        add_wrap(sig, s0, norm_peak(v) * 0.85)
    # closing major chord, sustained
    cs = int(0.36 * SR)
    for name in ("D6", "F#6", "A6"):
        ln = n - cs
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.26 * np.sin(2 * np.pi * 2.0 * f * tt)
        v *= note_env(ln, 0.02, decay=0.48, release=0.12)
        add_wrap(sig, cs, norm_peak(v) * 0.55)
    # low root for weight
    ln = n - int(0.30 * SR)
    tt = np.arange(ln) / SR
    low = np.sin(2 * np.pi * hz("D3") * tt) * note_env(ln, 0.01, decay=0.40, release=0.15)
    add_wrap(sig, int(0.30 * SR), norm_peak(low) * 0.40)
    sig = short_reverb(sig, SEED + 36, rt60=0.6, wet=0.18)
    return sfx_finish(sig, peak_db=-1.2, fade_out=0.008)


def sfx_lose(rng):
    n = int(1.20 * SR)
    sig = np.zeros(n)
    # descending B minor: B4 A4 F#4 D4
    for i, name in enumerate(("B4", "A4", "F#4", "D4")):
        ln = int(0.95 * SR)
        s0 = int(0.110 * i * SR)
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.30 * np.sin(2 * np.pi * 2.0 * f * tt) \
            + 0.10 * np.sin(2 * np.pi * 3.0 * f * tt)
        v *= note_env(ln, 0.008, decay=0.34, release=0.06)
        add_wrap(sig, s0, norm_peak(v) * (0.80 - 0.03 * i))
    # low minor chord (B2 F#3 D3), soft
    cs = int(0.44 * SR)
    for name, g in (("B2", 0.50), ("F#3", 0.34), ("D3", 0.30)):
        ln = n - cs
        tt = np.arange(ln) / SR
        f = hz(name)
        v = np.sin(2 * np.pi * f * tt) + 0.22 * np.sin(2 * np.pi * 2.0 * f * tt)
        v *= note_env(ln, 0.03, decay=0.55, release=0.15)
        add_wrap(sig, cs, norm_peak(v) * g)
    sig = circ_lowpass(sig, 4200.0, 2)
    sig = short_reverb(sig, SEED + 37, rt60=0.55, wet=0.15)
    return sfx_finish(sig, peak_db=-1.4, fade_out=0.008)


# --------------------------------------------------------------------------------------
# I/O
# --------------------------------------------------------------------------------------
def write_wav16(path, mono, sr=SR):
    x = np.clip(np.asarray(mono, dtype=np.float64), -0.9999, 0.9999)
    data = np.round(x * 32767.0).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())
    return data.size


def read_wav(path):
    with wave.open(path, "rb") as w:
        ch = w.getnchannels()
        sr = w.getframerate()
        sw = w.getsampwidth()
        frames = w.getnframes()
        raw = w.readframes(frames)
    if sw != 2:
        raise ValueError("expected 16-bit, got %d" % sw)
    a = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    if ch > 1:
        a = a.reshape(-1, ch)
    return a, sr, ch


def _ogg_crc_table():
    poly = 0x04C11DB7
    tbl = []
    for i in range(256):
        r = i << 24
        for _ in range(8):
            r = ((r << 1) ^ poly) & 0xFFFFFFFF if (r & 0x80000000) else ((r << 1) & 0xFFFFFFFF)
        tbl.append(r)
    return tbl


_OGG_TBL = _ogg_crc_table()


def ogg_crc(data):
    crc = 0
    for b in data:
        crc = ((crc << 8) & 0xFFFFFFFF) ^ _OGG_TBL[((crc >> 24) ^ b) & 0xFF]
    return crc


def pin_ogg_serial(path, serial):
    """Replace ffmpeg's random Ogg serial with a fixed one and fix every page CRC.

    ffmpeg seeds the Ogg stream serial randomly, so two identical encodes only differ
    in the container header. Pinning it makes the whole delivery byte-reproducible;
    the audio frames are untouched.
    """
    with open(path, "rb") as fh:
        data = bytearray(fh.read())
    n = len(data)
    pos = 0
    pages = 0
    while pos + 27 <= n:
        if data[pos:pos + 4] != b"OggS":
            raise ValueError("bad Ogg page at byte %d" % pos)
        nseg = data[pos + 26]
        hdr_end = pos + 27 + nseg
        body_len = sum(data[pos + 27:hdr_end])
        page_end = hdr_end + body_len
        data[pos + 14:pos + 18] = struct.pack("<I", serial)
        data[pos + 22:pos + 26] = b"\x00\x00\x00\x00"
        data[pos + 22:pos + 26] = struct.pack("<I", ogg_crc(bytes(data[pos:page_end])))
        pos = page_end
        pages += 1
    if pos != n:
        raise ValueError("trailing bytes after last Ogg page")
    with open(path, "wb") as fh:
        fh.write(bytes(data))
    return pages


def encode_ogg(stereo, out_path, ffmpeg=FFMPEG):
    """Encode a float stereo array to Ogg Vorbis (q4) via ffmpeg, using raw f32le input."""
    tmpdir = tempfile.mkdtemp(prefix="dsh_audio_")
    raw_path = os.path.join(tmpdir, "mix.f32")
    try:
        data = np.asarray(stereo, dtype="<f4").reshape(-1)
        with open(raw_path, "wb") as f:
            f.write(data.tobytes())
        cmd = [ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
               "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", raw_path,
               "-c:a", "libvorbis", "-q:a", "4", "-ar", str(SR), "-ac", "2",
               out_path]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0 or not os.path.exists(out_path):
            sys.stderr.write("ffmpeg failed (rc=%s)\ncmd: %s\nstderr:\n%s\n"
                             % (proc.returncode, " ".join(cmd), proc.stderr))
            raise RuntimeError("ffmpeg encoding failed for %s" % out_path)
        if proc.stderr.strip():
            print("  ffmpeg: " + proc.stderr.strip().replace("\n", " | "))
        # deterministic container: pin the stream serial (derived from the file name)
        serial = zlib.crc32(os.path.basename(out_path).encode("utf-8")) & 0x7FFFFFFF
        pages = pin_ogg_serial(out_path, serial)
        if pages <= 0:
            raise RuntimeError("no Ogg pages rewritten for %s" % out_path)
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)


def decode_audio(path, ffmpeg=FFMPEG):
    """Decode any ffmpeg-readable file to float32 stereo at SR; returns (array, probe_text)."""
    cmd = [ffmpeg, "-hide_banner", "-loglevel", "info", "-i", path,
           "-f", "f32le", "-ar", str(SR), "-ac", "2", "-"]
    proc = subprocess.run(cmd, capture_output=True)
    if proc.returncode != 0:
        sys.stderr.write("ffmpeg decode failed for %s\nstderr:\n%s\n"
                         % (path, proc.stderr.decode("utf-8", "replace")))
        raise RuntimeError("decode failed: %s" % path)
    a = np.frombuffer(proc.stdout, dtype="<f4").astype(np.float64).reshape(-1, 2)
    info = proc.stderr.decode("utf-8", "replace")
    return a, info


def probe(path):
    """Lightweight ffprobe replacement: read stream metadata from ffmpeg's stderr banner."""
    cmd = [FFMPEG, "-hide_banner", "-i", path, "-f", "null", "-"]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    txt = proc.stderr
    out = {"raw": txt}
    m = re.search(r"Duration:\s*(\d+):(\d+):(\d+\.\d+)", txt)
    if m:
        out["duration_s"] = int(m.group(1)) * 3600 + int(m.group(2)) * 60 + float(m.group(3))
    m = re.search(r"Stream #\d+:\d+.*: Audio: (\w+).*?, (\d+) Hz, (mono|stereo|(\d+) channels)", txt)
    if m:
        out["codec"] = m.group(1)
        out["sample_rate"] = int(m.group(2))
        out["channels"] = 1 if m.group(3) == "mono" else (2 if m.group(3) == "stereo" else int(m.group(5) or 2))
    m = re.search(r"bitrate:\s*(\d+)\s*kb/s", txt)
    if m:
        out["bitrate_kbps"] = int(m.group(1))
    return out


# --------------------------------------------------------------------------------------
# Waveform PNG (PIL if present, otherwise a tiny hand-rolled PNG writer)
# --------------------------------------------------------------------------------------
def render_waveform_png(path, tracks, width=1500):
    """tracks: list of dicts {label, x (n,2), sr, bpm, info}."""
    try:
        from PIL import Image, ImageDraw, ImageFont
    except Exception:      # pragma: no cover
        write_png_fallback(path, tracks)
        return

    pad = 26
    title_h = 46
    panel_h = 300
    seam_h = 190
    row_gap = 26
    n_panels = len(tracks)
    height = (title_h + n_panels * (panel_h + row_gap) + 30
              + len(tracks) * (seam_h + 8) + 16)
    img = Image.new("RGB", (width, height), (16, 18, 24))
    d = ImageDraw.Draw(img)

    def font(size):
        try:
            return ImageFont.load_default(size=size)
        except Exception:
            return ImageFont.load_default()

    f_title = font(24)
    f_lbl = font(16)
    f_small = font(13)

    d.text((pad, 14), "Reversi BGM waveform overview  |  procedural numpy synthesis, 44.1 kHz stereo Vorbis",
           fill=(232, 236, 244), font=f_title)

    x0, x1 = pad, width - pad
    y = title_h
    for tr in tracks:
        a = np.asarray(tr["x"], dtype=np.float64)
        n = a.shape[0]
        mono = 0.5 * (a[:, 0] + a[:, 1])
        cols = x1 - x0
        per = n / float(cols)
        lo = np.empty(cols)
        hi = np.empty(cols)
        for c in range(cols):
            s = int(c * per)
            e = max(s + 1, int((c + 1) * per))
            seg = mono[s:e]
            lo[c] = seg.min()
            hi[c] = seg.max()
        mid = y + panel_h / 2.0
        amp = (panel_h / 2.0) - 16
        # panel bg + grid
        d.rectangle([x0 - 2, y - 2, x1 + 2, y + panel_h + 2], fill=(23, 26, 34), outline=(46, 52, 64))
        bar_s = tr["bar_s"]
        bars = tr["bars"]
        step = bars // 4
        for b in range(0, bars, step):
            gx = x0 + (b / float(bars)) * cols
            d.line([gx, y, gx, y + panel_h], fill=(40, 46, 58), width=1)
        d.line([x0, mid, x1, mid], fill=(60, 68, 84), width=1)
        # waveform (min/max envelope, mirrored)
        colr = (120, 200, 240)
        for c in range(cols):
            top = mid - hi[c] * amp
            bot = mid - lo[c] * amp
            d.line([x0 + c, top, x0 + c, bot], fill=colr)
        # loop seam markers
        d.line([x0, y, x0, y + panel_h], fill=(240, 160, 90), width=2)
        d.line([x1, y, x1, y + panel_h], fill=(240, 160, 90), width=2)
        d.text((x0 + 8, y + 6), tr["label"], fill=(250, 250, 255), font=f_lbl)
        d.text((x0 + 8, y + panel_h - 22), tr["info"], fill=(178, 188, 205), font=f_small)
        d.text((x1 - 92, y + 6), "loop", fill=(240, 160, 90), font=f_small)
        y += panel_h + row_gap

    # seam zoom: last 40 ms | first 40 ms
    d.text((pad, y - 6), "Loop seam zoom: last 40 ms (left)  ->  |  <-  first 40 ms (right), both channels",
           fill=(232, 236, 244), font=f_lbl)
    yy = y + 22
    for tr in tracks:
        a = np.asarray(tr["x"], dtype=np.float64)
        k = int(0.040 * SR)
        tail = a[-k:]
        head = a[:k]
        half = (x1 - x0) // 2
        cy = yy + seam_h / 2.0
        d.rectangle([x0, yy, x1, yy + seam_h], fill=(23, 26, 34), outline=(46, 52, 64))
        d.line([x0 + half, yy, x0 + half, yy + seam_h], fill=(240, 160, 90), width=2)
        for ch, base_y, colr in ((0, cy - seam_h * 0.25, (120, 200, 240)),
                                 (1, cy + seam_h * 0.25, (160, 220, 170))):
            seg = np.concatenate([tail[:, ch], head[:, ch]])
            cols = x1 - x0 - 8
            per = seg.size / float(cols)
            amp = seam_h * 0.22
            for c in range(cols):
                s = int(c * per)
                e = max(s + 1, int((c + 1) * per))
                p = seg[s:e]
                d.line([x0 + 4 + c, base_y - p.max() * amp, x0 + 4 + c, base_y - p.min() * amp],
                       fill=colr)
        d.text((x0 + 8, yy + 4), tr["short"] + "  seam", fill=(200, 208, 222), font=f_small)
        yy += seam_h + 8

    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def write_png_fallback(path, tracks):   # pragma: no cover - only if PIL is missing
    """Minimal greyscale PNG writer (no external deps) so the check image always exists."""
    import zlib

    w = 1200
    h = 40 + len(tracks) * 260
    buf = np.zeros((h, w), dtype=np.uint8)
    for i, tr in enumerate(tracks):
        a = np.asarray(tr["x"], dtype=np.float64)
        mono = 0.5 * (a[:, 0] + a[:, 1])
        per = mono.size / float(w)
        mid = 40 + i * 260 + 130
        for c in range(w):
            s = int(c * per)
            e = max(s + 1, int((c + 1) * per))
            seg = mono[s:e]
            buf[mid - int(seg.max() * 120): mid - int(seg.min() * 120) + 1, c] = 200
        buf[40 + i * 260: 40 + i * 260 + 2, :] = 60
    raw = b"".join(b"\x00" + buf[r].tobytes() for r in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + \
            struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + \
        chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


# --------------------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------------------
def main():
    for d in (AUDIO_DIR, BGM_DIR, SFX_DIR, DOCS_DIR):
        os.makedirs(d, exist_ok=True)
    if not os.path.exists(FFMPEG):
        sys.stderr.write("ffmpeg not found at %s\n" % FFMPEG)
        return 2

    print("=" * 78)
    print("Reversi audio factory - procedural BGM + SFX (numpy only)")
    print("=" * 78)

    # ---------------- BGM ----------------
    menu, menu_meta = gen_menu()
    game, game_meta = gen_game()

    tracks_src = []
    bgm_files = []
    for name, buf, meta in (("bgm_menu", menu, menu_meta), ("bgm_game", game, game_meta)):
        path = os.path.join(BGM_DIR, name + ".ogg")
        encode_ogg(buf, path)
        st = analyze(buf)
        seam = seam_stats(buf, int(0.010 * SR))
        bgm_files.append({
            "name": name, "path": path, "buf": buf, "meta": meta,
            "stats": st, "seam": seam, "bytes": os.path.getsize(path),
        })
        tracks_src.append({"label": name + ".ogg", "short": name, "x": buf,
                           "sr": SR, "bpm": meta["bpm"], "bars": meta["bars"],
                           "bar_s": meta["bar_s"],
                           "info": "%.2f s | %.0f BPM | %d bars | peak %.2f dBFS | RMS %.2f dBFS"
                                   % (st["duration_s"], meta["bpm"], meta["bars"],
                                      st["peak_dbfs"], st["rms_dbfs"])})

    # ---------------- SFX ----------------
    sfx_specs = [
        ("sfx_click", sfx_click, (0.060, 0.090)),
        ("sfx_place", sfx_place, (0.120, 0.180)),
        ("sfx_flip", sfx_flip, (0.180, 0.260)),
        ("sfx_warn", sfx_warn, (0.160, 0.220)),
        ("sfx_tick", sfx_tick, (0.070, 0.090)),
        ("sfx_item", sfx_item, (0.330, 0.380)),
        ("sfx_hint", sfx_hint, (0.280, 0.330)),
        ("sfx_special", sfx_special, (0.380, 0.430)),
        ("sfx_win", sfx_win, (1.150, 1.250)),
        ("sfx_lose", sfx_lose, (1.150, 1.250)),
    ]
    sfx_files = []
    for i, (name, fn, rng_range) in enumerate(sfx_specs):
        rng = np.random.default_rng(SEED + 900 + i * 37)
        sig = fn(rng)
        path = os.path.join(SFX_DIR, name + ".wav")
        write_wav16(path, sig)
        st = analyze(sig)
        dur = st["duration_s"]
        ok = rng_range[0] - 0.002 <= dur <= rng_range[1] + 0.002
        fade = (5, 8) if name in ("sfx_win", "sfx_lose") else (5, 6)
        sfx_files.append({"name": name, "path": path, "stats": st, "fade": fade,
                          "spec": rng_range, "dur_ok": ok, "bytes": os.path.getsize(path)})
        if not ok:
            print("  !! %s duration %.3f s outside spec %s" % (name, dur, rng_range))

    # ---------------- verification ----------------
    print("\n[1] BGM decode / probe check (ffprobe not bundled -> ffmpeg used)")
    report_bgm = []
    for f in bgm_files:
        pr = probe(f["path"])
        dec, info = decode_audio(f["path"])
        st = analyze(dec, SR)
        seam = seam_stats(dec, int(0.010 * SR))
        f["probe"] = pr
        f["decoded"] = st
        f["seam_dec"] = seam
        expect = f["meta"]["bars"] * f["meta"]["bar_s"]
        crest = f["decoded"]["peak_dbfs"] - f["decoded"]["rms_dbfs"]
        print("  %-9s codec=%-8s %5d Hz  %d ch  dur=%.3f s (expect %.3f, err %+.1f ms)  "
              "peak %.2f dBFS  RMS %.2f dBFS  crest %.1f dB  %d KB  %d kb/s"
              % (f["name"], pr.get("codec", "?"), pr.get("sample_rate", 0), pr.get("channels", 0),
                 st["duration_s"], expect, (st["duration_s"] - expect) * 1000.0,
                 st["peak_dbfs"], st["rms_dbfs"], crest,
                 f["bytes"] // 1024, pr.get("bitrate_kbps", 0)))
        print("            seam: head10ms RMS %6.2f dBFS | tail10ms RMS %6.2f dBFS | "
              "|x[0]-x[-1]| L=%.6f R=%.6f | seam 2nd-diff / global p99.9 = %.2f / %.2f "
              "(<=1 -> smooth)"
              % (seam["head_rms_dbfs"], seam["tail_rms_dbfs"],
                 seam["wrap_step"][0], seam["wrap_step"][1],
                 seam["click_ratio"][0], seam["click_ratio"][1]))

    print("\n[2] SFX parse check (python wave)")
    for f in sfx_files:
        a, sr, ch = read_wav(f["path"])
        st = analyze(a, sr)
        on = onset_times(a, sr)
        f["decoded"] = st
        f["wav_sr"] = sr
        f["wav_ch"] = ch
        print("  %-12s %6.1f ms  %d Hz  %d ch  16-bit  peak %5.2f dBFS  RMS %6.2f dBFS  %5.1f KB  %s  "
              "onsets_ms=%s"
              % (f["name"], st["duration_s"] * 1000, sr, ch,
                 st["peak_dbfs"], st["rms_dbfs"], f["bytes"] / 1024.0,
                 "dur OK" if f["dur_ok"] else "DUR!!", on[:6]))

    # ---------------- waveform png ----------------
    # refresh the panel labels with the values measured on the *encoded* files
    for tr, f in zip(tracks_src, bgm_files):
        st = f["decoded"]
        tr["info"] = ("%.2f s | %.0f BPM | %d bars | peak %.2f dBFS | RMS %.2f dBFS"
                      % (st["duration_s"], f["meta"]["bpm"], f["meta"]["bars"],
                         st["peak_dbfs"], st["rms_dbfs"]))
    try:
        render_waveform_png(WAVEFORM_PNG, tracks_src)
        print("\n[3] waveform overview -> %s" % WAVEFORM_PNG)
    except Exception as exc:                      # pragma: no cover
        print("\n[3] waveform PNG failed: %r" % (exc,))

    # ---------------- manifest ----------------
    manifest = {
        "generator": "tools/gen_audio.py",
        "generated_by": "numpy procedural synthesis (no third-party audio)",
        "sample_rate": SR,
        "style": "modern casual board game: warm, clean, no 8-bit, no vocals",
        "bgm": [],
        "sfx": [],
    }
    for f in bgm_files:
        manifest["bgm"].append({
            "name": f["name"],
            "path": "assets/audio/bgm/%s.ogg" % f["name"],
            "format": "Ogg Vorbis (libvorbis -q:a 4), 44.1 kHz stereo",
            "duration_s": round(f["decoded"]["duration_s"], 3),
            "bar_seconds": round(f["meta"]["bar_s"], 4),
            "bpm": f["meta"]["bpm"],
            "bars": f["meta"]["bars"],
            "sample_rate": f["probe"].get("sample_rate", SR),
            "channels": f["probe"].get("channels", 2),
            "peak_dbfs": round(f["decoded"]["peak_dbfs"], 2),
            "rms_dbfs": round(f["decoded"]["rms_dbfs"], 2),
            "crest_db": round(f["decoded"]["peak_dbfs"] - f["decoded"]["rms_dbfs"], 2),
            "loop_point": f["meta"]["loop"],
            "loop_start_s": 0.0,
            "loop_end_s": round(f["decoded"]["duration_s"], 3),
            "seam_head_rms_dbfs": round(f["seam_dec"]["head_rms_dbfs"], 2),
            "seam_tail_rms_dbfs": round(f["seam_dec"]["tail_rms_dbfs"], 2),
            "seam_wrap_step": [round(v, 6) for v in f["seam_dec"]["wrap_step"]],
            "seam_click_ratio": [round(v, 3) for v in f["seam_dec"]["click_ratio"]],
            "fade": "none (gapless by construction; no global fade-out)",
            "bytes": f["bytes"],
        })
    for f in sfx_files:
        manifest["sfx"].append({
            "name": f["name"],
            "path": "assets/audio/sfx/%s.wav" % f["name"],
            "format": "PCM WAV 16-bit mono 44.1 kHz",
            "duration_s": round(f["decoded"]["duration_s"], 3),
            "sample_rate": f["wav_sr"],
            "channels": f["wav_ch"],
            "peak_dbfs": round(f["decoded"]["peak_dbfs"], 2),
            "rms_dbfs": round(f["decoded"]["rms_dbfs"], 2),
            "loop_point": "n/a (one-shot effect), %d-%d ms fade in/out"
                          % (f["fade"][0], f["fade"][1]),
            "fade_in_ms": f["fade"][0], "fade_out_ms": f["fade"][1],
            "bytes": f["bytes"],
        })
    with open(MANIFEST, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
    print("[4] manifest -> %s" % MANIFEST)

    # ---------------- summary table ----------------
    print("\n[5] final file list")
    total = 0
    for f in bgm_files + sfx_files:
        total += f["bytes"]
        print("  %-58s %8.1f KB  %6.2f s  peak %6.2f dBFS" %
              (os.path.relpath(f["path"], ROOT).replace("\\", "/"), f["bytes"] / 1024.0,
               f["decoded"]["duration_s"], f["decoded"]["peak_dbfs"]))
    print("  %-58s %8.1f KB" % ("TOTAL", total / 1024.0))
    print("\ndone.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
