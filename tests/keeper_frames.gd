extends Node3D
## Films the Keeper turning the crank, to look at its arms frame by frame.
## Use Godot's Movie Maker, which saves every frame as a PNG at a fixed rate:
##   Godot --path . res://tests/keeper_frames.tscn --write-movie <folder>/f.png --fixed-fps 30 --quit-after 240 -- side
## The last word picks the camera: side (default), back (the cutscene's view)
## or hands (close on the bar). "fast" after it films the frenzy (frenzy 0.8).

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var view: String = args[0] if args.size() > 0 else "side"
	var hall := ClockHall.new()
	add_child(hall)
	if args.has("fast"):
		hall.frenzy = 0.8
	var cam := Camera3D.new()
	cam.environment = hall.environment
	cam.fov = 50
	add_child(cam)
	cam.current = true
	match view:
		"back":
			cam.position = Vector3(6.6, 4.2, 1.2)
			cam.look_at(Vector3(5.6, 2.2, -4.0))
		"hands":
			cam.position = Vector3(7.4, 3.8, -2.6)
			cam.look_at(Vector3(5.6, 2.4, -4.4))
		_:
			cam.position = Vector3(10.0, 3.2, -3.4)
			cam.look_at(Vector3(5.6, 2.2, -3.8))
