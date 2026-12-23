extends Node
## Global game flow (autoload "GameState"): which level is running, the last
## checkpoint, the level timer, and save data (best times + unlocked levels).
##
## Respawning at a checkpoint RELOADS the whole level scene. That resets every
## object for free; this autoload survives the reload and remembers the
## checkpoint index and the elapsed time.

signal level_completed(time: float, best: float, new_best: bool)
signal hint_requested(text: String)
signal checkpoint_reached(index: int)

const TITLE_SCENE := "res://scenes/menus/title_screen.tscn"
const SAVE_PATH := "user://save.cfg"
const UNLOCK_ALL := false   ## set to true while testing to open every level

## Worlds group the levels. Each has its own sky (see tools/levelgen.py) and
## an accent colour used by the level select.
const WORLDS := [
	{"name": "First Light", "desc": "Learn to bend three seconds", "accent": Color("5cc8ff")},
	{"name": "High Noon", "desc": "Lifts, ferries and fragile ground", "accent": Color("ffb86b")},
	{"name": "Midnight", "desc": "Everything at once, in the dark", "accent": Color("a48cff")},
	{"name": "Clockwork", "desc": "Belts and sweepers in the machine", "accent": Color("ff8f6b")},
	{"name": "Skyward", "desc": "Springs and blocks that blink away", "accent": Color("6fe3b0")},
	{"name": "Eclipse", "desc": "Race the countdown, then everything", "accent": Color("ff6fa8")},
	# A secret world: the map hides it until it's open (see visible_worlds), so
	# it doesn't spoil the false ending after the Echo.
	{"name": "The Great Clock", "desc": "The top of the clock, at the edge of dawn", "accent": Color("ffcf6b")},
]

