extends Control
## Title screen. Three "pages" share this scene: the main menu, the level
## select (WorldMap, a 3D map) and the settings page (SettingsMenu). Only one is shown
## at a time; the others are created when needed and freed when closed.

var _main: Control


func _ready() -> void:
	theme = UIStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_build_main()
	# Back from playing one of your own levels: straight to their list.
	if GameState.custom_return == "levels":
		GameState.custom_return = ""
		_open_levels()
	elif GameState.custom_return == "community":
		GameState.custom_return = ""
		_open_community()
	# Back from watching a cutscene again.
	elif GameState.open_cutscenes:
		GameState.open_cutscenes = false
		_open_cutscenes()
	# Back from a level of the game: straight to the map (GameState.goto_map).
	elif GameState.open_map:
		GameState.open_map = false
		_open_select(GameState.current_level)


func _build_main() -> void:
	_main = Control.new()
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main)
	_main.add_child(UIStyle.backdrop(true))

	# Illustration on the right half.
	var art := UITitleArt.new()
	art.anchor_left = 0.47
	art.anchor_right = 0.98
	art.anchor_top = 0.08
	art.anchor_bottom = 0.86
	art.offset_left = 0
	art.offset_right = 0
	art.offset_top = 0
	art.offset_bottom = 0
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main.add_child(art)

	# Left column: tagline, wordmark, menu.
	# It starts 104 px from the top, the same as its distance from the left
	# edge, so the corner margin is even and the Quit button keeps a clear gap
	# (about 60 px) above the key hints pinned to the bottom of the screen.
	var col := VBoxContainer.new()
	UIStyle.pin(col, Vector2(0, 0), Vector2(104, 104))
	col.add_theme_constant_override("separation", 0)
	_main.add_child(col)
	col.add_child(UIStyle.caption("A 3D platformer about three seconds", UIStyle.DIM, 14))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	col.add_child(gap)
	col.add_child(UILogo.new())
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 36
	col.add_child(gap2)

	var menu := VBoxContainer.new()
	# No extra space between entries: each button is already 56 px tall, which
	# leaves enough air around the text, and only one is highlighted at a time.
	menu.add_theme_constant_override("separation", 0)
	col.add_child(menu)

	var next := _first_unfinished_level()
	var play_label := "Play" if next == 0 else "Continue"
	var play := UIMenuButton.make(play_label, func(): _play(next))
	menu.add_child(play)
	menu.add_child(UIMenuButton.make("Level select", _open_select))
	# The level editor opens once the whole game is beaten; until then it's
	# shown greyed out, saying how to get it.
	var editor := UIMenuButton.make("Level editor", _open_levels)
	if not GameState.game_beaten():
		editor.disabled = true
		editor.focus_mode = Control.FOCUS_NONE
		editor.mouse_default_cursor_shape = Control.CURSOR_ARROW
		editor.text = "LEVEL EDITOR  ·  BEAT THE GAME TO UNLOCK"
		editor.add_theme_color_override("font_disabled_color", UIStyle.DIM)
		editor.add_theme_font_size_override("font_size", 16)
		editor.add_theme_stylebox_override("disabled", editor.get_theme_stylebox("normal"))
	menu.add_child(editor)
	# Anyone can play what others made; making and uploading needs the editor.
	menu.add_child(UIMenuButton.make("Community levels", _open_community))
	# Once there's something to watch again.
	if not CutsceneList.seen().is_empty():
		menu.add_child(UIMenuButton.make("Cutscenes", _open_cutscenes))
	menu.add_child(UIMenuButton.make("Settings", _open_settings))
	if OS.get_name() != "Web":
		menu.add_child(UIMenuButton.make("Quit", func(): get_tree().quit()))
	# With seven entries, each one gives up a little height to keep the gap above
	# the key hints.
	if menu.get_child_count() > 6:
		for b: Control in menu.get_children():
			b.custom_minimum_size.y = 49
	play.grab_focus.call_deferred()

	# Footer.
	var pairs := [["↑ ↓", "Navigate"], ["Enter", "Select"], ["Esc", "Back"]]
	if OS.is_debug_build():
		pairs.append(["F3", "Save editor"])   # debug builds only (running from the editor)
	var hints := UIStyle.footer_hints(pairs)
	UIStyle.pin(hints, Vector2(0, 1), Vector2(104, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	_main.add_child(hints)
	# The one version number (Project Settings > Application > Config >
	# Version): the launcher and the exported .exe read the same one, and the
	# GitHub release that carries a build is named after it ("v0.1").
	var version := UIStyle.label("v" + str(ProjectSettings.get_setting("application/config/version", "?")), "body", 14, UIStyle.DIM)
	UIStyle.pin(version, Vector2(1, 1), Vector2(-104, -40), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_main.add_child(version)


## Play: the very first time (nothing played yet, intro never seen), the
## opening cutscene comes first; it starts level 1-1 itself when it ends.
func _play(level: int) -> void:
	if not GameState.intro_seen and level == 0 and GameState.best_times.is_empty():
		get_tree().change_scene_to_file(GameState.INTRO_SCENE)
	else:
		GameState.start_level(level)


func _first_unfinished_level() -> int:
	for i in GameState.LEVELS.size():
		if GameState.is_unlocked(i) and not GameState.best_times.has(i):
			return i
	return 0


## The world map. `at`: the level Tick stands on (-1: the one it suggests).
func _open_select(at := -1) -> void:
	_main.visible = false
	var page := WorldMap.new()
	page.start_at = at
	add_child(page)
	page.closed.connect(_back_to_main)


func _open_community() -> void:
	_main.visible = false
	var page := CommunityPage.new()
	add_child(page)
	page.closed.connect(_back_to_main)


func _open_levels() -> void:
	_main.visible = false
	var page := LevelList.new()
	add_child(page)
	page.closed.connect(_back_to_main)


func _open_cutscenes() -> void:
	_main.visible = false
	var page := CutsceneList.new()
	add_child(page)
	page.closed.connect(func() -> void:
		page.queue_free()
		_back_to_main())


func _open_settings() -> void:
	_main.visible = false
	var page := SettingsMenu.new()
	add_child(page)
	page.closed.connect(_back_to_main)


## Debug save editor: F3 on the title page, only in debug builds.
func _open_debug() -> void:
	_main.visible = false
	var page := DebugMenu.new()
	add_child(page)
	page.closed.connect(_back_to_main)


func _unhandled_input(event: InputEvent) -> void:
	var f3: bool = event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_F3
	if f3 and OS.is_debug_build() and _main.visible:
		get_viewport().set_input_as_handled()
		_open_debug()


func _back_to_main() -> void:
	# Rebuild the page, so "Play" / "Continue" matches the progress (it may
	# have been cleared in the settings).
	_main.queue_free()
	_build_main()   # also puts the keyboard focus back on the first entry
