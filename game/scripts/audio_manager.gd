extends Node
## Data-driven procedural + file-override AudioManager for BeetSchwestern.
## Supports: audio.json config, procedural 16-bit PCM synthesis fallbacks,
## multi-layer ambient crossfades, adaptive cozy music, Flora & Rosa voices,
## 3D spatial water sounds, classroom Ruhemodus, M-key mute, persistence, and tab-pause.

signal settings_changed()

const SAMPLE_RATE: int = 22050
const SETTINGS_KEY: String = "audio_settings_v1"

# User-configurable audio settings
var is_muted: bool = false
var quiet_mode: bool = false # "Ruhemodus" (nur leise UI-Töne)
var volumes: Dictionary = {
	"master": 0.85,
	"music": 0.65,
	"ambient": 0.60,
	"sfx": 0.80,
	"ui": 0.75,
	"voice": 0.75,
}

# Runtime state
var _unlocked: bool = false
var _tab_paused: bool = false
var _max_sfx: int = 10
var _sound_defs: Dictionary = {} # id -> dict
var _sound_streams: Dictionary = {} # id -> AudioStream
var _last_play_ms: Dictionary = {} # id -> int

var _sfx_players: Array[AudioStreamPlayer] = []
var _music_player: AudioStreamPlayer
var _adaptive_music_player: AudioStreamPlayer

# Ambient crossfade layers
var _amb_players: Dictionary = {} # layer_key -> AudioStreamPlayer
var _amb_targets: Dictionary = {} # layer_key -> float (0..1)
var _amb_levels: Dictionary = {} # layer_key -> float (0..1)

# Context for adaptive audio
var _ctx_hour: float = 9.5
var _ctx_weather: String = "Sonne"
var _ctx_season: int = 0
var _ctx_mode: String = "inspect"
var _ctx_visitors: bool = false
var _ctx_market_day: bool = false
var _ctx_garden_show: bool = false
var _ambient_event_timer: float = 4.0

var _water_loop_stream: AudioStreamWAV


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_audio_config()
	_setup_players()
	_load_saved_settings()


func _load_audio_config() -> void:
	var path := "res://data/audio.json"
	if not FileAccess.file_exists(path):
		push_warning("Missing data/audio.json")
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	_max_sfx = clampi(int(d.get("max_simultaneous_sfx", 10)), 4, 16)
	var list: Variant = d.get("sounds", [])
	if list is Array:
		for item in list:
			if item is Dictionary:
				var sid: String = str(item.get("id", ""))
				if sid != "":
					_sound_defs[sid] = item


func _setup_players() -> void:
	# 1. Pooled SFX/UI/Voice players
	for _i in range(_max_sfx):
		var sp := AudioStreamPlayer.new()
		add_child(sp)
		_sfx_players.append(sp)

	# 2. Primary background music (file if available, else procedural)
	_music_player = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/garden_ambient.ogg"):
		var stream: AudioStream = load("res://assets/audio/garden_ambient.ogg")
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_music_player.stream = stream
	else:
		_music_player.stream = _synth_cozy_music_loop(0)
	add_child(_music_player)

	# 3. Adaptive melodic layer (glockenspiel/flute/guitar shimmer for season/mode)
	_adaptive_music_player = AudioStreamPlayer.new()
	_adaptive_music_player.stream = _synth_cozy_music_loop(1)
	add_child(_adaptive_music_player)

	# 4. Ambient crossfade layers
	var amb_specs := {
		"rain": _synth_rain_loop(),
		"wind": _synth_wind_loop(),
		"crickets": _synth_crickets_loop(),
		"visitors": _synth_visitors_loop(),
	}
	for k in amb_specs.keys():
		var ap := AudioStreamPlayer.new()
		ap.stream = amb_specs[k]
		ap.volume_db = -80.0
		add_child(ap)
		_amb_players[k] = ap
		_amb_targets[k] = 0.0
		_amb_levels[k] = 0.0

	# 5. Spatial 3D water loop stream
	_water_loop_stream = _synth_water_loop()


func _load_saved_settings() -> void:
	var res: Dictionary = await PillowfortStorage.get_value(SETTINGS_KEY, null)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		var d: Dictionary = res["data"]
		is_muted = bool(d.get("is_muted", false))
		quiet_mode = bool(d.get("quiet_mode", false))
		if d.get("volumes") is Dictionary:
			for k in volumes.keys():
				volumes[k] = clampf(float((d["volumes"] as Dictionary).get(k, volumes[k])), 0.0, 1.0)
	_apply_live_volumes()
	settings_changed.emit()


