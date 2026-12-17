extends Node
## Test for the level editor (and that levels no longer show their
## neighbours past their ends: you reach them by the world map):
##   - 1-2 shows no other level's platforms or exit ring
##   the level editor
##   - it's locked until every level is finished
##   - a custom level saves, lists and loads back the same
##   - the editor places blocks and things, erases, undoes, and saves each change
##   - a custom level builds into a real level you can stand in and finish,
##     and quitting a test run goes back into the editor
##   Godot --headless --path . res://tests/editor_test.tscn

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	Settings.save_path = "user://test_settings.cfg"   # leave the player's own settings alone
	Settings.reset_editor_keys()                      # ...and don't depend on their keys
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()             # keeps this test alive across scene changes
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	# Custom objects go to a file of the test's own (not the player's).
	CustomObjects.path = "user://custom_objects_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CustomObjects.path))

	# --- No previews of the neighbouring levels (you reach them by the map) ---
	GameState.start_level(1)
	await _frames(5)
	var geo := tree.current_scene.get_node("Geometry")
	_check("1-2 shows no other level past its ends", _named(geo, "PreviewPrev").is_empty()
			and _named(geo, "PreviewNext").is_empty()
			and tree.current_scene.find_child("PreviousExit", true, false) == null)

	# --- Unlocking ---
	var saved_times := GameState.best_times
	var saved_open := GameState.editor_open    # "opened once": would keep it open
	GameState.best_times = {}
	GameState.editor_open = false
	_check("locked before the game is beaten", not GameState.game_beaten())
	for i in GameState.LEVELS.size():
		GameState.best_times[i] = 60.0
	_check("open once every level is finished", GameState.game_beaten())
	var title: Node = load(GameState.TITLE_SCENE).instantiate()
	_swap(title)
	await _frames(2)
	_check("the title screen's editor button works when beaten", not _editor_button(title).disabled)
	GameState.best_times = {}
	GameState.editor_open = false
	title = load(GameState.TITLE_SCENE).instantiate()
	_swap(title)
	await _frames(2)
	_check("...and is greyed out before", _editor_button(title).disabled)
	GameState.best_times = saved_times
	GameState.editor_open = saved_open

	# --- Saving and loading ---
	var data := CustomLevels.new_level()
	data.id = "test_editor_level"
	data.name = "Test run"
	CustomLevels.save(data)
	var back := CustomLevels.load_level(data.id)
	_check("a level loads back the same", back.name == "Test run" and back.blocks.size() == data.blocks.size())
	var listed := false
	for l in CustomLevels.list():
		listed = listed or l.id == data.id
	_check("and is listed", listed)

	# Deleting a level from the list (twice: "Sure?"), then Undo.
	var page := LevelList.new()
	tree.root.add_child(page)
	await _frames(2)
	page._delete(data.id)
	page._delete(data.id)
	_check("Delete twice deletes the level", CustomLevels.load_level(data.id).is_empty())
	await _frames(2)
	var undo_shown := false
	for b in page.find_children("*", "Button", true, false):
		undo_shown = undo_shown or (b as Button).text.to_lower() == "undo"
	_check("...and offers Undo", undo_shown)
	page._undo_delete()
	_check("Undo brings it back", CustomLevels.load_level(data.id).get("name", "") == "Test run")
	page.free()

	# --- The editor ---
	GameState.editor_level = data
	tree.change_scene_to_file(CustomLevels.EDITOR_SCENE)
	await _frames(5)
	var ed := tree.current_scene as LevelEditor
	_check("the editor opens", ed != null)
	if ed:
		ed._select("block")
		ed._set_height(0.0)
		ed._place_block(Vector3(-3, 0, -6), Vector3(2, 0, -20))     # a long floor ahead
		_check("drawing a block adds one (6 x 15 m)", data.blocks.size() == 2
				and CustomLevels.vec(data.blocks[1].size).is_equal_approx(Vector3(6, 1, 15)))
		ed._select("exit")
		ed._place_item(Vector3(0, 0, -18))
		ed._place_item(Vector3(0.2, 0, -17.8))
		var exits := 0
		for it in data.items:
			exits += 1 if it.type == "exit" else 0
		_check("there's only ever one exit", exits == 1)
		ed._select("spikes")
		ed._place_item(Vector3(0, 0, -10))
		var things: int = data.items.size()
		ed._undo()
		_check("Ctrl+Z takes the spikes back", data.items.size() == things - 1)
		_check("each change is saved", CustomLevels.load_level(data.id).items.size() == data.items.size())
		_check("the level can be played", CustomLevels.problem(data) == "")
		await _test_tall_blocks(ed, data)
		await _test_keys(ed)
		# Movers turn six ways with R (up and down too); other things four.
		ed._select("mover")
		var r := InputEventKey.new()
		r.physical_keycode = KEY_R
		r.pressed = true
		var ways := []
		for i in 6:
			ed._key(r)
			ways.append(ed._dir)
		_check("R turns a mover six ways, up and down included", ways == [1, 2, 3, 4, 5, 0], str(ways))
		for i in 4:
			ed._key(r)
		_check("...and it can face up", ed._dir == 4)
		ed._place_item(Vector3(4, 0, -12))
		ed._select("spikes")
		_check("up is only for movers", ed._dir == 0)

		# --- The Edit tab ---
		ed._set_mode("edit")
		_check("the Edit tab shows the settings panel", ed._inspector.visible and not ed._palette_grid.visible)
		# Click the long floor (on screen) to select it, then drag it 2 m right.
		var top := Vector3(-0.5, 0.0, -13.0)
		ed._click_select(ed._cam.unproject_position(top))
		_check("clicking a block selects it", ed._sel.get("list", "") == "blocks" and ed._sel.get("index", -1) == 1, str(ed._sel))
		_check("...and shows its size", ed._inspector.get_child_count() >= 5)
		var before := CustomLevels.vec(data.blocks[1].pos)
		ed._drag_selected(ed._cam.unproject_position(top + Vector3(2.2, 0, 0)))
		ed._end_move()
		_check("dragging moves it, in whole metres", CustomLevels.vec(data.blocks[1].pos).is_equal_approx(before + Vector3(2, 0, 0)),
				str(CustomLevels.vec(data.blocks[1].pos)))
		ed._undo()
		_check("one undo puts the whole drag back", CustomLevels.vec(data.blocks[1].pos).is_equal_approx(before))
		# Hold it and scroll: three notches up, one down = 1 m higher, then drag it on.
		var plane_h: float = ed._height
		ed._click_select(ed._cam.unproject_position(top))
		var wheel := InputEventMouseButton.new()
		wheel.pressed = true
		for notch in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			wheel.button_index = notch
			ed._mouse_button(wheel)
		_check("holding it and scrolling lifts it (1 m)", is_equal_approx(data.blocks[1].pos[1], before.y + 1.0),
				str(data.blocks[1].pos))
		_check("...not the work plane", is_equal_approx(ed._height, plane_h))
		ed._drag_selected(ed._cam.unproject_position(top + Vector3(2.2, 1.0, 0)))
		ed._end_move()
		_check("...and it stays at that height while dragged on",
				CustomLevels.vec(data.blocks[1].pos).is_equal_approx(before + Vector3(2, 1, 0)), str(data.blocks[1].pos))
		ed._undo()
		_check("one undo puts the lift and the drag back", CustomLevels.vec(data.blocks[1].pos).is_equal_approx(before))
		ed._set_sel({"list": "blocks", "index": 1})
		ed._nudge(Vector3(0, 0.5, 0))
		_check("PgUp raises it half a metre", is_equal_approx(data.blocks[1].pos[1], before.y + 0.5))
		ed._undo()
		ed._set_sel({"list": "blocks", "index": 1})
		ed._turn_selected()
		_check("turning a block swaps width and depth", CustomLevels.vec(data.blocks[1].size).is_equal_approx(Vector3(15, 1, 6)))
		ed._undo()
		ed._set_sel({"list": "blocks", "index": 1})
		ed._resize_block(1, 3.0)
		var box: AABB = ed._sel_aabb()
		_check("making it taller keeps its top where it was", is_equal_approx(box.end.y, 0.0) and is_equal_approx(box.size.y, 3.0))
		ed._undo()
		_check("...and undo puts it all back", CustomLevels.vec(data.blocks[1].size).is_equal_approx(Vector3(6, 1, 15))
				and CustomLevels.vec(data.blocks[1].pos).is_equal_approx(before))
		# A mover's settings.
		var mover_i := -1
		for i in data.items.size():
			if data.items[i].type == "mover":
				mover_i = i
		ed._set_sel({"list": "items", "index": mover_i})
		ed._set_setting("travel", 4.0)
		ed._set_setting("period", 2.0)
		_check("settings are saved with the level", CustomLevels.load_level(data.id).items[mover_i].set.period == 2.0)
		var count: int = data.items.size()
		ed._copy_selected()
		_check("Ctrl+D copies it, and the copy is selected", data.items.size() == count + 1 and ed._sel.index == count)
		ed._delete_selected()
		_check("X deletes it", data.items.size() == count and ed._sel.is_empty())
		# Ctrl+Z on a French (AZERTY) keyboard: the key says Z but sits where a
		# US keyboard has W.
		var z := InputEventKey.new()
		z.keycode = KEY_Z
		z.physical_keycode = KEY_W
		z.ctrl_pressed = true
		z.pressed = true
		ed._key(z)
		_check("Ctrl+Z brings a deleted thing back (on an AZERTY keyboard too)", data.items.size() == count + 1)
		ed._undo()                                       # and the copy goes too
		_check("...and the next undo takes the copy away", data.items.size() == count)
		for i in data.items.size():
			if data.items[i].type == "exit":
				ed._set_sel({"list": "items", "index": i})
		ed._copy_selected()
		_check("the exit can't be copied (only one)", data.items.size() == count)

		# A patrol's "Chases you" setting: a Yes / No menu, and the built patrol obeys it.
		data.items.append({"type": "enemy", "pos": [0, 1, -6], "dir": 1})
		ed._set_mode("edit")
		ed._set_sel({"list": "items", "index": data.items.size() - 1})
		await _frames(2)
		var menus := ed._inspector.find_children("*", "OptionButton", true, false)
		var chase_menu: OptionButton = menus[-1] if menus.size() > 1 else null
		_check("a patrol shows 'Chases you' as Yes / No, Yes to start", chase_menu != null
				and chase_menu.item_count == 2 and chase_menu.selected == 0)
		if chase_menu:
			chase_menu.select(1)
			chase_menu.item_selected.emit(1)
		var calm := CustomLevels.make_item(data.items[-1])
		_check("...set to No, its patrol never chases", calm.get("chases") == false)
		calm.free()
		data.items.remove_at(data.items.size() - 1)
		ed._set_sel({})

		# --- Selecting several (a box dragged over them) ---
		ed._set_sel({})
		ed._yaw = 0.0
		ed._pitch = -0.8
		ed._cam.position = Vector3(30, 14, 10)
		ed._cam.rotation = Vector3(ed._pitch, ed._yaw, 0.0)
		ed._select("block")
		ed._place_block(Vector3(28, 0, -2), Vector3(29, 0, -1))        # 2 x 2
		ed._place_block(Vector3(32, 0, -2), Vector3(32, 0, -2))        # 1 x 1
		ed._select("spikes")
		ed._place_item(Vector3(30, 0, 1))
		var g_blocks: int = data.blocks.size()
		var g_items: int = data.items.size()
		var trio := [data.blocks[g_blocks - 2], data.blocks[g_blocks - 1], data.items[g_items - 1]]
		var band := Rect2()
		for i in trio.size():
			var at := ed._cam.unproject_position(ed._box_of(trio[i]).get_center())
			band = Rect2(at, Vector2.ZERO) if i == 0 else band.expand(at)
		band = band.grow(6.0)
		ed._band_from = band.position
		ed._end_band(band.end)
		var same := ed._group.size() == 3
		for e in trio:
			same = same and ed._index_in(ed._group, e) >= 0
		_check("dragging a box over three pieces selects those three", same, str(ed._group.size()))
		_check("...and the panel says so", ed._inspector.get_child(0).text == "3 selected")
		var befores := []
		for e in trio:
			befores.append(CustomLevels.vec(e.pos))
		var grip: Vector3 = ed._box_of(trio[0]).end - Vector3(1, 0, 1)
		ed._click_select(ed._cam.unproject_position(grip))
		ed._drag_selected(ed._cam.unproject_position(grip + Vector3(3.2, 0, 0)))
		ed._end_move()
		var all_moved := true
		for i in trio.size():
			all_moved = all_moved and CustomLevels.vec(trio[i].pos).is_equal_approx(befores[i] + Vector3(3, 0, 0))
		_check("dragging one of them moves all three, in whole metres", all_moved)
		ed._undo()
		_check("...and one undo puts them all back", CustomLevels.vec(data.blocks[g_blocks - 2].pos).is_equal_approx(befores[0])
				and CustomLevels.vec(data.items[g_items - 1].pos).is_equal_approx(befores[2]))
		trio = [data.blocks[g_blocks - 2], data.blocks[g_blocks - 1], data.items[g_items - 1]]
		ed._select_entries(trio.duplicate())
		var dir0 := int(trio[2].get("dir", 0))
		ed._turn_selected()
		var on_grid := true
		for e in trio.slice(0, 2):
			var corner := CustomLevels.vec(e.pos) - CustomLevels.vec(e.size) / 2.0
			on_grid = on_grid and is_equal_approx(corner.x, roundf(corner.x)) and is_equal_approx(corner.z, roundf(corner.z))
		_check("R turns the whole group: blocks stay on the grid, the spikes turn too",
				on_grid and int(trio[2].dir) == (dir0 + 1) % 4
				and CustomLevels.vec(trio[0].size).is_equal_approx(Vector3(2, 1, 2)), str(trio))
		var b_off := CustomLevels.vec(trio[1].pos) - CustomLevels.vec(trio[0].pos)
		# The small block was 3.5 m right of the big one and 0.5 m ahead: a quarter
		# turn (like R on one thing: away becomes right) puts it 3.5 m behind, 0.5 m right.
		_check("...around its middle, the pieces keeping their places in the group",
				b_off.is_equal_approx(Vector3(0.5, 0, 3.5)), str(b_off))
		ed._copy_selected()
		_check("Ctrl+D copies the group, and the copies become the group",
				data.blocks.size() == g_blocks + 2 and data.items.size() == g_items + 1
				and ed._group.size() == 3 and ed._index_in(ed._group, trio[0]) < 0)
		ed._delete_selected()
		_check("X deletes the whole group", data.blocks.size() == g_blocks and data.items.size() == g_items
				and ed._group.is_empty())
		ed._select_entries(trio.duplicate())
		ed._click_select(ed._cam.unproject_position(ed._box_of(trio[1]).end - Vector3(0.5, 0, 0.5)), true)
		_check("Ctrl+click takes one out of the group", ed._group.size() == 2 and ed._index_in(ed._group, trio[1]) < 0)
		ed._click_select(ed._cam.unproject_position(ed._box_of(trio[0]).end - Vector3(1, 0, 1)), true)
		_check("...and with one left, it's a normal selection, with its settings",
				ed._group.is_empty() and ed._sel.get("list", "") == "items")

		# --- Custom objects (the third tab) ---
		ed._select_entries(trio.duplicate())            # two blocks and the spikes
		ed._save_object()
		_check("Save as custom object keeps the group, in its file",
				ed._objects.size() == 1 and CustomObjects.load_all().size() == 1)
		var obj: Dictionary = ed._objects[0]
		_check("...its blocks and things, without the room's ids",
				obj.blocks.size() == 2 and obj.items.size() == 1 and not obj.blocks[0].has("pid"), str(obj))
		ed._set_mode("custom")
		_check("the Custom objects tab shows it (and not the palette)",
				ed._custom_panel.visible and not ed._palette_grid.visible and not ed._inspector.visible
				and ed._custom_panel.get_child_count() > 1)
		ed._choose_object(0)
		var nb: int = data.blocks.size()
		var ni: int = data.items.size()
		ed._cursor = Vector3(40.3, 0, 7.8)
		ed._place_object()
		_check("a click places all its pieces", data.blocks.size() == nb + 2 and data.items.size() == ni + 1)
		var placed_ok := true
		for b in data.blocks.slice(nb):
			var corner := CustomLevels.vec(b.pos) - CustomLevels.vec(b.size) / 2.0
			placed_ok = placed_ok and is_equal_approx(corner.x, roundf(corner.x)) and is_equal_approx(corner.z, roundf(corner.z))
		_check("...with its blocks on the grid", placed_ok)
		var off_was := CustomLevels.vec(trio[1].pos) - CustomLevels.vec(trio[0].pos)
		var off_now := CustomLevels.vec(data.blocks[nb + 1].pos) - CustomLevels.vec(data.blocks[nb].pos)
		_check("...in the same shape", off_now.is_equal_approx(off_was), "%s vs %s" % [off_now, off_was])
		ed._undo()
		_check("one undo takes the whole object back", data.blocks.size() == nb and data.items.size() == ni)
		var turn_key := InputEventKey.new()
		turn_key.pressed = true
		turn_key.physical_keycode = KEY_R
		ed._key(turn_key)
		ed._place_object()
		var off_turned := CustomLevels.vec(data.blocks[nb + 1].pos) - CustomLevels.vec(data.blocks[nb].pos)
		_check("R turns it before it's placed", off_turned.is_equal_approx(Vector3(-off_was.z, off_was.y, off_was.x)),
				str(off_turned))
		ed._undo()
		ed._set_mode("edit")
		ed._select_entries([CustomLevels.find_item(data, "exit")])
		ed._save_object()
		_check("the exit alone can't be a custom object (only one per level)", ed._objects.size() == 1)
		ed._set_mode("custom")
		ed._choose_object(0)
		ed._delete_object()
		_check("Delete asks first", ed._objects.size() == 1)
		ed._delete_object()
		_check("...then removes it from the list and the file", ed._objects.is_empty() and CustomObjects.load_all().is_empty())
		var f := FileAccess.open(CustomObjects.path, FileAccess.WRITE)
		f.store_string('[{"name": "odd", "blocks": [{"pos": [0, 0, 0], "size": [1, 1, 1], "mat": "lava"}], '
				+ '"items": [{"type": "exit", "pos": [0, 0, 0]}, {"type": "rocket", "pos": [1, 0, 0]}]}, 7, "x"]')
		f.close()
		var odd := CustomObjects.load_all()
		_check("a broken file is cleaned: unknown materials replaced, no exit, unknown things dropped",
				odd.size() == 1 and odd[0].blocks[0].mat == "ground" and odd[0].items.is_empty(), str(odd))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CustomObjects.path))
		ed._set_sel({})
		ed._set_mode("place")

	# --- Playing it, then back to the editor ---
	CustomLevels.play(data, "editor")
	await _frames(10)
	var level := tree.current_scene
	var player := level.get("player") as Player if level else null
	_check("the custom level starts", player != null)
	if player:
		await _frames(40)
		_check("Tick stands on its first block", player.is_on_floor() and not player.dead)
		var lift: Node3D = null
		for m in level.find_children("*", "MovingPlatform", true, false):
			if (m.get("move_offset") as Vector3).is_equal_approx(Vector3(0, 4, 0)):
				lift = m
		_check("the mover facing up became a lift, with its settings (4 m up, 2 s)",
				lift != null and is_equal_approx(lift.get("period"), 2.0))
		if lift:
			var y0 := lift.global_position.y
			await _frames(90)
			_check("...and it rises", lift.global_position.y > y0 + 0.5, "%.2f -> %.2f" % [y0, lift.global_position.y])
		var done := [false]
		GameState.level_completed.connect(func(_t, _b, _n): done[0] = true, CONNECT_ONE_SHOT)
		var goal := level.find_children("*", "GoalPortal", true, false)[0] as Node3D
		player.teleport(goal.global_transform)
		await _frames(10)
		_check("its exit finishes it", done[0])
		_check("finishing your own level marks this version cleared", CustomLevels.is_cleared(data)
				and CustomLevels.clear_time(data) > 0.0)
		var reloaded := CustomLevels.load_level(data.id)
		_check("...saved, and still cleared after a trip through the file (3 == 3.0)", CustomLevels.is_cleared(reloaded))
		var changed: Dictionary = reloaded.duplicate(true)
		changed.items[0].pos[0] += 0.5
		_check("moving anything means it has to be cleared again", not CustomLevels.is_cleared(changed))
		var renamed: Dictionary = reloaded.duplicate(true)
		renamed.name = "Another name"
		_check("...but renaming it doesn't", CustomLevels.is_cleared(renamed))
		_check("the quit button says it goes back to the editor", GameState.quit_label() == "Back to editor")
		await _frames(120)
		GameState.goto_title()
		await _frames(5)
		_check("quitting goes back into the editor", tree.current_scene is LevelEditor)
		_check("...with the same level", GameState.editor_level.get("id", "") == data.id)
	CustomLevels.delete(data.id)
	GameState.editor_level = {}

	# --- A downloaded level is checked before it's built (CustomLevels.sanitize) ---
	var raw := {"name": "x".repeat(500), "world": 99, "blocks": [
			{"pos": [0, -0.5, 0], "size": [1e9, 1, 4], "mat": "res://evil.tres"},
			{"pos": [0, "nope", 0], "size": [1, 1, 1]},
			"not a block"],
		"items": [
			{"type": "start", "pos": [0, 0, 0], "dir": 0},
			{"type": "start", "pos": [5, 0, 0], "dir": 0},
			{"type": "exit", "pos": [0, 0, -10], "dir": 77},
			{"type": "res://scenes/player/player.tscn", "pos": [0, 0, 0]},
			{"type": "mover", "pos": [0, 0, -5], "dir": 4, "set": {"period": -5, "travel": 1e6, "script": "evil"}},
		]}
	var clean := CustomLevels.sanitize(raw)
	_check("a bad download is cleaned, not refused, when it's still playable", not clean.is_empty())
	if not clean.is_empty():
		_check("...name cut to 40, world kept in range", clean.name.length() == 40 and clean.world == 5)
		_check("...broken blocks dropped, huge ones shrunk, unknown materials replaced",
				clean.blocks.size() == 1 and clean.blocks[0].size[0] <= 200.0 and clean.blocks[0].mat == "ground")
		var types := []
		for it in clean.items:
			types.append(it.type)
		_check("...one start, unknown things dropped", types == ["start", "exit", "mover"], str(types))
		var mover: Dictionary = clean.items[2]
		_check("...settings kept in their ranges, unknown ones dropped", mover.set.period == 1.0
				and mover.set.travel == 30.0 and not mover.set.has("script") and mover.dir == 4)
		_check("...a facing out of range is fixed", clean.items[1].dir == 3)
	_check("a download with no exit can't be played", CustomLevels.sanitize({"blocks": [], "items": [
			{"type": "start", "pos": [0, 0, 0]}]}).is_empty())
	_check("nor one that isn't a level at all", CustomLevels.sanitize("hello").is_empty()
			and CustomLevels.sanitize({"blocks": 5, "items": []}).is_empty())

	await _test_level_files(tree)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.save_path))
	print("EDITOR TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


## Export a level as a .rwlevel file, then import it back (CustomLevels
## export_file / import_file, and the level list's Import). The files go in a
## folder of the test's own, never in your Documents.
func _test_level_files(tree: SceneTree) -> void:
	CustomLevels.export_dir = "user://test_exports"
	var dir := ProjectSettings.globalize_path(CustomLevels.export_dir)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	var data := CustomLevels.new_level()
	data.id = "lvl_export_test"
	data.name = "Bridge: the \"long\" one?"           # characters a file name can't have
	data.world = 3
	data.items.append({"type": "exit", "pos": [0.0, 0.0, -5.0], "dir": 0})
	data.items.append({"type": "mover", "pos": [0.0, 0.0, -3.0], "dir": 4, "set": {"period": 2.5}, "pid": 7})
	data["cleared"] = {"hash": "abc", "time": 3.0}
	data["online_id"] = "xyz"
	var path := CustomLevels.export_file(data)
	_check("export writes a .rwlevel file", path.ends_with(".rwlevel") and FileAccess.file_exists(path), path)
	var again := CustomLevels.export_file(data)
	_check("...and never overwrites one", again != path and again.ends_with("(2).rwlevel"), again)
	var file = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check("...it's JSON: the game's name, a format number, and the level",
			file is Dictionary and file.get("game") == "Rewind Runner" and int(file.get("format", 0)) == 1
			and file.level.name == data.name and int(file.level.world) == 3)
	_check("...without what only matters on this computer",
			not file.level.has("id") and not file.level.has("cleared") and not file.level.has("online_id")
			and not JSON.stringify(file).contains("\"pid\""))

	var page := LevelList.new()
	tree.root.add_child(page)
	await _frames(2)
	page.import_files(PackedStringArray([path]))
	var back := {}
	for l in CustomLevels.list():
		if l.name == data.name and l.id != data.id:
			back = l
	_check("import adds it to your levels, as a new one", not back.is_empty())
	if not back.is_empty():
		_check("...the same level: same fingerprint", CustomLevels.fingerprint(back) == CustomLevels.fingerprint(data))
		_check("...not cleared, not online (that was the other computer)",
				not CustomLevels.is_cleared(back) and not back.has("online_id"))
		CustomLevels.delete(back.id)
	# A half-finished level (no exit yet) comes back too.
	var half := CustomLevels.new_level()
	half.id = "lvl_half_test"
	var half_path := CustomLevels.export_file(half)
	var half_back := CustomLevels.import_file(half_path)
	_check("a level with no exit yet can still be imported", not half_back.is_empty())
	if not half_back.is_empty():
		CustomLevels.delete(half_back.id)
	# Something that isn't a level.
	var junk := CustomLevels.export_dir.path_join("junk.rwlevel")
	var f := FileAccess.open(junk, FileAccess.WRITE)
	f.store_string("hello")
	f.close()
	_check("a file that isn't a level is refused", CustomLevels.import_file(junk).is_empty())
	var before := CustomLevels.list().size()
	page.import_files(PackedStringArray([junk]))
	_check("...and adds nothing", CustomLevels.list().size() == before)
	page.queue_free()
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)


