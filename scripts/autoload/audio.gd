extends Node
## 音频总线：BGM 交叉淡入淡出 + 音效池。文件缺失时静默降级，不阻塞游戏。

const BGM_TRACKS := {
	# 剧情 BGM：按文件名对应
	"peace": "res://assets/audio/bgm/bgm_peace.ogg",    # 1 序章，平和的村子
	"depart": "res://assets/audio/bgm/bgm_depart.ogg",  # 2 启程
	"battle": "res://assets/audio/bgm/bgm_battle.ogg",  # 对局中 BGM
	"truth": "res://assets/audio/bgm/bgm_truth.ogg",    # 4 真实的村子？
}

const SFX_FILES := {
	"click": "res://assets/audio/sfx/sfx_click.wav",
	"place": "res://assets/audio/sfx/sfx_place.wav",
	"flip": "res://assets/audio/sfx/sfx_flip.wav",
	"warn": "res://assets/audio/sfx/sfx_warn.wav",
	"tick": "res://assets/audio/sfx/sfx_tick.wav",
	"item": "res://assets/audio/sfx/sfx_item.wav",
	"hint": "res://assets/audio/sfx/sfx_hint.wav",
	"win": "res://assets/audio/sfx/sfx_win.wav",
	"lose": "res://assets/audio/sfx/sfx_lose.wav",
	"special": "res://assets/audio/sfx/sfx_special.wav",
	"dialog": "res://assets/audio/sfx/sfx_dialog.wav",
	"blackout": "res://assets/audio/sfx/sfx_blackout.wav",
	"coin": "res://assets/audio/sfx/sfx_coin.wav",
	"error": "res://assets/audio/sfx/sfx_error.wav",
	"crush": "res://assets/audio/sfx/sfx_crush.wav",
	"bomb": "res://assets/audio/sfx/sfx_bomb.wav",
}

## 用户提供的真实录音与合成音效之间的播放增益（dB），不修改源文件
const SFX_GAIN_DB := {
	"click": 0.0,
	"dialog": 3.0,
	"warn": 0.0,
	"place": -4.0,
	"flip": -5.0,
	"crush": 0.0,
	"bomb": -3.0,
}

const FADE_TIME := 0.9
const SFX_VOICES := 6

var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _bgm_active_a := true
var _sfx_pool: Array[AudioStreamPlayer] = []
var _warn_player: AudioStreamPlayer
var _sfx_next := 0
var _sfx_cache := {}
var _current_track := ""
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_a = _make_player("BgmA")
	_bgm_b = _make_player("BgmB")
	for i in SFX_VOICES:
		var p := _make_player("Sfx%d" % i)
		_sfx_pool.append(p)
	_warn_player = _make_player("SfxWarn")
	for key in SFX_FILES.keys():
		var stream := _load_stream(SFX_FILES[key])
		if stream != null:
			_sfx_cache[key] = stream
	_apply_volumes()


func _make_player(player_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = player_name
	p.bus = "Master"
	add_child(p)
	return p


func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	return load(path)


func _apply_volumes() -> void:
	var vol := 0.0 if GameSettings.muted else GameSettings.bgm_volume
	vol = clampf(vol, 0.0, 1.0)
	# 感知线性：Square 曲线让滑块手感更自然。
	var linear := vol * vol
	var active := _bgm_a if _bgm_active_a else _bgm_b
	var idle := _bgm_b if _bgm_active_a else _bgm_a
	active.volume_db = _to_db(linear)
	idle.volume_db = _to_db(0.0)


func _to_db(linear: float) -> float:
	if linear <= 0.0001:
		return -80.0
	return linear_to_db(linear)


func play_bgm(track: String) -> void:
	# 旧调用名兼容
	if track == "menu":
		track = "peace"
	elif track == "game":
		track = "battle"
	if track == _current_track:
		_apply_volumes()
		return
	var path: String = BGM_TRACKS.get(track, "")
	if path == "":
		return
	var stream := _load_stream(path)
	if stream == null:
		_current_track = track
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true
	_current_track = track

	var active := _bgm_a if _bgm_active_a else _bgm_b
	var idle := _bgm_b if _bgm_active_a else _bgm_a

	# 旧曲淡出，新曲淡入。
	if idle.playing:
		idle.stop()
	idle.stream = stream
	idle.volume_db = -80.0
	idle.play()
	_bgm_active_a = not _bgm_active_a
	active = idle
	var target := _to_db(0.0 if GameSettings.muted else GameSettings.bgm_volume * GameSettings.bgm_volume)
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(active, "volume_db", target, FADE_TIME)
	if _bgm_a.playing:
		_fade_tween.tween_property(_bgm_a, "volume_db", -80.0, FADE_TIME)
	if _bgm_b.playing:
		_fade_tween.tween_property(_bgm_b, "volume_db", -80.0, FADE_TIME)


func stop_bgm() -> void:
	_current_track = ""
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	for p in [_bgm_a, _bgm_b]:
		if p.playing:
			_fade_tween.tween_property(p, "volume_db", -80.0, 0.5)


func play_sfx(key: String) -> void:
	if GameSettings.muted:
		return
	var stream: AudioStream = _sfx_cache.get(key, null)
	if stream == null:
		return
	var gain: float = float(SFX_GAIN_DB.get(key, 0.0))
	if key == "warn":
		# 倒计时 7 秒的滴答声专用播放器，回合结束时可以立即停止
		_warn_player.stream = stream
		_warn_player.volume_db = _to_db(clampf(GameSettings.sfx_volume, 0.0, 1.0)) + gain
		_warn_player.play()
		return
	var p := _sfx_pool[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_pool.size()
	p.stream = stream
	p.volume_db = _to_db(clampf(GameSettings.sfx_volume, 0.0, 1.0)) + gain
	p.play()


func stop_warn() -> void:
	if _warn_player != null and _warn_player.playing:
		_warn_player.stop()


func refresh_volumes() -> void:
	_apply_volumes()
	if _current_track != "":
		var active := _bgm_a if _bgm_active_a else _bgm_b
		var target := _to_db(0.0 if GameSettings.muted else GameSettings.bgm_volume * GameSettings.bgm_volume)
		var t := create_tween()
		t.tween_property(active, "volume_db", target, 0.15)