## Every level. Save data uses the index in this list, so only ever ADD levels
## at the end (or old best times will point at the wrong level).
##
## The list order is NOT the play order: a world's boss was added after all
## the worlds existed, so it sits at the end of the list but is played as the
## LAST level of its world. `play_order` (built in _ready) gives the real order:
## world by world, and inside a world in list order. Entries with "boss": true
## are boss fights.
##
## "story" (optional): a LevelCutscene script that plays the first time the
## level starts (see Level._ready and `stories_seen`). Every boss has one (its
## introduction), and so does the first level of every world after the first
## (the arrival: how the last boss's defeat brought Tick there). The fake
## ending does that job for the Keeper of Dawn.
## "ending" (optional): finishing the level the first time plays an ending
## (EndingScene) instead of the "Level complete" screen: "fake" after the Echo
## (the credits roll... then jam, and the Keeper of Dawn comes for Tick),
## "true" after the Keeper (the credits roll to the end).
const LEVELS := [
	# World 1: First Light
	{"world": 0, "path": "res://levels/level_1.tscn", "name": "First Steps",
		"desc": "Movement and switching camera views"},
	{"world": 0, "path": "res://levels/level_2.tscn", "name": "Second Chance",
		"desc": "Rewind to undo a bad jump"},
	{"world": 0, "path": "res://levels/level_3.tscn", "name": "Crumble",
		"desc": "Rewind falling platforms back into place"},
	{"world": 0, "path": "res://levels/level_4.tscn", "name": "Out of Time",
		"desc": "Golden objects ignore the rewind",
		"story": "res://scripts/ui/memory_first_steps.gd"},
	{"world": 0, "path": "res://levels/level_5.tscn", "name": "Paradox",
		"desc": "Everything you have learned"},
	# World 2: High Noon
	{"world": 1, "path": "res://levels/level_6.tscn", "name": "Rush Hour",
		"desc": "Ferries and lifts that never wait",
		"story": "res://scripts/ui/noon_arrival.gd"},
	{"world": 1, "path": "res://levels/level_7.tscn", "name": "Regrowth",
		"desc": "Tiles that grow back by themselves"},
	{"world": 1, "path": "res://levels/level_8.tscn", "name": "Noon Spire",
		"desc": "Climb, ride, and trust the golden lift",
		"story": "res://scripts/ui/memory_noon.gd"},
	{"world": 1, "path": "res://levels/level_9.tscn", "name": "Relay",
		"desc": "Doors that need more than one plate"},
	{"world": 1, "path": "res://levels/level_10.tscn", "name": "Sundial",
		"desc": "A full turn of the clock"},
	# World 3: Midnight
	{"world": 2, "path": "res://levels/level_11.tscn", "name": "Night Watch",
		"desc": "Slip past the patrols",
		"story": "res://scripts/ui/midnight_arrival.gd"},
	{"world": 2, "path": "res://levels/level_12.tscn", "name": "Free Fall",
		"desc": "The only way is down"},
	{"world": 2, "path": "res://levels/level_13.tscn", "name": "Golden Gate",
		"desc": "Two pits, one door, three seconds",
		"story": "res://scripts/ui/memory_night.gd"},
	{"world": 2, "path": "res://levels/level_14.tscn", "name": "Spike Garden",
		"desc": "Mind your step"},
	{"world": 2, "path": "res://levels/level_15.tscn", "name": "Last Second",
		"desc": "The final run of the night"},
	# World 4: Clockwork
	{"world": 3, "path": "res://levels/level_16.tscn", "name": "Conveyor",
		"desc": "Belts carry you, for better or worse",
		"story": "res://scripts/ui/clockwork_arrival.gd"},
	{"world": 3, "path": "res://levels/level_17.tscn", "name": "Sweepers",
		"desc": "Jump the red bars as they come round"},
	{"world": 3, "path": "res://levels/level_18.tscn", "name": "Assembly Line",
		"desc": "Boxes ride the belts to the plates",
		"story": "res://scripts/ui/memory_big_key.gd"},
	{"world": 3, "path": "res://levels/level_19.tscn", "name": "Gearbox",
		"desc": "Sweepers on belts, belts against you"},
	{"world": 3, "path": "res://levels/level_20.tscn", "name": "Overtime",
		"desc": "A gold sweeper never stops for you"},
	# World 5: Skyward
	{"world": 4, "path": "res://levels/level_21.tscn", "name": "Spring Step",
		"desc": "Green pads throw you high",
		"story": "res://scripts/ui/skyward_arrival.gd"},
	{"world": 4, "path": "res://levels/level_22.tscn", "name": "Blink",
		"desc": "Teal blocks vanish, rewind brings them back"},
	{"world": 4, "path": "res://levels/level_23.tscn", "name": "Updraft",
		"desc": "Bounce up through blinking blocks",
		"story": "res://scripts/ui/memory_tomorrow.gd"},
	{"world": 4, "path": "res://levels/level_24.tscn", "name": "Flicker Bridge",
		"desc": "Gold blocks keep their own rhythm"},
	{"world": 4, "path": "res://levels/level_25.tscn", "name": "Cloudbreak",
		"desc": "The highest climb"},
	# World 6: Eclipse
	{"world": 5, "path": "res://levels/level_26.tscn", "name": "Countdown",
		"desc": "Clock switches hold doors open for a while",
		"story": "res://scripts/ui/eclipse_arrival.gd"},
	{"world": 5, "path": "res://levels/level_27.tscn", "name": "Race the Clock",
		"desc": "Belts and springs to beat the timer"},
	{"world": 5, "path": "res://levels/level_28.tscn", "name": "Totality",
		"desc": "Sweepers and blinking blocks in the dark",
		"story": "res://scripts/ui/memory_good_night.gd"},
	{"world": 5, "path": "res://levels/level_29.tscn", "name": "Penumbra",
		"desc": "A switch, a gold door and three seconds"},
	{"world": 5, "path": "res://levels/level_30.tscn", "name": "Zero Hour",
		"desc": "Everything, one last time"},
	# Bosses (each one is played as the 6th level of its world)
	{"world": 0, "path": "res://levels/level_31.tscn", "name": "The Regulator",
		"desc": "Jam its gears before the pendulum takes the floor", "boss": true,
		"story": "res://scripts/ui/regulator_intro.gd"},
	{"world": 1, "path": "res://levels/level_32.tscn", "name": "The Sundial Sentinel",
		"desc": "Hide in its shadow when the sun flares", "boss": true,
		"story": "res://scripts/ui/sentinel_intro.gd"},
	{"world": 2, "path": "res://levels/level_33.tscn", "name": "The Night Warden",
		"desc": "Keep out of its beam and bring it the sunset", "boss": true,
		"story": "res://scripts/ui/warden_intro.gd"},
	{"world": 3, "path": "res://levels/level_34.tscn", "name": "The Foreman",
		"desc": "Let its hammer crush the crate, then rewind", "boss": true,
		"story": "res://scripts/ui/foreman_intro.gd"},
	{"world": 4, "path": "res://levels/level_35.tscn", "name": "The Stormcaller",
		"desc": "It throws you off the sky: rewind back through it", "boss": true,
		"story": "res://scripts/ui/stormcaller_intro.gd"},
	{"world": 5, "path": "res://levels/level_36.tscn", "name": "The Echo",
		"desc": "It walks in your steps: lead it into the light", "boss": true,
		"story": "res://scripts/ui/echo_intro.gd", "ending": "fake"},
	# World 7, the Great Clock: only its boss, the last fight of the game.
	{"world": 6, "path": "res://levels/level_37.tscn", "name": "The Keeper of Dawn",
		"desc": "Wind the clock forward while it turns it back", "boss": true,
		"story": "res://scripts/ui/keeper_intro.gd", "ending": "true"},
]

