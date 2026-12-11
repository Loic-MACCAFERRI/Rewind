@tool
class_name HintTrigger
extends Area3D
## Invisible box: when the player walks in, a tutorial message appears on the HUD.

@export var size := Vector3(4, 3, 2):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export_multiline var text := ""
@export var once := true

var _shown := false


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)


func _build() -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	$CollisionShape3D.shape = shape
	$CollisionShape3D.position.y = size.y * 0.5


func _on_body_entered(body: Node) -> void:
	if body is Player and not (once and _shown):
		_shown = true
		GameState.show_hint(text)