## Holding the left button and turning the wheel builds up (or down), as one block.
func _test_tall_blocks(ed: LevelEditor, data: Dictionary) -> void:
	var n: int = data.blocks.size()
	ed._select("wall")
	ed._cursor = Vector3(20, 0, 20)
	_mouse(ed, MOUSE_BUTTON_LEFT, true)
	for i in 6:
		_mouse(ed, MOUSE_BUTTON_WHEEL_UP, true)
	_mouse(ed, MOUSE_BUTTON_WHEEL_DOWN, true)
	ed._cursor = Vector3(23, 0, 20)
	_check("the wheel doesn't move the grid while a block is drawn", ed._height == 0.0)
	_mouse(ed, MOUSE_BUTTON_LEFT, false)
	var box: AABB = ed._box_of(data.blocks[-1])
	_check("hold + wheel up draws a tall wall, as ONE block", data.blocks.size() == n + 1
			and box.is_equal_approx(AABB(Vector3(20, -1, 20), Vector3(4, 6, 1))), str(box))
	ed._undo()
	_check("...and one undo takes it all away", data.blocks.size() == n)
	ed._cursor = Vector3(20, 0, 20)
	_mouse(ed, MOUSE_BUTTON_LEFT, true)
	for i in 3:
		_mouse(ed, MOUSE_BUTTON_WHEEL_DOWN, true)
	_mouse(ed, MOUSE_BUTTON_LEFT, false)
	box = ed._box_of(data.blocks[-1])
	_check("hold + wheel down makes it deeper, its top staying put", is_equal_approx(box.end.y, 0.0)
			and is_equal_approx(box.size.y, 4.0), str(box))
	ed._undo()
	ed._cursor = Vector3(20, 0, 20)
	_mouse(ed, MOUSE_BUTTON_LEFT, true)
	for i in 90:
		_mouse(ed, MOUSE_BUTTON_WHEEL_UP, true)
	_check("a block stops at 40 m tall", ed._block_box(ed._drag_from, ed._cursor, ed._stretch).size.y == LevelEditor.MAX_TALL)
	_press(KEY_ESCAPE, ed)
	_mouse(ed, MOUSE_BUTTON_LEFT, false)
	_check("Esc lets go of the block without leaving the editor", data.blocks.size() == n
			and ed.is_inside_tree() and not ed.is_queued_for_deletion())
	_mouse(ed, MOUSE_BUTTON_WHEEL_UP, true)
	_check("without the button, the wheel moves the grid as before", ed._height == 0.5)
	ed._set_height(0.0)
	await _frames(1)


