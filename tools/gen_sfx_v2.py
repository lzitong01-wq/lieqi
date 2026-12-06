#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""gen_sfx_v2.py — 与四首剧情 BGM（A 小调 / D 小调、温暖原声+氛围）匹配的游戏音效。

设计：
* click / dialog / warn / place / flip / crush / bomb 使用用户提供的真实录音
  （Mixkit / SoundBible，见 docs/audio_licenses.txt），本脚本不覆盖；
* 本脚本只生成其余 9 个补充音效：tick / hint / item / special / win / lose /
  blackout / coin / error，以拨弦、钟片、木质敲击、柔和噪声为主；
* 音高落在 BGM 的调性内（A 小调：A C D E G；失败用 D 小调：D F A）；
* 所有音效带短混响尾音，44.1 kHz / 16-bit / 单声道 WAV。

运行：python tools/gen_sfx_v2.py
"""
from __future__ import annotations

import json
import math
import os
import wave

import numpy as np

SR = 44100
RNG = np.random.default_rng(20261205)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "assets", "audio", "sfx")
MANIFEST = os.path.join(ROOT, "assets", "audio", "manifest.json")


def tt(dur: float) -> np.ndarray:
    return np.arange(max(1, int(dur * SR))) / SR


def fade(x: np.ndarray, ms: float = 4.0) -> np.ndarray:
    n = min(len(x), max(1, int(ms * SR / 1000.0)))
    if n > 1:
        x[:n] *= np.linspace(0.0, 1.0, n)
        x[-n:] *= np.linspace(1.0, 0.0, n)
    return x


def mix(*parts) -> np.ndarray:
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def norm(x: np.ndarray, peak_db: float) -> np.ndarray:
    p = float(np.max(np.abs(x))) + 1e-12
    return x * (10.0 ** (peak_db / 20.0) / p)


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    centre = math.sqrt(max(lo, 20.0) * max(hi, lo + 1.0))
    width = max((hi - lo) * 0.65, 60.0)
    h = np.exp(-0.5 * ((f - centre) / width) ** 2)
    return np.fft.irfft(spec * h, n)


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    h = 1.0 / (1.0 + (f / max(cutoff, 20.0)) ** 4)
    return np.fft.irfft(spec * h, n)


def bell(freq: float, dur: float, amp: float = 1.0, decay: float = 0.35,
         bright: float = 1.0, attack: float = 0.004) -> np.ndarray:
    t = tt(dur)
    out = np.zeros_like(t)
    # 钟片：略微非谐的分音，高次衰减更快
    partials = [(1.0, 1.0, 1.0), (2.0, 0.42 * bright, 0.72), (3.01, 0.20 * bright, 0.50),
                (4.18, 0.10 * bright, 0.36), (5.43, 0.05 * bright, 0.24)]
    for ratio, a, dk in partials:
        ph = RNG.uniform(0.0, 2.0 * math.pi)
        out += a * np.sin(2.0 * math.pi * freq * ratio * t + ph) * np.exp(-t / (decay * dk))
    # 极轻的噪声起音，避免过于电子
    out += 0.03 * RNG.normal(0.0, 1.0, len(t)) * np.exp(-t / 0.006)
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return amp * out * a


def pluck(freq: float, dur: float, amp: float = 1.0, damp: float = 0.996,
          bright: float = 0.55) -> np.ndarray:
    """Karplus-Strong 拨弦（古筝/木琴感），带一点琴体共鸣。"""
    n = max(2, int(round(SR / freq)))
    buf = RNG.uniform(-1.0, 1.0, n)
    buf = bright * buf + (1.0 - bright) * np.convolve(buf, [0.5, 0.5], mode="same")
    out = np.zeros(max(1, int(dur * SR)))
    idx = 0
    for i in range(len(out)):
        out[i] = buf[idx]
        buf[idx] = damp * 0.5 * (buf[idx] + buf[(idx + 1) % n])
        idx = (idx + 1) % n
    t = tt(dur)[:len(out)]
    body = 0.18 * np.sin(2.0 * math.pi * freq * 0.5 * t) * np.exp(-t / 0.22)
    return amp * (out * np.exp(-t / 0.55) + body)


def wood(freq: float, dur: float, amp: float = 1.0) -> np.ndarray:
    t = tt(dur)
    tone = np.sin(2.0 * math.pi * freq * t) * np.exp(-t / 0.035)
    tone += 0.5 * np.sin(2.0 * math.pi * freq * 2.32 * t) * np.exp(-t / 0.02)
    click = RNG.normal(0.0, 1.0, len(t)) * np.exp(-t / 0.006)
    return amp * (0.8 * tone + 0.5 * click)


def thud(freq: float, dur: float, amp: float = 1.0) -> np.ndarray:
    t = tt(dur)
    # 低频下坠的正弦 + 低通噪声
    f = freq * (1.0 + 0.7 * np.exp(-t / 0.03))
    phase = 2.0 * math.pi * np.cumsum(f) / SR
    low = np.sin(phase) * np.exp(-t / 0.16)
    breath = lowpass(RNG.normal(0.0, 1.0, len(t)), 320.0) * np.exp(-t / 0.09) * 2.0
    return amp * (low + 0.35 * breath)


def swish(dur: float, lo: float, hi: float, amp: float = 1.0) -> np.ndarray:
    t = tt(dur)
    noise = RNG.normal(0.0, 1.0, len(t))
    air = band(noise, lo, hi)
    env = np.sin(math.pi * np.clip(t / dur, 0.0, 1.0)) ** 1.4
    # 轻微的音高扫动，增加“翻纸/气流”感
    f = lo + (hi - lo) * 0.25 * (t / dur)
    tone = np.sin(2.0 * math.pi * np.cumsum(f) / SR) * 0.08
    return amp * (air * 0.9 + tone) * env


def reverb(x: np.ndarray, mix: float = 0.25, decay: float = 0.55, lo: float = 180.0,
           hi: float = 5200.0) -> np.ndarray:
    t = tt(decay)
    ir = RNG.normal(0.0, 1.0, len(t)) * np.exp(-t / (decay * 0.45))
    ir = band(ir, lo, hi)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    wet = np.fft.irfft(np.fft.rfft(x, len(x) + len(ir) - 1) * np.fft.rfft(ir, len(x) + len(ir) - 1))
    wet = wet[:len(x)]
    return (1.0 - mix) * x + mix * 2.0 * wet


def pad(freqs: list[float], dur: float, amp: float = 1.0, attack: float = 0.25,
        release: float = 0.7) -> np.ndarray:
    t = tt(dur)
    out = np.zeros_like(t)
    for i, f in enumerate(freqs):
        det = 1.0 + (i - 1) * 0.0015
        vib = 1.0 + 0.002 * np.sin(2.0 * math.pi * (4.2 + i * 0.3) * t)
        out += np.sin(2.0 * math.pi * f * det * vib * t + i * 0.7) / (i + 1.6)
    env = np.clip(t / attack, 0.0, 1.0) * np.clip((dur - t) / release, 0.0, 1.0)
    return amp * lowpass(out, 1400.0) * env


def write(name: str, x: np.ndarray, peak_db: float) -> dict:
    os.makedirs(SFX_DIR, exist_ok=True)
    x = np.asarray(x, dtype=np.float64)
    x = x - np.mean(x)
    x = fade(x, 4.0)
    x = norm(x, peak_db)
    x = np.clip(x, -1.0, 1.0)
    path = os.path.join(SFX_DIR, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767.0).astype(np.int16).tobytes())
    return {
        "file": os.path.basename(path),
        "seconds": round(len(x) / SR, 3),
        "peak_db": round(peak_db, 1),
        "rms_db": round(20.0 * math.log10(float(np.sqrt(np.mean(x ** 2))) + 1e-12), 1),
    }


def make() -> dict:
    out = {}

    # 非法点击 / 跳过回合
    x = mix(0.9 * wood(1680.0, 0.055, 0.8), 0.2 * bell(2640.0, 0.06, 0.3, decay=0.06, bright=0.4))
    out["tick"] = write("sfx_tick", x, -12.0)

    # 提示 / 道具 / 特殊
    x = mix(bell(880.0, 0.85, 0.9, decay=0.55, bright=0.8), 0.55 * bell(1318.51, 0.85, 0.6, decay=0.5, bright=0.7))
    out["hint"] = write("sfx_hint", reverb(x, 0.30, 0.80), -5.0)

    x = np.zeros(int(0.55 * SR))
    for i, f in enumerate([440.0, 523.25, 659.25]):
        note = mix(pluck(f, 0.45, 0.8), 0.35 * bell(f, 0.45, 0.5, decay=0.25, bright=0.6))
        start = int((0.05 + i * 0.08) * SR)
        end = min(len(x), start + len(note))
        x[start:end] += note[:end - start]
    out["item"] = write("sfx_item", reverb(x, 0.28, 0.60), -6.0)

    x = np.zeros(int(1.0 * SR))
    for i, f in enumerate([880.0, 1046.5, 1318.51, 1760.0]):
        note = mix(0.55 * bell(f, 0.9, 0.5, decay=0.45, bright=1.0), 0.2 * pluck(f, 0.7, 0.4))
        start = int(i * 0.07 * SR)
        end = min(len(x), start + len(note))
        x[start:end] += note[:end - start]
    x = mix(x, 0.12 * swish(0.9, 2500.0, 8000.0, 0.5))
    out["special"] = write("sfx_special", reverb(x, 0.35, 0.95), -5.0)

    # 胜 / 负
    x = np.zeros(int(1.7 * SR))
    for i, f in enumerate([220.0, 261.63, 329.63, 440.0, 659.25]):
        note = mix(0.55 * bell(f, 1.5, 0.6, decay=0.7, bright=0.8), 0.35 * pluck(f, 1.2, 0.5))
        start = int(i * 0.13 * SR)
        end = min(len(x), start + len(note))
        x[start:end] += note[:end - start]
    x = mix(x, 0.10 * pad([110.0, 164.81], 1.7, 0.5, attack=0.08, release=0.9))
    out["win"] = write("sfx_win", reverb(x, 0.32, 1.00), -4.0)

    x = mix(0.75 * pad([146.83, 174.61, 220.0], 1.8, 0.8, attack=0.02, release=1.0),
            0.45 * pad([73.42, 110.0], 1.8, 0.7, attack=0.02, release=1.1),
            0.22 * thud(73.42, 0.6, 0.7),
            0.10 * swish(1.8, 120.0, 900.0, 0.5))
    out["lose"] = write("sfx_lose", reverb(x, 0.30, 0.90), -5.0)

    # 黑屏 / 购买 / 失败
    x = mix(swish(1.0, 80.0, 500.0, 0.9), 0.4 * thud(55.0, 1.0, 0.5))
    out["blackout"] = write("sfx_blackout", reverb(x, 0.35, 0.9), -10.0)

    x = np.zeros(int(0.6 * SR))
    for i, f in enumerate([1318.51, 1760.0]):
        note = 0.6 * bell(f, 0.55, 0.6, decay=0.35, bright=0.9)
        start = int(i * 0.06 * SR)
        end = min(len(x), start + len(note))
        x[start:end] += note[:end - start]
    out["coin"] = write("sfx_coin", reverb(x, 0.22, 0.55), -6.0)

    x = mix(0.8 * thud(146.83, 0.22, 0.9), 0.25 * wood(440.0, 0.08, 0.4))
    out["error"] = write("sfx_error", reverb(x, 0.15, 0.30), -9.0)

    return out


def wav_stats(path: str) -> dict:
    import wave
    with wave.open(path, "rb") as w:
        data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
        dur = len(data) / w.getframerate()
        peak = 20.0 * math.log10(float(np.max(np.abs(data))) + 1e-9)
        rms = 20.0 * math.log10(float(np.sqrt(np.mean(data ** 2))) + 1e-9)
    return {"file": os.path.basename(path), "seconds": round(dur, 2),
            "peak_db": round(peak, 1), "rms_db": round(rms, 1)}


def main() -> None:
    sfx = make()
    provided = {
        "click": "sfx_click.wav", "dialog": "sfx_dialog.wav", "warn": "sfx_warn.wav",
        "place": "sfx_place.wav", "flip": "sfx_flip.wav",
        "crush": "sfx_crush.wav", "bomb": "sfx_bomb.wav",
    }
    provided_stats = {k: wav_stats(os.path.join(SFX_DIR, f)) for k, f in provided.items()}
    attribution = ('Sound effects "Crumbling" by Mike Koenig and "Blast" by SoundBible.com '
                   'from https://soundbible.com, licensed under CC BY 3.0.')
    manifest = {
        "note": "BGM：四首剧情 MP3 + 对局 BGM（转 OGG）。音效：7 个用户提供的真实录音 + 9 个本脚本补充音效。",
        "bgm": {
            "peace": "assets/audio/bgm/bgm_peace.ogg (1序章，平和的村子)",
            "depart": "assets/audio/bgm/bgm_depart.ogg (2启程)",
            "battle": "assets/audio/bgm/bgm_battle.ogg (对局中bgm)",
            "truth": "assets/audio/bgm/bgm_truth.ogg (4真实的村子？)",
        },
        "sfx_provided": provided_stats,
        "sfx_generated": sfx,
        "license_file": "docs/audio_licenses.txt",
        "attribution": attribution,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    for k, v in provided_stats.items():
        print(f"provided {k:8s} {v['seconds']:.2f}s peak {v['peak_db']:5.1f} rms {v['rms_db']:5.1f}")
    for k, v in sfx.items():
        print(f"generated {k:8s} {v['seconds']:.2f}s peak {v['peak_db']:5.1f} rms {v['rms_db']:5.1f}")


if __name__ == "__main__":
    main()
