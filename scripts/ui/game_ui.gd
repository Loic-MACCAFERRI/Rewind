extends CanvasLayer
## Everything drawn on top of the 3D world during a level:
##   - the rewind/death post-process (full-screen shader)
##   - the HUD (level + timer, camera mode, rewind meter, hints, death prompt,
##     and a boss bar when the level has a boss)
##   - the pause screen (PauseMenu) and the level-complete screen
## Level.gd creates one of these automatically.

const POSTFX_SHADER := preload("res://shaders/rewind_postfx.gdshader")

var level_title := ""

var _postfx: ColorRect
var _fx_mat: ShaderMaterial
var _fx_strength := 0.0
var _death_fx := 0.0

var _hud: Control
var _meter: _RewindMeter
var _rewind_caption: Label
var _time_label: Label
var _view_label: Label
var _crosshair: Control
var _hint_panel: PanelContainer
var _hint_label: Label
var _hint_timer := 0.0
var _death_box: VBoxContainer
var _death_title: Label
var _death_sub: Label
var _boss_bar: _BossBar
var _shard: UIBadge          ## under the clock: this level's shard (null: it has none)

var _pause: PauseMenu
var _complete: Control


var _view_key: UIKeycap      ## the camera key, top right
var _rewind_key: UIKeycap    ## "hold Shift" (or "hold RT") under the rewind meter

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # must keep working while the game is paused
	_build_postfx()
	_build_hud()
	_build_boss_bar()
	GameState.hint_requested.connect(_show_hint)
	GameState.level_completed.connect(_on_level_completed)


# ---------------------------------------------------------------- building

func _build_postfx() -> void:
	_postfx = ColorRect.new()
	_postfx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_postfx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = POSTFX_SHADER
	_postfx.material = _fx_mat
	_postfx.visible = false
	add_child(_postfx)


func _build_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UIStyle.theme()
	add_child(_hud)

	# Top-left: which level + the clock.
	var tl := VBoxContainer.new()
	tl.add_theme_constant_override("separation", 0)
	UIStyle.pin(tl, Vector2(0, 0), Vector2(32, 24))
	_hud.add_child(tl)
	var where := GameState.level_label()
	tl.add_child(_shadowed(UIStyle.caption(where, UIStyle.MUTED, 12)))
	tl.add_child(_shadowed(UIStyle.label(GameState.level_name(level_title), "heading", 22, UIStyle.TEXT)))
	_time_label = _shadowed(UIStyle.label("00:00.00", "heading", 30, UIStyle.TEXT))
	tl.add_child(_time_label)
	if get_tree().get_first_node_in_group("shard"):
		_shard = UIBadge.make(true, UIStyle.GOLD, false, 26.0)
		_shard.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tl.add_child(_shard)

	# Top-right: current camera + its key.
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 12)
	UIStyle.pin(tr, Vector2(1, 0), Vector2(-32, 28), Control.GROW_DIRECTION_BEGIN)
	_hud.add_child(tr)
	_view_label = _shadowed(UIStyle.caption("Third person", UIStyle.MUTED, 13))
	_view_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.add_child(_view_label)
	_view_key = UIKeycap.make(UIStyle.key_for("toggle_view"))
	tr.add_child(_view_key)

	# Bottom-centre: rewind meter with its label and key.
	var meter_box := VBoxContainer.new()
	meter_box.add_theme_constant_override("separation", 8)
	UIStyle.pin(meter_box, Vector2(0.5, 1), Vector2(0, -32), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	_hud.add_child(meter_box)
	_meter = _RewindMeter.new()
	_meter.custom_minimum_size = Vector2(340, 12)
	meter_box.add_child(_meter)
	var meter_row := HBoxContainer.new()
	meter_row.alignment = BoxContainer.ALIGNMENT_CENTER
	meter_row.add_theme_constant_override("separation", 12)
	_rewind_caption = _shadowed(UIStyle.caption("Rewind", UIStyle.MUTED, 12))
	_rewind_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter_row.add_child(_rewind_caption)
	_rewind_key = UIKeycap.make(tr("hold %s") % UIStyle.key_for("rewind"), "accent")
	meter_row.add_child(_rewind_key)
	# Picking up a controller (or going back to the keyboard) changes the keys shown.
	Settings.device_changed.connect(_refresh_keys)
	meter_box.add_child(meter_row)

	# Centre dot, first person only.
	_crosshair = _Dot.new()
	UIStyle.pin(_crosshair, Vector2(0.5, 0.5), Vector2(-2, -2))
	_crosshair.custom_minimum_size = Vector2(4, 4)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_crosshair)

	# Death prompt.
	_death_box = VBoxContainer.new()
	_death_box.alignment = BoxContainer.ALIGNMENT_CENTER
	UIStyle.pin(_death_box, Vector2(0.5, 0.5), Vector2(0, 72), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	_death_title = _shadowed(UIStyle.heading("Hold Shift to rewind", 40))
	_death_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_sub = _shadowed(UIStyle.label("", "body", 17, UIStyle.MUTED))
	_death_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_box.add_child(_death_title)
	_death_box.add_child(_death_sub)
	_death_box.visible = false
	_hud.add_child(_death_box)

	# Hint panel, top centre.
	var hint_row := HBoxContainer.new()
	hint_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint_row.offset_top = 24
	hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(hint_row)
	_hint_panel = PanelContainer.new()
	_hint_panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.9), UIStyle.PANEL_BORDER, 10, 1, 16))
	_hint_panel.modulate.a = 0.0
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.add_child(_hint_panel)
	_hint_label = UIStyle.label("", "body", 17)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size.x = 520
	_hint_panel.add_child(_hint_label)


