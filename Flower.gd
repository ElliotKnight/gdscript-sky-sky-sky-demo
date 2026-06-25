extends Area2D
# A small edible green alien flower growing on a plant cell. Eating one gives
# the player a bite of plant food; the parent cell stays put until it drifts
# off-screen. Each flower is unique: petal count, size, hue and gentle sway.

const Px := preload("res://PixelArt.gd")
const CELL := 2.0

var radius := 9.0

var _t := 0.0
var _petals := 5
var _petal_col: Color
var _tip_col: Color
var _core_col: Color
var _spin := 0.0
var _phase := 0.0


func _ready() -> void:
	add_to_group("food")
	add_to_group("flower")
	z_index = 3
	_t = randf() * 10.0
	_phase = randf() * TAU
	_petals = 4 + randi() % 3                       # 4..6
	radius = randf_range(7.0, 11.0)
	var hue := randf_range(0.28, 0.40)              # greens
	_petal_col = Color.from_hsv(hue, randf_range(0.55, 0.75), randf_range(0.80, 0.95))
	_tip_col = Color.from_hsv(maxf(hue - 0.04, 0.0), 0.45, 1.0)
	_core_col = Color.from_hsv(randf_range(0.18, 0.26), 0.55, 1.0)   # pale lime core
	_spin = randf_range(-0.5, 0.5)

	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius * 1.2
	cs.shape = c
	add_child(cs)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func food_color() -> Color:
	return _petal_col


func eaten() -> void:
	var cell := get_parent()
	if cell and cell.has_method("burst_at"):
		cell.burst_at(global_position, _petal_col, 12)
	queue_free()


func _draw() -> void:
	var t := _t
	var rot := _spin + sin(t * 1.3 + _phase) * 0.12
	var br := radius * (1.0 + sin(t * 2.5 + _phase) * 0.06)

	# Faint bioluminescent glow.
	draw_circle(Vector2.ZERO, radius * 1.5, Color(_petal_col.r, _petal_col.g, _petal_col.b, 0.14))

	# Petals fanned around the core, each with a brighter tip.
	for i in _petals:
		var a := rot + TAU * float(i) / float(_petals)
		var dir := Vector2.RIGHT.rotated(a)
		Px.fill_ellipse(self, dir * (br * 0.7), br * 0.5, br * 0.32, CELL, _petal_col)
		Px.square(self, dir * (br * 1.15), CELL * 1.4, _tip_col)

	# Glowing core.
	Px.fill_ellipse(self, Vector2.ZERO, br * 0.45, br * 0.45, CELL, _core_col)
	Px.square(self, Vector2(-br * 0.12, -br * 0.12), CELL, Color(1, 1, 1, 0.8))
