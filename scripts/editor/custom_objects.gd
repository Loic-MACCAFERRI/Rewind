class_name CustomObjects
extends RefCounted
## Custom objects: groups of pieces saved from the level editor, to place
## again in any level (the editor's third tab). Select pieces in the Edit tab
## (drag a box around them), press "Save as custom object", and the group is
## kept here: a staircase, a jump section, a little house...
##
## They're saved once for the computer, not inside a level, in
## user://custom_objects.json: a list of
##   {"name": "Stairs", "blocks": [...], "items": [...]}
## where blocks and items are exactly like a level's (CustomLevels), except
## that their positions are RELATIVE to the object's ANCHOR: the middle of its
## bottom, on whole metres. Placing an object adds the anchor's new place to
## every position. Whole metres matter: blocks sit on the metre grid, and
## moving them by whole metres (or turning them around a whole-metre point)
## keeps them on it.
##
## The file is read through CustomLevels.clean_block / clean_item, the same
## checks as a level from the internet: a file edited by hand (or broken) can't
## make the editor build something it shouldn't.

## Where they're kept. A variable, not a constant, so the tests can use a file
## of their own and never touch yours.
static var path := "user://custom_objects.json"
const MAX_OBJECTS := 60           ## saved objects, at most
const MAX_PIECES := 400           ## blocks and things in one object, at most
const MAX_NAME := 24


## Every saved object, in the order they were saved.
static func load_all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Array:
		return out
	for o in (raw as Array).slice(0, MAX_OBJECTS):
		var obj := _clean(o)
		if not obj.is_empty():
			out.append(obj)
	return out


static func save_all(list: Array[Dictionary]) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list, "\t"))


## A new object from pieces of a level (copies: the level isn't touched).
## `anchor` is the point that becomes the object's (0, 0, 0): the editor picks
## the middle of the pieces' bottom, on whole metres. The start and the exit
## are left out (a level has only one of each). Returns {} if nothing's left.
static func make(name: String, entries: Array, anchor: Vector3) -> Dictionary:
	var obj := {"name": name.strip_edges().left(MAX_NAME), "blocks": [], "items": []}
	for e in entries:
		if e.has("size"):
			var b: Dictionary = (e as Dictionary).duplicate(true)
			b.erase("pid")                         # a room's id for the piece: not part of the shape
			b.pos = CustomLevels.arr(CustomLevels.vec(b.pos) - anchor)
			obj.blocks.append(b)
		elif not CustomLevels.ITEMS.get(e.get("type", ""), {}).get("unique", false):
			var it: Dictionary = (e as Dictionary).duplicate(true)
			it.erase("pid")
			it.pos = CustomLevels.arr(CustomLevels.vec(it.pos) - anchor)
			obj.items.append(it)
	if obj.blocks.size() + obj.items.size() == 0:
		return {}
	return obj


## The object's pieces, ready to add to a level: turned `turns` quarters
## (around its anchor, the way R turns a group), then moved so the anchor is
## at `at`. New copies every time.
static func placed(obj: Dictionary, at: Vector3, turns: int) -> Dictionary:
	var out := {"blocks": [], "items": []}
	for b in obj.blocks:
		var block: Dictionary = (b as Dictionary).duplicate(true)
		block.pos = CustomLevels.arr(at + _turned(CustomLevels.vec(b.pos), turns))
		if turns % 2 == 1:
			var size := CustomLevels.vec(b.size)
			block.size = CustomLevels.arr(Vector3(size.z, size.y, size.x))
		out.blocks.append(block)
	for i in obj.items:
		var it: Dictionary = (i as Dictionary).duplicate(true)
		it.pos = CustomLevels.arr(at + _turned(CustomLevels.vec(i.pos), turns))
		var dir := int(it.get("dir", 0))
		if dir < 4:
			it.dir = (dir + turns) % 4                # up and down (lifts) stay up and down
		out.items.append(it)
	return out


## A quarter turn, `turns` times: the same turn as dir + 1 (CustomLevels.facing).
static func _turned(p: Vector3, turns: int) -> Vector3:
	for i in turns % 4:
		p = Vector3(-p.z, p.y, p.x)
	return p


## One object from the file, checked; {} if it's no good.
static func _clean(o: Variant) -> Dictionary:
	if not o is Dictionary or not o.get("blocks") is Array or not o.get("items") is Array:
		return {}
	var obj := {"name": str(o.get("name", "")).left(MAX_NAME), "blocks": [], "items": []}
	for b in (o.blocks as Array).slice(0, MAX_PIECES):
		var block := CustomLevels.clean_block(b)
		if not block.is_empty():
			obj.blocks.append(block)
	for i in (o.items as Array).slice(0, MAX_PIECES):
		var it := CustomLevels.clean_item(i)
		if not it.is_empty() and not CustomLevels.ITEMS[it.type].get("unique", false):
			obj.items.append(it)
	return obj if obj.blocks.size() + obj.items.size() > 0 else {}
