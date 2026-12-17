extends Node
## Global rewind clock (autoload "TimeManager").
##
## HOW IT WORKS
## Every physics frame (60 per second) happens in this order:
##   1. TimeManager._physics_process()  (priority -1000, runs FIRST)
##        - decides whether we are rewinding this frame
##        - if yes: every Rewindable pops its newest snapshot and applies it
##   2. All game objects run their own _physics_process()
##        - they call `rewindable.is_halted()` and skip their logic while rewinding
##   3. _Recorder._physics_process()     (priority +1000, runs LAST)
##        - if not rewinding: every Rewindable pushes a snapshot of its state
##
## Because snapshots are popped while rewinding, releasing SHIFT simply means we
## start pushing new snapshots from wherever we stopped: the "future" is discarded
## automatically.
##
## DEATH
## When the player dies the world FREEZES (nothing records or moves) and a
## countdown starts. Holding rewind during the countdown undoes the death; if the
## countdown runs out, the level reloads from the last checkpoint.
## The rewind only ever runs while the key is held: let go and it stops on that
## very frame, even right after undoing a death.
##
## RUNNING OUT
## When the meter (or the recorded history) runs dry mid-rewind, the rewind is
## cut and LOCKED: you can't rewind again until EXHAUSTED_COOLDOWN has passed AND
## you have let go of the key. Without this, the meter would refill a sliver on
## the next frame, the still-held key would rewind one more frame, empty it again,
## and so on: you would hover half-inside the rewind forever.

signal rewind_started
signal rewind_stopped
signal player_died
signal player_revived

const MAX_FRAMES := 180              ## 3 seconds at 60 fps (size of every ring buffer)
const METER_MAX := 3.0               ## seconds of rewind when the meter is full
const METER_REFILL_PER_SECOND := 0.5 ## meter seconds regained per real second (slow on purpose)
const DEATH_WAIT := 3.0              ## seconds the player has to rewind after dying
const EXHAUSTED_COOLDOWN := 1.0     ## seconds you must wait after using up the meter

var enabled := false        ## true only while a level is running
var is_rewinding := false   ## true during frames in which snapshots are being played back
var is_frozen := false      ## true while the player is dead (world paused)
var meter := METER_MAX      ## remaining rewind "fuel" in seconds
var frames_available := 0   ## how many frames of history we can still rewind
var death_timer := 0.0
var cooldown := 0.0         ## > 0 while rewinding is locked after running out

var _need_release := false  ## true until the rewind key is let go after running out
## Frames of FORCED rewind still to play (see pull_back): the Keeper of Dawn
## drags Tick back in time, whether he holds the key or not.
var pull_frames := 0

var _rewindables: Array = []   # Array[Rewindable]; untyped to avoid load-order issues


# A tiny helper node whose only job is to run at the END of each physics frame.
class _Recorder extends Node:
	func _physics_process(_delta: float) -> void:
		TimeManager._record_all()


func _ready() -> void:
	process_physics_priority = -1000
	var recorder := _Recorder.new()
	recorder.name = "Recorder"
	recorder.process_physics_priority = 1000
	add_child(recorder)


# ---------------------------------------------------------------- registration

func register(r: Node) -> void:
	if not _rewindables.has(r):
		_rewindables.append(r)


func unregister(r: Node) -> void:
	_rewindables.erase(r)


## Called by Level._ready(): fresh history, full meter.
func begin_level() -> void:
	enabled = true
	is_rewinding = false
	is_frozen = false
	meter = METER_MAX
	frames_available = 0
	death_timer = 0.0
	cooldown = 0.0
	_need_release = false
	pull_frames = 0
	for r in _rewindables:
		r.clear_history()


func end_level() -> void:
	if is_rewinding:
		is_rewinding = false
		rewind_stopped.emit()
	enabled = false
	is_frozen = false
	pull_frames = 0


# ---------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	if not enabled:
		return

	var pressed := Input.is_action_pressed("rewind")
	if _need_release and not pressed:
		_need_release = false
	cooldown = maxf(cooldown - delta, 0.0)

	# A forced rewind (pull_back) comes first: it plays whatever the keys say,
	# and costs no meter (it's done TO Tick, not by him).
	if pull_frames > 0 and frames_available > 0 and not is_frozen:
		pull_frames -= 1
		if not is_rewinding:
			is_rewinding = true
			rewind_started.emit()
		_step_back()
		return
	pull_frames = 0

	var wants := pressed and not is_locked()
	var can := frames_available > 0 and meter > 0.0

	if wants and can:
		if not is_rewinding:
			is_rewinding = true
			rewind_started.emit()
		_step_back()
		meter = maxf(meter - delta, 0.0)
		if meter <= 0.0 or frames_available <= 0:
			_exhaust()
	else:
		if is_rewinding:
			is_rewinding = false
			rewind_stopped.emit()
		if is_frozen:
			death_timer -= delta
			if death_timer <= 0.0:
				enabled = false
				GameState.respawn_at_checkpoint()
		else:
			meter = minf(meter + METER_REFILL_PER_SECOND * delta, METER_MAX)


## Out of meter or history: kick the player out of the rewind and lock it.
func _exhaust() -> void:
	is_rewinding = false
	cooldown = EXHAUSTED_COOLDOWN
	_need_release = true
	rewind_stopped.emit()


## True while rewinding is blocked after running out (cooling down, or the key
## hasn't been released yet).
func is_locked() -> bool:
	return cooldown > 0.0 or _need_release


func _step_back() -> void:
	frames_available -= 1
	for r in _rewindables:
		r.rewind_step()


func _record_all() -> void:
	if not enabled or is_rewinding or is_frozen:
		return
	for r in _rewindables:
		r.record()
	frames_available = mini(frames_available + 1, MAX_FRAMES)


# ---------------------------------------------------------------- forced rewind

## Rewind the world by `frames` (as far as the history goes), as if the key
## were held, but without the key and without using the meter. Used by the
## Keeper of Dawn, World 7's boss, who turns the clock backwards. Everything
## that follows the rewind (the screen effect, the sound, Rewindables, gold
## ignoring it) works exactly as for a normal rewind, because it IS one: the
## same is_rewinding, the same signals, the same _step_back().
func pull_back(frames: int) -> void:
	if enabled:
		pull_frames = maxi(pull_frames, frames)


## True while a forced rewind is playing.
func is_pulled() -> bool:
	return pull_frames > 0 and is_rewinding


# ---------------------------------------------------------------- player hooks

func notify_player_died() -> void:
	is_frozen = true
	# If there is nothing to rewind with, don't make the player wait long.
	death_timer = DEATH_WAIT if (meter > 0.1 and frames_available > 0) else 1.0
	player_died.emit()


func notify_player_revived() -> void:
	if not is_frozen:
		return
	is_frozen = false
	player_revived.emit()


## 0..1, handy for UI.
func meter_ratio() -> float:
	return meter / METER_MAX
