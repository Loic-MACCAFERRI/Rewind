class_name LevelEditor
extends Node3D
## The level editor (scenes/menus/level_editor.tscn): build a level in 3D,
## then test it. It edits GameState.editor_level (a CustomLevels Dictionary)
## and saves it after every change, so nothing is ever lost.
##
## How you build:
##   - You work on a flat, see-through grid: the WORK PLANE. Everything you
##     place stands on it (blocks have their top on it). The mouse wheel moves
##     it up and down by half a metre; G puts it on top of the block under the
##     mouse, so you can build on what's there.
##   - Pick something in the palette (or 1 to 0). Blocks are drawn: press the
##     left button on one corner, drag to the other and let go. Turn the wheel
##     before letting go and the block grows up (or down) a metre a notch: a
##     whole wall in one go, as one block. Everything else is placed with a click. R turns what you place
##     (movers and patrols travel the way it faces, conveyors run that way).
##   - Right-click erases what's under the mouse (or X). Hold the right button
##     and drag to look around; WASD moves, Shift goes down and Caps Lock up,
##     Space is faster. F flies back to the start.
##   - Ctrl+Z undoes. T (or Test) plays the level; quitting it comes back here.
##   - These keys are the ones you start with: the Keys button changes them
##     (EditorKeysPage). They're input actions named "editor_..." (Settings).
##
## Two tabs (Tab switches): PLACE, above, and EDIT. In Edit, click something
## to select it (it gets a gold box), then:
##   - drag it to move it, or nudge it with the arrow keys (and PgUp / PgDn
##     for up and down)
##   - R turns it, Ctrl+D copies it, X (or Delete) removes it, Esc lets go
##   - press on empty space and drag a box to select everything inside it (a
##     GROUP; Ctrl adds to what's selected, Ctrl+click adds or takes out one
##     piece). Drag any piece of the group to move them all; the keys above
##     work on the whole group (R turns it around its middle)
##   - the panel on the left shows its settings: size for blocks; distance,
##     speed, timings and size for the things that have them (see
##     CustomLevels.SETTINGS)
##
## A third tab, CUSTOM OBJECTS: groups of pieces you saved (select them in
## Edit, then "Save as custom object") to place again, in any level. Pick one,
## then click to place it; R turns it, the wheel and G set the height as for
## everything else. They're kept in user://custom_objects.json (CustomObjects).
##
## Building together (BuildRoom, in Online.room): when you're in a room, the
## level is the room's. Every change still goes through _changed(), which also
## tells the room (room.local_changed() works out what's different and sends
## it). Others' changes arrive through the room's `changed` signal: the view
## is rebuilt, and what they touched flashes in their colour, with their name.
## Undo then only takes back your own changes.
##
## What you see are the game's real objects (CustomLevels.make_item), with
## their processing switched off so they hold still. The whole view is rebuilt
## after each change: simple, and fast enough for levels of a few hundred pieces.

const LOOK_SPEED := 0.004        ## radians per pixel of mouse movement
const FLY_SPEED := 14.0          ## metres per second (x3 with Space)
const STRETCH := 1.0             ## a wheel notch while drawing a block: this much taller
const MAX_TALL := 40.0           ## and no taller than the Edit tab allows
const CLICK_SLOP := 6.0          ## a right "click" moves the mouse less than this (pixels)
const HEIGHTS := [1.0, 2.0, 4.0, 8.0]   ## block heights H cycles through

var _data: Dictionary
var _tool := "block"
var _dir := 0                     ## which way new things face (CustomLevels.facing)
var _height := 0.0                ## the work plane's height
var _block_h := 0                 ## index into HEIGHTS
var _history: Array[Dictionary] = []

var _cam: Camera3D
var _yaw := 0.0
var _pitch := -0.7
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _content: Node3D              ## the level as it is now (rebuilt on every change)
var _plane: MeshInstance3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D

var _looking := false             ## right button held: turning the camera
var _right_moved := 0.0           ## how far the mouse went while the right button was held
var _drag_from := Vector3.INF     ## a block being drawn: the corner it started at
var _stretch := 0.0               ## ...and how far the wheel has stretched it up (+) or down (-)
var _cursor := Vector3.INF        ## where the mouse meets the work plane (INF = it doesn't)

# The Edit tab
var _mode := "place"              ## "place" or "edit"
var _sel := {}                    ## what's selected: {"list": "blocks" or "items", "index": i}, or {}
var _sel_box: MeshInstance3D      ## the gold box around it
var _moving := false              ## the left button is held on the selected thing
var _moved := false               ## ...and it has actually moved (so there's something to undo)
var _move_y := 0.0                ## the height of the flat plane it slides on
var _move_grab := Vector3.ZERO    ## where the mouse first met that plane
var _move_from := Vector3.ZERO    ## where the thing was when the drag began

# Selecting several (the Edit tab): a group. Kept as the pieces' entries
# themselves (Dictionaries in _data.blocks / items), not their numbers, since
# the numbers change when something is deleted. Only ever 2 or more: one
# piece is a normal selection (_sel), with its settings in the panel.
var _group: Array = []
var _group_from: Array = []       ## where each was when the drag began
var _group_boxes: Node3D          ## a gold box around each
var _band_from := Vector2.INF     ## the left button went down on empty space here (INF = no)
var _band_add := false            ## ...with Ctrl: add to what's selected
var _band: Panel                  ## the box being drawn on the screen

# Custom objects (the third tab; see CustomObjects).
var _objects: Array[Dictionary] = []   ## the saved objects
var _obj_thumbs: Array = []       ## a picture of each (same order), drawn when first shown
var _obj := -1                    ## the one picked to place (-1: none)
var _obj_turns := 0               ## quarter turns R gave it
var _obj_ghost: Node3D            ## a see-through box for each of its pieces, following the mouse
var _custom_panel: VBoxContainer  ## the tab's panel: the objects, and the picked one's name
var _obj_armed := -1              ## Delete was pressed once on this object

# The interface
var _ui: Control
var _keys_page: EditorKeysPage    ## the Keys page, while it's open
var _test_button: UIMenuButton
var _palette: Array[Button] = []
var _tabs: Array[Button] = []     ## Place, Edit, Custom objects
var _palette_grid: GridContainer
var _inspector: VBoxContainer     ## the Edit tab's panel: what's selected and its settings
var _sel_info: Label
var _hints: Control
var _side: PanelContainer         ## the panel on the left (palette / settings)
var _status: Label
var _toast: Label
var _name: LineEdit
var _world: OptionButton

# Building together
var _room: BuildRoom              ## the room you're in, or null
var _sel_pid := ""                ## the selected piece's id (indexes change when others edit)
var _room_panel: PanelContainer
var _players: VBoxContainer
var _room_message: Label
var _armed := ""                  ## "leave" or "close": pressed once, press again to do it


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_data = GameState.editor_level
	if Online.room != null and Online.room.active:
		_room = Online.room
		_data = _room.level
		GameState.editor_level = _data
	var ended_while_away := Online.room != null and not Online.room.active
	if ended_while_away:
		Online.room.queue_free()         # it ended while you were testing the level
		Online.room = null
	if _data.is_empty():
		_data = CustomLevels.new_level()
		GameState.editor_level = _data
	_keep_clear()
	_objects = CustomObjects.load_all()
	_build_world()
	_build_ui()
	_rebuild()
	_frame_start()
	if _room != null:
		_build_room_panel()
		_room.changed.connect(_on_room_changed)
		_room.members_changed.connect(_fill_players)
		_room.ended.connect(_on_room_ended)
		_room.trouble.connect(_on_room_trouble)
	elif ended_while_away:
		_show_toast.call_deferred("The room ended while you were testing. Your copy is in your levels")


## Back from a test run in a room: the run played a COPY of the level (others
## may change it meanwhile), so a clear is copied over, if it was of exactly
## the level as it is now (CustomLevels.is_cleared checks that).
func _keep_clear() -> void:
	var played: Dictionary = GameState.custom_playing
	if played.is_empty() or is_same(played, _data) or played.get("id") != _data.get("id"):
		return
	var clear: Dictionary = played.get("cleared", {})
	if clear.get("hash", "") == CustomLevels.fingerprint(_data):
		_data["cleared"] = clear.duplicate()
		CustomLevels.save(_data)


# ================================================================= the 3D view

func _build_world() -> void:
	_env = WorldEnvironment.new()
	add_child(_env)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	add_child(_sun)
	_apply_world()

	_cam = Camera3D.new()
	_cam.fov = 60
	_cam.far = 800
	add_child(_cam)
	_cam.current = true

	_content = Node3D.new()
	add_child(_content)

	# The work plane: a big see-through grid, lines every metre (drawn by a
	# small shader, so it costs nothing however big it is).
	_plane = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 240)
	_plane.mesh = pm
	var grid := ShaderMaterial.new()
	grid.shader = _grid_shader()
	_plane.material_override = grid
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plane)

	# The ghost: what you're about to place, see-through.
	_ghost = MeshInstance3D.new()
	_ghost.mesh = BoxMesh.new()
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(UIStyle.ACCENT, 0.35)
	_ghost_mat.no_depth_test = true
	_ghost.material_override = _ghost_mat
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)

	# The selection: the same kind of see-through box, in gold.
	_sel_box = MeshInstance3D.new()
	_sel_box.mesh = BoxMesh.new()
	var sel_mat := _ghost_mat.duplicate() as StandardMaterial3D
	sel_mat.albedo_color = Color(UIStyle.GOLD, 0.3)
	_sel_box.material_override = sel_mat
	_sel_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sel_box.visible = false
	add_child(_sel_box)
	_group_boxes = Node3D.new()
	add_child(_group_boxes)
	_obj_ghost = Node3D.new()
	_obj_ghost.visible = false
	add_child(_obj_ghost)