var editor_open := false      ## the level editor has been opened once (see game_beaten)
var current_level := -1        ## index into LEVELS (-1 = a scene run on its own, e.g. F6)
var checkpoint_index := -1     ## -1 = start of level
var run_time := 0.0            ## seconds since the level started (keeps counting across respawns)
var timer_running := false
var kill_y := -25.0            ## anything falling below this height dies / resets (set per level)
var active_level_path := ""    ## used to detect "fresh start" vs "checkpoint reload"
var remembered_view := -1      ## camera view kept across respawns (-1 = use the setting)
var debug_fly := false         ## debug fly mode (F4, see Player.flying), kept across respawns
var flew_this_run := false     ## fly mode was used since the level started: its time isn't saved

var save_enabled := true      ## tests turn this off so they never touch your real save
var best_times := {}           ## level index -> best time in seconds
var shards := {}               ## the shards found: level index -> true (see TimeShard)
var unlocked := 1              ## how many levels can be played, counted in PLAY order
var intro_seen := false        ## the opening cutscene has played (it plays once, on the first Play)
var tick_story_pending := false ## set as the opening ends: level 1-1 then opens with Tick's story (not saved)
## The level cutscenes already played, by id (the script's path): each plays
## once per save. Saved.
var stories_seen := {}
var replaying := ""            ## the cutscene being watched again ("" = none, see replay)
var last_replayed := ""        ## the last one watched, so the page comes back on it
var open_cutscenes := false    ## the title screen opens straight on the Cutscenes page
const INTRO_SCENE := "res://scenes/menus/intro.tscn"   ## the opening cutscene (see IntroCutscene)
const ENDING_SCENE := "res://scenes/menus/ending.tscn"
var ending := ""                ## the ending EndingScene plays: "fake" or "true" (see ending_after)
## Tests turn this off, so levels start straight away whatever the save says.
var play_stories := true
## Where "Quit to menu" goes after a custom level (see CustomLevels.play):
## "" = the title screen as usual, "editor" = back into the level editor
## (with `editor_level` loaded), "levels" = the list of your own levels.
var custom_return := ""
## Levels end on the world map, never straight in the next level: you walk
## there yourself. `open_map` tells the title screen to open the map at once
## (it's the map's home), and `just_unlocked` is the level a finished run has
## just opened (-1: none). The map plays its unlock animation once for it,
## then sets it back to -1.
var open_map := false
var just_unlocked := -1
var editor_level := {}          ## the custom level being edited (not saved here: see CustomLevels)
var custom_playing := {}        ## your own custom level being played: finishing it marks it cleared

## Level indices in the order you play them (see the note above LEVELS), and
## the reverse lookup: _position[level index] = place in that order.
var play_order: Array[int] = []
var _position := {}


func _ready() -> void:
	_build_play_order()
	_load()


func _build_play_order() -> void:
	play_order.clear()
	for w in WORLDS.size():
		play_order.append_array(world_levels(w))
	for p in play_order.size():
		_position[play_order[p]] = p


