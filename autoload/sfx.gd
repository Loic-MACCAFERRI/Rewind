extends Node
## Sound effects (autoload "Sfx").
##
## There are no audio files in the project: every sound is synthesised into an
## AudioStreamWAV when the game starts (takes a fraction of a second). This keeps
## the project asset-free and shows how simple game sounds are built:
## an oscillator (sine/square/saw/noise) + a pitch sweep + a volume envelope.
##
## Usage:  Sfx.play("jump")   or   Sfx.play_at("crumble", global_position)
##
## Buses:  Master <- Music (the background loop)
##          Master <- Sfx <- World (game sounds; muffled by a low-pass while rewinding)
## The rewind warble plays on Sfx directly so it stays crisp. The music slows down
## a little while you rewind.
##
## Music: a calm loop everywhere, and a faster boss loop while a boss (a node in
## the "boss" group) is alive in the scene. _process watches for that, so
## levels and bosses never have to tell the music what to do.

const RATE := 22050
const POOL_SIZE := 10

var sounds := {}            # name -> AudioStreamWAV
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _rewind_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _world_bus := -1
var _calm_music: AudioStreamWAV
var _boss_music: AudioStreamWAV     ## built the first time a boss appears
var _boss_absent := 0.0              ## seconds without a live boss
var _fading := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_build_sounds()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "World"
		add_child(p)
		_pool.append(p)
	_rewind_player = AudioStreamPlayer.new()
	_rewind_player.stream = sounds.rewind_loop
	_rewind_player.volume_db = -6.0
	_rewind_player.bus = "Sfx"
	add_child(_rewind_player)
	_music_player = AudioStreamPlayer.new()
	_calm_music = _music_loop()
	_music_player.stream = _calm_music
	_music_player.bus = "Music"
	_music_player.volume_db = -10.0
	add_child(_music_player)
	_music_player.play()
	Settings.apply()   # buses exist now, so the saved volumes can be applied
	TimeManager.rewind_started.connect(_on_rewind_started)
	TimeManager.rewind_stopped.connect(_on_rewind_stopped)


func play(sound_name: String, volume_db := 0.0, pitch_variation := 0.06) -> void:
	if not sounds.has(sound_name):
		push_warning("Unknown sound: " + sound_name)
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % POOL_SIZE
	p.stream = sounds[sound_name]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	p.play()


## Positional version: louder when close to the camera.
func play_at(sound_name: String, pos: Vector3, volume_db := 0.0) -> void:
	if not sounds.has(sound_name):
		return
	var tree := get_tree()
	if tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = sounds[sound_name]
	p.bus = "World"
	p.volume_db = volume_db
	p.unit_size = 6.0
	p.pitch_scale = 1.0 + randf_range(-0.06, 0.06)
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func _on_rewind_started() -> void:
	AudioServer.set_bus_effect_enabled(_world_bus, 0, true)
	play("rewind_start", -2.0, 0.0)
	_rewind_player.pitch_scale = 1.0
	_rewind_player.play()
	_music_player.pitch_scale = 0.85


func _on_rewind_stopped() -> void:
	AudioServer.set_bus_effect_enabled(_world_bus, 0, false)
	_rewind_player.stop()
	_music_player.pitch_scale = 1.0


func _process(delta: float) -> void:
	_update_music(delta)
	if _rewind_player.playing:
		# Pitch slowly drops as the meter empties: an audible "fuel gauge".
		_rewind_player.pitch_scale = lerpf(0.7, 1.1, TimeManager.meter_ratio())


# ---------------------------------------------------------------- setup

func _setup_buses() -> void:
	_add_bus("Music", "Master")
	_add_bus("Sfx", "Master")
	_world_bus = AudioServer.get_bus_index("World")
	if _world_bus == -1:
		_world_bus = _add_bus("World", "Sfx")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 900.0
		AudioServer.add_bus_effect(_world_bus, lp, 0)
	AudioServer.set_bus_effect_enabled(_world_bus, 0, false)


