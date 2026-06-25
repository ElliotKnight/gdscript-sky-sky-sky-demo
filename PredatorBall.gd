extends Area2D
# An edible ball attached to a predator (its back, or — from level 2 — its
# front too). Counts as meat, like a dropped chunk. Eating it tells the parent
# predator which part went, so it can track being half- or fully-eaten.

const Px := preload("res://PixelArt.gd")
const CELL := 2.0

var radius := 7.0
var color := Color(0.95, 0.46, 0.52)
var predator: Node2D            # set by the predator that owns this part

var _t := 0.0


func _ready() -> void:
	add_to_group("food")
	add_to_group("prey")        # makes the player count it as meat
	add_to_group("meat")        # makes Main skip respawning it as prey
	add_to_group("creature")
	z_index = 7
	_t = randf() * 10.0

	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius
	cs.shape = c
	add_child(cs)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func food_color() -> Color:
	return color


func eaten() -> void:
	if is_instance_valid(predator):
		var main := predator.get_parent()
		if main and main.has_method("spawn_burst"):
			main.spawn_burst(global_position, color, 12)
		if predator.has_method("part_eaten"):
			predator.part_eaten(self)
	queue_free()


func _draw() -> void:
	var r := radius * (1.0 + sin(_t * 4.0) * 0.06)
	draw_circle(Vector2.ZERO, radius * 1.7, Color(color.r, color.g, color.b, 0.14))
	Px.fill_ellipse(self, Vector2.ZERO, r, r * 0.9, CELL, color)
	Px.square(self, Vector2(-r * 0.25, -r * 0.25), CELL, Color(1, 1, 1, 0.6))
	Px.square(self, Vector2(r * 0.2, r * 0.15), CELL, Color(color.r * 0.6, color.g * 0.5, color.b * 0.5))
