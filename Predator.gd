extends Node2D
# A horned predator. Slow, and docile by default; it only chases and RAMS the
# player (a frontal hit costs a life) when the player strays close.
#
# It carries an edible ball on its BACK (counts as meat). The player can swim
# behind it, eat the ball, and leave — the front is not edible and still bites.
# From level 2 the predator is TAMED: it can no longer hurt the player, and a
# second edible ball appears on its FRONT, so the whole thing can be eaten.

const Px := preload("res://PixelArt.gd")
const BallScene := preload("res://PredatorBall.gd")
const CELL := 2.0

const BODY_COL := Color(0.45, 0.18, 0.30)
const BODY_HOT := Color(0.95, 0.45, 0.45)
const HORN_COL := Color(0.90, 0.86, 0.80)
const SPOT_COL := Color(0.20, 0.06, 0.12)
const MEAT_COL := Color(0.92, 0.32, 0.34)

const SPEED := 17.0             # slow cruise while hunting
const RAM_SPEED := 56.0         # lunge speed (was a much faster 84)
const WANDER_SPEED := 11.0      # gentle drift when it has lost interest
const TURN_RATE := 0.8          # radians/sec while hunting — sluggish
const WANDER_TURN := 0.45       # even slower turning while wandering

const AGGRO_RADIUS := 240.0     # only notices the player within this range
const INTEREST_TIME := 6.0      # gives up the hunt if it lands no hit in this long
const BORED_TIME := 9.0         # then ignores the player entirely for this long

var bounds := Rect2()
var radius := 14.0

var _t := 0.0
var _face := Vector2.RIGHT
var _hit_cd := 0.0
var _flash := 0.0
var _ramming := false
var _harmless := false          # from level 2 it can no longer hurt the player
var _interest := 0.0            # remaining hunting drive (s); > 0 means hunting
var _bored := 0.0               # cooldown after giving up; > 0 means ignoring player
var _wander := Vector2.RIGHT    # gentle drift heading when not hunting
var _wander_cd := 0.0
var _back_food: Area2D          # edible ball on the back (always present)
var _front_food: Area2D         # edible ball on the front (appears at level 2)
var _back_eaten := false
var _front_eaten := false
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

	# Faint deep-red bloom — the hot-red accent of the palette, on the dark deep.
	add_child(Px.glow_sprite(radius * 1.7, Color(0.85, 0.28, 0.34, 0.32), -2))

	# The edible ball on its back.
	_back_food = _spawn_food_part(Color(0.96, 0.47, 0.53))