func _add_bus(bus_name: String, send_to: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, send_to)
	return i


func _build_sounds() -> void:
	#                     duration, f_start, f_end, wave, volume, noise, lowpass
	sounds.jump = _synth(0.16, 280.0, 720.0, "square", 0.25, 0.0, 0.5)
	sounds.land = _synth(0.12, 140.0, 50.0, "sine", 0.7, 0.35, 0.25)
	sounds.death = _synth(0.7, 420.0, 60.0, "saw", 0.35, 0.15, 0.35)
	sounds.crumble = _synth(0.55, 90.0, 40.0, "sine", 0.6, 0.85, 0.12)
	sounds.shake = _synth(0.25, 200.0, 180.0, "noise", 0.2, 1.0, 0.08)
	sounds.plate_down = _synth(0.07, 900.0, 500.0, "square", 0.2, 0.0, 0.4)
	sounds.plate_up = _synth(0.07, 500.0, 900.0, "square", 0.15, 0.0, 0.4)
	sounds.door = _synth(0.6, 70.0, 95.0, "saw", 0.3, 0.3, 0.1)
	sounds.push = _synth(0.12, 60.0, 55.0, "noise", 0.12, 1.0, 0.05)
	sounds.bounce = _synth(0.22, 220.0, 880.0, "sine", 0.45, 0.0, 0.6)
	sounds.tick = _synth(0.04, 1800.0, 1500.0, "square", 0.15, 0.0, 0.6)
	sounds.click = _synth(0.05, 1200.0, 900.0, "sine", 0.3, 0.0, 1.0)
	sounds.toggle_view = _synth(0.12, 500.0, 900.0, "sine", 0.25, 0.0, 1.0)
	sounds.checkpoint = _concat([
		_synth(0.09, 523.0, 523.0, "square", 0.2, 0.0, 0.5),
		_synth(0.09, 659.0, 659.0, "square", 0.2, 0.0, 0.5),
		_synth(0.22, 784.0, 784.0, "square", 0.2, 0.0, 0.5)])
	sounds.goal = _concat([
		_synth(0.1, 523.0, 523.0, "saw", 0.22, 0.0, 0.4),
		_synth(0.1, 659.0, 659.0, "saw", 0.22, 0.0, 0.4),
		_synth(0.1, 784.0, 784.0, "saw", 0.22, 0.0, 0.4),
		_synth(0.5, 1046.0, 1046.0, "saw", 0.25, 0.0, 0.4)])
	# Metal scraping on metal (repeated quickly while two gears grind).
	sounds.grind = _synth(0.14, 2400.0, 1700.0, "saw", 0.12, 0.7, 0.55)
	# A boss running down: a long falling growl, then a low thud.
	sounds.boss_down = _concat([
		_synth(1.1, 320.0, 45.0, "saw", 0.4, 0.3, 0.2),
		_synth(0.5, 70.0, 35.0, "sine", 0.7, 0.6, 0.15)])
	# The Sundial Sentinel's sun: a rising hum while it charges (the envelope is
	# reversed so it swells instead of fading), then a hot burst of noise.
	sounds.charge = _synth(1.4, 180.0, 620.0, "saw", 0.22, 0.25, 0.3, true)
	sounds.flare = _synth(0.7, 900.0, 120.0, "noise", 0.5, 1.0, 0.35)
	# The Night Warden: a sharp two-note alarm when its beam finds you, a bright
	# rising chime when a sunset crystal lights up or is picked up, and a warm
	# low chord when one is set into its feet.
	sounds.spotted = _concat([
		_synth(0.07, 1250.0, 1250.0, "square", 0.18, 0.0, 0.5),
		_synth(0.12, 940.0, 940.0, "square", 0.18, 0.0, 0.5)])
	sounds.chime = _concat([
		_synth(0.08, 1046.0, 1046.0, "sine", 0.3, 0.0, 1.0),
		_synth(0.08, 1318.0, 1318.0, "sine", 0.3, 0.0, 1.0),
		_synth(0.3, 1568.0, 1568.0, "sine", 0.3, 0.0, 1.0)])
	sounds.socket = _synth(0.9, 262.0, 196.0, "saw", 0.3, 0.1, 0.25)
	sounds.rewind_start = _synth(0.35, 1400.0, 200.0, "saw", 0.22, 0.4, 0.3, true)
	sounds.rewind_loop = _rewind_loop()
	# The opening cutscene: a gear snapping (a sharp crack falling away), and the
	# Great Clock blowing apart (a long, low roar of noise).
	sounds.snap = _synth(0.45, 3200.0, 240.0, "noise", 0.7, 0.8, 0.6)
	sounds.boom = _synth(2.4, 90.0, 22.0, "noise", 0.9, 0.9, 0.08)


