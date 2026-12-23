class_name WorldMap
extends Control
## The level select: a 3D world map. Tick stands on the spot of a level and
## walks to the next or previous one along the path. One island per world;
## walking past the last level of an island crosses a bridge to the next one.
##
##   arrows / WASD   walk along the path (towards the side you press)
##   Q / E           jump to the previous / next world (or click a world tab)
##   Enter           play the level Tick stands on
##   click a spot    walk there (click the spot Tick is on to play it)
##   Esc             back to the title
##
## Every level of the game ends here (GameState.goto_map): Tick stands on the
## level he just finished, and if that opened a new one, the map plays its
## unlock (_play_unlock), then Tick walks over to it.
##
## This node is the 2D overlay (tabs, info panel, hints) and the controller.
## The 3D scene is MapWorld (map_world.gd), Tick is MapTick (map_tick.gd).
## A Node3D inside a Control draws in the same window, behind the 2D UI.

signal closed

const WALK_SPEED := 13.0       ## m/s on an island
## What the map says as the bridge to each world grows back (by world, 0-based).
const BRIDGE_LINES := {
	1: "Dawn had let go, and the way to High Noon grew back.",
	2: "The sun had set, and the way to Midnight grew back.",
	3: "The dark had lifted, and the way into the clock grew back.",
	4: "The hammer was still, and the way up to the sky grew back.",
	5: "The shards were home, and the way to the Eclipse grew back.",
	6: "One last way grew back, up to the top of the Great Clock.",
}
const BRIDGE_SPEED := 20.0    ## m/s across a bridge (they are long)
const HOP_TIME := 0.45        ## the little jump before a level starts

## Which way each key points on screen (x right, y down).
const DIRS := {
	"ui_right": Vector2.RIGHT, "ui_left": Vector2.LEFT, "ui_up": Vector2.UP, "ui_down": Vector2.DOWN,
	"move_right": Vector2.RIGHT, "move_left": Vector2.LEFT, "move_forward": Vector2.UP, "move_back": Vector2.DOWN,
}

var current := 0              ## level index of the spot Tick stands on (or is walking to)
## Set before adding the map: the level just played, where Tick starts (-1:
## the suggested level, as when opened from the title screen).
var start_at := -1

var _map: MapWorld
var _tick: MapTick
var _route := PackedVector3Array()
var _route_len := 0.0
var _route_pos := 0.0         ## metres walked along _route
var _speed := WALK_SPEED
var _moving := false
var _hold_action := ""        ## the key that started this walk; holding it keeps walking
var _hold_dir := 0
var _goal := -1               ## a clicked spot further away than the next one
var _hop := -1.0              ## time since Enter was pressed (-1 = not hopping)
var _starting := false        ## the fade to the level has begun
var _cam_rate := 5.0
var _snap := true
var _unlocking := false       ## the unlock animation plays: no walking, no playing
var _look := Vector3.INF      ## the camera looks here instead of at Tick (INF: at Tick)

# Overlay
var _tabs: Array[UIWorldTab] = []
var _caption: Label
var _title: Label
var _desc: Label
var _best: Label
var _state: Label
var _medals: HBoxContainer    ## the level's medals and shard, filled by _show_info
var _play_hint: Control
var _fade: ColorRect


func _ready() -> void:
	theme = UIStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # clicks on empty space reach _gui_input

	_map = MapWorld.new()
	_map.pending_unlock = GameState.just_unlocked   # built locked, opened by _play_unlock
	GameState.just_unlocked = -1                    # it plays once
	add_child(_map)
	_tick = MapTick.new()
	_tick.scale = Vector3.ONE * 1.6   # a bit bigger than life, like a game piece
	_map.add_child(_tick)

	_build_overlay()

	current = start_at if start_at >= 0 else _suggested_level()
	_tick.position = _map.pad_position(current)
	_tick.face_camera()
	_map.select(current)
	_show_info(current)

	# Fade in from black.
	_fade.color.a = 1.0
	create_tween().tween_property(_fade, "color:a", 0.0, 0.35)
	if _map.pending_unlock >= 0:
		_play_unlock.call_deferred()


## A level was just unlocked: a short pause, the camera glides to it if it's
## far (across a bridge, after a boss), the map opens it (MapWorld.play_unlock:
## the path lights up, the padlock pops off), the camera comes back, and Tick
## walks over to it, ready to play.
func _play_unlock() -> void:
	_unlocking = true
	var target := _map.pending_unlock
	await get_tree().create_timer(0.5).timeout
	var far := _map.pad_position(target).distance_to(_tick.position) > 14.0
	if _map.has_new_bridge():
		await _play_bridge(target)
	elif far:
		_look = _map.pad_position(target)
		_cam_rate = 2.5
		await get_tree().create_timer(1.0).timeout
	await _map.play_unlock()
	if _look != Vector3.INF:
		_look = Vector3.INF
		_cam_rate = 2.5
		await get_tree().create_timer(0.6).timeout
	_unlocking = false
	if GameState.next_of(current) == target:
		_step(1)