func _process(delta: float) -> void:
	_t += delta
	_hit_cd = max(_hit_cd - delta, 0.0)
	_flash = max(_flash - delta, 0.0)
	if _bored > 0.0:
		_bored = max(_bored - delta, 0.0)

	var pl := get_tree().get_first_node_in_group("player") as Node2D
	if pl == null:
		queue_redraw()
		return

	var to := pl.global_position - global_position
	var dist := to.length()
	var tdir := to / maxf(dist, 0.001)

	# From level 2 the predator is tamed: harmless, and its front becomes edible.
	_harmless = int(pl.level) >= 2
	if _harmless and _front_food == null and not _front_eaten:
		_front_food = _spawn_food_part(Color(0.98, 0.56, 0.42))

	if _harmless:
		# Tamed: it just drifts, ignoring the player.
		_ramming = false
		_wander_drift(delta)
	else:
		# Decide whether it's hunting. It only takes an interest in a nearby
		# player, and only if it isn't bored. Once hunting, its drive ticks down —
		# if it can't land a hit before INTEREST_TIME runs out, it gives up and
		# wanders off, ignoring the player for a while.
		var hunting := _interest > 0.0
		if hunting:
			_interest = max(_interest - delta, 0.0)
			if _interest <= 0.0:
				_bored = BORED_TIME
				hunting = false
		elif _bored <= 0.0 and dist < AGGRO_RADIUS:
			_interest = INTEREST_TIME
			hunting = true

		if hunting:
			# Turn slowly toward the player and chase, lunging when lined up.
			var cur := _face.angle()
			var da := wrapf(tdir.angle() - cur, -PI, PI)
			cur += clamp(da, -TURN_RATE * delta, TURN_RATE * delta)
			_face = Vector2.RIGHT.rotated(cur)
			var aligned := _face.dot(tdir)
			_ramming = aligned > 0.8 and dist < 200.0
			var spd := RAM_SPEED if _ramming else SPEED
			position += _face * spd * delta * scale.x
		else:
			_ramming = false
			_wander_drift(delta)

	if bounds.size != Vector2.ZERO:
		position.x = clamp(position.x, bounds.position.x + radius, bounds.position.x + bounds.size.x - radius)
		position.y = clamp(position.y, bounds.position.y + radius, bounds.position.y + bounds.size.y - radius)

	# Solid plant cells block it too (nothing passes through them).
	for n in get_tree().get_nodes_in_group("solid"):
		var cell := n as Node2D
		if not is_instance_valid(cell) or not cell.has_method("solid_radius"):
			continue
		var co := global_position - cell.global_position
		var cd := co.length()
		if cd < 0.001:
			continue
		var surf: float = cell.solid_radius(co.angle()) + radius * scale.x
		if cd < surf:
			position = cell.global_position + co / cd * surf

	# Keep the edible balls stuck to the back and (once tamed) the front.
	if is_instance_valid(_back_food):
		_back_food.position = -_face * (radius * 0.95)
	if is_instance_valid(_front_food):
		_front_food.position = _face * (radius * 0.95)

	# Contact: the front hurts the player — but only while it's still dangerous.
	if not _harmless:
		var pr: float = pl.radius
		var contact := radius * scale.x + pr * 0.55
		if dist < contact:
			var front := tdir.dot(_face)         # +1 player in front, -1 behind
			if front > 0.25 and _hit_cd <= 0.0:
				pl.take_hit(_face)
				_hit_cd = 1.3
				position -= _face * 6.0
				# It drew blood — renew its appetite and shake off any boredom.
				_interest = INTEREST_TIME
				_bored = 0.0

	queue_redraw()


# Gentle aimless drift used when the predator isn't hunting: it picks a new
# heading every few seconds and eases toward it, moving at a slow wander pace.
func _wander_drift(delta: float) -> void:
	_wander_cd -= delta
	if _wander_cd <= 0.0:
		_wander_cd = randf_range(2.0, 4.5)
		_wander = Vector2.RIGHT.rotated(randf() * TAU)
	var cur := _face.angle()
	var da := wrapf(_wander.angle() - cur, -PI, PI)
	cur += clamp(da, -WANDER_TURN * delta, WANDER_TURN * delta)
	_face = Vector2.RIGHT.rotated(cur)
	position += _face * WANDER_SPEED * delta * scale.x


# Make an edible ball, parented to the predator, with `col` as its colour.
func _spawn_food_part(col: Color) -> Area2D:
	var b := BallScene.new()
	b.radius = radius * 0.55
	b.color = col
	b.predator = self
	add_child(b)
	return b


# Called by an edible ball when the player eats it.
func part_eaten(part: Node) -> void:
	_flash = 0.18
	if part == _back_food:
		_back_eaten = true
		_back_food = null
	elif part == _front_food:
		_front_eaten = true
		_front_food = null
	# Both ends gone (only possible once tamed) -> the predator is fully eaten.
	if _back_eaten and _front_eaten:
		var main := get_parent()
		if main and main.has_method("spawn_burst"):
			main.spawn_burst(global_position, MEAT_COL, 24)
		queue_free()


func _draw() -> void:
	var t := _t
	var perp := Vector2(-_face.y, _face.x)
	var calm := Color(0.30, 0.36, 0.48)              # tamed: cool, placid blue
	var base := calm if _harmless else BODY_COL
	var body := BODY_HOT if _flash > 0.0 else base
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

	# Eyes near the front — angry yellow normally, calm cyan once tamed.
	var eye_col := Color(0.55, 0.95, 1.0) if _harmless else Color(1.0, 0.85, 0.2)
	for s: float in [-1.0, 1.0]:
		var e := _face * (r * 0.4) + perp * (s * r * 0.28)
		Px.square(self, e, CELL * 1.4, eye_col)
		Px.square(self, e + _face * (CELL * 0.6), CELL, Color(0.25, 0.0, 0.0))
