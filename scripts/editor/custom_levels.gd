class_name CustomLevels
extends RefCounted
## Your own levels, made in the level editor (LevelEditor): how they're
## described, saved, listed, and turned into a real level you can play.
##
## A custom level is a plain Dictionary, saved as JSON in user://levels/:
##   {
##     "id": "lvl_1765400000",       the file name: never changes, even on a rename
##     "name": "My first level",
##     "world": 0,                    which world it looks like (sky, light, landscape)
##     "blocks": [ {"pos": [x, y, z], "size": [w, h, d], "mat": "ground"}, ... ],
##     "items":  [ {"type": "mover", "pos": [x, y, z], "dir": 0}, ... ],
##   }
## An item can also carry "set": {"period": 3.0, ...}, the settings changed in
## the editor's Edit tab (see SETTINGS); anything not in it keeps its default.
## "pos" of a block is its centre; "pos" of an item is the spot on the floor
## it stands on (the top of the block under it). "dir" (0 to 3) is which way
## it faces: 0 = away from the start (-Z, the way every level runs), then a
## quarter turn to the right each step. Movers can also go 4 = up, 5 = down. The start ("start") and the exit
## ("exit") are items too, one of each.
##
## Why JSON and not a Godot scene: it's small, easy to read, and only holds
## what the editor can change. To PLAY a level, build() turns it into a real
## level scene (the same nodes as the game's own levels: Level, Geometry,
## Objects, Player, Scenery), which play() saves as a scene file and starts.
## Saving it as a file (instead of just adding the nodes) matters: restarting
## and respawning reload the current scene from its file.

const DIR := "user://levels/"
const PLAY_PATH := "user://custom_level.tscn"   ## the level being played (rebuilt each time)
const EDITOR_SCENE := "res://scenes/menus/level_editor.tscn"
const GRID := 1.0                 ## block corners snap to whole metres
const STEP := 0.5                 ## floor heights go up and down in half metres

