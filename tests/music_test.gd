extends Node
## Test for the music (MusicMaker, played by Sfx):
##   - every track is written correctly: as many bars of tune as chords, every
##     bar full, every pattern the right length
##   - the tune fits its chords: the first note of a bar never sits a semitone
##     away from the chord under it (that's what sounds like a wrong note)
##   - every track renders to the same loudness, isn't distorted, and loops
##     without a click
##   - the right track plays: the title, each world, its boss, the endings
##   Godot --headless --path . res://tests/music_test.tscn [-- <folder>]
## With a folder, it also saves every track there as a .wav, to listen to.

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	for id: String in MusicMaker.TRACKS:
		_check_notes(id, MusicMaker.TRACKS[id])
	await _check_sound()
	await _check_player()
	print("MUSIC TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


func _check_notes(id: String, t: Dictionary) -> void:
	var steps: int = t.get("steps", 8)
	var bars: PackedStringArray = t.tune.split("|")
	var full := true
	for b in bars:
		full = full and b.split(" ", false).size() == steps
	_check(id + ": a full bar of tune for each chord", full and bars.size() == t.chords.size())
	var patterns: Array = [t.bass[3]] if t.has("bass") else []
	patterns.append(t.arp[3])
	patterns.append_array(t.get("drums", {}).values())
	_check(id + ": its patterns are one bar long",
			patterns.all(func(p: String) -> bool: return p.split(" ", false).size() == steps))
	var clashes := []
	for n in MusicMaker.tune_notes(t.tune):
		if n.at % steps != 0:
			continue
		var bar: int = n.at / steps
		for up in [0, 2, 4]:
			var apart: int = posmod(MusicMaker.pitch(t, n.degree) - MusicMaker.pitch(t, t.chords[bar] + up), 12)
			if apart == 1 or apart == 11:
				clashes.append("bar %d: %d on chord %d" % [bar + 1, n.degree, t.chords[bar]])
	_check(id + ": no bar starts on a wrong note", clashes.is_empty(), str(clashes))


## All of them at once, each on its own thread (one after the other would take
## most of a minute).
func _check_sound() -> void:
	var made := {}
	var ids := MusicMaker.TRACKS.keys()
	var t0 := Time.get_ticks_msec()
	var lock := Mutex.new()
	var job := func(k: int) -> void:
		var data := MusicMaker.render(ids[k])
		lock.lock()
		made[ids[k]] = data
		lock.unlock()
	var group := WorkerThreadPool.add_group_task(job, ids.size(), 4)
	while not WorkerThreadPool.is_group_task_completed(group):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(group)
	print("      (%d tracks rendered in %.1f s)" % [ids.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	var folder := OS.get_cmdline_user_args()
	for id: String in ids:
		var data: PackedByteArray = made[id]
		var n := data.size() / 2
		var power := 0.0
		var peak := 0.0
		var jump := 0.0            # the biggest step between two samples, anywhere
		var last := 0.0
		for i in n:
			var s := data.decode_s16(i * 2) / 32767.0
			power += s * s
			peak = maxf(peak, absf(s))
			if i > 0:
				jump = maxf(jump, absf(s - last))
			last = s
		var loud := sqrt(power / n)
		var seam := absf(data.decode_s16(0) / 32767.0 - last)
		_check(id + ": loud enough, not distorted", loud > 0.1 and loud < 0.15 and peak < 0.9,
				"(%.0f s, level %.3f, peak %.2f)" % [n / float(MusicMaker.RATE), loud, peak])
		_check(id + ": loops without a click", seam <= maxf(jump, 0.02), "(%.3f, elsewhere up to %.3f)" % [seam, jump])
		if not folder.is_empty():
			Sfx.music_stream(data).save_to_wav(folder[0].path_join(id + ".wav"))


func _check_player() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	tree.change_scene_to_file("res://scenes/menus/title_screen.tscn")
	await _plays("title", "the title screen")
	for w in 6:
		GameState.start_level([0, 5, 10, 15, 20, 25][w])
		await _plays("w%d" % w, GameState.WORLDS[w].name)
	GameState.start_level(31)
	await _plays("boss1", "the Sentinel")
	GameState.start_level(36)
	await _plays("keeper", "the Keeper of Dawn")
	GameState.play_ending("true")
	await _plays("memory", "the true ending")
	GameState.goto_title()
	await _plays("title", "back on the title screen")


func _plays(id: String, where: String) -> void:
	for i in 900:
		await get_tree().process_frame
		if Sfx.now_playing == id:
			break
	_check("%s plays \"%s\"" % [where, id], Sfx.now_playing == id and Sfx._music_player.playing, "(%s)" % Sfx.now_playing)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])