func _physics_process(delta: float) -> void:
	if timer_running:
		run_time += delta


# ---------------------------------------------------------------- flow

func start_level(index: int) -> void:
	replaying = ""
	current_level = index
	custom_playing = {}      # one of the game's own levels: not a custom one
	custom_return = ""
	active_level_path = ""   # forces a fresh start (no checkpoint, timer = 0)
	get_tree().paused = false
	get_tree().change_scene_to_file(LEVELS[index].path)


## Called by Level._ready(). Returns true if this is a fresh start.
func on_level_loaded(scene_path: String) -> bool:
	var fresh := scene_path != active_level_path
	if fresh:
		active_level_path = scene_path
		checkpoint_index = -1
		run_time = 0.0
		remembered_view = -1
		flew_this_run = debug_fly
		current_level = -1
		for i in LEVELS.size():
			if LEVELS[i].path == scene_path:
				current_level = i
	timer_running = true
	return fresh


func respawn_at_checkpoint() -> void:
	TimeManager.end_level()
	get_tree().paused = false
	get_tree().reload_current_scene()


func restart_level() -> void:
	TimeManager.end_level()
	active_level_path = ""
	get_tree().paused = false
	get_tree().reload_current_scene()


func set_checkpoint(index: int) -> bool:
	if index <= checkpoint_index:
		return false
	checkpoint_index = index
	checkpoint_reached.emit(index)
	return true


func complete_level() -> void:
	if not timer_running:
		return
	timer_running = false
	TimeManager.end_level()
	var best: float = run_time
	var new_best := false
	# A run you flew through doesn't count: no best time, nothing unlocked.
	if current_level >= 0 and not flew_this_run:
		var prev: float = best_times.get(current_level, INF)
		new_best = run_time < prev
		best = minf(run_time, prev)
		best_times[current_level] = best
		# Open the level that comes after this one in play order.
		var was := unlocked
		unlocked = maxi(unlocked, mini(position_of(current_level) + 2, LEVELS.size()))
		if unlocked > was and not UNLOCK_ALL:
			just_unlocked = play_order[unlocked - 1]
		_save()
	# Your own level, finished without flying: it's possible, so it may be uploaded.
	if current_level < 0 and not flew_this_run and not custom_playing.is_empty():
		CustomLevels.mark_cleared(custom_playing, run_time)
	level_completed.emit(run_time, best, new_best)


func has_next_level() -> bool:
	return current_level >= 0 and next_of(current_level) >= 0


func next_level() -> void:
	if has_next_level():
		start_level(next_of(current_level))
	else:
		goto_title()


## Back to the world map, where Tick stands on the level just played. A
## level that run unlocked opens there with a little animation (see
## WorldMap._play_unlock).
func goto_map() -> void:
	open_map = true
	goto_title()


func goto_title() -> void:
	replaying = ""
	TimeManager.end_level()
	timer_running = false
	active_level_path = ""
	get_tree().paused = false
	# A custom level goes back where it was started from (the editor, or the
	# list of your levels, which is a page of the title screen).
	if custom_return == "editor":
		custom_return = ""
		get_tree().change_scene_to_file(CustomLevels.EDITOR_SCENE)
		return
	get_tree().change_scene_to_file(TITLE_SCENE)


## Start a custom level saved as a scene file (CustomLevels.play builds it).
func start_custom(scene_path: String) -> void:
	current_level = -1
	active_level_path = ""   # a fresh start, even if this file was played before
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)


## What "Quit to menu" is called: it says where a custom level goes back to.
func quit_label() -> String:
	match custom_return:
		"editor": return "Back to editor"
		"levels": return "Back to my levels"
		"community": return "Back to community levels"
	return "Quit to menu"


## Every level finished, bosses included: this opens the level editor.
## Once open it stays open (`editor_open`, saved), even when a new level is
## added to the game later: nobody loses the editor to an update.
func game_beaten() -> bool:
	if UNLOCK_ALL or editor_open:
		return true
	for i in LEVELS.size():
		if not best_times.has(i):
			return false
	editor_open = true
	_save()
	return true


func is_unlocked(index: int) -> bool:
	return UNLOCK_ALL or position_of(index) < unlocked