const LEVEL_SCRIPT := preload("res://scripts/level/level.gd")
const SCENERY_SCRIPT := preload("res://scripts/level/scenery.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
const THEMES := ["gorge", "desert", "night", "machine", "sky", "eclipse"]   ## Scenery.theme per world
const MATERIALS := {
	"ground": preload("res://materials/ground.tres"),
	"ground_alt": preload("res://materials/ground_alt.tres"),
	"wall": preload("res://materials/wall.tres"),
}

## Everything the editor can place, in palette order. For each:
##   name     shown in the palette
##   scene    the game's own object (none for blocks, the start)
##   rise     how high its origin sits above the floor it's on: platforms
##            (0.5 m thick) have their origin in their middle, so -0.25 keeps
##            their top level with the floor; everything else stands on it
##   foot     its size, for the editor's ghost and for picking it to erase
##   props    settings passed to the object (sizes, timings)
##   travel   movers and patrols: how far they go, in the way they face
##   vertical  can also travel up or down (dir 4 and 5), like a lift
##   unique   only one in a level (the start, the exit)
const ITEMS := {
	"block": {"name": "Block", "mat": "ground"},
	"alt": {"name": "Stone block", "mat": "ground_alt"},
	"wall": {"name": "Wall", "mat": "wall"},
	"crumble": {"name": "Crumbling tile", "scene": "res://scenes/objects/crumbling_platform.tscn",
		"rise": -0.25, "foot": Vector3(2, 0.5, 2), "props": {"size": Vector3(2, 0.5, 2)}},
	"mover": {"name": "Moving platform", "scene": "res://scenes/objects/moving_platform.tscn",
		"rise": -0.25, "foot": Vector3(3, 0.5, 3), "props": {"size": Vector3(3, 0.5, 3), "period": 5.0}, "travel": 6.0, "vertical": true},
	"gold_mover": {"name": "Gold lift", "scene": "res://scenes/objects/gold_moving_platform.tscn",
		"rise": -0.25, "foot": Vector3(3, 0.5, 3), "props": {"size": Vector3(3, 0.5, 3), "period": 6.0}, "travel": 6.0, "vertical": true},
	"phase": {"name": "Blinking block", "scene": "res://scenes/objects/phase_block.tscn",
		"rise": -0.25, "foot": Vector3(3, 0.5, 3), "props": {"size": Vector3(3, 0.5, 3)}},
	"conveyor": {"name": "Conveyor", "scene": "res://scenes/objects/conveyor.tscn",
		"rise": -0.25, "foot": Vector3(3, 0.5, 8), "props": {"size": Vector3(3, 0.5, 8)}},
	"box": {"name": "Box", "scene": "res://scenes/objects/pushable_box.tscn", "foot": Vector3(1.2, 1.2, 1.2)},
	"gold_box": {"name": "Gold box", "scene": "res://scenes/objects/gold_box.tscn", "foot": Vector3(1.2, 1.2, 1.2)},
	"spikes": {"name": "Spikes", "scene": "res://scenes/objects/spikes.tscn",
		"foot": Vector3(2, 0.4, 2), "props": {"size": Vector2(2, 2)}},
	"bounce": {"name": "Spring pad", "scene": "res://scenes/objects/bounce_pad.tscn", "foot": Vector3(1.6, 0.3, 1.6)},
	"spinner": {"name": "Sweeper", "scene": "res://scenes/objects/spinner.tscn",
		"foot": Vector3(1, 1, 1), "props": {"length": 3.0}},
	"enemy": {"name": "Patrol", "scene": "res://scenes/objects/enemy.tscn", "foot": Vector3(1, 1.2, 1), "travel": 6.0},
	"checkpoint": {"name": "Checkpoint", "scene": "res://scenes/objects/checkpoint.tscn", "foot": Vector3(1, 2, 1)},
	"start": {"name": "Start", "foot": Vector3(1, 1.8, 1), "unique": true},
	"exit": {"name": "Exit", "scene": "res://scenes/objects/goal_portal.tscn", "foot": Vector3(3.6, 3.2, 3.6), "unique": true},
}


## What can be changed on each kind of thing in the editor's Edit tab:
##   [key, label, smallest, biggest, step, unit, default]
## A few keys are special: "travel" is how far a mover or patrol goes, "width"
## and "depth" are its size across and along the way it faces. The rest are the
## object's own settings (its @export variables), passed on as they are. A unit
## of "bool" makes it a Yes / No menu.
const SETTINGS := {
	"mover": [["travel", "Distance", 1.0, 30.0, 0.5, "m", 6.0], ["period", "Trip time", 1.0, 20.0, 0.5, "s", 5.0],
		["phase", "Head start", 0.0, 0.95, 0.05, "", 0.0], ["width", "Width", 1.0, 12.0, 0.5, "m", 3.0], ["depth", "Depth", 1.0, 12.0, 0.5, "m", 3.0]],
	"gold_mover": [["travel", "Distance", 1.0, 30.0, 0.5, "m", 6.0], ["period", "Trip time", 1.0, 20.0, 0.5, "s", 6.0],
		["phase", "Head start", 0.0, 0.95, 0.05, "", 0.0], ["width", "Width", 1.0, 12.0, 0.5, "m", 3.0], ["depth", "Depth", 1.0, 12.0, 0.5, "m", 3.0]],
	"phase": [["on_time", "Solid for", 0.5, 10.0, 0.5, "s", 2.0], ["off_time", "Gone for", 0.5, 10.0, 0.5, "s", 1.5],
		["phase", "Head start", 0.0, 0.95, 0.05, "", 0.0], ["width", "Width", 1.0, 12.0, 0.5, "m", 3.0], ["depth", "Depth", 1.0, 12.0, 0.5, "m", 3.0]],
	"crumble": [["shake_time", "Falls after", 0.1, 3.0, 0.1, "s", 0.6], ["respawn_time", "Comes back after (0 = never)", 0.0, 20.0, 0.5, "s", 0.0],
		["width", "Width", 1.0, 12.0, 0.5, "m", 2.0], ["depth", "Depth", 1.0, 12.0, 0.5, "m", 2.0]],
	"conveyor": [["speed", "Speed", 0.5, 12.0, 0.5, "m/s", 3.5], ["width", "Width", 1.0, 12.0, 0.5, "m", 3.0], ["depth", "Length", 2.0, 40.0, 1.0, "m", 8.0]],
	"spikes": [["width", "Width", 1.0, 12.0, 0.5, "m", 2.0], ["depth", "Depth", 1.0, 12.0, 0.5, "m", 2.0]],
	"spinner": [["length", "Arm length", 1.0, 8.0, 0.5, "m", 3.0], ["turn_speed", "Speed", 15.0, 360.0, 15.0, "°/s", 90.0],
		["start_angle", "Starting angle", 0.0, 345.0, 15.0, "°", 0.0], ["two_sided", "Arm on both sides", 0, 1, 1, "bool", false]],
	"bounce": [["launch_speed", "Launch power", 6.0, 30.0, 1.0, "m/s", 16.0]],
	"enemy": [["travel", "Patrol distance", 1.0, 30.0, 0.5, "m", 6.0], ["speed", "Speed", 1.0, 10.0, 0.5, "m/s", 3.0],
		["chases", "Chases you when it sees you", 0, 1, 1, "bool", true]],
}


## An item's setting: what was set in the editor, or the default.
static func setting(it: Dictionary, key: String) -> Variant:
	var s: Dictionary = it.get("set", {})
	if s.has(key):
		return s[key]
	for row in SETTINGS.get(it.type, []):
		if row[0] == key:
			return row[6]
	return null


## How far a mover or patrol travels (0 for the rest).
static func travel_of(it: Dictionary) -> float:
	var t = setting(it, "travel")
	return float(t) if t != null else 0.0


## Its footprint on the floor (width across, depth along the way it faces),
## when it has one that can be changed; otherwise ITEMS' "foot".
static func footprint(it: Dictionary) -> Vector3:
	var foot: Vector3 = ITEMS[it.type].get("foot", Vector3.ONE)
	var w = setting(it, "width")
	var d = setting(it, "depth")
	if w != null:
		foot.x = float(w)
	if d != null:
		foot.z = float(d)
	return foot


## Movers and patrols aren't turned (they travel the way they face, but their
## shape stays put); everything else is.
static func turns(type: String) -> bool:
	return not type in ["mover", "gold_mover", "enemy"]


# ---------------------------------------------------------------- the data

## A new, empty level: one block to start on, the start on it.
static func new_level() -> Dictionary:
	return {
		"id": "lvl_%d" % int(Time.get_unix_time_from_system()),
		"name": TranslationServer.translate("New level"),   # in the player's language; theirs to rename
		"world": 0,
		"blocks": [{"pos": [0.0, -0.5, -2.0], "size": [6.0, 1.0, 8.0], "mat": "ground"}],
		"items": [{"type": "start", "pos": [0.0, 0.0, 1.0], "dir": 0}],
	}


## The way `dir` faces (0 = -Z, then a quarter turn right each step; 4 = up
## and 5 = down, for movers only).
static func facing(dir: int) -> Vector3:
	if dir == 4:
		return Vector3.UP
	if dir == 5:
		return Vector3.DOWN
	return Basis(Vector3.UP, -PI / 2.0 * dir) * Vector3.FORWARD


static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## The first item of a type ("start", "exit"), or {}.
static func find_item(data: Dictionary, type: String) -> Dictionary:
	for it in data.items:
		if it.type == type:
			return it
	return {}


## What's missing before the level can be played ("" = nothing).
static func problem(data: Dictionary) -> String:
	if find_item(data, "start").is_empty():
		return "Place the start first"
	if find_item(data, "exit").is_empty():
		return "Place the exit first"
	return ""


# ---------------------------------------------------------------- files

static func save(data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(DIR + data.id + ".json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


static func load_level(id: String) -> Dictionary:
	if not FileAccess.file_exists(DIR + id + ".json"):
		return {}
	var text := FileAccess.get_file_as_string(DIR + id + ".json")
	var data = JSON.parse_string(text)
	return data if data is Dictionary and data.has("blocks") and data.has("items") else {}


static func delete(id: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + id + ".json"))


## Every saved level, newest first.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			var data := load_level(f.get_basename())
			if not data.is_empty():
				out.append(data)
	out.sort_custom(func(a, b): return String(a.id) > String(b.id))
	return out


# ---------------------------------------------------------------- cleared?

## A level can only be uploaded once you've finished it, in exactly the version
## you upload. The fingerprint is a short code made from everything that
## matters to playing it (the world, every block and thing, with their
## settings), not its name. Any change makes a different fingerprint.
##
## Numbers are written out the same way every time ("%.2f"): after a trip
## through JSON a whole number like 3 comes back as 3.0, and that mustn't
## change the fingerprint.
static func fingerprint(data: Dictionary) -> String:
	var parts := PackedStringArray(["w%d" % int(data.get("world", 0))])
	for b in data.get("blocks", []):
		parts.append("b%s%s%s" % [_num3(b.pos), _num3(b.size), String(b.get("mat", "ground"))])
	for it in data.get("items", []):
		var line := "i%s%s%d" % [String(it.type), _num3(it.pos), int(it.get("dir", 0))]
		var set: Dictionary = it.get("set", {})
		var keys := set.keys()
		keys.sort()
		for k in keys:
			line += "%s=%s" % [k, ("%.2f" % float(set[k])) if not set[k] is bool else str(set[k])]
		parts.append(line)
	return "|".join(parts).sha256_text()


static func _num3(a: Array) -> String:
	return "(%.2f,%.2f,%.2f)" % [float(a[0]), float(a[1]), float(a[2])]


## Called when a test run of `data` reaches the exit (GameState.complete_level):
## remember that THIS version was finished, and the best time on it.
static func mark_cleared(data: Dictionary, time: float) -> void:
	var print_now := fingerprint(data)
	var old: Dictionary = data.get("cleared", {})
	if old.get("hash", "") == print_now:
		time = minf(time, float(old.get("time", time)))
	data["cleared"] = {"hash": print_now, "time": time}
	save(data)


## Finished in exactly this version?
static func is_cleared(data: Dictionary) -> bool:
	return data.get("cleared", {}).get("hash", "") == fingerprint(data)


static func clear_time(data: Dictionary) -> float:
	return float(data.get("cleared", {}).get("time", 0.0)) if is_cleared(data) else 0.0


# ---------------------------------------------------------------- downloaded levels

const MAX_PIECES := 2000          ## blocks or things in one level, at most

## A level downloaded from the internet is written by a stranger: never trust
## it. This keeps only what the editor itself could have made: known kinds of
## things, materials and settings, numbers within their ranges, one start and
## one exit. Anything else is dropped, so a bad file can't make the game build
## something it shouldn't. Returns {} if there's no level left to play.
##
## `playable` = false keeps a level that has no start or exit yet: a level file
## you exported half-finished (see import_file) must still come back.
static func sanitize(raw: Variant, playable := true) -> Dictionary:
	if not raw is Dictionary or not raw.get("blocks") is Array or not raw.get("items") is Array:
		return {}
	var out := {"id": "online", "name": str(raw.get("name", "Level")).left(40),
		"world": clampi(int(_num(raw.get("world"), 0.0)), 0, THEMES.size() - 1), "blocks": [], "items": []}
	for b in (raw.blocks as Array).slice(0, MAX_PIECES):
		var block := clean_block(b)
		if not block.is_empty():
			out.blocks.append(block)
	var seen := {}
	for it in (raw.items as Array).slice(0, MAX_PIECES):
		var item := clean_item(it)
		if item.is_empty():
			continue
		if ITEMS[item.type].get("unique", false) and seen.has(item.type):
			continue                                   # one start, one exit
		seen[item.type] = true
		out.items.append(item)
	return out if not playable or problem(out) == "" else {}


## One block from a stranger, checked (see sanitize): {} if it's no good.
## Also used for the pieces other players send while building together
## (BuildRoom), which is why it's its own function.
static func clean_block(b: Variant) -> Dictionary:
	if not b is Dictionary or not _vec_ok(b.get("pos")) or not _vec_ok(b.get("size")):
		return {}
	var size := vec(b.size).clamp(Vector3.ONE * 0.5, Vector3.ONE * 200.0)
	var mat := str(b.get("mat", "ground"))
	return {"pos": arr(vec(b.pos).clamp(-Vector3.ONE * 2000.0, Vector3.ONE * 2000.0)),
		"size": arr(size), "mat": mat if MATERIALS.has(mat) else "ground"}


## One thing (not a block) from a stranger, checked: {} if it's no good.
static func clean_item(it: Variant) -> Dictionary:
	if not it is Dictionary or not ITEMS.has(str(it.get("type", ""))) or not _vec_ok(it.get("pos")):
		return {}
	var type := str(it.type)
	var def: Dictionary = ITEMS[type]
	if def.has("mat"):
		return {}                                      # blocks aren't items
	var item := {"type": type, "pos": arr(vec(it.pos).clamp(-Vector3.ONE * 2000.0, Vector3.ONE * 2000.0)),
		"dir": clampi(int(_num(it.get("dir"), 0.0)), 0, 5 if def.get("vertical", false) else 3)}
	var raw_set = it.get("set", {})
	if raw_set is Dictionary:
		var set := {}
		for row in SETTINGS.get(type, []):
			if raw_set.has(row[0]):
				set[row[0]] = bool(raw_set[row[0]]) if row[5] == "bool" \
						else clampf(_num(raw_set[row[0]], row[6]), row[2], row[3])
		if not set.is_empty():
			item["set"] = set
	return item


static func _num(v: Variant, fallback: float) -> float:
	if (v is float or v is int) and is_finite(float(v)):
		return float(v)
	return fallback


static func _vec_ok(a: Variant) -> bool:
	if not a is Array or a.size() != 3:
		return false
	for n in a:
		if not (n is float or n is int) or not is_finite(float(n)):
			return false
	return true


## What gets uploaded: only the playable part (the name and world travel as
## their own fields, the rest is this one JSON text).
static func payload(data: Dictionary) -> String:
	# Without the "pid" each piece gets while building together (BuildRoom):
	# it only matters inside a room.
	var blocks := []
	for b in data.blocks:
		var c: Dictionary = b.duplicate(true)
		c.erase("pid")
		blocks.append(c)
	var items := []
	for it in data.items:
		var c: Dictionary = it.duplicate(true)
		c.erase("pid")
		items.append(c)
	return JSON.stringify({"blocks": blocks, "items": items})


# ---------------------------------------------------------------- level files

## A level can leave the game as a file, and come back in: to keep a copy, to
## move it to another computer, or to give it to someone (or to Claude, to
## turn into one of the game's own levels: see tools/level_from_file.gd).
##
## A level file ends in ".rwlevel" (Rewind Runner level). Inside, it's plain
## JSON, readable in any text editor:
##   {
##     "game": "Rewind Runner",
##     "format": 1,
##     "level": {"name": ..., "world": ..., "blocks": [...], "items": [...]}
##   }
## "level" is exactly what the editor saves (see the top of this file), minus
## what only matters on this computer: its id, whether you cleared it, and
## whether it's online. "format" is there so a later version of the game can
## still read today's files, if what's inside ever changes.
##
## Importing reads it like a download from a stranger (sanitize): a file can
## come from anywhere, and a broken or edited one must not break the game.
const FILE_EXT := "rwlevel"
const FILE_FORMAT := 1
const MAX_FILE_SIZE := 4_000_000  ## bytes: far bigger than any real level

## Where exports go: Documents/Rewind Runner/Levels, easy to find (the save
## folder is hidden away in AppData). A variable, so the tests can use a
## folder of their own and never write into your Documents.
static var export_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Rewind Runner").path_join("Levels")


## The text of a level file for `data`.
static func file_text(data: Dictionary) -> String:
	var level: Dictionary = JSON.parse_string(payload(data))   # blocks and items, without "pid"
	level = {"name": String(data.get("name", "Level")), "world": int(data.get("world", 0)),
		"blocks": level.blocks, "items": level.items}
	return JSON.stringify({"game": "Rewind Runner", "format": FILE_FORMAT, "level": level}, "\t")


## Save `data` as a level file in export_dir, named after the level ("My
## level.rwlevel"; "My level (2).rwlevel" if that's taken). Returns the
## file's full path, or "" if it couldn't be written.
static func export_file(data: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(export_dir)
	var base := String(data.get("name", "")).strip_edges().validate_filename()
	if base == "":
		base = "Level"
	var path := export_dir.path_join("%s.%s" % [base, FILE_EXT])
	var n := 2
	while FileAccess.file_exists(path):
		path = export_dir.path_join("%s (%d).%s" % [base, n, FILE_EXT])
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(file_text(data))
	f.close()
	return path


## Read a level file and add it to your levels, as a new level (it never
## replaces one you have). Also takes a bare level, like the .json files in
## user://levels/. Returns the new level, or {} if the file isn't a level.
static func import_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE_SIZE:
		return {}
	var raw = JSON.parse_string(f.get_as_text())
	if raw is Dictionary and raw.get("level") is Dictionary:
		raw = raw.level
	var data := sanitize(raw, false)
	if data.is_empty():
		return {}
	# A new id: the time, plus a number if a level was just made in the same
	# second (importing several files at once).
	var stamp := int(Time.get_unix_time_from_system())
	var id := "lvl_%d" % stamp
	var k := 1
	while FileAccess.file_exists(DIR + id + ".json"):
		id = "lvl_%d_%d" % [stamp, k]
		k += 1
	data.id = id
	save(data)
	return data


# ---------------------------------------------------------------- playing

## Build the level, save it as a scene file and start it. `back_to` is where
## "Quit to menu" goes afterwards ("editor" or "levels"; see GameState).
static func play(data: Dictionary, back_to: String) -> void:
	var root := build(data)
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	ResourceSaver.save(packed, PLAY_PATH)
	GameState.custom_return = back_to
	# Finishing your own level records the clear (see mark_cleared); someone
	# else's, downloaded, records nothing.
	GameState.custom_playing = data if back_to != "community" else {}
	GameState.start_custom(PLAY_PATH)


## The level as a real scene, made like the game's own levels (see
## tools/levelgen.py): Level, WorldEnvironment, Sun, Geometry, Objects,
## Player, Scenery. Every node gets the root as its `owner`: that's what
## PackedScene.pack() saves (an instanced scene, like the player, is saved as
## a link to its own file, so only ITS root needs the owner).
static func build(data: Dictionary) -> Node3D:
	var world: int = clampi(int(data.get("world", 0)), 0, THEMES.size() - 1)
	var theme: Dictionary = MapWorld.THEMES[world]
	var root := Node3D.new()
	root.name = "Level"
	root.set_script(LEVEL_SCRIPT)
	root.set("level_title", String(data.get("name", TranslationServer.translate("Custom level"))))

	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	env.environment = load(theme.env)
	_own(root, root, env)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = theme.sun
	sun.light_energy = theme.energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(theme.pitch), deg_to_rad(35.0), 0.0)), Vector3(0, 20, 0))
	_own(root, root, sun)

	var geo := Node3D.new()
	geo.name = "Geometry"
	_own(root, root, geo)
	var lowest := 0.0
	var n := 0
	for b in data.blocks:
		var box := CSGBox3D.new()
		n += 1
		box.name = "Floor%d" % n
		box.size = vec(b.size)
		box.position = vec(b.pos)
		box.material = MATERIALS.get(b.get("mat", "ground"), MATERIALS.ground)
		box.use_collision = true
		_own(root, geo, box)
		lowest = minf(lowest, box.position.y - box.size.y / 2.0)

	var objects := Node3D.new()
	objects.name = "Objects"
	_own(root, root, objects)
	var checkpoints := 0
	for it in data.items:
		var pos := vec(it.pos)
		lowest = minf(lowest, pos.y)
		if it.type == "start":
			var player: Node3D = PLAYER.instantiate()
			player.name = "Player"
			player.position = pos
			player.rotation.y = -PI / 2.0 * int(it.get("dir", 0))
			_own(root, root, player)
			continue
		var node := make_item(it)
		if node == null:
			continue
		if it.type == "checkpoint":
			checkpoints += 1
			node.set("index", checkpoints)        # in the order they were placed
		_own(root, objects, node)
	root.set("kill_y", lowest - 12.0)              # well under the lowest thing in the level

	var scenery := Node3D.new()
	scenery.name = "Scenery"
	scenery.set_script(SCENERY_SCRIPT)
	scenery.set("theme", THEMES[world])
	scenery.set("seed", absi(String(data.id).hash()) % 1000)
	scenery.set("distant_tower", false)           # no landmark: that's the story levels'
	_own(root, root, scenery)
	return root


