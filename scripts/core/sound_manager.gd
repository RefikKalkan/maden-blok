class_name SoundManager
extends Node
## Balanced puzzle & mining SFX + looping BGM manager with Music/SFX toggles.

const COMBO_PITCHES: Array[float] = [1.0, 1.122, 1.260, 1.335, 1.498, 1.682]

var music_enabled: bool = true
var sfx_enabled: bool = true

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _bgm_player: AudioStreamPlayer


func _ready() -> void:
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

	_streams["place"] = _load_audio("res://assets/sfx/place.wav")
	_streams["clear"] = _load_audio("res://assets/sfx/clear.wav")
	_streams["dig"] = _load_audio("res://assets/sfx/dig.wav")
	_streams["coin"] = _load_audio("res://assets/sfx/coin.wav")
	_streams["buy"] = _load_audio("res://assets/sfx/buy.wav")
	_streams["gameover"] = _load_audio("res://assets/sfx/gameover.wav")
	_streams["boom"] = _load_audio("res://assets/sfx/boom.wav")

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	_bgm_player.volume_db = -10.0
	_bgm_player.finished.connect(func():
		if music_enabled and _bgm_player.stream != null:
			_bgm_player.play()
	)
	add_child(_bgm_player)

	var bgm_stream := _load_bgm()
	if bgm_stream != null:
		_bgm_player.stream = bgm_stream
		if music_enabled:
			_bgm_player.play()


func _load_bgm() -> AudioStream:
	for path in ["res://assets/sfx/bgm.ogg", "res://assets/sfx/bgm.mp3", "res://assets/sfx/bgm.wav"]:
		var st := _load_audio(path)
		if st != null:
			if st is AudioStreamWAV:
				st.loop_mode = AudioStreamWAV.LOOP_FORWARD
				st.loop_begin = 0
				st.loop_end = int(st.get_length() * st.mix_rate)
			elif st is AudioStreamOggVorbis or st is AudioStreamMP3:
				st.loop = true
			return st
	return null


func _load_audio(res_path: String) -> AudioStream:
	if ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is AudioStream:
			return res
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path) and res_path.ends_with(".wav"):
		return AudioStreamWAV.load_from_file(abs_path)
	return null


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if _bgm_player == null:
		return
	if enabled and _bgm_player.stream != null and not _bgm_player.playing:
		_bgm_player.play()
	elif not enabled and _bgm_player.playing:
		_bgm_player.stop()


func ensure_music_playing() -> void:
	if music_enabled and _bgm_player != null and _bgm_player.stream != null and not _bgm_player.playing:
		_bgm_player.play()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled


func play_place() -> void:
	_play("place", -5.0, randf_range(0.96, 1.04))


func play_clear(combo: int) -> void:
	var idx := clampi(combo - 1, 0, COMBO_PITCHES.size() - 1)
	_play("clear", -3.0, COMBO_PITCHES[idx])


func play_dig() -> void:
	_play("dig", -7.0, randf_range(0.92, 1.08))


func play_coin() -> void:
	_play("coin", -6.0, 1.0)


func play_buy() -> void:
	_play("buy", -4.0, 1.0)


func play_gameover() -> void:
	_play("gameover", -4.0, 1.0)


func play_boom() -> void:
	_play("boom", -2.0, randf_range(0.95, 1.05))


func _play(key: String, vol_db: float, pitch: float) -> void:
	if not sfx_enabled:
		return
	var stream: AudioStream = _streams.get(key, null)
	if stream == null or _pool.is_empty():
		return
	var player := _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	player.stream = stream
	player.volume_db = vol_db
	player.pitch_scale = pitch
	player.play()