## Where a level comes in play order (0 = the very first level).
func position_of(index: int) -> int:
	return _position.get(index, -1)


## The level played after / before `index`, or -1 at either end.
func next_of(index: int) -> int:
	var p := position_of(index) + 1
	return play_order[p] if p > 0 and p < play_order.size() else -1


func prev_of(index: int) -> int:
	var p := position_of(index) - 1
	return play_order[p] if p >= 0 else -1


func is_boss(index: int) -> bool:
	return index >= 0 and LEVELS[index].get("boss", false)


## The cutscene to play as level `index` starts, or "" if there's none to
## play (none for this level, already seen, or turned off).
func story_for(index: int) -> String:
	if index < 0 or not play_stories:
		return ""
	var path: String = LEVELS[index].get("story", "")
	return "" if stories_seen.has(path) and replaying != path else path


## The ending to play now that `index` has been finished ("" = none: show the
## usual "Level complete" screen). Each ending plays once per save.
func ending_after(index: int) -> String:
	if index < 0 or not play_stories or flew_this_run:
		return ""
	var kind: String = LEVELS[index].get("ending", "")
	return "" if kind == "" or stories_seen.has("ending_" + kind) else kind


## Play an ending (see EndingScene, which reads `ending`).
func play_ending(kind: String) -> void:
	replaying = ""
	ending = kind
	get_tree().paused = false
	get_tree().change_scene_to_file(ENDING_SCENE)


## Watch a cutscene again (the title screen's Cutscenes page). `id` is "intro",
## "tick" (Tick's story), "ending_fake", "ending_true", or a level cutscene's
## script path, as in `stories_seen`. It plays where it always does; when it
## ends or is skipped, end_replay() brings you back to the page.
func replay(id: String) -> void:
	if id == "intro":
		get_tree().change_scene_to_file(INTRO_SCENE)
	elif id == "tick":
		tick_story_pending = true
		start_level(0)
	elif id.begins_with("ending_"):
		play_ending(id.trim_prefix("ending_"))
	else:
		for i in LEVELS.size():
			if LEVELS[i].get("story", "") == id:
				start_level(i)
	replaying = id              # last: starting something clears it
	last_replayed = id


## Every cutscene asks this as it ends. True: it was being watched again, and
## we're on our way back to the page, so don't go on with the game.
func end_replay() -> bool:
	if replaying == "":
		return false
	open_cutscenes = true
	goto_title()
	return true


## How many worlds the map shows: the last one, the Great Clock, stays hidden
## until its level is open.
func visible_worlds() -> int:
	var last := WORLDS.size() - 1
	return WORLDS.size() if world_unlocked(last) else last


## How many levels the game shows: the hidden world's don't count until it opens.
func shown_level_count() -> int:
	var n := 0
	for i in LEVELS.size():
		if world_of(i) < visible_worlds():
			n += 1
	return n


## Tick brought the running level's shard back to solid ground: it's his.
func keep_shard() -> void:
	if current_level < 0:
		return
	shards[current_level] = true
	_save()
	if shards.size() >= shard_total():
		TimeShard.gild(get_tree().get_first_node_in_group("player"))
		show_hint("Every shard of the lost day is found.\nTick's key turns to gold.")
	else:
		show_hint(tr("The shard is yours: %d of %d") % [shards.size(), shard_total()])


## How many shards the game hides: one in every level but the bosses'.
func shard_total() -> int:
	var n := 0
	for i in LEVELS.size():
		n += int(not is_boss(i))
	return n


func mark_story_seen(id: String) -> void:
	stories_seen[id] = true
	_save()


func show_hint(text: String) -> void:
	hint_requested.emit(text)


# ---------------------------------------------------------------- worlds

func world_of(index: int) -> int:
	return LEVELS[index].world


## Level indices belonging to world `w`, in order.
func world_levels(w: int) -> Array[int]:
	var out: Array[int] = []
	for i in LEVELS.size():
		if LEVELS[i].world == w:
			out.append(i)
	return out


## Position of a level inside its world, starting at 1 (level 7 is "2-2", so 2).
func number_in_world(index: int) -> int:
	return world_levels(world_of(index)).find(index) + 1