## One placed item as the game's own object (also used by the editor to show
## it). The start has no scene (the player): null for it.
static func make_item(it: Dictionary) -> Node3D:
	var def: Dictionary = ITEMS.get(it.type, {})
	if not def.has("scene"):
		return null
	var node: Node3D = (load(def.scene) as PackedScene).instantiate()
	node.position = vec(it.pos) + Vector3.UP * float(def.get("rise", 0.0))
	var dir := int(it.get("dir", 0))
	for key in def.get("props", {}):
		node.set(key, def.props[key])
	# Its settings from the Edit tab (only those that are the object's own).
	for row in SETTINGS.get(it.type, []):
		var key: String = row[0]
		if key in ["travel", "width", "depth"]:
			continue
		node.set(key, setting(it, key))
	if setting(it, "width") != null:
		var foot := footprint(it)
		if node.get("size") is Vector2:
			node.set("size", Vector2(foot.x, foot.z))        # spikes: a patch on the floor
		else:
			node.set("size", Vector3(foot.x, 0.5, foot.z))   # platforms are 0.5 m thick
	var travel := facing(dir) * travel_of(it)
	match it.type:
		"mover", "gold_mover":
			node.set("move_offset", travel)
		"enemy":
			node.set("patrol_offset", travel)
		_:
			node.rotation.y = -PI / 2.0 * (dir % 4)     # conveyors run, and the rest face, that way
	return node


static func _own(root: Node, parent: Node, child: Node) -> void:
	parent.add_child(child)
	child.owner = root
