extends Node

var disabled = false
var streams: Dictionary = {}
var voices: Array = []
var music: AudioStreamPlayer
var last_ms: Dictionary = {}
var gesture_ok := true
const VOICES = 8
const TRACKS := ["music_forge", "music_frost", "music_bog", "music_sky", "music_void"]
var track := "music"
## Music level while the pause screen is up.
const PAUSE_DUCK := 0.3

## Swap the music loop (biome change). Same track keeps playing without a restart.
func set_track(name: String) -> void:
	if disabled or music == null:
		track = name
		return
	if name == track or not streams.has(name):
		return
	track = name
	music.stream = streams[name]
	if gesture_ok and _music_linear() > 0.01:
		music.play()

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		disabled = true
		return
	gesture_ok = not OS.has_feature("web")
	for name in ["music", "hit", "kill", "dash", "hurt", "ui", "draft", "ready", "slam", "die", "win", "boss", "low", "coin"]:
		var s = load("res://audio/%s.wav" % name)
		if s != null:
			streams[name] = s
	# One music loop per biome; the Crypt uses the main theme.
	for name in TRACKS:
		var t = load("res://audio/%s.wav" % name)
		if t != null:
			streams[name] = t
	for name in ["music"] + TRACKS:
		if streams.has(name) and streams[name] is AudioStreamWAV:
			# The import loops forward over the whole file; keep a guard so a
			# re-import without loop points still loops cleanly.
			var mw: AudioStreamWAV = streams[name]
			mw.loop_mode = AudioStreamWAV.LOOP_FORWARD
			if mw.loop_end <= mw.loop_begin:
				mw.loop_begin = 0
				mw.loop_end = int(round(mw.get_length() * float(mw.mix_rate))) - 1
	# Many hits at once must not clip the output: a hard limiter on Master
	# (desktop/Android mixer; Web sample playback bypasses bus effects).
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, lim)
	music = AudioStreamPlayer.new()
	music.stream = streams.get("music")
	add_child(music)
	for _i in VOICES:
		var p = AudioStreamPlayer.new()
		add_child(p)
		voices.append(p)
	apply_volumes()
	if gesture_ok and music.stream != null and _music_linear() > 0.01:
		music.play()

func _process(_dt: float) -> void:
	if disabled or music == null or not gesture_ok or music.stream_paused:
		return
	if _music_linear() > 0.01 and music.stream != null and not music.playing:
		music.play()

func unlock_from_gesture() -> void:
	if disabled:
		return
	if gesture_ok:
		return
	gesture_ok = true
	if music != null and music.stream != null and _music_linear() > 0.01 and not music.playing:
		music.play()

func play(name: String, min_gap: float = 0.045, pitch: float = 1.0) -> void:
	if disabled:
		return
	if not gesture_ok:
		unlock_from_gesture()
	if _sfx_linear() <= 0.001:
		return
	if not streams.has(name):
		return
	var now = Time.get_ticks_msec()
	if now - int(last_ms.get(name, -9999)) < int(min_gap * 1000.0):
		return
	last_ms[name] = now
	var voice: AudioStreamPlayer = null
	for p in voices:
		if not p.playing:
			voice = p
			break
	if voice == null:
		voice = voices[0]
	voice.stream = streams[name]
	voice.pitch_scale = pitch
	voice.volume_db = _db(_sfx_linear())
	voice.play()

## Music stops while the app is in the background and picks up where it left off on return.
func _notification(what: int) -> void:
	if disabled or music == null:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			music.stream_paused = true
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			music.stream_paused = false
			apply_volumes()

func apply_volumes() -> void:
	if disabled or music == null:
		return
	music.volume_db = _db(_music_linear() * _duck())

func _duck() -> float:
	if not is_instance_valid(Game):
		return 1.0
	if Game.suspended:
		return PAUSE_DUCK
	match Game.phase:
		Game.Phase.DRAFT, Game.Phase.REPLACE:
			return 0.62
		Game.Phase.DEAD, Game.Phase.VICTORY:
			return 0.45
		_:
			return 1.0

func _music_linear() -> float:
	return float(SaveManager.setting("music", 0.6))

func _sfx_linear() -> float:
	return float(SaveManager.setting("sfx", 0.8))

func _db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(linear)