func save_settings() -> void:
	PillowfortStorage.set_value(SETTINGS_KEY, {
		"is_muted": is_muted,
		"quiet_mode": quiet_mode,
		"volumes": volumes.duplicate(),
	})


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_tab_paused = true
		_pause_all_loops(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_tab_paused = false
		_pause_all_loops(false)


func _pause_all_loops(paused: bool) -> void:
	if _music_player:
		_music_player.stream_paused = paused
	if _adaptive_music_player:
		_adaptive_music_player.stream_paused = paused
	for k in _amb_players.keys():
		var ap: AudioStreamPlayer = _amb_players[k]
		if ap:
			ap.stream_paused = paused


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo and ek.keycode == KEY_M:
			toggle_mute()
	if not _unlocked and (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch):
		_unlock_audio()


func _unlock_audio() -> void:
	if _unlocked:
		return
	_unlocked = true
	if _music_player and _music_player.stream and not _music_player.playing:
		_music_player.play()
	if _adaptive_music_player and _adaptive_music_player.stream and not _adaptive_music_player.playing:
		_adaptive_music_player.play()
	for k in _amb_players.keys():
		var ap: AudioStreamPlayer = _amb_players[k]
		if ap and not ap.playing:
			ap.play()
	_apply_live_volumes()


func set_volume(cat: String, val: float) -> void:
	volumes[cat] = clampf(val, 0.0, 1.0)
	_apply_live_volumes()
	save_settings()
	settings_changed.emit()


func set_quiet_mode(enabled: bool) -> void:
	quiet_mode = enabled
	_apply_live_volumes()
	save_settings()
	settings_changed.emit()


func toggle_mute() -> bool:
	is_muted = not is_muted
	_apply_live_volumes()
	save_settings()
	settings_changed.emit()
	return is_muted


func _get_effective_gain(category: String) -> float:
	if is_muted or _tab_paused:
		return 0.0
	var master_g: float = float(volumes.get("master", 0.85))
	if quiet_mode:
		if category == "ui":
			return master_g * float(volumes.get("ui", 0.75)) * 0.45
		return 0.0
	return master_g * float(volumes.get(category, 0.75))


func set_context(hour: float, weather: String, season: int, mode: String, has_visitors: bool, is_market: bool, is_show: bool = false) -> void:
	_ctx_hour = hour
	_ctx_weather = weather
	_ctx_season = season
	_ctx_mode = mode
	_ctx_visitors = has_visitors
	_ctx_market_day = is_market
	_ctx_garden_show = is_show

	_amb_targets["rain"] = 0.85 if weather == "Regen" else 0.0
	_amb_targets["wind"] = 0.45 if (season == 2 or season == 3 or weather == "Hitzewelle") else 0.16
	_amb_targets["crickets"] = 0.55 if (hour >= 18.5 or hour <= 5.5) and weather != "Regen" else 0.0
	_amb_targets["visitors"] = 0.45 if has_visitors and hour >= 9.0 and hour <= 20.0 else 0.0


func _process(delta: float) -> void:
	if not _unlocked or _tab_paused:
		return

	# Smooth ambient layer crossfades
	var amb_gain := _get_effective_gain("ambient")
	for k in _amb_players.keys():
		var cur: float = float(_amb_levels.get(k, 0.0))
		var tgt: float = float(_amb_targets.get(k, 0.0))
		cur = lerpf(cur, tgt, clampf(delta * 1.4, 0.0, 1.0))
		_amb_levels[k] = cur
		var ap: AudioStreamPlayer = _amb_players[k]
		var g := cur * amb_gain
		ap.volume_db = linear_to_db(maxf(0.0001, g)) if g > 0.001 else -80.0

	_apply_music_adaptation(delta)

	# Occasional natural ambient one-shots (morning birds, night owl, rain thunder)
	_ambient_event_timer -= delta
	if _ambient_event_timer <= 0.0:
		_ambient_event_timer = randf_range(7.0, 14.0)
		if amb_gain > 0.05:
			if _ctx_weather == "Regen" and randf() < 0.28:
				_play_procedural_oneshot(_synth_thunder(), 0.45 * amb_gain, randf_range(0.85, 1.05))
			elif _ctx_hour >= 6.0 and _ctx_hour <= 11.5 and _ctx_weather != "Regen":
				play_sfx("bird_chirp", 0.12)
			elif _ctx_hour >= 21.0 or _ctx_hour <= 4.5:
				_play_procedural_oneshot(_synth_owl(), 0.32 * amb_gain, randf_range(0.95, 1.05))


func _apply_music_adaptation(_delta: float) -> void:
	var mus_gain := _get_effective_gain("music")
	if _music_player:
		var mode_scale := 0.72 if _ctx_mode == "build" else (1.05 if (_ctx_market_day or _ctx_garden_show) else 0.90)
		var g := mus_gain * 0.34 * mode_scale
		_music_player.volume_db = linear_to_db(maxf(0.0001, g)) if g > 0.001 else -80.0
	if _adaptive_music_player:
		var layer_scale := 0.18 if _ctx_mode == "build" else (0.50 if (_ctx_market_day or _ctx_garden_show) else 0.28)
		var g2 := mus_gain * layer_scale
		_adaptive_music_player.volume_db = linear_to_db(maxf(0.0001, g2)) if g2 > 0.001 else -80.0
		_adaptive_music_player.pitch_scale = 1.06 if _ctx_garden_show else (1.03 if _ctx_market_day else (0.96 if _ctx_season == 3 else 1.0))


func _apply_live_volumes() -> void:
	_apply_music_adaptation(0.0)


func create_spatial_water_player() -> AudioStreamPlayer3D:
	var p3d := AudioStreamPlayer3D.new()
	p3d.stream = _water_loop_stream
	p3d.unit_size = 3.5
	p3d.max_distance = 12.0
	p3d.volume_db = -14.0
	p3d.autoplay = true
	return p3d


func get_material_place_sfx(object_id: String) -> String:
	if object_id in ["hochbeet_stein", "kraeuterspirale", "natursteinweg", "vogeltraenke", "zisterne"]:
		return "place_stone"
	if object_id in ["terrakotta_kuebel"]:
		return "place_gravel"
	if object_id in ["gartenlaterne", "solarpaneel", "saftpresse"]:
		return "place_metal"
	if object_id in ["kompost", "gartenteich"]:
		return "place_earth"
	return "place_wood"


func play_voice_blip(speaker: String) -> void:
	play_sfx("voice_rosa" if speaker == "rosa" else "voice_flora", 0.10)


func play_speaker_jingle(speaker: String) -> void:
	play_sfx("jingle_rosa" if speaker == "rosa" else "jingle_flora", 0.02)


func play_sfx(sfx_name: String, pitch_jitter_override: float = -1.0) -> void:
	if not _unlocked:
		return
	var now_ms := Time.get_ticks_msec()
	if _last_play_ms.has(sfx_name) and now_ms - int(_last_play_ms[sfx_name]) < 45:
		return
	_last_play_ms[sfx_name] = now_ms

	var def: Dictionary = _sound_defs.get(sfx_name, {"kategorie": "sfx", "lautstaerke": 0.75, "fallback": "ui_click"})
	var cat: String = str(def.get("kategorie", "sfx"))
	var eff_gain := _get_effective_gain(cat)
	if eff_gain <= 0.001:
		return

	var stream := _get_or_build_stream(sfx_name, def)
	if stream == null:
		return

	var vars: Dictionary = def.get("variationen", {})
	var pj: float = pitch_jitter_override if pitch_jitter_override >= 0.0 else float(vars.get("pitch", 0.05))
	var vj: float = float(vars.get("vol", 0.04))
	var base_v: float = float(def.get("lautstaerke", 0.75))
	var final_gain := clampf(base_v * eff_gain * randf_range(1.0 - vj, 1.0 + vj), 0.001, 1.2)
	var pitch := randf_range(1.0 - pj, 1.0 + pj)

	_play_procedural_oneshot(stream, final_gain, pitch)


func _play_procedural_oneshot(stream: AudioStream, gain: float, pitch: float) -> void:
	if gain <= 0.001 or _sfx_players.is_empty():
		return
	for sp in _sfx_players:
		if not sp.playing:
			sp.stream = stream
			sp.volume_db = linear_to_db(gain)
			sp.pitch_scale = pitch
			sp.play()
			return
	var first := _sfx_players[0]
	first.stream = stream
	first.volume_db = linear_to_db(gain)
	first.pitch_scale = pitch
	first.play()


func _get_or_build_stream(sid: String, def: Dictionary) -> AudioStream:
	if _sound_streams.has(sid):
		return _sound_streams[sid]
	var fpath: String = str(def.get("datei", ""))
	if fpath != "" and ResourceLoader.exists(fpath):
		var loaded: AudioStream = load(fpath)
		if loaded != null:
			_sound_streams[sid] = loaded
			return loaded
	var fb: String = str(def.get("fallback", "ui_click"))
	var gen := _synth_fallback(fb)
	_sound_streams[sid] = gen
	return gen


# ==============================================================================
# PROCEDURAL 16-BIT PCM AUDIO SYNTHESIZER (Zero external file dependencies!)
# ==============================================================================
func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	wav.loop_end = samples.size()
	wav.data = bytes
	return wav


func _synth_notes(notes: Array, dur_each: float, wave: String = "sine", decay: float = 5.0) -> AudioStreamWAV:
	var n_each := int(SAMPLE_RATE * dur_each)
	var total := n_each * notes.size()
	var buf := PackedFloat32Array()
	buf.resize(total)
	for idx in range(notes.size()):
		var freq: float = float(notes[idx])
		for i in range(n_each):
			var t := float(i) / float(SAMPLE_RATE)
			var env := minf(1.0, t / 0.008) * exp(-t * decay)
			var ph := TAU * freq * t
			var v := sin(ph)
			if wave == "tri":
				v = asin(sin(ph)) * (2.0 / PI)
			elif wave == "bell":
				v = 0.65 * sin(ph) + 0.25 * sin(ph * 2.0) + 0.10 * sin(ph * 3.0)
			buf[idx * n_each + i] = v * env * 0.55
	return _make_wav(buf, false)


func _synth_noise_hit(dur: float, lp: float, tone_hz: float, decay: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var filt := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := minf(1.0, t / 0.005) * exp(-t * decay)
		var rnd := randf_range(-1.0, 1.0)
		filt = lerpf(filt, rnd, lp)
		var tone := sin(TAU * tone_hz * t) if tone_hz > 0.0 else 0.0
		buf[i] = (filt * 0.65 + tone * 0.35) * env * 0.6
	return _make_wav(buf, false)


func _synth_fallback(fb: String) -> AudioStreamWAV:
	match fb:
		"ui_click": return _synth_notes([620.0], 0.06, "tri", 35.0)
		"ui_hover": return _synth_notes([780.0], 0.035, "sine", 55.0)
		"ui_open": return _synth_notes([440.0, 587.0], 0.065, "sine", 16.0)
		"ui_close": return _synth_notes([523.0, 392.0], 0.065, "sine", 16.0)
		"ui_tab": return _synth_notes([540.0, 660.0], 0.045, "tri", 26.0)
		"ui_rotate": return _synth_notes([480.0, 560.0], 0.04, "tri", 32.0)
		"ui_undo": return _synth_notes([520.0, 410.0], 0.06, "sine", 18.0)
		"ui_error": return _synth_notes([220.0, 175.0], 0.10, "tri", 12.0)
		"chime_unlock": return _synth_notes([523.0, 659.0, 784.0, 1046.0], 0.08, "bell", 9.0)
		"fanfare_level": return _synth_notes([523.0, 659.0, 784.0, 1046.0, 1318.0], 0.10, "bell", 6.0)
		"fanfare_quest": return _synth_notes([440.0, 554.0, 659.0, 880.0], 0.11, "bell", 6.0)
		"coin_in": return _synth_notes([987.0, 1318.0], 0.085, "bell", 14.0)
		"coin_out": return _synth_notes([659.0, 493.0], 0.075, "tri", 16.0)
		"mat_wood": return _synth_noise_hit(0.11, 0.22, 165.0, 22.0)
		"mat_stone": return _synth_noise_hit(0.10, 0.45, 290.0, 28.0)
		"mat_gravel": return _synth_noise_hit(0.14, 0.55, 0.0, 18.0)
		"mat_earth": return _synth_noise_hit(0.15, 0.18, 95.0, 16.0)
		"mat_metal": return _synth_notes([880.0, 1180.0], 0.08, "bell", 18.0)
		"mat_demolish": return _synth_noise_hit(0.16, 0.30, 120.0, 14.0)
		"garden_seed": return _synth_noise_hit(0.12, 0.25, 180.0, 20.0)
		"garden_water": return _synth_noise_hit(0.28, 0.35, 340.0, 7.0)
		"garden_harvest": return _synth_notes([523.0, 698.0, 880.0], 0.07, "bell", 14.0)
		"garden_mow": return _synth_noise_hit(0.22, 0.42, 130.0, 10.0)
		"garden_prune": return _synth_noise_hit(0.08, 0.72, 920.0, 38.0)
		"garden_pling": return _synth_notes([880.0, 1174.0], 0.09, "bell", 12.0)
		"proc_cook": return _synth_noise_hit(0.26, 0.25, 240.0, 6.0)
		"proc_press": return _synth_noise_hit(0.24, 0.18, 150.0, 8.0)
		"proc_dry": return _synth_noise_hit(0.22, 0.50, 0.0, 9.0)
		"proc_done": return _synth_notes([659.0, 784.0, 1046.0], 0.09, "bell", 10.0)
		"animal_chicken": return _synth_notes([540.0, 680.0, 520.0], 0.06, "tri", 18.0)
		"animal_bee": return _synth_noise_hit(0.24, 0.15, 210.0, 5.0)
		"animal_frog": return _synth_notes([190.0, 240.0], 0.11, "tri", 10.0)
		"animal_dog": return _synth_notes([320.0, 260.0], 0.09, "tri", 14.0)
		"animal_bird": return _synth_notes([1650.0, 2100.0, 1820.0], 0.055, "sine", 22.0)
		"voice_flora": return _synth_notes([640.0], 0.048, "sine", 34.0)
		"voice_rosa": return _synth_notes([430.0], 0.058, "sine", 26.0)
		"jingle_flora": return _synth_notes([659.0, 784.0, 987.0], 0.075, "bell", 11.0)
		"jingle_rosa": return _synth_notes([440.0, 523.0, 659.0], 0.085, "bell", 9.0)
		_: return _synth_notes([520.0], 0.06, "sine", 28.0)


func _synth_cozy_music_loop(variant: int) -> AudioStreamWAV:
	# Gentle pentatonic acoustic pluck / glockenspiel loop (4 seconds)
	var scale := [261.6, 293.7, 329.6, 392.0, 440.0, 523.3, 587.3, 659.3]
	var pattern := [0, 2, 4, 5, 4, 2, 3, 1] if variant == 0 else [5, 7, 5, 4, 5, 6, 4, 2]
	var dur_each := 0.5
	var n_each := int(SAMPLE_RATE * dur_each)
	var buf := PackedFloat32Array()
	buf.resize(n_each * pattern.size())
	for idx in range(pattern.size()):
		var freq: float = scale[pattern[idx]]
		for i in range(n_each):
			var t := float(i) / float(SAMPLE_RATE)
			var env := minf(1.0, t / 0.015) * exp(-t * 4.2)
			var ph := TAU * freq * t
			var v := 0.65 * sin(ph) + 0.25 * sin(ph * 2.0)
			buf[idx * n_each + i] = v * env * 0.26
	return _make_wav(buf, true)


func _synth_rain_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE * 2
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in range(n):
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.26)
		buf[i] = lp * 0.22
	return _make_wav(buf, true)


func _synth_wind_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE * 3
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.04)
		var mod := 0.6 + 0.4 * sin(TAU * t / 3.0)
		buf[i] = lp * mod * 0.28
	return _make_wav(buf, true)


func _synth_crickets_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE * 2
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var pulse := maxf(0.0, sin(TAU * 4.0 * t)) * maxf(0.0, sin(TAU * 0.5 * t))
		buf[i] = sin(TAU * 4100.0 * t) * pulse * 0.08
	return _make_wav(buf, true)


func _synth_visitors_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE * 2
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.09)
		var mod := 0.5 + 0.5 * sin(TAU * 1.5 * t)
		buf[i] = lp * mod * 0.14
	return _make_wav(buf, true)


func _synth_water_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE * 2
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.18)
		var babble := 0.65 + 0.35 * sin(TAU * 2.5 * t)
		buf[i] = (lp * 0.20 + sin(TAU * (380.0 + 90.0 * sin(TAU * 3.0 * t)) * t) * 0.03) * babble
	return _make_wav(buf, true)


func _synth_thunder() -> AudioStreamWAV:
	return _synth_noise_hit(1.1, 0.06, 58.0, 2.2)


func _synth_owl() -> AudioStreamWAV:
	return _synth_notes([392.0, 330.0], 0.22, "sine", 5.5)