## After a boss: the camera follows the bridge as it grows, stone by stone,
## to the next island, with a line saying what beating that boss set free.
func _play_bridge(target: int) -> void:
	_say_line(BRIDGE_LINES.get(GameState.world_of(target), ""))
	var from := _map.pad_position(GameState.prev_of(target))
	_look = from
	_cam_rate = 2.5
	await get_tree().create_timer(0.8).timeout
	var along := func(at: Vector3) -> void:
		_look = at
		_cam_rate = 4.0
	create_tween().tween_method(along, from, _map.pad_position(target), 3.6).set_trans(Tween.TRANS_SINE)
	await _map.play_bridge(3.2)


## A line of narration at the bottom of the map, for a few seconds.
func _say_line(text: String) -> void:
	if text == "":
		return
	var line := UIStyle.label(text, "body", 24, UIStyle.TEXT)
	line.add_theme_constant_override("outline_size", 8)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.modulate.a = 0.0
	# Beside the info panel, above the key hints: clear of the path.
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 740
	UIStyle.pin(line, Vector2(1, 1), Vector2(-48, -104), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	add_child(line)
	var t := create_tween()
	t.tween_property(line, "modulate:a", 1.0, 0.4)
	t.tween_interval(4.6)
	t.tween_property(line, "modulate:a", 0.0, 0.6)
	t.tween_callback(line.queue_free)


## The first level that is playable but not beaten yet (or the last unlocked one).
func _suggested_level() -> int:
	for i in GameState.play_order:
		if GameState.is_unlocked(i) and not GameState.best_times.has(i):
			return i
	return GameState.play_order[mini(GameState.unlocked, GameState.play_order.size()) - 1]


# ------------------------------------------------------------- overlay

func _build_overlay() -> void:
	# A soft dark band at the top and bottom, so the text reads over any sky.
	for top in [true, false]:
		var shade := TextureRect.new()
		var grad := GradientTexture2D.new()
		grad.gradient = Gradient.new()
		grad.gradient.set_color(0, Color(UIStyle.BG, 0.88 if top else 0.85))
		grad.gradient.set_color(1, Color(UIStyle.BG, 0.0))
		grad.fill_from = Vector2(0, 0) if top else Vector2(0, 1)
		grad.fill_to = Vector2(0, 1) if top else Vector2(0, 0)
		shade.texture = grad
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			shade.offset_bottom = 180
		else:
			shade.offset_top = -260
		add_child(shade)

	# Top left: the world tabs (click one, or Q / E).
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	UIStyle.pin(tabs, Vector2(0, 0), Vector2(48, 40))
	add_child(tabs)
	for w in GameState.visible_worlds():       # the secret last world stays hidden until it opens
		var info: Dictionary = GameState.WORLDS[w]
		var tab := UIWorldTab.new()
		tab.world = w
		tab.title = info.name
		tab.accent = info.accent
		tab.locked = not GameState.world_unlocked(w)
		tab.compact = GameState.WORLDS.size() > 3   # too many for full-width tabs
		for i in GameState.world_levels(w):
			tab.done.append(GameState.best_times.has(i))
		tab.picked.connect(_switch_world)
		tabs.add_child(tab)
		_tabs.append(tab)

	# Top right: overall progress.
	var done := GameState.best_times.size()
	var total := 0.0
	for k in GameState.best_times:
		total += GameState.best_times[k]
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 20)
	UIStyle.pin(stats, Vector2(1, 0), Vector2(-48, 44), Control.GROW_DIRECTION_BEGIN)
	add_child(stats)
	stats.add_child(_stat("%d / %d" % [done, GameState.shown_level_count()], "completed"))
	stats.add_child(_stat("%d / %d" % [GameState.shards.size(), GameState.shard_total()], "shards"))
	stats.add_child(_stat(UIStyle.time_text(total) if done > 0 else "--:--.--", "total best time"))

	# Bottom left: what's on the spot Tick stands on.
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 400
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.94), UIStyle.PANEL_BORDER, 14, 1, 24))
	UIStyle.pin(panel, Vector2(0, 1), Vector2(48, -92), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	_caption = UIStyle.caption("")
	v.add_child(_caption)
	_title = UIStyle.heading("", 34)
	v.add_child(_title)
	_desc = UIStyle.label("", "body", 16, UIStyle.MUTED)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size.x = 352
	v.add_child(_desc)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	var best_col := VBoxContainer.new()
	best_col.add_theme_constant_override("separation", 0)
	_best = UIStyle.label("", "heading", 24, UIStyle.TEXT)
	best_col.add_child(_best)
	best_col.add_child(UIStyle.label("best time", "body", 13, UIStyle.DIM))
	row.add_child(best_col)
	_state = UIStyle.label("", "label", 15, UIStyle.MUTED)
	_state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_state)
	_play_hint = UIStyle.key_hint("Enter", "Play")
	_play_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_play_hint)

	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 8
	v.add_child(gap2)
	_medals = HBoxContainer.new()
	_medals.add_theme_constant_override("separation", 28)
	v.add_child(_medals)

	# Footer.
	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(48, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)
	var world_keys := UIStyle.key_name(KEY_Q) + " " + UIStyle.key_name(KEY_E)
	var hints := UIStyle.footer_hints([[world_keys, "World"], ["← →", "Walk"], ["Enter", "Play"], ["Esc", "Back"]])
	UIStyle.pin(hints, Vector2(1, 1), Vector2(-48, -40), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	add_child(hints)

	_fade = ColorRect.new()
	_fade.color = Color(UIStyle.BG, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)


func _stat(value: String, what: String) -> VBoxContainer:
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", 0)
	var l := UIStyle.label(value, "heading", 28, UIStyle.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.add_child(l)
	var c := UIStyle.label(what, "body", 13, UIStyle.DIM)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.add_child(c)
	return s


## Fill the info panel for level i, and highlight its world's tab.
func _show_info(i: int) -> void:
	var w := GameState.world_of(i)
	var info: Dictionary = GameState.LEVELS[i]
	var open := GameState.is_unlocked(i)
	var done := GameState.best_times.has(i)
	_caption.text = ("%s  ·  %s" % [GameState.level_label(i), tr(GameState.WORLDS[w].name)]).to_upper()
	_caption.add_theme_color_override("font_color", GameState.WORLDS[w].accent)
	_title.text = tr(info.name).to_upper()
	_desc.text = info.desc
	_best.text = UIStyle.time_text(GameState.best_times.get(i, -1.0))
	_best.add_theme_color_override("font_color", UIStyle.TEXT if done else UIStyle.DIM)
	_state.text = "Completed" if done else ("Not beaten yet" if open else "Locked")
	_state.add_theme_color_override("font_color", UIStyle.GREEN if done else UIStyle.MUTED)
	_play_hint.visible = open
	for old in _medals.get_children():
		_medals.remove_child(old)
		old.queue_free()
	_medals.add_child(UIBadge.medal_row(i, Medals.earned(i, GameState.best_times.get(i, -1.0))))
	if not GameState.is_boss(i):
		_medals.add_child(UIBadge.make(true, UIStyle.GOLD, GameState.shards.has(i)))
	for t in _tabs:
		t.selected = t.world == w


# ------------------------------------------------------------- walking

func _process(delta: float) -> void:
	if _moving:
		_walk(delta)
	elif _hop >= 0.0:
		_hop += delta
		_tick.hop = clampf(_hop / HOP_TIME, 0.0, 1.0)
		if _hop >= HOP_TIME and not _starting:
			_starting = true
			_start_level()
	_tick.speed = _speed if _moving else 0.0
	_map.follow(_tick.position if _look == Vector3.INF else _look, delta, _cam_rate, _snap)
	_snap = false
	# After a long glide, go back to the normal follow speed.
	_cam_rate = lerpf(_cam_rate, 5.0, 1.0 - exp(-1.5 * delta))


## Start walking from the current spot to its neighbour in play order
## (dir = +1 forwards, -1 backwards).
func _step(dir: int) -> bool:
	var target := GameState.next_of(current) if dir > 0 else GameState.prev_of(current)
	if _moving or _hop >= 0.0 or target < 0 or _unlocking:
		return false
	if not GameState.is_unlocked(target):
		_deny()
		return false
	_route = _map.route(current, target)
	_route_len = 0.0
	for k in range(1, _route.size()):
		_route_len += _route[k].distance_to(_route[k - 1])
	_route_pos = 0.0
	var bridge := GameState.world_of(current) != GameState.world_of(target)
	_speed = BRIDGE_SPEED if bridge else WALK_SPEED
	_moving = true
	current = target
	_map.select(current)
	_show_info(current)
	return true


func _walk(delta: float) -> void:
	# Ease in and out: slower for the first and last metre.
	var edge := minf(_route_pos, _route_len - _route_pos)
	var v := _speed * clampf(0.35 + edge * 0.65, 0.35, 1.0)
	_route_pos = minf(_route_pos + v * delta, _route_len)
	var p := _point_at(_route_pos)
	_tick.face(p - _tick.position)
	_tick.position = p
	if _route_pos < _route_len:
		return
	_moving = false
	Sfx.play("land", -16.0)
	# Keep going if the key is still held, or a clicked spot is further on.
	if _goal >= 0 and _goal != current:
		_step(signi(GameState.position_of(_goal) - GameState.position_of(current)))
	elif _hold_action != "" and Input.is_action_pressed(_hold_action) and _step(_hold_dir):
		pass
	else:
		_goal = -1
		_hold_action = ""
		_tick.face_camera()


func _point_at(d: float) -> Vector3:
	for k in range(1, _route.size()):
		var seg := _route[k].distance_to(_route[k - 1])
		if d <= seg:
			return _route[k - 1].lerp(_route[k], d / maxf(seg, 0.0001))
		d -= seg
	return _route[_route.size() - 1]


## Which way along the path does a key press point? Compare the key's screen
## direction with where the path heads on screen, forwards and backwards, and
## pick the closer one. So "up" works on a path that goes up the screen, and
## left / right always work.
func _dir_for(screen_dir: Vector2) -> int:
	var here := _map.camera.unproject_position(_map.pad_position(current))
	var best := 0
	var best_dot := 0.3     # must point at least roughly the same way
	for d in [1, -1]:
		var n: int = GameState.next_of(current) if d > 0 else GameState.prev_of(current)
		if n < 0:
			continue
		var r := _map.route(current, n)
		var ahead := _map.camera.unproject_position(r[mini(4, r.size() - 1)])
		var dot := (ahead - here).normalized().dot(screen_dir)
		if dot > best_dot:
			best_dot = dot
			best = d
	return best


func _deny() -> void:
	Sfx.play("click", -10.0, 0.0)
	_tick.shake_head()


## Jump to world w (Q / E or a tab): Tick lands on that world's suggested spot
## and the camera glides over.
func _switch_world(w: int) -> void:
	if w < 0 or w >= GameState.visible_worlds() or w == GameState.world_of(current) or _hop >= 0.0 or _unlocking:
		return
	if not GameState.world_unlocked(w):
		_deny()
		return
	var target := -1
	for i in GameState.world_levels(w):
		if GameState.is_unlocked(i):
			target = i
			if not GameState.best_times.has(i):
				break
	_moving = false
	_goal = -1
	_hold_action = ""
	current = target
	_tick.position = _map.pad_position(current)
	_tick.face_camera()
	_map.select(current)
	_show_info(current)
	_cam_rate = 2.5
	Sfx.play("click", -10.0, 0.0)


func _play() -> void:
	if _moving or _hop >= 0.0 or not GameState.is_unlocked(current):
		return
	_hop = 0.0
	_tick.face_camera()
	Sfx.play("jump", -6.0)


func _start_level() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.25)
	tw.tween_callback(GameState.start_level.bind(current))


# ------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
		return
	if _unlocking:
		return            # let the unlock play (it's a few seconds)
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_play()
		return
	# A controller's shoulder buttons switch worlds too.
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		_switch_world(GameState.world_of(current) + (-1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1))
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# Physical keys, so Q / E sit in the same place on any keyboard layout.
		if event.physical_keycode == KEY_Q:
			get_viewport().set_input_as_handled()
			_switch_world(GameState.world_of(current) - 1)
			return
		if event.physical_keycode == KEY_E:
			get_viewport().set_input_as_handled()
			_switch_world(GameState.world_of(current) + 1)
			return
	for action: String in DIRS:
		if event.is_action_pressed(action, false):
			get_viewport().set_input_as_handled()
			var d := _dir_for(DIRS[action])
			if d != 0 and _step(d):
				_hold_action = action
				_hold_dir = d
				_goal = -1
			return


## Clicks on the map: walk to the clicked spot, or play it if Tick is there.
func _gui_input(event: InputEvent) -> void:
	if _unlocking or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var best := -1
	var best_d := 56.0      # pixels
	for i in GameState.LEVELS.size():
		if GameState.world_of(i) >= GameState.visible_worlds():
			continue                            # a hidden world's pad isn't there
		var p := _map.pad_position(i)
		if _map.camera.is_position_behind(p):
			continue
		var d := _map.camera.unproject_position(p).distance_to(event.position)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return
	accept_event()
	if best == current and not _moving:
		_play()
	elif not GameState.is_unlocked(best):
		_deny()
	else:
		_goal = best
		_hold_action = ""
		if not _moving:
			_step(signi(GameState.position_of(best) - GameState.position_of(current)))


func _close() -> void:
	closed.emit()
	queue_free()
