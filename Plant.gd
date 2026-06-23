class_name Plant
extends Area2D
# A static alien plant built from pixels — a glowing bulb with swaying tendrils
# made of small squares. Edible: scatters into pixels when eaten.

const Px := preload("res://PixelArt.gd")
const CELL := 2.0

var radius := 8.0

var _t := randf() * 10.0
var _hue := randf_range(0.25, 0.55)
var _petals := 6
var _petal_col: Color
var _tip_col: Color


func _ready() -> void:
	add_to_group("food")
	add_to_group("creature")
	z_index = 1
	_petals = 4 + randi() % 4
	_petal_col = Color.from_hsv(_hue, 0.6, 0.85)
	_tip_col = Color.from_hsv(_hue, 0.3, 1.0)
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius * 1.4
	cs.shape = c
	add_child(cs)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func food_color() -> Color:
	return _petal_col


func eaten() -> void:
	get_parent().spawn_burst(global_position, _petal_col, 14)
	queue_free()


func _draw() -> void:
	# Faint glow so plants twinkle at night.
	draw_circle(Vector2.ZERO, radius * 1.5, Color(_petal_col.r, _petal_col.g, _petal_col.b, 0.10))
	# Swaying tendrils, each a chain of squares fanning upward.
	for i in _petals:
		var spread := (float(i) - (_petals - 1) * 0.5) * 0.42
		var a := -PI / 2.0 + spread + sin(_t * 1.4 + i) * 0.18
		var dir := Vector2.RIGHT.rotated(a)
		Px.chain(self, dir * (radius * 0.4), dir, 4, CELL * 1.2, CELL * 1.5, radius * 0.5, _t + i, _petal_col)
		Px.square(self, dir * (radius * 1.8), CELL * 1.6, _tip_col)
	# Glowing bulb base.
	Px.fill_ellipse(self, Vector2.ZERO, radius * 0.7, radius * 0.7, CELL, Color.from_hsv(_hue, 0.7, 0.65))
	Px.square(self, Vector2(-radius * 0.2, -radius * 0.2), CELL, Color(1, 1, 1, 0.6))