## The chosen world's sky and sun (the same as its levels).
func _apply_world() -> void:
	var theme: Dictionary = MapWorld.THEMES[clampi(int(_data.get("world", 0)), 0, 5)]
	_env.environment = load(theme.env)
	_sun.light_color = theme.sun
	_sun.light_energy = theme.energy
	_sun.rotation = Vector3(deg_to_rad(theme.pitch), deg_to_rad(35.0), 0.0)


static func _grid_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 g = abs(fract(w.xz - 0.5) - 0.5) / fwidth(w.xz);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	vec2 g5 = abs(fract(w.xz / 5.0 - 0.5) - 0.5) / fwidth(w.xz / 5.0);
	float major = 1.0 - min(min(g5.x, g5.y), 1.0);
	// Fade out with distance: far away the lines crowd into a blur.
	float fade = 1.0 - smoothstep(25.0, 70.0, length(VERTEX));
	ALBEDO = vec3(0.36, 0.78, 1.0);
	ALPHA = (0.02 + 0.25 * line + 0.3 * major) * fade;
}
"""
	return s


## Show the level as it is now: blocks as boxes, the rest as the game's own
## objects held still, the start as a little Tick.
func _rebuild() -> void:
	for c in _content.get_children():
		c.queue_free()
	for b in _data.blocks:
		_content.add_child(_block_node(b))
	for it in _data.items:
		var node := _item_node(it)
		if node == null:
			continue
		_content.add_child(node)
		var travel := CustomLevels.travel_of(it)
		if travel > 0.0:
			_content.add_child(_path_line(CustomLevels.vec(it.pos), CustomLevels.facing(int(it.get("dir", 0))) * travel))
	_update_status()
	_update_sel_box()


func _block_node(b: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = CustomLevels.vec(b.size)
	mi.mesh = mesh
	mi.material_override = CustomLevels.MATERIALS.get(b.get("mat", "ground"), CustomLevels.MATERIALS.ground)
	mi.position = CustomLevels.vec(b.pos)
	return mi


## A thing as the game's own object, held still (the start: a little Tick).
func _item_node(it: Dictionary) -> Node3D:
	var node: Node3D
	if it.type == "start":
		node = MapTick.new()
		node.position = CustomLevels.vec(it.pos)
		node.rotation.y = -PI / 2.0 * int(it.get("dir", 0))
	else:
		node = CustomLevels.make_item(it)
	if node != null:
		node.process_mode = Node.PROCESS_MODE_DISABLED     # hold still: it's a picture
	return node


## A thin bright line from a mover or patrol to where it travels.
func _path_line(from: Vector3, travel: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, travel.length())
	mi.mesh = mesh
	mi.material_override = _ghost_mat
	mi.position = from + travel / 2.0 + Vector3.UP * 0.6
	mi.basis = Basis.looking_at(travel.normalized(), Vector3.UP if absf(travel.normalized().y) < 0.99 else Vector3.BACK)
	return mi


# ================================================================= every frame

func _process(delta: float) -> void:
	_fly(delta)
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)
	_cursor = _plane_point(get_viewport().get_mouse_position())
	_plane.position = Vector3(snappedf(_cam.position.x, 1.0), _height + 0.005, snappedf(_cam.position.z, 1.0))
	if _moving:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_drag_selected(get_viewport().get_mouse_position())
		else:
			_end_move()                  # let go somewhere we didn't hear about (over the panel)
	if _band_from != Vector2.INF:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_draw_band(get_viewport().get_mouse_position())
		else:
			_end_band(get_viewport().get_mouse_position())
	_update_ghost()
	if _drag_from != Vector3.INF and _cursor != Vector3.INF:
		var s := _block_box(_drag_from, _cursor, _stretch).size
		_status.text = tr("%d × %d m, %d m tall") % [int(s.x), int(s.z), int(s.y)]


## The flying keys: along the ground, the way you look, and straight up and down.
func _fly(delta: float) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return                            # typing a name: those are letters
	if _keys_page != null:
		return                            # choosing keys, not using them
	var move := Vector3.ZERO
	move.x = Input.get_axis("editor_left", "editor_right")
	move.y = Input.get_axis("editor_down", "editor_up")
	move.z = Input.get_axis("editor_forward", "editor_back")
	if move == Vector3.ZERO or Input.is_key_pressed(KEY_CTRL):
		return
	var speed := FLY_SPEED * (3.0 if Input.is_action_pressed("editor_fast") else 1.0)
	var flat := Basis(Vector3.UP, _yaw) * Vector3(move.x, 0.0, move.z)
	_cam.position += (flat.normalized() * Vector2(move.x, move.z).length() + Vector3.UP * move.y) * speed * delta


## Where the mouse ray meets the work plane, or INF.
func _plane_point(mouse: Vector2) -> Vector3:
	var from := _cam.project_ray_origin(mouse)
	var dir := _cam.project_ray_normal(mouse)
	var hit = Plane(Vector3.UP, _height).intersects_ray(from, dir)
	return hit if hit != null and from.distance_to(hit) < 400.0 else Vector3.INF


func _update_ghost() -> void:
	_obj_ghost.visible = _mode == "custom" and _obj >= 0 and _cursor != Vector3.INF and not _looking and not _mouse_on_ui()
	if _obj_ghost.visible:
		_obj_ghost.position = _object_spot(_cursor)
	_ghost.visible = _mode == "place" and _cursor != Vector3.INF and not _looking and not _mouse_on_ui()
	if not _ghost.visible:
		return
	var box: AABB
	if _is_block(_tool):
		var drawing := _drag_from != Vector3.INF
		box = _block_box(_drag_from if drawing else _cursor, _cursor, _stretch if drawing else 0.0)
	else:
		var it := {"type": _tool, "pos": CustomLevels.arr(_snap_item(_cursor)), "dir": _dir}
		box = _item_box(it)
	(_ghost.mesh as BoxMesh).size = box.size + Vector3.ONE * 0.04
	_ghost.position = box.get_center()


# ================================================================= input

func _unhandled_input(event: InputEvent) -> void:
	if _keys_page != null:
		if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			_keys_page.close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion and _looking:
		_yaw -= event.relative.x * LOOK_SPEED
		_pitch = clampf(_pitch - event.relative.y * LOOK_SPEED, -1.5, 1.2)
		_right_moved += event.relative.length()
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event)


func _mouse_button(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_LEFT:
			if _mode == "edit":
				if e.pressed:
					get_viewport().gui_release_focus()
					_click_select(e.position, e.ctrl_pressed)
				else:
					_end_move()
					_end_band(e.position)
				return
			if e.pressed:
				get_viewport().gui_release_focus()   # clicking the level stops typing the name
				if _cursor == Vector3.INF:
					return
				if _mode == "custom":
					_place_object()
				elif _is_block(_tool):
					_drag_from = _cursor           # drawn: placed when the button is let go
					_stretch = 0.0
				else:
					_place_item(_cursor)
			elif _drag_from != Vector3.INF:
				if _cursor != Vector3.INF:
					_place_block(_drag_from, _cursor, _stretch)
				_drag_from = Vector3.INF
				_update_status()
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				_looking = true
				_right_moved = 0.0
			else:
				_looking = false
				if _right_moved < CLICK_SLOP and _mode != "edit":
					_erase(e.position)             # a click, not a look: erase
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var up := e.button_index == MOUSE_BUTTON_WHEEL_UP
			if e.pressed and _moving:
				# Holding something in the Edit tab: the wheel lifts IT (not the work plane).
				_lift_selected(CustomLevels.STEP if up else -CustomLevels.STEP)
			elif e.pressed and _drag_from != Vector3.INF:
				_stretch_block(STRETCH if up else -STRETCH)
			elif e.pressed:
				_set_height(_height + (CustomLevels.STEP if e.button_index == MOUSE_BUTTON_WHEEL_UP else -CustomLevels.STEP))


func _key(e: InputEventKey) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	# Ctrl+Z goes by the LETTER on the key (keycode), not its place on the
	# keyboard (physical_keycode, which the rest of the keys use so WASD stays
	# under your hand on any layout). On a French AZERTY keyboard the Z key sits
	# where a US keyboard has W: by place, Ctrl+Z would never be heard.
	if e.ctrl_pressed and (e.keycode == KEY_Z or e.key_label == KEY_Z):
		_undo()
		get_viewport().set_input_as_handled()
		return
	if e.is_action("editor_tab"):
		_set_mode({"place": "edit", "edit": "custom", "custom": "place"}[_mode])
		get_viewport().set_input_as_handled()
		return
	if _mode == "edit" and _edit_key(e):
		get_viewport().set_input_as_handled()
		return
	var tools := CustomLevels.ITEMS.keys()
	match e.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			_set_mode("place")
			_select(tools[e.physical_keycode - KEY_1])
		KEY_0:
			_set_mode("place")
			_select(tools[9])
		KEY_ESCAPE:
			if _drag_from != Vector3.INF:
				_drag_from = Vector3.INF       # let go of the block being drawn, don't leave
				_update_status()
			else:
				_leave()
		_:
			if not _action_key(e):
				return
	get_viewport().set_input_as_handled()


## The keys that can be changed (Settings.EDITOR_KEYS). False if it's none of them.
func _action_key(e: InputEventKey) -> bool:
	if e.is_action("editor_turn"):
		if _mode == "custom":
			_obj_turns = (_obj_turns + 1) % 4
			_build_obj_ghost()
		else:
			# Movers also go up and down (a lift): six ways for them, four for the rest.
			_dir = (_dir + 1) % (6 if _can_rise(_tool) else 4)
		_update_status()
	elif e.is_action("editor_block_height"):
		_block_h = (_block_h + 1) % HEIGHTS.size()
		_update_status()
	elif e.is_action("editor_pick_height"):
		_pick_height(get_viewport().get_mouse_position())
	elif e.is_action("editor_erase"):
		if _mode != "edit":
			_erase(get_viewport().get_mouse_position())
	elif e.is_action("editor_home"):
		_frame_start()
	elif e.is_action("editor_test"):
		_test()
	else:
		return false
	return true


## Open the page where the editor's keys are changed.
func _open_keys() -> void:
	if _keys_page != null:
		return
	get_viewport().gui_release_focus()
	_keys_page = EditorKeysPage.new()
	_keys_page.closed.connect(func():
		_keys_page = null
		_test_button.set_key(UIStyle.key_for("editor_test", true))
		_set_hints())                     # they show the new keys
	_ui.add_child(_keys_page)


func _mouse_on_ui() -> bool:
	var c := get_viewport().gui_get_hovered_control()
	return c != null and c != _ui


# ================================================================= editing

func _is_block(tool: String) -> bool:
	return not CustomLevels.ITEMS[tool].has("scene") and tool != "start"


## The block between two corner points on the work plane: whole metres, its
## top on the plane, HEIGHTS[_block_h] tall. `stretch` (the wheel, while it's
## being drawn) pulls its top up, or its bottom down if it's negative: the
## other end stays where it is.
func _block_box(a: Vector3, b: Vector3, stretch := 0.0) -> AABB:
	var x0 := floorf(minf(a.x, b.x))
	var z0 := floorf(minf(a.z, b.z))
	var x1 := floorf(maxf(a.x, b.x)) + 1.0
	var z1 := floorf(maxf(a.z, b.z)) + 1.0
	var h: float = HEIGHTS[_block_h]
	return AABB(Vector3(x0, _height - h + minf(stretch, 0.0), z0), Vector3(x1 - x0, h + absf(stretch), z1 - z0))


## The wheel turned while a block is being drawn.
func _stretch_block(by: float) -> void:
	var most: float = MAX_TALL - HEIGHTS[_block_h]
	_stretch = clampf(_stretch + by, -most, most)


## Things snap to half metres.
func _snap_item(p: Vector3) -> Vector3:
	return Vector3(snappedf(p.x, 0.5), _height, snappedf(p.z, 0.5))


## The space an item takes up (for the ghost and for erasing).
func _item_box(it: Dictionary) -> AABB:
	var def: Dictionary = CustomLevels.ITEMS[it.type]
	var foot := CustomLevels.footprint(it)
	if int(it.get("dir", 0)) % 2 == 1 and CustomLevels.turns(it.type):
		foot = Vector3(foot.z, foot.y, foot.x)        # turned a quarter: swap its width and depth
	var base := CustomLevels.vec(it.pos) + Vector3.UP * minf(float(def.get("rise", 0.0)), 0.0)
	return AABB(base - Vector3(foot.x / 2.0, 0.0, foot.z / 2.0), foot)


func _place_block(a: Vector3, b: Vector3, stretch := 0.0) -> void:
	var box := _block_box(a, b, stretch)
	_remember()
	_data.blocks.append({"pos": CustomLevels.arr(box.get_center()), "size": CustomLevels.arr(box.size),
		"mat": CustomLevels.ITEMS[_tool].mat})
	_changed()


func _place_item(at: Vector3) -> void:
	_remember()
	if CustomLevels.ITEMS[_tool].get("unique", false):
		for it in _data.items.duplicate():
			if it.type == _tool:
				_data.items.erase(it)                 # one start, one exit: this one moves it
	_data.items.append({"type": _tool, "pos": CustomLevels.arr(_snap_item(at)), "dir": _dir})
	_changed()


## Erase the nearest thing under the mouse.
func _erase(mouse: Vector2) -> void:
	var hit := _pick(mouse)
	if hit.is_empty():
		return
	_remember()
	(_data[hit.list] as Array).remove_at(hit.index)
	_set_sel({})                         # the numbers of what's after it have changed
	_changed()


## Put the work plane on top of the block under the mouse.
func _pick_height(mouse: Vector2) -> void:
	var hit := _pick(mouse, true)
	if not hit.is_empty():
		_set_height(hit.box.end.y)


## The nearest block or item along the mouse ray: {list, index, box}, or {}.
func _pick(mouse: Vector2, blocks_only := false) -> Dictionary:
	var from := _cam.project_ray_origin(mouse)
	var dir := _cam.project_ray_normal(mouse)
	var best := {}
	var best_d := INF
	var lists := ["blocks"] if blocks_only else ["items", "blocks"]
	for list in lists:
		for i in (_data[list] as Array).size():
			var e: Dictionary = _data[list][i]
			var box := AABB(CustomLevels.vec(e.pos) - CustomLevels.vec(e.size) / 2.0, CustomLevels.vec(e.size)) \
					if list == "blocks" else _item_box(e)
			var p = box.intersects_ray(from, dir)
			if p != null and from.distance_to(p) < best_d:
				best_d = from.distance_to(p)
				best = {"list": list, "index": i, "box": box}
	return best


func _can_rise(tool: String) -> bool:
	return CustomLevels.ITEMS[tool].get("vertical", false)


func _set_height(h: float) -> void:
	_height = clampf(snappedf(h, CustomLevels.STEP), -40.0, 80.0)
	_update_status()


func _select(tool: String) -> void:
	_tool = tool
	if _dir > 3 and not _can_rise(tool):
		_dir = 0                     # up and down are only for movers
	_drag_from = Vector3.INF
	var keys := CustomLevels.ITEMS.keys()
	for i in _palette.size():
		_palette[i].button_pressed = keys[i] == tool
	_update_status()


## Keep a copy for Ctrl+Z (the last 100 changes).
func _remember() -> void:
	if _room != null:
		return                           # in a room, the room keeps your undo (only your changes)
	_history.append(_data.duplicate(true))
	if _history.size() > 100:
		_history.pop_front()


func _undo() -> void:
	if _room != null:
		if not _room.undo():
			_show_toast("Nothing of yours to undo")
			return
		CustomLevels.save(_data)
		_on_room_changed({})
		return
	if _history.is_empty():
		_show_toast("Nothing to undo")
		return
	var old: Dictionary = _history.pop_back()
	_group.clear()                       # the level is a copy now: the group's entries are gone
	_data.clear()
	_data.merge(old)                     # same Dictionary: GameState.editor_level stays this one
	_name.text = String(_data.name)
	_world.select(int(_data.world))
	_apply_world()
	if not _sel.is_empty() and _sel.index >= (_data[_sel.list] as Array).size():
		_sel = {}
	_changed()
	_set_sel(_sel)                       # show its settings as they were


## After every change: save, and show it.
func _changed() -> void:
	CustomLevels.save(_data)
	if _room != null:
		_room.local_changed()
	_rebuild()


# ================================================================= the Edit tab

func _set_mode(mode: String) -> void:
	_mode = mode
	_drag_from = Vector3.INF
	_end_move()
	_tabs[0].button_pressed = mode == "place"
	_tabs[1].button_pressed = mode == "edit"
	_tabs[2].button_pressed = mode == "custom"
	_palette_grid.visible = mode == "place"
	_inspector.visible = mode == "edit"
	_custom_panel.visible = mode == "custom"
	if mode != "edit":
		_set_sel({})
		_cancel_band()
	if mode == "custom":
		_build_custom_panel()
	_set_hints()
	_update_status()


## The selected thing's entry in the level data, or {}.
func _sel_entry() -> Dictionary:
	return _data[_sel.list][_sel.index] if not _sel.is_empty() else {}


func _sel_aabb() -> AABB:
	var e := _sel_entry()
	if _sel.list == "blocks":
		return AABB(CustomLevels.vec(e.pos) - CustomLevels.vec(e.size) / 2.0, CustomLevels.vec(e.size))
	return _item_box(e)


func _set_sel(sel: Dictionary) -> void:
	_sel = sel
	_group.clear()                       # one thing (or nothing): not a group any more
	_sel_pid = str(_sel_entry().get("pid", "")) if not sel.is_empty() else ""
	_update_sel_box()
	if _inspector:
		_build_inspector()


func _update_sel_box() -> void:
	if _sel_box == null:
		return
	_sel_box.visible = _mode == "edit" and not _sel.is_empty()
	if _sel_box.visible:
		var box := _sel_aabb()
		(_sel_box.mesh as BoxMesh).size = box.size + Vector3.ONE * 0.12
		_sel_box.position = box.get_center()
	# The group: one gold box each (made again each time: groups are small).
	for c in _group_boxes.get_children():
		c.queue_free()
	if _mode != "edit":
		return
	for e in _group:
		var box := _box_of(e)
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size + Vector3.ONE * 0.12
		mi.mesh = mesh
		mi.material_override = _sel_box.material_override
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = box.get_center()
		_group_boxes.add_child(mi)


## A click in the Edit tab: select what's under the mouse (or nothing), and get
## ready to drag it. It slides on a flat plane at its own floor height, so it
## stays at its height however the camera looks at it.
func _click_select(mouse: Vector2, add := false) -> void:
	var hit := _pick(mouse)
	if hit.is_empty():
		# Empty space: start drawing a box (a plain click, without dragging,
		# still lets go of everything: see _end_band).
		_band_from = mouse
		_band_add = add
		return
	var entry: Dictionary = _data[hit.list][hit.index]
	if add:
		# Ctrl+click: add it to what's selected, or take it out.
		var now := _selected()
		var i := _index_in(now, entry)
		if i >= 0:
			now.remove_at(i)
		else:
			now.append(entry)
		_select_entries(now)
		return
	if _index_in(_group, entry) >= 0:
		_grab_group(mouse, entry)          # a piece of the group: drag them all
		return
	_set_sel({"list": hit.list, "index": hit.index})
	var e := _sel_entry()
	_move_from = CustomLevels.vec(e.pos)
	_move_y = _sel_aabb().end.y if _sel.list == "blocks" else _move_from.y
	var grab = _ray_at_height(mouse, _move_y)
	if grab != null:
		_move_grab = grab
		_moving = true
		_moved = false


## Where the mouse ray meets the flat plane at height y (or null).
func _ray_at_height(mouse: Vector2, y: float):
	return Plane(Vector3.UP, y).intersects_ray(_cam.project_ray_origin(mouse), _cam.project_ray_normal(mouse))


## While dragging: follow the mouse, in whole steps (blocks by a metre,
## things by half a metre, the same as when they were placed).
func _drag_selected(mouse: Vector2) -> void:
	if not _group.is_empty():
		_drag_group(mouse)
		return
	if _sel.is_empty():
		return
	var p = _ray_at_height(mouse, _move_y)
	if p == null:
		return
	var step := 1.0 if _sel.list == "blocks" else 0.5
	var shift: Vector3 = p - _move_grab
	var to := _move_from + Vector3(snappedf(shift.x, step), 0.0, snappedf(shift.z, step))
	var e := _sel_entry()
	if to.is_equal_approx(CustomLevels.vec(e.pos)):
		return
	if not _moved:
		_remember()                      # one undo step for the whole drag
		_moved = true
	e.pos = CustomLevels.arr(to)
	_rebuild()
	_update_sel_info()


## While it's held: scrolling raises or lowers it half a metre per notch. It
## stays at that height when you let go, and keeps sliding at its new height
## if you go on dragging. The whole hold (slide and lift) is still one undo.
func _lift_selected(by: float) -> void:
	if not _group.is_empty():
		_lift_group(by)
		return
	var e := _sel_entry()
	var pos := CustomLevels.vec(e.pos)
	var y := clampf(pos.y + by, -40.0, 80.0)
	if is_equal_approx(y, pos.y):
		return
	if not _moved:
		_remember()
		_moved = true
	by = y - pos.y
	pos.y = y
	e.pos = CustomLevels.arr(pos)
	_move_from.y += by                   # the drag goes on from the new height...
	_move_y += by                        # ...on a plane lifted with it
	_rebuild()
	_update_sel_info()


func _end_move() -> void:
	if _moving and _moved:
		CustomLevels.save(_data)
		if _room != null:
			_room.local_changed()         # others see it once you let go
	_moving = false
	_moved = false


# ================================================================= selecting several

## Everything selected: the group, the one selected thing, or nothing.
func _selected() -> Array:
	if not _group.is_empty():
		return _group.duplicate()
	return [] if _sel.is_empty() else [_sel_entry()]


## Select these entries: none, one (a normal selection, with its settings),
## or several (a group).
func _select_entries(entries: Array) -> void:
	if entries.size() <= 1:
		var ref := {}
		if entries.size() == 1:
			for list in ["blocks", "items"]:
				var i := _index_in(_data[list], entries[0])
				if i >= 0:
					ref = {"list": list, "index": i}
		_set_sel(ref)
		return
	_sel = {}
	_sel_pid = ""
	_group = entries
	_update_sel_box()
	_build_inspector()


## Where this very entry (the same Dictionary, not one equal to it) is in a list, or -1.
static func _index_in(list: Array, entry: Dictionary) -> int:
	for i in list.size():
		if is_same(list[i], entry):
			return i
	return -1


## The space a block or a thing takes up.
func _box_of(e: Dictionary) -> AABB:
	if e.has("size"):
		return AABB(CustomLevels.vec(e.pos) - CustomLevels.vec(e.size) / 2.0, CustomLevels.vec(e.size))
	return _item_box(e)


func _group_has_block() -> bool:
	for e in _group:
		if e.has("size"):
			return true
	return false


## The box being drawn: from where the button went down to the mouse. It only
## shows once the mouse has really moved (a click isn't a box).
func _draw_band(mouse: Vector2) -> void:
	if _band == null:
		_band = Panel.new()
		var look := StyleBoxFlat.new()
		look.bg_color = Color(UIStyle.GOLD, 0.08)
		look.border_color = Color(UIStyle.GOLD, 0.8)
		look.set_border_width_all(1)
		_band.add_theme_stylebox_override("panel", look)
		_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(_band)
	var rect := Rect2(_band_from, Vector2.ZERO).expand(mouse)
	_band.visible = rect.size.length() >= CLICK_SLOP
	_band.position = rect.position
	_band.size = rect.size


## The button was let go: select what's inside the box. Something is inside
## when the middle of it is (seen from the camera, in front of it).
func _end_band(mouse: Vector2) -> void:
	if _band_from == Vector2.INF:
		return
	var rect := Rect2(_band_from, Vector2.ZERO).expand(mouse)
	var add := _band_add
	_cancel_band()
	if rect.size.length() < CLICK_SLOP:
		if not add:
			_set_sel({})                     # a click on empty space: let go of everything
		return
	var found := _selected() if add else []
	for list in ["blocks", "items"]:
		for e in _data[list]:
			var middle := _box_of(e).get_center()
			if _cam.is_position_behind(middle):
				continue
			if rect.has_point(_cam.unproject_position(middle)) and _index_in(found, e) < 0:
				found.append(e)
	_select_entries(found)


func _cancel_band() -> void:
	_band_from = Vector2.INF
	if _band:
		_band.visible = false


## Ready to drag the group: it slides on a flat plane at the height of the
## piece you grabbed, like one piece does.
func _grab_group(mouse: Vector2, grabbed: Dictionary) -> void:
	var box := _box_of(grabbed)
	_move_y = box.end.y if grabbed.has("size") else CustomLevels.vec(grabbed.pos).y
	var grab = _ray_at_height(mouse, _move_y)
	if grab == null:
		return
	_move_grab = grab
	_group_from = []
	for e in _group:
		_group_from.append(CustomLevels.vec(e.pos))
	_moving = true
	_moved = false


## While dragging the group: all of it follows, by the same amount, in whole
## metres if there's a block in it (so blocks stay on the grid), else half metres.
func _drag_group(mouse: Vector2) -> void:
	var p = _ray_at_height(mouse, _move_y)
	if p == null:
		return
	var step := 1.0 if _group_has_block() else 0.5
	var shift: Vector3 = p - _move_grab
	var by := Vector3(snappedf(shift.x, step), 0.0, snappedf(shift.z, step))
	var to: Vector3 = _group_from[0] + by
	if to.is_equal_approx(CustomLevels.vec(_group[0].pos)):
		return
	if not _moved:
		_remember()
		_moved = true
	for i in _group.size():
		_group[i].pos = CustomLevels.arr(_group_from[i] + by)
	_rebuild()


func _lift_group(by: float) -> void:
	if not _moved:
		_remember()
		_moved = true
	for i in _group.size():
		var pos := CustomLevels.vec(_group[i].pos)
		pos.y = clampf(pos.y + by, -40.0, 80.0)
		_group[i].pos = CustomLevels.arr(pos)
		_group_from[i].y += by
	_move_y += by
	_rebuild()


## Turn the whole group a quarter, around its middle, the way R turns one
## thing (each thing's facing turns with it). The middle is put on the half-
## metre grid, the same in x and z, so turned blocks still sit on whole metres.
func _turn_group() -> void:
	var all := AABB()
	for i in _group.size():
		all = _box_of(_group[i]) if i == 0 else all.merge(_box_of(_group[i]))
	var c := all.get_center()
	var cx := snappedf(c.x, 0.5)
	var cz := floorf(c.z) + fposmod(cx, 1.0)          # same fraction as cx: both whole, or both halves
	var pivot := Vector3(cx, 0.0, cz)
	_remember()
	for e in _group:
		var off := CustomLevels.vec(e.pos) - pivot
		var turned := Vector3(-off.z, off.y, off.x)    # a quarter turn, like dir + 1 (CustomLevels.facing)
		e.pos = CustomLevels.arr(pivot + turned)
		if e.has("size"):
			var size := CustomLevels.vec(e.size)
			e.size = CustomLevels.arr(Vector3(size.z, size.y, size.x))
		elif int(e.get("dir", 0)) < 4:
			e.dir = (int(e.get("dir", 0)) + 1) % 4     # up and down (lifts) stay up and down
	_changed()


## Copy the group, just to its right; the copies become the group. (The start
## and the exit, of which there's only one, aren't copied.)
func _copy_group() -> void:
	var all := AABB()
	for i in _group.size():
		all = _box_of(_group[i]) if i == 0 else all.merge(_box_of(_group[i]))
	var shift := Vector3.RIGHT * ceilf(all.size.x + 1.0)
	_remember()
	var copies := []
	for e in _group:
		if CustomLevels.ITEMS.get(e.get("type", ""), {}).get("unique", false):
			continue
		var copy: Dictionary = e.duplicate(true)
		copy.erase("pid")                              # a new piece (a room gives it its own id)
		copy.pos = CustomLevels.arr(CustomLevels.vec(e.pos) + shift)
		(_data["blocks" if e.has("size") else "items"] as Array).append(copy)
		copies.append(copy)
	if copies.size() < _group.size():
		_show_toast("The start and the exit aren't copied: there's only one of each")
	_changed()
	_select_entries(copies)


## The panel for a group: how many, and Turn / Copy / Delete for all of them.
func _group_inspector() -> void:
	var blocks := 0
	for e in _group:
		blocks += 1 if e.has("size") else 0
	_inspector.add_child(UIStyle.label(UIStyle.count(_group.size(), "%d selected", "%d selected"), "heading", 22))
	var parts := []
	if blocks > 0:
		parts.append(UIStyle.count(blocks, "%d block", "%d blocks"))
	var things := _group.size() - blocks
	if things > 0:
		parts.append(UIStyle.count(things, "%d thing", "%d things"))
	_inspector.add_child(UIStyle.label(" · ".join(parts), "body", 14, UIStyle.DIM))
	var hint := UIStyle.label("Drag any of them to move them all. Ctrl+click adds or takes out one.", "body", 14, UIStyle.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 320
	_inspector.add_child(hint)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	buttons.add_child(_small_button("Turn", _turn_selected))
	buttons.add_child(_small_button("Copy", _copy_selected))
	buttons.add_child(_small_button("Delete", _delete_selected))
	_inspector.add_child(buttons)
	_inspector.add_child(_save_object_button())


## The Edit tab's keys. Returns false for keys it doesn't use (so the
## Place tab's keys, like flying with WASD and testing with T, still work).
func _edit_key(e: InputEventKey) -> bool:
	if e.physical_keycode == KEY_ESCAPE and (not _sel.is_empty() or not _group.is_empty()):
		_set_sel({})
		return true
	if _sel.is_empty() and _group.is_empty():
		return false
	var step := 1.0 if _sel.get("list", "") == "blocks" or _group_has_block() else 0.5
	# The arrow keys go along the grid, in the direction closest to where the
	# camera looks (so "up" always moves it away from you).
	var look := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	var ahead := Vector3(signf(look.x), 0, 0) if absf(look.x) > absf(look.z) else Vector3(0, 0, signf(look.z))
	var right := ahead.cross(Vector3.UP)
	match e.physical_keycode:
		KEY_UP: _nudge(ahead * step)
		KEY_DOWN: _nudge(-ahead * step)
		KEY_RIGHT: _nudge(right * step)
		KEY_LEFT: _nudge(-right * step)
		KEY_PAGEUP: _nudge(Vector3.UP * CustomLevels.STEP)
		KEY_PAGEDOWN: _nudge(Vector3.DOWN * CustomLevels.STEP)
		KEY_DELETE: _delete_selected()
		KEY_D:
			if not e.ctrl_pressed:
				return _edit_action(e)
			_copy_selected()
		_:
			return _edit_action(e)
	return true


## The Edit tab's keys that can be changed.
func _edit_action(e: InputEventKey) -> bool:
	if e.is_action("editor_turn"):
		_turn_selected()
	elif e.is_action("editor_erase"):
		_delete_selected()
	else:
		return false
	return true


func _nudge(by: Vector3) -> void:
	_remember()
	for e in (_group if not _group.is_empty() else [_sel_entry()]):
		e.pos = CustomLevels.arr(CustomLevels.vec(e.pos) + by)
	_changed()
	_update_sel_info()


## Turn it a quarter (movers: the six ways, up and down too). A block swaps its
## width and depth, keeping its corner where it was so it stays on the grid.
func _turn_selected() -> void:
	if not _group.is_empty():
		_turn_group()
		return
	var e := _sel_entry()
	_remember()
	if _sel.list == "blocks":
		var size := CustomLevels.vec(e.size)
		var corner := CustomLevels.vec(e.pos) - size / 2.0
		size = Vector3(size.z, size.y, size.x)
		e.pos = CustomLevels.arr(corner + size / 2.0)
		e.size = CustomLevels.arr(size)
	else:
		e.dir = (int(e.get("dir", 0)) + 1) % (6 if _can_rise(e.type) else 4)
	_changed()
	_build_inspector()


func _delete_selected() -> void:
	if not _group.is_empty():
		_remember()
		for e in _group:
			for list in ["blocks", "items"]:
				var i := _index_in(_data[list], e)
				if i >= 0:
					(_data[list] as Array).remove_at(i)
		_set_sel({})
		_changed()
		return
	_remember()
	(_data[_sel.list] as Array).remove_at(_sel.index)
	_set_sel({})
	_changed()


## A copy, just beside it (to its right), which becomes the selection.
func _copy_selected() -> void:
	if not _group.is_empty():
		_copy_group()
		return
	var e := _sel_entry()
	if CustomLevels.ITEMS.get(e.get("type", ""), {}).get("unique", false):
		_show_toast(tr("There's only one %s") % tr(CustomLevels.ITEMS[e.type].name))
		return
	_remember()
	var copy: Dictionary = e.duplicate(true)
	var width := _sel_aabb().size.x
	copy.pos = CustomLevels.arr(CustomLevels.vec(e.pos) + Vector3.RIGHT * ceilf(width + 1.0))
	(_data[_sel.list] as Array).append(copy)
	_changed()
	_set_sel({"list": _sel.list, "index": (_data[_sel.list] as Array).size() - 1})


## Change a block's size, keeping its corner and its top where they are.
func _resize_block(axis: int, value: float) -> void:
	var e := _sel_entry()
	_remember()
	var size := CustomLevels.vec(e.size)
	var low := CustomLevels.vec(e.pos) - size / 2.0
	var top := low.y + size.y
	size[axis] = value
	var pos := low + size / 2.0
	pos.y = top - size.y / 2.0
	e.pos = CustomLevels.arr(pos)
	e.size = CustomLevels.arr(size)
	_changed()


## Change one of a thing's settings (CustomLevels.SETTINGS).
func _set_setting(key: String, value: Variant) -> void:
	var e := _sel_entry()
	_remember()
	if not e.has("set"):
		e["set"] = {}
	e.set[key] = value
	_changed()


func _frame_start() -> void:
	var start := CustomLevels.find_item(_data, "start")
	var at := CustomLevels.vec(start.pos) if not start.is_empty() else Vector3.ZERO
	_yaw = 0.0
	_pitch = -0.65
	_cam.position = at + Vector3(0, 9, 12)
	_set_height(at.y)


func _test() -> void:
	var why := CustomLevels.problem(_data)
	if why != "":
		_show_toast(why)
		return
	CustomLevels.save(_data)
	# In a room, a copy: others' changes go on arriving while you play.
	CustomLevels.play(_data.duplicate(true) if _room != null else _data, "editor")


## Back to the list of your levels (on the title screen).
func _leave() -> void:
	if _room != null:
		_leave_room()                    # asks first; leaves the room, then goes
		return
	CustomLevels.save(_data)
	GameState.custom_return = "levels"
	get_tree().change_scene_to_file(GameState.TITLE_SCENE)


# ================================================================= the interface

const THUMB := 128               ## palette pictures are drawn this many pixels wide


## A picture of a palette entry: the real object, lit and seen from above at
## an angle, drawn into its own little viewport. A SubViewport is a separate
## screen Godot renders into a texture; `own_world_3d` gives it an empty world
## of its own, so only this object (and its light and camera) is in it. It's
## drawn for a moment, then frozen: the texture keeps the last picture.
func _thumbnail(type: String) -> Texture2D:
	return _thumbnail_of(_sample(type))


## The same picture, of any node (a custom object is several pieces in one).
func _thumbnail_of(thing: Node3D) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(THUMB, THUMB)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	thing.process_mode = Node.PROCESS_MODE_DISABLED       # hold still, like in the level
	vp.add_child(thing)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	vp.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR      # see-through behind the object
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.78, 0.9)
	env.ambient_light_energy = 0.7
	var cam := Camera3D.new()
	cam.environment = env
	# Orthographic: no perspective, so the object's size decides the framing
	# simply (cam.size = how many metres fit across the picture).
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var box := _bounds_of(thing)
	var centre := box.get_center()
	cam.size = maxf(box.size.length() * 0.95, 1.0)
	cam.look_at_from_position(centre + Vector3(1.0, 0.85, 1.25).normalized() * (box.size.length() + 6.0), centre)

	_freeze_later(vp)
	return vp.get_texture()


## Let a thumbnail draw for a few frames (some objects build their look a frame
## late), then stop redrawing it. Counted in frames, not seconds: what matters
## is how many pictures were drawn, however long each one took.
func _freeze_later(vp: SubViewport) -> void:
	var tree := get_tree()      # kept: if the editor closes meanwhile, get_tree() turns null
	for i in 6:
		await tree.process_frame
	if is_instance_valid(vp):
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


## What a palette entry looks like: a 2 x 1 x 2 piece for blocks, a little Tick
## for the start, and the game's own object for the rest.
func _sample(type: String) -> Node3D:
	if type == "start":
		return MapTick.new()
	var def: Dictionary = CustomLevels.ITEMS[type]
	if def.has("mat"):
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(2, 1, 2) if type != "wall" else Vector3(1, 2, 2)
		mi.mesh = mesh
		mi.material_override = CustomLevels.MATERIALS[def.mat]
		return mi
	return CustomLevels.make_item({"type": type, "pos": [0.0, 0.0, 0.0], "dir": 0})


## The box around everything visible in a node (its meshes), to frame it.
## Lights and particles are left out: their "size" is how far they reach.
func _bounds_of(root: Node3D) -> AABB:
	var nodes: Array = root.find_children("*", "GeometryInstance3D", true, false)
	nodes.append(root)
	var box := AABB()
	var first := true
	for n in nodes:
		if not n is GeometryInstance3D or n is GPUParticles3D or n is CPUParticles3D:
			continue
		if not (n as Node3D).is_visible_in_tree():
			continue
		var b: AABB = (n as GeometryInstance3D).global_transform * (n as GeometryInstance3D).get_aabb()
		if b.size == Vector3.ZERO:
			continue
		box = b if first else box.merge(b)
		first = false
	return box if not first else AABB(Vector3(-1, 0, -1), Vector3(2, 1, 2))

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.theme = UIStyle.theme()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)

	# Top bar: back, the level's name and world, the status, Test.
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.92), UIStyle.PANEL_BORDER, 0, 0, 10))
	top.anchor_right = 1.0
	_ui.add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	top.add_child(bar)
	bar.add_child(UIStyle.back_link(_leave))
	_name = LineEdit.new()
	_name.text = String(_data.name)
	_name.custom_minimum_size.x = 280
	_name.max_length = 40
	_name.text_changed.connect(_rename)
	_name.text_submitted.connect(func(_t): _name.release_focus())
	bar.add_child(_name)
	_world = OptionButton.new()
	for w in GameState.WORLDS:
		_world.add_item(w.name)
	_world.select(int(_data.get("world", 0)))
	_world.focus_mode = Control.FOCUS_NONE
	_world.item_selected.connect(func(i: int): _remember(); _data.world = i; _apply_world(); _changed())
	bar.add_child(_world)
	_status = UIStyle.label("", "body", 15, UIStyle.MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# A long line (longer in French) ends in "…" instead of pushing the buttons
	# past the edge of the window.
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_status)
	var undo := UIMenuButton.make("Undo", _undo, "panel", "Ctrl Z")
	undo.custom_minimum_size = Vector2(190, 44)   # wide enough for "ANNULER" and its keycap
	undo.focus_mode = Control.FOCUS_NONE
	bar.add_child(undo)
	var keys_button := UIMenuButton.make("Keys", _open_keys, "panel")
	keys_button.custom_minimum_size = Vector2(110, 44)
	keys_button.focus_mode = Control.FOCUS_NONE
	bar.add_child(keys_button)
	var test := UIMenuButton.make("Test", _test, "panel", UIStyle.key_for("editor_test", true))
	_test_button = test
	test.custom_minimum_size = Vector2(150, 44)
	test.focus_mode = Control.FOCUS_NONE
	bar.add_child(test)

	# Palette, down the left side: a grid of tiles, each with a picture of the
	# thing (see _thumbnail) and its name. The selected one gets a bright edge.
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.92), UIStyle.PANEL_BORDER, 10, 1, 8))
	UIStyle.pin(side, Vector2(0, 0), Vector2(16, 72))
	_ui.add_child(side)
	_side = side
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	side.add_child(column)

	# The two tabs.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	column.add_child(tabs)
	var tab_group := ButtonGroup.new()
	for t in [["Place", "place"], ["Edit", "edit"], ["Custom objects", "custom"]]:
		var tab := Button.new()
		tab.text = t[0]
		tab.toggle_mode = true
		tab.button_group = tab_group
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 36
		tab.add_theme_font_size_override("font_size", 14)
		tab.clip_text = true                 # "Custom objects" is the longest; the three share the width
		tab.add_theme_stylebox_override("normal", UIStyle.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8, 0, 6))
		tab.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.SURFACE, Color(0, 0, 0, 0), 8, 0, 6))
		tab.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.ACCENT, Color(0, 0, 0, 0), 8, 0, 6))
		tab.add_theme_stylebox_override("hover_pressed", UIStyle.box(UIStyle.ACCENT, Color(0, 0, 0, 0), 8, 0, 6))
		tab.add_theme_color_override("font_color", UIStyle.MUTED)
		tab.add_theme_color_override("font_pressed_color", UIStyle.ON_ACCENT)
		tab.add_theme_color_override("font_hover_pressed_color", UIStyle.ON_ACCENT)
		tab.pressed.connect(_set_mode.bind(t[1]))
		tabs.add_child(tab)
		_tabs.append(tab)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	_palette_grid = grid

	_inspector = VBoxContainer.new()
	_inspector.add_theme_constant_override("separation", 8)
	_inspector.custom_minimum_size.x = 332      # as wide as the palette, so the panel doesn't jump
	_inspector.visible = false
	column.add_child(_inspector)

	_custom_panel = VBoxContainer.new()
	_custom_panel.add_theme_constant_override("separation", 8)
	_custom_panel.custom_minimum_size.x = 332
	_custom_panel.visible = false
	column.add_child(_custom_panel)
	var group := ButtonGroup.new()
	var keys := CustomLevels.ITEMS.keys()
	var clear := Color(0, 0, 0, 0)
	for i in keys.size():
		var b := Button.new()
		b.text = CustomLevels.ITEMS[keys[i]].name
		b.icon = _thumbnail(keys[i])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP   # picture on top, name under it
		b.add_theme_constant_override("icon_max_width", 56)  # drawn at 128 px, shown smaller: sharp
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART     # "Moving platform" goes on two lines
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(80, 96)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_constant_override("h_separation", 2)
		b.add_theme_stylebox_override("normal", UIStyle.box(clear, clear, 8, 0, 6))
		b.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.SURFACE, clear, 8, 0, 6))
		b.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 2, 6))
		b.add_theme_stylebox_override("hover_pressed", UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 2, 6))
		b.add_theme_color_override("font_color", UIStyle.MUTED)
		b.add_theme_color_override("font_pressed_color", UIStyle.TEXT)
		b.add_theme_color_override("font_hover_pressed_color", UIStyle.TEXT)
		b.pressed.connect(_select.bind(keys[i]))
		if i < 10:
			# Its key (1 to 9, then 0) in the top-left corner.
			var key := UIStyle.label(str((i + 1) % 10), "body_bold", 12, UIStyle.DIM)
			key.position = Vector2(7, 3)
			key.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(key)
		grid.add_child(b)
		_palette.append(b)

	_set_hints()

	_toast = UIStyle.label("", "body_bold", 20, UIStyle.DANGER)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 0.82
	_toast.modulate.a = 0.0
	_ui.add_child(_toast)
	_select(_tool)
	_set_mode("place")


## The keys along the bottom, for the tab you're in.
func _set_hints() -> void:
	if _hints:
		_hints.queue_free()
	var turn := UIStyle.key_for("editor_turn", true)
	var pick := UIStyle.key_for("editor_pick_height", true)
	var tab := UIStyle.key_for("editor_tab", true)
	var pairs := [["LMB", "Place / drag a block"], ["Hold + wheel", "Taller"], ["RMB", "Erase · hold to look"],
		[_fly_keys(), "Fly"], [_up_down_keys(), "Up / down"], ["Wheel", "Height"], [pick, "Height of block"], [turn, "Turn"],
		[UIStyle.key_for("editor_block_height", true), "Block height"], [tab, "Edit"], ["Ctrl Z", "Undo"], ["Esc", "Leave room" if _room != null else "Levels"]]
	if _mode == "edit":
		# (Ctrl to add to a selection is explained in the panel: the row is full.)
		pairs = [["LMB", "Select · drag"], ["Drag empty", "Box select"], ["Hold + wheel", "Height"], ["Arrows", "Move"],
			["PgUp PgDn", "Up / down"], [turn, "Turn"], ["Ctrl D", "Copy"],
			[UIStyle.key_for("editor_erase", true), "Delete"], ["RMB", "Look"], [tab, "Custom objects"], ["Ctrl Z", "Undo"], ["Esc", "Let go"]]
	elif _mode == "custom":
		pairs = [["LMB", "Place"], ["RMB", "Erase · hold to look"], [_fly_keys(), "Fly"], [_up_down_keys(), "Up / down"],
			["Wheel", "Height"], [pick, "Height of block"], [turn, "Turn"], [tab, "Place"], ["Ctrl Z", "Undo"],
			["Esc", "Leave room" if _room != null else "Levels"]]
	# A row that wraps onto a second line when the window is too narrow for
	# all of them (the editor has more keys than any other screen).
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 24)
	flow.add_theme_constant_override("v_separation", 8)
	flow.alignment = FlowContainer.ALIGNMENT_BEGIN
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p in pairs:
		flow.add_child(UIStyle.key_hint(p[0], p[1]))
	flow.anchor_left = 0.0
	flow.anchor_right = 1.0
	flow.anchor_top = 1.0
	flow.anchor_bottom = 1.0
	# Beside the panel on the left, not over it (it reaches the bottom on small screens).
	flow.offset_left = 16 + (_side.get_combined_minimum_size().x + 24 if _side else 0.0)
	flow.offset_right = -16
	flow.offset_bottom = -16
	flow.grow_vertical = Control.GROW_DIRECTION_BEGIN     # a second line pushes it up, not off the screen
	_hints = flow
	_ui.add_child(_hints)


## The flying keys as they're labelled on this keyboard: "WASD" on QWERTY,
## "ZQSD" on a French AZERTY (the editor reads them by their place). Keys with
## longer names ("Space") get spaces between them.
func _fly_keys() -> String:
	var names := PackedStringArray()
	var longest := 0
	for action in ["editor_forward", "editor_left", "editor_back", "editor_right"]:
		names.append(UIStyle.key_for(action, true))
		longest = maxi(longest, names[-1].length())
	return ("" if longest == 1 else " ").join(names)


func _up_down_keys() -> String:
	return UIStyle.key_for("editor_up", true) + " / " + UIStyle.key_for("editor_down", true)


## The Edit tab's panel, for what's selected: its name and where it is, its
## facing, its size, its settings, and Turn / Copy / Delete. Rebuilt when the
## selection changes (not on every change: that would take the keyboard away
## from a number box you're typing in).
func _build_inspector() -> void:
	for c in _inspector.get_children():
		_inspector.remove_child(c)
		c.queue_free()
	_sel_info = null
	if not _group.is_empty():
		_group_inspector()
		return
	if _sel.is_empty():
		var hint := UIStyle.label("Click something in the level to select it, then drag it to move it. Drag a box over empty space to select several (Ctrl adds to what's selected).",
				"body", 15, UIStyle.MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = 320
		_inspector.add_child(hint)
		return
	var e := _sel_entry()
	var is_block: bool = _sel.list == "blocks"
	var type: String = _block_type(e) if is_block else String(e.type)
	_inspector.add_child(UIStyle.label(CustomLevels.ITEMS[type].name, "heading", 22))
	_sel_info = UIStyle.label("", "body", 14, UIStyle.DIM)
	_inspector.add_child(_sel_info)
	_update_sel_info()

	if is_block:
		var size := CustomLevels.vec(e.size)
		_inspector.add_child(_number_row("Width", size.x, 1, 60, 1, "m", _resize_block.bind(0)))
		_inspector.add_child(_number_row("Depth", size.z, 1, 60, 1, "m", _resize_block.bind(2)))
		_inspector.add_child(_number_row("Height", size.y, 0.5, 40, 0.5, "m", _resize_block.bind(1)))
		var look := OptionButton.new()
		var mats := ["block", "alt", "wall"]
		for m in mats:
			look.add_item(CustomLevels.ITEMS[m].name)
		look.select(mats.find(type))
		look.focus_mode = Control.FOCUS_NONE
		look.item_selected.connect(func(i: int):
			_remember()
			_sel_entry().mat = CustomLevels.ITEMS[mats[i]].mat
			_changed()
			_build_inspector())
		_inspector.add_child(_row("Style", look))
	else:
		var facing := OptionButton.new()
		var ways := ["Away", "Right", "Towards you", "Left"] + (["Up", "Down"] if _can_rise(type) else [])
		for w in ways:
			facing.add_item(w)
		facing.select(int(e.get("dir", 0)))
		facing.focus_mode = Control.FOCUS_NONE
		facing.item_selected.connect(func(i: int):
			_remember()
			_sel_entry().dir = i
			_changed())
		_inspector.add_child(_row("Facing", facing))
		for row in CustomLevels.SETTINGS.get(type, []):
			var key: String = row[0]
			if row[5] == "bool":
				# A Yes / No menu, like Facing above. (A tick box was tried first,
				# but the theme draws an empty one as nothing at all: you couldn't
				# tell the setting was there.)
				var yes_no := OptionButton.new()
				yes_no.add_item("Yes")
				yes_no.add_item("No")
				yes_no.select(0 if bool(CustomLevels.setting(e, key)) else 1)
				yes_no.focus_mode = Control.FOCUS_NONE
				yes_no.item_selected.connect(func(i: int): _set_setting(key, i == 0))
				_inspector.add_child(_row(row[1], yes_no))
			else:
				_inspector.add_child(_number_row(row[1], float(CustomLevels.setting(e, key)),
						row[2], row[3], row[4], row[5], func(v: float): _set_setting(key, v)))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	buttons.add_child(_small_button("Turn", _turn_selected))
	buttons.add_child(_small_button("Copy", _copy_selected))
	buttons.add_child(_small_button("Delete", _delete_selected))
	_inspector.add_child(buttons)
	_inspector.add_child(_save_object_button())


## Which palette entry a block is (by its material).
func _block_type(b: Dictionary) -> String:
	for key in ["block", "alt", "wall"]:
		if CustomLevels.ITEMS[key].mat == b.get("mat", "ground"):
			return key
	return "block"


func _update_sel_info() -> void:
	if _sel_info == null or _sel.is_empty():
		return
	var box := _sel_aabb()
	var at := CustomLevels.vec(_sel_entry().pos)
	var y: float = box.end.y if _sel.list == "blocks" else at.y
	_sel_info.text = tr("x %.1f  ·  z %.1f  ·  height %+.1f m") % [at.x, at.z, y]


## A label and a control, side by side.
func _row(text: String, control: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := UIStyle.label(text, "body", 14, UIStyle.MUTED)
	l.custom_minimum_size.x = 150
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	return h


## A number box (type in it, or use its little arrows).
func _number_row(text: String, value: float, low: float, high: float, step: float, unit: String,
		on_change: Callable) -> HBoxContainer:
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value = value                   # before connecting: setting it isn't a change
	spin.suffix = unit
	spin.custom_minimum_size.x = 120
	spin.get_line_edit().text_submitted.connect(func(_t): spin.get_line_edit().release_focus())
	spin.value_changed.connect(func(v: float): on_change.call(v); _update_sel_info())
	return _row(text, spin)


func _small_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 36
	b.pressed.connect(on_press)
	return b


func _update_status() -> void:
	if _status == null:
		return
	if _mode == "edit":
		_status.text = "%s  ·  %s" % [tr("Edit"), _counts()]
		return
	if _mode == "custom":
		var what: String = _objects[_obj].name if _obj >= 0 else tr("Custom objects")
		var facing := tr(", facing %s") % tr(["away", "right", "towards you", "left"][_obj_turns]) if _obj >= 0 else ""
		_status.text = "%s%s  ·  %s  ·  %s" % [what, facing, tr("height %+.1f m") % _height, _counts()]
		return
	var turn: String = tr(["away", "right", "towards you", "left", "up", "down"][_dir])
	var extra := tr(", %d m tall") % int(HEIGHTS[_block_h]) if _is_block(_tool) else tr(", facing %s") % turn
	# Cleared = finished in exactly this version: needed to upload it.
	var cleared := tr("cleared") if CustomLevels.is_cleared(_data) else tr("not cleared yet")
	_status.text = "%s%s  ·  %s  ·  %s  ·  %s" % [
		tr(CustomLevels.ITEMS[_tool].name), extra, tr("height %+.1f m") % _height, _counts(), cleared]


## "12 blocks, 3 things", in the game's language.
func _counts() -> String:
	return "%s, %s" % [UIStyle.count(_data.blocks.size(), "%d block", "%d blocks"),
		UIStyle.count(_data.items.size(), "%d thing", "%d things")]


func _rename(t: String) -> void:
	_data.name = t if t.strip_edges() != "" else tr("Untitled")
	CustomLevels.save(_data)
	if _room != null:
		_room.local_changed(false)       # the name isn't a step of Undo


## A message for a moment, over the level: red for "that didn't work", blue
## for "done" (`ok`).
func _show_toast(text: String, ok := false) -> void:
	_toast.add_theme_color_override("font_color", UIStyle.ACCENT if ok else UIStyle.DANGER)
	_toast.text = text
	var t := create_tween()
	t.tween_property(_toast, "modulate:a", 1.0, 0.15)
	t.tween_interval(1.8)
	t.tween_property(_toast, "modulate:a", 0.0, 0.4)


# ================================================================= custom objects

## "Save as custom object", under what's selected in the Edit tab.
func _save_object_button() -> Button:
	var b := _small_button("Save as custom object", _save_object)
	b.size_flags_horizontal = Control.SIZE_FILL
	return b


## Keep what's selected as a new custom object. Its anchor (the point it's
## placed by) is the middle of its bottom, rounded to whole metres so blocks
## stay on the grid wherever it goes.
func _save_object() -> void:
	var entries := _selected()
	if entries.is_empty():
		return
	if _objects.size() >= CustomObjects.MAX_OBJECTS:
		_show_toast(tr("You can keep %d custom objects at most. Delete one first") % CustomObjects.MAX_OBJECTS)
		return
	if entries.size() > CustomObjects.MAX_PIECES:
		_show_toast(tr("Too big for a custom object (%d pieces at most)") % CustomObjects.MAX_PIECES)
		return
	var all := AABB()
	for i in entries.size():
		all = _box_of(entries[i]) if i == 0 else all.merge(_box_of(entries[i]))
	var c := all.get_center()
	var anchor := Vector3(roundf(c.x), all.position.y, roundf(c.z))
	var obj := CustomObjects.make(tr("Object %d") % (_objects.size() + 1), entries, anchor)
	if obj.is_empty():
		_show_toast("The start and the exit can't be part of a custom object")
		return
	_objects.append(obj)
	CustomObjects.save_all(_objects)
	_obj = _objects.size() - 1             # ready to place when you open the tab
	_obj_turns = 0
	_build_obj_ghost()
	_show_toast("Saved in Custom objects", true)


## Where an object's anchor goes for the mouse at `p`: whole metres, on the
## work plane (its bottom stands on it, like things do).
func _object_spot(p: Vector3) -> Vector3:
	return Vector3(roundf(p.x), _height, roundf(p.z))


func _place_object() -> void:
	if _obj < 0:
		_show_toast("Pick a custom object first")
		return
	var pieces := CustomObjects.placed(_objects[_obj], _object_spot(_cursor), _obj_turns)
	_remember()
	_data.blocks.append_array(pieces.blocks)
	_data.items.append_array(pieces.items)
	_changed()


func _choose_object(i: int) -> void:
	_obj = i
	_obj_turns = 0
	_obj_armed = -1
	_build_obj_ghost()
	_build_custom_panel()
	_update_status()


## The ghost of the picked object: a see-through box for each piece, turned as
## it will be placed, around (0, 0, 0). _update_ghost moves it to the mouse.
func _build_obj_ghost() -> void:
	for c in _obj_ghost.get_children():
		c.queue_free()
	if _obj < 0:
		return
	var pieces := CustomObjects.placed(_objects[_obj], Vector3.ZERO, _obj_turns)
	for e in pieces.blocks + pieces.items:
		var box := _box_of(e)
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size + Vector3.ONE * 0.04
		mi.mesh = mesh
		mi.material_override = _ghost_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = box.get_center()
		_obj_ghost.add_child(mi)


## The Custom objects tab: a tile for each saved object (its picture and
## name, like the Place tab), then the picked one's name and Delete.
func _build_custom_panel() -> void:
	for c in _custom_panel.get_children():
		_custom_panel.remove_child(c)
		c.queue_free()
	if _objects.is_empty():
		_custom_panel.add_child(UIStyle.label("No custom objects yet", "heading", 22))
		var hint := UIStyle.label("Select pieces in the Edit tab (drag a box around them), then press Save as custom object. You can place it again in all your levels.",
				"body", 15, UIStyle.MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = 320
		_custom_panel.add_child(hint)
		return
	while _obj_thumbs.size() < _objects.size():
		_obj_thumbs.append(_thumbnail_of(_object_sample(_objects[_obj_thumbs.size()])))
	# Many objects: the grid scrolls instead of growing past the screen.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A row of tiles is 96 px and the gap 4: room for up to four rows, then it scrolls.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.custom_minimum_size = Vector2(332, minf(ceilf(_objects.size() / 4.0), 4.0) * 104.0)
	_custom_panel.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	var clear := Color(0, 0, 0, 0)
	for i in _objects.size():
		var b := Button.new()
		b.text = _objects[i].name
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # the player's own name
		b.icon = _obj_thumbs[i]
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 56)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.toggle_mode = true
		b.button_pressed = i == _obj
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(80, 96)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", UIStyle.box(clear, clear, 8, 0, 6))
		b.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.SURFACE, clear, 8, 0, 6))
		b.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 2, 6))
		b.add_theme_stylebox_override("hover_pressed", UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 2, 6))
		b.add_theme_color_override("font_color", UIStyle.MUTED)
		b.add_theme_color_override("font_pressed_color", UIStyle.TEXT)
		b.add_theme_color_override("font_hover_pressed_color", UIStyle.TEXT)
		b.pressed.connect(_choose_object.bind(i))
		grid.add_child(b)
	if _obj < 0:
		var pick := UIStyle.label("Pick one, then click in the level to place it", "body", 14, UIStyle.MUTED)
		pick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pick.custom_minimum_size.x = 320
		_custom_panel.add_child(pick)
		return
	var obj := _objects[_obj]
	var name_box := LineEdit.new()
	name_box.text = obj.name
	name_box.max_length = CustomObjects.MAX_NAME
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.text_changed.connect(_rename_object)
	name_box.text_submitted.connect(func(_t): name_box.release_focus(); _build_custom_panel())
	name_box.focus_exited.connect(_refresh_tile_names)
	_custom_panel.add_child(_row("Name", name_box))
	var parts := []
	if not obj.blocks.is_empty():
		parts.append(UIStyle.count(obj.blocks.size(), "%d block", "%d blocks"))
	if not obj.items.is_empty():
		parts.append(UIStyle.count(obj.items.size(), "%d thing", "%d things"))
	_custom_panel.add_child(UIStyle.label(" · ".join(parts), "body", 14, UIStyle.DIM))
	var del := _small_button("Press again to delete it" if _obj_armed == _obj else "Delete", _delete_object)
	if _obj_armed == _obj:
		del.add_theme_color_override("font_color", UIStyle.DANGER)
	_custom_panel.add_child(del)


func _rename_object(t: String) -> void:
	if _obj < 0:
		return
	_objects[_obj].name = t.strip_edges() if t.strip_edges() != "" else tr("Object %d") % (_obj + 1)
	CustomObjects.save_all(_objects)
	_update_status()


## The tiles show the new name (without rebuilding the panel while you type).
func _refresh_tile_names() -> void:
	for grid in _custom_panel.find_children("*", "GridContainer", true, false):
		for i in grid.get_child_count():
			(grid.get_child(i) as Button).text = _objects[i].name


## Pressed once: asks. Pressed again: the object is gone (from the list only:
## pieces already placed with it stay in their levels).
func _delete_object() -> void:
	if _obj < 0:
		return
	if _obj_armed != _obj:
		_obj_armed = _obj
		_build_custom_panel()
		return
	_objects.remove_at(_obj)
	if _obj < _obj_thumbs.size():
		_obj_thumbs.remove_at(_obj)
	CustomObjects.save_all(_objects)
	_obj = -1
	_obj_armed = -1
	_build_obj_ghost()
	_build_custom_panel()
	_update_status()


## What an object looks like, for its tile: its pieces, as in the level.
func _object_sample(obj: Dictionary) -> Node3D:
	var root := Node3D.new()
	for b in obj.blocks:
		root.add_child(_block_node(b))
	for it in obj.items:
		var node := _item_node(it)
		if node != null:
			root.add_child(node)
	return root


# ================================================================= building together

## Others changed something (or your Undo did): show it. The selection is
## found again by its id, since its place in the lists may have moved.
func _on_room_changed(by: Dictionary) -> void:
	if not _group.is_empty():
		# Others' changes may have replaced the entries: find each again by its id.
		var still := []
		for e in _group:
			var found := _find_pid(str(e.get("pid", "")))
			if not found.is_empty():
				still.append(_data[found.list][found.index])
		if still.size() != _group.size():
			_end_move()
		_select_entries(still)
	if _sel_pid != "":
		var found := _find_pid(_sel_pid)
		if found.is_empty():
			_end_move()
			_set_sel({})                 # someone removed what you had selected
		elif found != _sel:
			_sel = found
	if not _name.has_focus():
		_name.text = String(_data.name)
	_world.select(int(_data.world))
	_apply_world()
	_rebuild()
	if by.is_empty() or by.has(_sel_pid):
		_build_inspector()               # its settings may have changed
	_update_sel_info()
	for pid in by:
		_flash(pid, by[pid])


## Where the piece with this id is: {list, index}, or {}.
func _find_pid(pid: String) -> Dictionary:
	for list in ["blocks", "items"]:
		var entries: Array = _data[list]
		for i in entries.size():
			if str(entries[i].get("pid", "")) == pid:
				return {"list": list, "index": i}
	return {}


## A piece someone else just changed lights up in their colour for a moment,
## with their name over it.
func _flash(pid: String, uid: String) -> void:
	var at := _find_pid(pid)
	if at.is_empty() or _room == null:
		return
	var e: Dictionary = _data[at.list][at.index]
	var box := AABB(CustomLevels.vec(e.pos) - CustomLevels.vec(e.size) / 2.0, CustomLevels.vec(e.size)) \
			if at.list == "blocks" else _item_box(e)
	var colour := _room.colour_of(uid)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box.size + Vector3.ONE * 0.16
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(colour, 0.45)
	mat.no_depth_test = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = box.get_center()
	add_child(mi)
	var tag := Label3D.new()
	tag.text = str(_room.members.get(uid, "?"))
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true                # the same size on screen however far away
	tag.pixel_size = 0.0012
	tag.font_size = 28
	tag.outline_size = 8
	tag.modulate = colour
	tag.position = Vector3(0, box.size.y / 2.0 + 0.6, 0)
	mi.add_child(tag)
	var t := create_tween()
	t.tween_interval(1.2)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.6)
	t.parallel().tween_property(tag, "modulate:a", 0.0, 0.6)
	t.tween_callback(mi.queue_free)


## The room's panel, top right: its code (to send to friends), who's in, and
## Leave (Close, for the host).
func _build_room_panel() -> void:
	_room_panel = PanelContainer.new()
	_room_panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.92), UIStyle.PANEL_BORDER, 10, 1, 12))
	UIStyle.pin(_room_panel, Vector2(1, 0), Vector2(-16, 72), Control.GROW_DIRECTION_BEGIN)
	_ui.add_child(_room_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size.x = 240
	_room_panel.add_child(col)
	col.add_child(UIStyle.caption("Room code"))
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	col.add_child(code_row)
	var code := UIStyle.label(_room.code, "heading", 26)
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(code)
	var copy := _small_button("Copy", func():
		DisplayServer.clipboard_set(_room.code)
		_show_toast("Code copied"))
	copy.size_flags_horizontal = Control.SIZE_SHRINK_END
	copy.custom_minimum_size.x = 72
	code_row.add_child(copy)
	_players = VBoxContainer.new()
	_players.add_theme_constant_override("separation", 4)
	col.add_child(_players)
	_room_message = UIStyle.label("", "body", 13, UIStyle.DANGER)
	_room_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_message.custom_minimum_size.x = 240
	_room_message.visible = false
	col.add_child(_room_message)
	col.add_child(_small_button("Close room" if _room.is_host() else "Leave room", _leave_room))
	_fill_players()


func _fill_players() -> void:
	if _players == null or _room == null:
		return
	for c in _players.get_children():
		c.queue_free()
	var order := _room.members.keys()
	order.sort()
	order.erase(_room.host)
	order.push_front(_room.host)
	for uid in order:
		if not _room.members.has(uid):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.color = _room.colour_of(uid)
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var who := str(_room.members[uid])
		if uid == _room.host:
			who += "  · host"
		if uid == Online.uid:
			who += "  · you"
		var label := UIStyle.label(who, "body", 15, UIStyle.TEXT if uid == Online.uid else UIStyle.MUTED)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if _room.is_host() and uid != _room.host:
			var kick := _small_button("Remove", func(): _remove_player(uid))
			kick.size_flags_horizontal = Control.SIZE_SHRINK_END
			kick.custom_minimum_size = Vector2(80, 28)
			row.add_child(kick)
		_players.add_child(row)
	var spare := BuildRoom.MAX_PLAYERS - _room.members.size()
	if spare > 0:
		_players.add_child(UIStyle.caption(tr("Room for %d more") % spare))


func _remove_player(uid: String) -> void:
	var r := await _room.remove_player(uid)
	if not r.ok:
		_on_room_trouble(r.error)
	_fill_players()


## Leave the room (the host closes it for everyone). Asks once first; your
## copy of the level stays in your list.
func _leave_room() -> void:
	var what := "close" if _room.is_host() else "leave"
	if _armed != what:
		_armed = what
		_show_toast("Press again to close the room for everyone" if what == "close" else "Press again to leave the room")
		get_tree().create_timer(3.0).timeout.connect(func(): _armed = "")
		return
	await _room.leave()
	_drop_room()
	CustomLevels.save(_data)
	GameState.custom_return = "levels"
	get_tree().change_scene_to_file(GameState.TITLE_SCENE)


## The room ended without you leaving (closed by the host, or you were
## removed): go on editing your copy, alone.
func _on_room_ended(reason: String) -> void:
	_drop_room()
	_show_toast(reason + ". Your copy is in your levels")


func _drop_room() -> void:
	if Online.room == _room and _room != null:
		Online.room.queue_free()
		Online.room = null
	_room = null
	if _room_panel != null:
		_room_panel.queue_free()
		_room_panel = null
		_players = null
	_set_hints()


func _on_room_trouble(text: String) -> void:
	if _room_message == null:
		return
	_room_message.text = text
	_room_message.visible = true
	get_tree().create_timer(5.0).timeout.connect(func():
		if is_instance_valid(_room_message):
			_room_message.visible = false)