## Top centre: the boss's name and one segment per hit it can still take.
## Any node in the "boss" group with a `boss_name`, `hits_left()` and a
## `health_changed(hits_left, max_hits)` signal gets one.
func _build_boss_bar() -> void:
	var boss := get_tree().get_first_node_in_group("boss")
	if boss == null:
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	UIStyle.pin(box, Vector2(0.5, 0), Vector2(0, 24), Control.GROW_DIRECTION_BOTH)
	_hud.add_child(box)
	var name_l := _shadowed(UIStyle.caption(boss.boss_name, UIStyle.TEXT, 14))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_l)
	_boss_bar = _BossBar.new()
	_boss_bar.custom_minimum_size = Vector2(360, 12)
	_boss_bar.segments = boss.MAX_HITS
	_boss_bar.left = boss.hits_left()
	box.add_child(_boss_bar)
	boss.health_changed.connect(func(left: int, _max: int): _boss_bar.left = left)
	# Beaten: the caption says so, then the whole bar fades away.
	boss.defeated.connect(func():
		# Each boss can say how it ends ("stopped", "sunset"...); "stopped" if not.
		var how: String = boss.get("defeat_caption") if boss.get("defeat_caption") else "stopped"
		name_l.text = "%s  ·  %s" % [tr(boss.boss_name), tr(how)]
		name_l.add_theme_color_override("font_color", UIStyle.GOLD)
		var tw := box.create_tween()
		tw.tween_interval(2.5)
		tw.tween_property(box, "modulate:a", 0.0, 1.0))
	# Hints move down so they don't cover the bar.
	(_hint_panel.get_parent() as Control).offset_top = 84


## A soft dark outline keeps HUD text readable over bright scenery.
func _shadowed(l: Label) -> Label:
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08, 0.55))
	return l


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	# Fade the post-process in and out instead of popping.
	var target := 1.0 if TimeManager.is_rewinding else 0.0
	_fx_strength = move_toward(_fx_strength, target, delta * 5.0)
	var dying := TimeManager.is_frozen and not TimeManager.is_rewinding
	_death_fx = move_toward(_death_fx, 1.0 if dying else 0.0, delta * 3.0)
	_fx_mat.set_shader_parameter("strength", _fx_strength)
	_fx_mat.set_shader_parameter("death", _death_fx)
	_postfx.visible = _fx_strength > 0.001 or _death_fx > 0.001

	_time_label.text = UIStyle.time_text(GameState.run_time)
	if _shard:
		# Filled once it's yours, and blinking while Tick still has to land with it.
		var s := get_tree().get_first_node_in_group("shard") as TimeShard
		var got := s != null and (s.state == TimeShard.State.HOME or (s.state == TimeShard.State.CARRIED
				and fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.2))
		if got != _shard.on:
			_shard.on = got
	_meter.ratio = TimeManager.meter_ratio()
	_meter.active = TimeManager.is_rewinding
	_meter.locked = TimeManager.is_locked()
	# Caption: accent while rewinding, red while locked after running out.
	var cap_color := UIStyle.MUTED
	if TimeManager.is_rewinding:
		cap_color = UIStyle.ACCENT
	elif _meter.locked:
		cap_color = UIStyle.DANGER
	_rewind_caption.add_theme_color_override("font_color", cap_color)
	_rewind_caption.text = "Recharging" if TimeManager.cooldown > 0.0 else "Rewind"   # a caption: shown in capitals

	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		_view_label.text = "First person" if player.first_person else "Third person"
		_crosshair.visible = player.view_blend > 0.9

	_death_box.visible = dying
	if dying:
		var can_rewind := TimeManager.meter > 0.0 and TimeManager.frames_available > 0
		if TimeManager.cooldown > 0.0 and can_rewind:
			_death_title.text = "Rewind recharging"          # a heading: shown in capitals
		elif can_rewind:
			_death_title.text = tr("Hold %s to rewind") % UIStyle.key_for("rewind")
		else:
			_death_title.text = "Out of rewind"
		_death_sub.text = tr("Back to the last checkpoint in %.1f s") % maxf(TimeManager.death_timer, 0.0)

	if _hint_timer > 0.0:
		_hint_timer -= delta
	_hint_panel.modulate.a = move_toward(_hint_panel.modulate.a, 1.0 if _hint_timer > 0.0 else 0.0, delta * 4.0)


