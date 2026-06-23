extends Node2D
# A horned predator. Slow, but it chases and RAMS the player (a frontal hit
# costs the player a life). It turns slowly, so the player can swim behind it
# and BITE its back 3 times to kill it — on death it bursts into 3 meat chunks.

const Px := preload("res://PixelArt.gd")
const CELL := 2.0

const BODY_COL := Color(0.45, 0.18, 0.30)
const BODY_HOT := Color(0.95, 0.45, 0.45)
const HORN_COL := Color(0.90, 0.86, 0.80)
const SPOT_COL := Color(0.20, 0.06, 0.12)
const MEAT_COL := Color(0.92, 0.32, 0.34)

const SPEED := 26.0
const RAM_SPEED := 84.0
const TURN_RATE := 1.1          # radians/sec — deliberately slow

var bounds := Rect2()
var radius := 14.0

var _t := 0.0
var _face := Vector2.RIGHT
var _bites := 3
var _hit_cd := 0.0
var _bite_cd := 0.0
var _flash := 0.0
var _ramming := false
var _motes: CPUParticles2D


func _ready() -> void:
	add_to_group("predator")
	add_to_group("creature")
	z_index = 6
	_t = randf() * 10.0
	_face = Vector2.RIGHT.rotated(randf() * TAU)

	_motes = CPUParticles2D.new()
	_motes.texture = get_parent().square_tex
	_motes.z_index = -1
	_motes.amount = 8
	_motes.lifetime = 1.4
	_motes.preprocess = 1.4
	_motes.spread = 180.0
	_motes.initial_velocity_min = 3.0
	_motes.initial_velocity_max = 9.0
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = radius
	var grad := Gradient.new()
	grad.set_color(0, Color(0.8, 0.3, 0.4, 0.6))
	grad.set_color(1, Color(0.8, 0.3, 0.4, 0.0))
	_motes.color_ramp = grad
	add_child(_motes)


func _process(delta: float) -> void:
	_t += delta
	_hit_cd = max(_hit_cd - delta, 0.0)
	_bite_cd = max(_bite_cd - delta, 0.0)
	_flash = max(_flash - delta, 0.0)

	var pl := get_tree().get_first_node_in_group("player") as Node2D
	if pl == null:
		queue_redraw()
		return

	var to := pl.global_position - global_position
	var dist := to.length()
	var tdir := to / maxf(dist, 0.001)

	# Turn slowly toward the player.
	var cur := _face.angle()
	var da := wrapf(tdir.angle() - cur, -PI, PI)
	cur += clamp(da, -TURN_RATE * delta, TURN_RATE * delta)
	_face = Vector2.RIGHT.rotated(cur)

	# Lunge if it is facing the player and within range.
	var aligned := _face.dot(tdir)
	_ramming = aligned > 0.7 and dist < 230.0
	var spd := RAM_SPEED if _ramming else SPEED
	position += _face * spd * delta * scale.x

	if bounds.size != Vector2.ZERO:
		position.x = clamp(position.x, bounds.position.x + radius, bounds.position.x + bounds.size.x - radius)
		position.y = clamp(position.y, bounds.position.y + radius, bounds.position.y + bounds.size.y - radius)

	# Contact: front of predator hurts the player; the player biting its back hurts it.
	var pr: float = pl.radius
	var contact := radius * scale.x + pr * 0.55
	if dist < contact:
		var front := tdir.dot(_face)         # +1 player in front, -1 behind
		if front > 0.25 and _hit_cd <= 0.0:
			pl.take_hit(_face)
			_hit_cd = 1.3
			position -= _face * 6.0
		elif front < -0.1 and _bite_cd <= 0.0:
			_take_bite(tdir)
			_bite_cd = 0.45

	queue_redraw()


func _take_bite(toward_player: Vector2) -> void:
	_bites -= 1
	_flash = 0.18
	position -= toward_player * 8.0          # lurch away from the bite
	get_parent().spawn_burst(global_position, MEAT_COL, 8)
	if _bites <= 0:
		_die()


func _die() -> void:
	var main := get_parent()
	for i in 3:
		main.spawn_meat(global_position + Vector2.RIGHT.rotated(randf() * TAU) * radius * 0.8)
	main.spawn_burst(global_position, MEAT_COL, 30)
	queue_free()


func _draw() -> void:
	var t := _t
	var perp := Vector2(-_face.y, _face.x)
	var body := BODY_HOT if _flash > 0.0 else BODY_COL
	var r := radius * (1.0 + sin(t * 2.5) * 0.04)

	draw_circle(Vector2.ZERO, radius * 1.6, Color(0.8, 0.2, 0.2, 0.10))

	# Legs paddling along the sides.
	for s: float in [-1.0, 1.0]:
		var ld := (-_face * 0.3 + perp * s).normalized()
		Px.chain(self, perp * (s * r * 0.6), ld, 3, CELL * 1.4, CELL * 1.6, radius * 0.5, t + s, body)

	# Bulky body.
	Px.fill_ellipse(self, Vector2.ZERO, r, r * 0.88, CELL, body)
	Px.square(self, -_face * r * 0.4, CELL * 1.6, SPOT_COL)
	Px.square(self, -_face * r * 0.4 + perp * r * 0.3, CELL, SPOT_COL)

	# Two forward-pointing horns.
	for s: float in [-1.0, 1.0]:
		var hb := _face * (r * 0.7) + perp * (s * r * 0.42)
		var hd := (_face + perp * (s * 0.45)).normalized()
		Px.chain(self, hb, hd, 3, CELL * 1.3, CELL * 2.2, 0.0, 0.0, HORN_COL)
		Px.square(self, hb + hd * (CELL * 3.2), CELL * 1.5, HORN_COL)

	# Angry little eyes near the front.
	for s: float in [-1.0, 1.0]:
		var e := _face * (r * 0.4) + perp * (s * r * 0.28)
		Px.square(self, e, CELL * 1.4, Color(1.0, 0.85, 0.2))
		Px.square(self, e + _face * (CELL * 0.6), CELL, Color(0.25, 0.0, 0.0))
