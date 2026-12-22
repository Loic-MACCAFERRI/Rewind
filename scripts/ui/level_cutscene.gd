class_name LevelCutscene
extends Node3D
## The base for every story cutscene that plays INSIDE a level, with the real
## Tick and the real level around him: Tick's story (1-1), the Regulator's
## introduction (World 1's boss) and the arrival at High Noon (2-1).
##
## Playing inside the level (instead of in a scene of its own, like the
## opening) means a cutscene can end without any cut: its camera glides into
## the player's own camera, the letterbox bars slide away, and you're playing.
##
## What this base does, so each cutscene only has to tell its story:
##   - holds the game still: Tick is `locked` (no keys, no mouse), the HUD is
##     hidden, the level timer is stopped, and the TimeManager is off (no
##     rewind, no recording);
##   - gives a camera (`_cam`, placed from `_cam_xf` every frame, plus a shake)
##     and the letterbox screen (`_screen`: subtitles, white and black fades);
##   - small timeline helpers: _say, _wait, _fade, _dolly, _look, _hand_over;
##   - Esc or Enter skips; _finish() gives everything back, also when skipped.
##
## How to write one: extend this class, override _setup() to build what the
## story needs, _run() for the timeline itself, and _cleanup() to put the
## level back the way the game expects it. In _run(), every `await` of
## _say / _wait returns false once the cutscene was skipped: stop right there
## (`if not await _say(...): return`), because _finish() has already run.
##
## Who starts it: Level._ready() adds the level's cutscene on a fresh start
## (see "story" in GameState.LEVELS), unless it's already been seen.

signal finished

var hint := ""            ## the level's intro hint, shown once you can play
var story_id := ""        ## remembered as seen when it ends ("" = not remembered)

var _level: Node
var _player: Player
var _anim: TickAnimator
var _screen: CutsceneScreen
var _cam: Camera3D
var _cam_xf := Transform3D()       ## where the camera would be without the shake
var _shake := 0.0                  ## how hard the camera shakes (metres)
var _hidden: Array[CanvasLayer] = []   ## the level's HUD layers, hidden until the hand-over
var _sun: DirectionalLight3D       ## the level's sun (may be null)
var _scenery: Scenery              ## the level's landscape (may be null)
var _move: Tween                  ## the camera's current glide (see _dolly)
var _done := false


func _ready() -> void:
	_level = get_parent()
	_player = _level.get("player") as Player
	if _player == null:
		queue_free()
		return
	_anim = _player.animator
	# Hold the game still (see the class comment).
	_player.locked = true
	GameState.timer_running = false
	TimeManager.enabled = false
	for c in _level.get_children():
		if c is CanvasLayer and c.visible:
			c.visible = false
			_hidden.append(c)
	_sun = _level.get_node_or_null("Sun") as DirectionalLight3D
	_scenery = _level.get_node_or_null("Scenery") as Scenery

	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 700
	add_child(_cam)
	_cam.current = true
	_cam_xf = _player.camera.global_transform
	_screen = CutsceneScreen.new()
	add_child(_screen)
	_setup()
	_run()


## Build what the story needs (props, lights, starting camera). Override it.
func _setup() -> void:
	pass


## The timeline. Override it (it's a coroutine: it awaits lines and waits).
func _run() -> void:
	pass


## Put the level back the way the game expects it. Override it. Runs once,
## when the cutscene ends or is skipped.
func _cleanup() -> void:
	pass


# ================================================================= timeline helpers

## Show a line of narration and wait while it's read. Returns false if the
## cutscene was skipped meanwhile (the caller then stops).
func _say(text: String, hold: float) -> bool:
	await _screen.say(text, hold)
	return not _done


func _wait(seconds: float) -> bool:
	await get_tree().create_timer(seconds).timeout
	return not _done


func _fade(rect: ColorRect, alpha: float, time: float) -> void:
	await _screen.fade(rect, alpha, time)


## Glide the camera from one view to another (eased), looking at a point.
## Not awaited by itself: the lines go on while the camera moves.
func _dolly(from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3, time: float) -> void:
	_cam_xf = _look(from, from_look)
	_stop_dolly()                 # one camera move at a time
	_move = create_tween()
	_move.tween_method(_dolly_step.bind(from, from_look, to, to_look), 0.0, 1.0, time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Drop the current glide, so the camera can be put somewhere else. (One that
## outlasts its lines would drag the camera straight back.)
func _stop_dolly() -> void:
	if _move:
		_move.kill()


func _dolly_step(k: float, from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3) -> void:
	if not _done:
		_cam_xf = _look(from.lerp(to, k), from_look.lerp(to_look, k))


## A camera at `from`, looking at `at`.
func _look(from: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis(), from).looking_at(at, Vector3.UP)


## The end: glide into the player's own camera while the bars slide away,
## then give the game back.
func _hand_over(time := 2.4) -> void:
	if GameState.replaying != "":        # watched from the title screen: nothing to hand over
		await _fade(_screen.black, 1.0, 0.8)
		_finish()
		return
	var from := _cam_xf
	var glide := create_tween().set_parallel()
	glide.tween_method(_glide_step.bind(from), 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	glide.tween_property(_cam, "fov", _player.camera.fov, time).from(_cam.fov)
	_screen.open_bars(time * 0.85)
	if not await _wait(time): return
	_finish()


## The last glide: from `from` to wherever the player's camera is right now.
func _glide_step(k: float, from: Transform3D) -> void:
	if not _done:
		_cam_xf = from.interpolate_with(_player.camera.global_transform, k)


## Give the game back: the level as it should be (_cleanup), the player's
## camera and controls, the HUD, the timer (from zero) and a full rewind.
## Also what skipping does.
func _finish() -> void:
	if _done:
		return
	_done = true
	_cleanup()
	if GameState.end_replay():
		finished.emit()
		return
	_player.camera.current = true
	_player.locked = false
	_player.auto_walk = Vector3.ZERO
	for c in _hidden:
		c.visible = true
	TimeManager.begin_level()           # fresh history, full meter, rewind on
	GameState.run_time = 0.0
	GameState.timer_running = true
	if story_id != "":
		GameState.mark_story_seen(story_id)
	if hint != "":
		GameState.show_hint(hint)
	finished.emit()
	queue_free()


## Esc or Enter skips. (_input, not _unhandled_input: we must see the key
## before the pause menu does.)
func _input(event: InputEvent) -> void:
	if _done:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


## Place the camera, with the shake on top. A cutscene that overrides
## _process must call super._process(delta).
func _process(_delta: float) -> void:
	if _done:
		return
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake
	_cam.global_transform = _cam_xf.translated_local(jolt)


## Walk Tick (the real player) in a direction, at a fraction of his top
## speed, for `time` seconds. He keeps his footing and his walk animation,
## since it's the player's own movement doing it (Player.auto_walk).
func _walk_player(dir: Vector3, speed: float, time: float) -> void:
	_player.auto_walk = Vector3(dir.x, 0.0, dir.z).normalized() * speed
	if await _wait(time):
		_player.auto_walk = Vector3.ZERO