## Generic one-shot synth: oscillator with a pitch sweep, noise mix,
## a one-pole low-pass filter and an attack/decay envelope.
func _synth(dur: float, f0: float, f1: float, wave: String, vol: float,
		noise := 0.0, lowpass := 1.0, reverse_env := false) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var p := float(i) / n                      # 0..1 progress through the sound
		var f := lerpf(f0, f1, p)
		phase = fmod(phase + f / RATE, 1.0)
		var s := _osc(wave, phase)
		s = lerpf(s, randf_range(-1.0, 1.0), noise)
		lp += (s - lp) * lowpass                   # smooths harsh highs
		var env := minf(float(i) / (0.005 * RATE), 1.0) * pow(1.0 - p, 2.0)
		if reverse_env:
			env = pow(p, 2.0) * minf((1.0 - p) * 20.0, 1.0)  # swells IN, like reversed audio
		data.encode_s16(i * 2, int(clampf(lp * env * vol, -1.0, 1.0) * 32767.0))
	return _wav(data)


## 2-second seamless loop: detuned saws with a wobbling pitch and "tape" noise.
## All frequencies complete whole cycles in 2 s, so the loop point is inaudible.
func _rewind_loop() -> AudioStreamWAV:
	var dur := 2.0
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph1 := 0.0
	var ph2 := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var wobble := sin(TAU * 3.0 * t)                     # 3 Hz pitch wobble
		ph1 = fmod(ph1 + (110.0 + 18.0 * wobble) / RATE, 1.0)
		ph2 = fmod(ph2 + (165.0 - 12.0 * wobble) / RATE, 1.0)
		var s := (_osc("saw", ph1) + _osc("saw", ph2)) * 0.5
		s += randf_range(-1.0, 1.0) * 0.25 * (0.5 + 0.5 * sin(TAU * 6.0 * t))
		lp += (s - lp) * 0.18
		var trem := 0.75 + 0.25 * sin(TAU * 6.0 * t)        # "tick tick" tremolo
		data.encode_s16(i * 2, int(clampf(lp * trem * 0.5, -1.0, 1.0) * 32767.0))
	var w := _wav(data)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


