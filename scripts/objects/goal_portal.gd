class_name GoalPortal
extends Area3D
## The level exit, an "hour gate" (a door to the next moment). Step into it to
## finish the level.
##
## Finishing plays a short exit animation (EXIT_TIME seconds): Tick is drawn
## to the middle of the ring, lifted and spun as the ring speeds up, then
## vanishes into it in a flash of sparks. The timer stops the moment you touch
## the ring (the animation never costs you time), and the "Level complete"
## screen comes up half a second after the animation (GameUI waits for
## EXIT_TIME + 0.5).
##
## The round base is solid: you can stand on it. Its collision follows the
## portal's visibility, because bosses hide the exit in the arena until they
## are beaten (an invisible bump in the floor would trip you up).

const EXIT_TIME := 1.2         ## seconds from touching the ring to Tick being gone
const RING_HEIGHT := 1.75      ## where the middle of the ring is, above the base
const SPIN := 1.2              ## the ring's usual spin (radians per second)

## false: no solid base (the High Noon cutscene's gate, which opens where Tick
## already stands).
@export var solid := true

@onready var ring: Node3D = $Ring
@onready var _light: OmniLight3D = $Light

var _done := false
var _spin := SPIN
var _pulse := 1.0              ## extra ring size during the exit (1 = normal)
var _base_body: StaticBody3D


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if solid:
		_build_base_collision()


## A solid copy of the base's shape. The base is a cone cut flat at the top
## (1.8 m wide at the floor, 1.6 m at the top, 0.2 m high): its sides slope at
## 45 degrees, gentle enough for Tick to walk up (Player.floor_max_angle is
## 50), so he steps onto it instead of bumping into a ledge.
func _build_base_collision() -> void:
	var base := $Base as MeshInstance3D
	_base_body = StaticBody3D.new()
	_base_body.name = "BaseBody"
	var shape := CollisionShape3D.new()
	shape.shape = base.mesh.create_convex_shape()
	shape.transform = base.transform
	_base_body.add_child(shape)
	add_child(_base_body)
	visibility_changed.connect(_sync_base)
	_sync_base()


func _sync_base() -> void:
	# Layer 1 = the world (what the player walks on); 0 = nothing hits it.
	_base_body.collision_layer = 1 if is_visible_in_tree() else 0


func _on_body_entered(body: Node) -> void:
	if _done or not body is Player or body.dead:
		return
	_done = true
	Sfx.play("goal")
	GameState.complete_level()          # the timer stops now, not after the show
	_exit(body as Player)


func _process(delta: float) -> void:
	ring.rotate_y(delta * _spin)
	ring.scale = Vector3.ONE * _pulse * (1.0 + 0.04 * sin(Time.get_ticks_msec() * 0.004))


# ---------------------------------------------------------------- the exit

## Tick goes through the gate. The player's own movement is switched off for
## it (set_physics_process(false)), so tweens can move him freely: nothing
## else pushes him around, and gravity doesn't pull him back down.
func _exit(player: Player) -> void:
	player.locked = true
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	var pivot := player.body_pivot
	var centre := global_position
	var hover := centre + Vector3.UP * (RING_HEIGHT - 1.0)   # his middle at the ring's middle

	var t := create_tween().set_parallel()
	# 1. Drawn to the middle (0.25 s), then lifted into the ring (0.7 s)...
	t.tween_property(player, "global_position", Vector3(centre.x, player.global_position.y, centre.z), 0.25) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(player, "global_position", hover, 0.7).set_delay(0.25) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# ...spinning faster and faster (three turns),
	t.tween_property(pivot, "rotation:y", pivot.rotation.y + TAU * 3.0, 0.95) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# while the ring spins up and the light swells.
	t.tween_property(self, "_spin", 14.0, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(_light, "light_energy", 4.0, 0.95)
	# 2. Gone: he shrinks to nothing in a flash, and the ring gives a pop.
	t.tween_property(pivot, "scale", Vector3.ONE * 0.01, 0.2).set_delay(0.95) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(_flash.bind(hover + Vector3.UP * 0.9)).set_delay(1.05)
	t.tween_property(self, "_pulse", 1.25, 0.08).set_delay(1.05)
	t.tween_property(self, "_pulse", 1.0, 0.4).set_delay(1.13).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_property(_light, "light_energy", 2.0, 0.5).set_delay(1.05)
	t.tween_property(self, "_spin", SPIN * 3.0, 0.8).set_delay(1.05)


func _flash(at: Vector3) -> void:
	Sfx.play("checkpoint", -2.0, 0.0)
	ClockHall.burst(get_parent() as Node3D, at, Color(0.8, 0.55, 1.0), 50, 6.0, 0.08)
	_light.light_energy = 9.0
