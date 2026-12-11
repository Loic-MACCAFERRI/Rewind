class_name Checkpoint
extends Area3D
## Touch it to save your progress in the level. If you die and don't rewind in
## time, the level reloads and you appear here, facing the checkpoint's -Z.
## Give each checkpoint in a level a higher `index` than the previous one.

@export var index := 1

const MAT_OFF := preload("res://materials/checkpoint_off.tres")
const MAT_ON := preload("res://materials/checkpoint_on.tres")

var active := false

@onready var flag: MeshInstance3D = $Flag
@onready var light: OmniLight3D = $Light


func _ready() -> void:
	add_to_group("checkpoint")
	body_entered.connect(_on_body_entered)
	set_active(false, false)


func _on_body_entered(body: Node) -> void:
	if body is Player and not body.dead and GameState.set_checkpoint(index):
		set_active(true, true)


func set_active(on: bool, with_sound: bool) -> void:
	active = on
	flag.material_override = MAT_ON if on else MAT_OFF
	light.visible = on
	if on and with_sound:
		Sfx.play("checkpoint")
		GameState.show_hint("Checkpoint reached")


func get_spawn_transform() -> Transform3D:
	return global_transform


func _process(delta: float) -> void:
	if active:
		flag.rotate_y(delta * 1.5)