## The flying keys, and the Keys page.
func _test_keys(ed: LevelEditor) -> void:
	var y := ed._cam.position.y
	await _hold(KEY_SHIFT, 10)
	var down := ed._cam.position.y
	_check("Shift moves the camera down", down < y - 0.5, "%.2f -> %.2f" % [y, down])
	await _hold(KEY_CAPSLOCK, 10)
	_check("Caps Lock moves it up", ed._cam.position.y > down + 0.5)
	ed._open_keys()
	await _frames(2)
	var page := ed._keys_page
	var b: UIKeyButton = page._buttons.filter(func(k): return k.action == "editor_up")[0]
	b._start()
	_send(KEY_E, true)
	_send(KEY_E, false)
	await _frames(2)
	_check("the Keys page gives an action a new key", Settings.editor_key("editor_up") == KEY_E and b.text == "E", b.text)
	page.change("editor_up", KEY_SHIFT)
	_check("a key already used is swapped, not shared", Settings.editor_key("editor_up") == KEY_SHIFT
			and Settings.editor_key("editor_down") == KEY_E)
	page.change("editor_turn", KEY_1)
	_check("keys with a fixed job are refused", Settings.editor_key("editor_turn") == KEY_R)
	_check("the game's own Shift still rewinds", UIStyle.key_for("rewind", true) == UIStyle.key_name(KEY_SHIFT)
			or Settings.keys.has("rewind"))
	y = ed._cam.position.y
	await _hold(KEY_SHIFT, 5)
	_check("the editor holds still while the page is open", ed._cam.position.y == y)
	_press(KEY_ESCAPE, ed)
	await _frames(2)
	_check("Esc closes the page, not the editor", ed._keys_page == null and ed.is_inside_tree())
	await _hold(KEY_SHIFT, 10)
	_check("the new key works straight away", ed._cam.position.y > y + 0.5)
	Settings.editor_keys = {}
	Settings.load_settings()
	_check("the keys are saved", Settings.editor_key("editor_up") == KEY_SHIFT)
	Settings.reset_editor_keys()
	_check("...and can be reset", Settings.editor_key("editor_up") == KEY_CAPSLOCK)
	ed._frame_start()


func _mouse(ed: LevelEditor, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	ed._unhandled_input(e)


## A key straight to the editor.
func _press(key: Key, ed: LevelEditor) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	ed._unhandled_input(e)


## A key through the whole game, as if from the keyboard.
func _send(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _hold(key: Key, frames: int) -> void:
	_send(key, true)
	await _frames(frames)
	_send(key, false)
	await _frames(2)


func _named(parent: Node, prefix: String) -> Array:
	var out := []
	for c in parent.get_children():
		if String(c.name).begins_with(prefix):
			out.append(c)
	return out


func _editor_button(title: Node) -> Button:
	for b in title.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("LEVEL EDITOR"):
			return b
	return null


func _swap(scene: Node) -> void:
	var tree := get_tree()
	var old := tree.current_scene
	tree.root.add_child(scene)
	tree.current_scene = scene
	if old and old != self:
		old.queue_free()


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