## Show the keys of what the player is using now: keyboard or controller.
func _refresh_keys() -> void:
	_view_key.set_text(UIStyle.key_for("toggle_view"))
	_rewind_key.set_text(tr("hold %s") % UIStyle.key_for("rewind"))


## A hint can name a key: "{sneak}" in its text becomes the key that action has
## right now, so the hint stays true after rebinding, and shows the button when
## a controller is in use. (Translated first: the French text has the same {...}.)
func _show_hint(text: String) -> void:
	text = tr(text)
	for action in Settings.DEFAULT_KEYS:
		text = text.replace("{%s}" % action, UIStyle.key_for(action))
	_hint_label.text = text
	_hint_timer = 3.0 + text.length() * 0.05


# ---------------------------------------------------------------- pause

func _unhandled_input(event: InputEvent) -> void:
	if _complete:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _pause:
			_resume()
		else:
			_open_pause()
	elif event is InputEventMouseButton and event.pressed and not get_tree().paused \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Clicking back into the window recaptures the mouse.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.visible = false
	_pause = PauseMenu.new()
	_pause.resume_requested.connect(_resume)
	add_child(_pause)


func _resume() -> void:
	if _pause:
		_pause.queue_free()
		_pause = null
	_hud.visible = true
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------- level complete

func _on_level_completed(time: float, best: float, new_best: bool) -> void:
	# Let the exit animation play (Tick goes through the ring, see
	# GoalPortal._exit), then half a second more before the screen comes up.
	await get_tree().create_timer(GoalPortal.EXIT_TIME + 0.5).timeout
	# The Echo and the Keeper of Dawn end the story: the first time, an
	# ending plays instead of this screen (see GameState.ending_after).
	var ending := GameState.ending_after(GameState.current_level)
	if ending != "":
		GameState.play_ending(ending)
		return
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _pause:
		_pause.queue_free()
		_pause = null
	_hud.visible = false
	_complete = LevelCompleteScreen.new()
	_complete.time = time
	_complete.best = best
	_complete.new_best = new_best
	_complete.title = GameState.level_name(level_title)
	add_child(_complete)


# ---------------------------------------------------------------- widgets

## The rewind bar: three segments, one per second of rewind.
class _RewindMeter extends Control:
	var ratio := 1.0:
		set(v):
			ratio = v
			queue_redraw()
	var active := false
	var locked := false:            ## after running out: drawn red and faded
		set(v):
			locked = v
			modulate.a = 0.55 if v else 1.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UIStyle.box(Color(0.03, 0.05, 0.1, 0.8), Color(1, 1, 1, 0.12), 3, 1, 0).draw(get_canvas_item(), r)
		var col := UIStyle.ACCENT.lightened(0.25) if active else UIStyle.ACCENT
		if ratio < 0.2 or locked:
			col = UIStyle.DANGER
		var fill := Rect2(2, 2, (size.x - 4) * ratio, size.y - 4)
		if fill.size.x > 0.5:
			UIStyle.box(col, Color(0, 0, 0, 0), 2, 0, 0).draw(get_canvas_item(), fill)
		for i in range(1, 3):
			var x := roundf(size.x * i / 3.0)
			draw_line(Vector2(x, 1), Vector2(x, size.y - 1), Color(0.03, 0.05, 0.1, 0.9), 2.0)


## The boss bar: one red segment per hit left. A segment that was just lost
## flashes white and fades out.
class _BossBar extends Control:
	var segments := 3
	var left := 3:
		set(v):
			if v < left:
				_flash = 1.0
			left = v
			queue_redraw()
	var _flash := 0.0

	func _process(delta: float) -> void:
		if _flash > 0.0:
			_flash = maxf(_flash - delta * 1.5, 0.0)
			queue_redraw()

	func _draw() -> void:
		var gap := 6.0
		var w := (size.x - gap * (segments - 1)) / segments
		for k in segments:
			var r := Rect2(k * (w + gap), 0, w, size.y)
			UIStyle.box(Color(0.03, 0.05, 0.1, 0.8), Color(1, 1, 1, 0.12), 3, 1, 0).draw(get_canvas_item(), r)
			var fill := r.grow(-2)
			if k < left:
				UIStyle.box(UIStyle.DANGER, Color(0, 0, 0, 0), 2, 0, 0).draw(get_canvas_item(), fill)
			elif k == left and _flash > 0.0:
				UIStyle.box(Color(1, 1, 1, _flash), Color(0, 0, 0, 0), 2, 0, 0).draw(get_canvas_item(), fill)


class _Dot extends Control:
	func _draw() -> void:
		draw_circle(Vector2(2, 2), 2.0, Color(1, 1, 1, 0.75))
