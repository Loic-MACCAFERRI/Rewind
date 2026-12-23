class_name MemoryScene
extends LevelCutscene
## A memory: a short cutscene (about 15 seconds) partway through a world. Tick
## remembers one small thing about the Keeper of Dawn, who built him.
##
## There's one per world, and together they're one story, told so that the last
## fight hurts: before you find out what the Keeper did, you know how it was
## with him. They never say who broke the clock. And two of them are promises
## that the true ending keeps: "Tomorrow" (Come. Let's watch it together.)
## and "Good night, little one" (Good morning, Tick.).
##
## Each memory is a small script of its own (memory_*.gd) that only overrides
## _remember(). They're short on purpose: they interrupt a level you came to
## play. This base fades in and out of the hall (MemoryHall, the same one as in
## Tick's story), built far above the level where nothing of it can show.

const MEMORY_AT := Vector3(0, 3000, 0)

var _hall: MemoryHall
var _beat := 0.0


func _setup() -> void:
	_hall = MemoryHall.new()
	_hall.position = MEMORY_AT
	add_child(_hall)


func _run() -> void:
	Sfx.play_music(self, "memory")       # the Keeper's lullaby, on a music box
	_show_hall(true)
	_fade(_screen.black, 0.0, 1.0)
	if not await _remember(): return
	await _fade(_screen.black, 1.0, 0.7)
	if _done: return
	if GameState.replaying != "":          # watched from the title screen: no level to go back to
		_finish()
		return
	# Back in the level, straight behind Tick.
	_stop_dolly()
	Sfx.play_music(self, "")
	_show_hall(false)
	_cam.fov = _player.camera.fov
	_cam_xf = _player.camera.global_transform
	_fade(_screen.black, 0.0, 0.6)
	_screen.open_bars(0.6)
	if not await _wait(0.6): return
	_finish()


## The memory itself. Returns false if it was skipped. Override it.
func _remember() -> bool:
	return not _done


func _cleanup() -> void:
	Sfx.play_music(self, "")
	_show_hall(false)


## The Great Clock ticks, slowly and softly, through every memory.
func _process(delta: float) -> void:
	if not _done and _hall.visible and _hall.gears.running:
		_beat -= delta
		if _beat <= 0.0:
			_beat = 1.0
			Sfx.play("tick", -16.0, 0.0)
	super(delta)


func _show_hall(on: bool) -> void:
	_hall.visible = on
	if _sun:
		_sun.visible = not on
	_cam.environment = _hall.faded if on else null


## _dolly, in the hall's own coordinates.
func _pan(from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3, time: float) -> void:
	_dolly(MEMORY_AT + from, MEMORY_AT + from_look, MEMORY_AT + to, MEMORY_AT + to_look, time)
