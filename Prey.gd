class_name Prey
extends Area2D
# A small ALIEN critter (not a fish): a pulsating pixel blob with wiggling
# tentacles, stalked eyes and antennae. Three rough "species" for variety.
# Edible: in the "food" group, scatters into pixels when eaten.

const Px := preload("res://PixelArt.gd")
const FLEE_RADIUS := 150.0
const CELL := 2.0

var bounds := Rect2()
var radius := 8.0

var _t := 0.0
var _vel := Vector2.ZERO
var _face := Vector2(1, 0)
var _color: Color
var _spot: Color
var _species := 0
var _arms := 4
var _eyes := 2
var _antennae := false
var _motes: CPUParticles2D


func _ready() -> void:
	add_to_group("food")
	add_to_group("prey")
	add_to_group("creature")
	z_index = 5
	_t = randf() * 10.0
	# Disciplined microcosm palette: mostly green/cyan critters, with the odd
	# hot magenta one — no full rainbow, so they sit in the bioluminescent world.
	var roll := randf()
	var hue: float
	if roll < 0.62:
		hue = randf_range(0.30, 0.42)            # greens
	elif roll < 0.85:
		hue = randf_range(0.46, 0.53)            # cyans
	else:
		hue = randf_range(0.88, 0.96)            # hot magenta/red
	_color = Color.from_hsv(hue, randf_range(0.55, 0.80), 1.0)
	_spot = Color.from_hsv(fmod(hue + 0.5, 1.0), 0.7, 1.0)
	_species = randi() % 3
	match _species:
		0: _arms = 5; _eyes = 2; _antennae = true
		1: _arms = 3; _eyes = 1; _antennae = false   # cyclops
		2: _arms = 6; _eyes = 3; _antennae = true     # many-eyed
	_vel = Vector2.RIGHT.rotated(randf() * TAU) * 45.0

	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius * 1.2
	cs.shape = c
	add_child(cs)

	# Faint pixel-motes so the critter shimmers with life.
	_motes = CPUParticles2D.new()
	_motes.texture = get_parent().square_tex
	_motes.z_index = -1
	_motes.amount = 8
	_motes.lifetime = 1.3
	_motes.preprocess = 1.3
	_motes.spread = 180.0
	_motes.initial_velocity_min = 3.0
	_motes.initial_velocity_max = 10.0
	_motes.scale_amount_min = 1.0
	_motes.scale_amount_max = 1.5
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = radius
	var grad := Gradient.new()
	grad.set_color(0, Color(_color.r, _color.g, _color.b, 0.7))
	grad.set_color(1, Color(_color.r, _color.g, _color.b, 0.0))
	_motes.color_ramp = grad
	add_child(_motes)

	# Additive bloom so the critter glows against the dark deep.
	add_child(Px.glow_sprite(radius * 1.9, Color(_color.r, _color.g, _color.b, 0.4), -2))


func _process(delta: float) -> void:
	_t += delta
	var p := get_tree().get_first_node_in_group("player") as Node2D

	if p and global_position.distance_to(p.global_position) < FLEE_RADIUS:
		_vel = (global_position - p.global_position).normalized() * 95.0
	else:
		_vel = _vel.rotated(randf_range(-1.0, 1.0) * delta * 2.0)
		if _vel.length() < 1.0:
			_vel = Vector2.RIGHT * 45.0
		_vel = _vel.normalized() * 48.0

	position += _vel * delta

	if bounds.size != Vector2.ZERO:
		if position.x < bounds.position.x + radius or position.x > bounds.position.x + bounds.size.x - radius:
			_vel.x = -_vel.x
		if position.y < bounds.position.y + radius or position.y > bounds.position.y + bounds.size.y - radius:
			_vel.y = -_vel.y
		position.x = clamp(position.x, bounds.position.x + radius, bounds.position.x + bounds.size.x - radius)
		position.y = clamp(position.y, bounds.position.y + radius, bounds.position.y + bounds.size.y - radius)

	_avoid_solids()

	if _vel.length() > 1.0:
		_face = _face.lerp(_vel.normalized(), clamp(delta * 5.0, 0.0, 1.0)).normalized()
	queue_redraw()


# Keep out of the solid plant cells (nothing passes through them).
func _avoid_solids() -> void:
	for n in get_tree().get_nodes_in_group("solid"):
		var cell := n as Node2D
		if not is_instance_valid(cell) or not cell.has_method("solid_radius"):
			continue
		var to := global_position - cell.global_position
		var dd := to.length()
		if dd < 0.001:
			continue
		var surf: float = cell.solid_radius(to.angle()) + radius * scale.x
		if dd < surf:
			position = cell.global_position + to / dd * surf
			_vel = _vel.bounce(to / dd)


func food_color() -> Color:
	return _color


func eaten() -> void:
	get_parent().spawn_burst(global_position, _color, 18)
	queue_free()


# --- drawing (kept upright so the pixels stay crisp) ----------------------

func _draw() -> void:
	var t := _t
	var br := radius * (1.0 + sin(t * 3.0) * 0.08)        # pulsating body
	var back := -_face
	var perp := Vector2(-_face.y, _face.x)

	# Bioluminescent aura.
	draw_circle(Vector2.ZERO, radius * 1.7, Color(_color.r, _color.g, _color.b, 0.12))

	# Tentacles trailing behind, fanned out.
	for a in _arms:
		var spread := (float(a) - (_arms - 1) * 0.5) * 0.5
		var dir := back.rotated(spread)
		Px.chain(self, dir * (br * 0.7), dir, 3, CELL * 1.3, CELL * 1.6, radius * 0.7, t + a, _color)

	# Antennae poking forward (some species).
	if _antennae:
		for s in [-1.0, 1.0]:
			var adir := _face.rotated(s * 0.5)
			var tip := adir * (br * 1.3) + perp * sin(t * 4.0 + s) * 2.0
			Px.chain(self, _face * (br * 0.6), adir, 3, CELL, CELL, 1.5, t, _color)
			Px.square(self, tip, CELL * 1.4, _spot)

	# Body blob + a couple of alien spots.
	Px.fill_ellipse(self, Vector2.ZERO, br, br * 0.92, CELL, _color)
	Px.square(self, perp * br * 0.4 + _face * br * 0.1, CELL * 1.5, _spot)
	Px.square(self, -perp * br * 0.5 - _face * br * 0.2, CELL, _spot)

	# Eyes near the front, looking the way it swims.
	var look := _face * (radius * 0.18)
	var positions := _eye_positions(br, perp)
	for ep in positions:
		Px.fill_ellipse(self, ep, radius * 0.34, radius * 0.34, CELL, Color(0.96, 1.0, 1.0))
		Px.square(self, ep + look, CELL * 1.3, Color(0.05, 0.05, 0.12))


func _eye_positions(br: float, perp: Vector2) -> Array:
	var front := _face * (br * 0.45)
	match _eyes:
		1:
			return [front]
		3:
			return [front + perp * br * 0.5, front, front - perp * br * 0.5]
		_:
			return [front + perp * br * 0.4, front - perp * br * 0.4]
