extends Area2D
# A chunk of meat dropped when a predator dies. Edible, counts as meat in the
# player's diet. Drifts outward then slows to a gentle bob.

const Px := preload("res://PixelArt.gd")
const CELL := 2.0
const COLOR := Color(0.92, 0.32, 0.34)
const DARK := Color(0.60, 0.16, 0.20)

var radius := 6.0
var _t := 0.0
var _vel := Vector2.ZERO


func _ready() -> void:
	add_to_group("food")
	add_to_group("prey")
	add_to_group("meat")
	add_to_group("creature")
	z_index = 4
	_t = randf() * 10.0
	_vel = Vector2.RIGHT.rotated(randf() * TAU) * randf_range(40.0, 90.0)

	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius
	cs.shape = c
	add_child(cs)


func _process(delta: float) -> void:
	_t += delta
	position += _vel * delta
	_vel = _vel.lerp(Vector2.ZERO, clamp(delta * 2.5, 0.0, 1.0))
	queue_redraw()


func food_color() -> Color:
	return COLOR


func eaten() -> void:
	get_parent().spawn_burst(global_position, COLOR, 12)
	queue_free()


func _draw() -> void:
	var r := radius * (1.0 + sin(_t * 4.0) * 0.05)
	draw_circle(Vector2.ZERO, radius * 1.5, Color(COLOR.r, COLOR.g, COLOR.b, 0.12))
	Px.fill_ellipse(self, Vector2.ZERO, r, r * 0.85, CELL, COLOR)
	Px.square(self, Vector2(r * 0.2, -r * 0.2), CELL, DARK)
	Px.square(self, Vector2(-r * 0.3, r * 0.1), CELL, DARK)
	Px.square(self, Vector2(-r * 0.1, -r * 0.3), CELL, Color(1, 1, 1, 0.5))
