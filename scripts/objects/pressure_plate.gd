class_name PressurePlate
extends Area3D
## Pressed while the player or a box stands on it.
## Doors read `is_pressed`. The plate itself has no history: its state is derived
## every frame from what is standing on it, so it is automatically correct after
## a rewind (bodies are rewound, so the plate follows).

signal changed(pressed: bool)

const MAT_IDLE := preload("res://materials/interactive.tres")
const MAT_LIT := preload("res://materials/interactive_light.tres")

var is_pressed := false
var _idle: Material = MAT_IDLE      ## the top's look when nothing stands on it...
var _lit: Material = MAT_LIT        ## ...and when pressed (a world can change both: restyle())

@onready var top: MeshInstance3D = $Top


func _ready() -> void:
	add_to_group("pressure_plate")


## A world's own look (see Scenery): the top when idle and when pressed, and the
## ring it sits in.
func restyle(idle: Material, lit: Material, base: Material) -> void:
	_idle = idle
	_lit = lit
	top.material_override = _lit if is_pressed else _idle
	($Base as MeshInstance3D).set_surface_override_material(0, base)


func _physics_process(_delta: float) -> void:
	var pressed := false
	for b in get_overlapping_bodies():
		if b.is_in_group("presses_plates"):
			pressed = true
			break
	if pressed != is_pressed:
		is_pressed = pressed
		top.material_override = _lit if pressed else _idle
		if not TimeManager.is_rewinding:
			Sfx.play_at("plate_down" if pressed else "plate_up", global_position)
		changed.emit(pressed)
	top.position.y = lerpf(top.position.y, 0.03 if is_pressed else 0.1, 0.4)