## 16-second ambient loop: four soft chords (Am, F, C, G), each fading in and
## out over 4 s, with a slow plucked arpeggio on top. Every chord starts and ends
## at silence, so the loop point is seamless. Low sample rate keeps it cheap.
func _music_loop() -> AudioStreamWAV:
	const MRATE := 11025
	const CHORD_LEN := 4.0
	var chords := [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63],
			[130.81, 196.0, 261.63], [196.0, 246.94, 293.66]]
	var n := int(CHORD_LEN * chords.size() * MRATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in n:
		var t := float(i) / MRATE
		var ci := int(t / CHORD_LEN)
		var ct := fmod(t, CHORD_LEN)
		var env := sin(PI * ct / CHORD_LEN)          # 0 -> 1 -> 0 over the chord
		var s := 0.0
		for f in chords[ci]:
			s += sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.003 * t)
		s *= env * 0.18
		# Arpeggio: one note every 0.5 s, cycling through the chord an octave up.
		var step := int(ct / 0.5)
		var nt := fmod(ct, 0.5)
		var nf: float = chords[ci][step % 3] * 2.0
		s += sin(TAU * nf * t) * exp(-nt * 7.0) * 0.12 * env
		lp += (s - lp) * 0.35
		data.encode_s16(i * 2, int(clampf(lp, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MRATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


## Pick the loop: boss music while a boss is fighting. Waiting half a second
## before going back stops a checkpoint reload (one frame without the boss)
## from restarting the music.
func _update_music(delta: float) -> void:
	var boss := get_tree().get_first_node_in_group("boss")
	var fighting: bool = boss != null and not boss.get("is_defeated")
	_boss_absent = 0.0 if fighting else _boss_absent + delta
	if fighting and _boss_music == null:
		_boss_music = _boss_loop()
	var want := _boss_music if fighting else (_music_player.stream if _boss_absent < 0.5 else _calm_music)
	if want != _music_player.stream and not _fading:
		_switch_music(want)


## Fade out, swap the stream, fade back in.
func _switch_music(stream: AudioStreamWAV) -> void:
	_fading = true
	var tw := create_tween()
	tw.tween_property(_music_player, "volume_db", -40.0, 0.4)
	tw.tween_callback(func():
		_music_player.stream = stream
		_music_player.play())
	tw.tween_property(_music_player, "volume_db", -10.0, 0.4)
	tw.tween_callback(func(): _fading = false)


## 8-second boss loop at 120 beats per minute, in A minor with a tense E major
## at the end: a pumping saw bass on every eighth note (jumping an octave on
## the off-beats), a clock "tick" on every beat, and a fast plucked arpeggio.
## Every note has its own short envelope, so the loop point is seamless.
func _boss_loop() -> AudioStreamWAV:
	const MRATE := 11025
	const BAR := 2.0                                   # 4 beats of 0.5 s
	var roots := [110.0, 87.31, 98.0, 82.41]          # A, F, G, E
	var thirds := [1.189, 1.26, 1.26, 1.26]           # minor third on A, major on the rest
	var n := int(BAR * roots.size() * MRATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in n:
		var t := float(i) / MRATE
		var bar := int(t / BAR)
		var bt := fmod(t, BAR)
		var root: float = roots[bar]
		# Bass, on eighth notes.
		var e := int(bt / 0.25)
		var et := fmod(bt, 0.25)
		var bf := root * (2.0 if e % 2 == 1 else 1.0)
		var s := _osc("saw", fmod(bf * t, 1.0)) * exp(-et * 9.0) * 0.32
		# Tick, on every beat (louder on the first beat of the bar).
		var beat := int(bt / 0.5)
		var tt := fmod(bt, 0.5)
		s += randf_range(-1.0, 1.0) * exp(-tt * 70.0) * (0.3 if beat == 0 else 0.14)
		# Arpeggio, on sixteenth notes: root, third, fifth, octave (two octaves up).
		var k := int(bt / 0.125)
		var st := fmod(bt, 0.125)
		var ratios := [2.0, 2.0 * thirds[bar], 3.0, 4.0]
		var lf: float = root * ratios[k % 4] * 2.0
		s += _osc("square", fmod(lf * t, 1.0)) * exp(-st * 20.0) * 0.07
		# A quiet sustained fifth underneath, so it isn't all attack.
		s += (sin(TAU * root * 2.0 * t) + sin(TAU * root * 3.0 * t)) * 0.05
		lp += (s - lp) * 0.3
		data.encode_s16(i * 2, int(clampf(lp, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MRATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


func _osc(wave: String, phase: float) -> float:
	match wave:
		"sine": return sin(TAU * phase)
		"square": return 1.0 if phase < 0.5 else -1.0
		"saw": return phase * 2.0 - 1.0
		"noise": return randf_range(-1.0, 1.0)
	return 0.0


func _concat(parts: Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	for w in parts:
		data.append_array(w.data)
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