## "Level 2-3" ("World 1 boss" for a boss), or `fallback` for a scene run on its own.
func level_label(index := current_level, fallback := "Test") -> String:
	if index < 0:
		return tr("Your level") if custom_return != "" else fallback
	if is_boss(index):
		return tr("World %d boss") % (world_of(index) + 1)
	return tr("Level %d-%d") % [world_of(index) + 1, number_in_world(index)]


## Short tag for maps and lists: "2-3", or "B" for a boss.
func short_label(index: int) -> String:
	if is_boss(index):
		return "%d-B" % (world_of(index) + 1)
	return "%d-%d" % [world_of(index) + 1, number_in_world(index)]


func world_unlocked(w: int) -> bool:
	return is_unlocked(world_levels(w)[0])


static func format_time(t: float) -> String:
	return "%02d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


## Display name of the running level, e.g. "Crumble" (or the scene's own title),
## in the game's language. (The fallback isn't translated: for a custom level
## it's the name its maker gave it.)
func level_name(fallback := "") -> String:
	return tr(LEVELS[current_level].name) if current_level >= 0 else fallback


# ---------------------------------------------------------------- save data

func _save() -> void:
	if save_enabled:
		to_config().save(SAVE_PATH)


## All the progress, as it's written in the save file.
func to_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	# The furthest open level is saved by its LEVELS index, not as a count: a
	# count would point somewhere else every time a level is inserted into the
	# play order (as the bosses were).
	cfg.set_value("progress", "frontier", play_order[clampi(unlocked, 1, play_order.size()) - 1])
	cfg.set_value("progress", "intro_seen", intro_seen)
	cfg.set_value("progress", "editor_open", editor_open)
	cfg.set_value("progress", "stories_seen", stories_seen.keys())
	cfg.set_value("progress", "shards", shards.keys())
	for k in best_times:
		cfg.set_value("best_times", str(k), best_times[k])
	return cfg


## Write the current progress to the save file (used by the debug save editor).
func save_progress() -> void:
	_save()


## Forget all progress: best times and unlocked levels, as on a first launch.
## Deletes the save file itself (settings live in a separate file and are kept).
func clear_save() -> void:
	best_times = {}
	shards = {}
	unlocked = 1
	intro_seen = false        # a cleared save is a first launch: the intro plays again
	editor_open = false
	stories_seen = {}         # ...and so do the level cutscenes
	if save_enabled and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## If the furthest open level has already been beaten, open the one after it.
## Beating a level normally does that at once, but when 6-5 was beaten it was the
## last level of the game: the Echo, added after it, has to open on its own.
func open_after_last_beaten() -> void:
	while unlocked < play_order.size() and best_times.has(play_order[unlocked - 1]):
		unlocked += 1


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		from_config(cfg)


## Take the progress from a save file's contents (the reverse of to_config).
func from_config(cfg: ConfigFile) -> void:
	if cfg.has_section_key("progress", "frontier"):
		unlocked = position_of(cfg.get_value("progress", "frontier", 0)) + 1
	else:
		# Old save from before the bosses: "unlocked" counted LEVELS in list
		# order, so its last open level is index unlocked - 1.
		var old: int = clampi(cfg.get_value("progress", "unlocked", 1), 1, LEVELS.size())
		unlocked = position_of(old - 1) + 1
	unlocked = maxi(unlocked, 1)
	intro_seen = cfg.get_value("progress", "intro_seen", false)
	editor_open = cfg.get_value("progress", "editor_open", false)
	for id in cfg.get_value("progress", "stories_seen", []):
		stories_seen[id] = true
	for i in cfg.get_value("progress", "shards", []):
		shards[int(i)] = true
	if cfg.has_section("best_times"):
		for k in cfg.get_section_keys("best_times"):
			best_times[int(k)] = cfg.get_value("best_times", k)
	open_after_last_beaten()
	# A save from before `editor_open` existed: if its player had finished the
	# 32 levels the game had then, the editor was open for them. Keep it open,
	# even though the Night Warden (level 33) is new to them.
	if not cfg.has_section_key("progress", "editor_open"):
		editor_open = true
		for i in 32:
			editor_open = editor_open and best_times.has(i)
