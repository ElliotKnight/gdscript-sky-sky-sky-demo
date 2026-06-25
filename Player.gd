class_name Player
extends Node2D
# The glowing alien sea creature the player controls.
#
# Body: a small head + a slightly bigger separate body, with a beak — a fresh,
# newly-evolved look. Swims with momentum: each tail wag fires a thrust pulse,
# then it glides through the liquid (drag). Translucent body shows the food it
# has eaten; its colour drifts green (plant eater) or pink-red (meat eater).
#
# Eat 10 food -> it freezes, vibrates out pixels, spins and grows: LEVEL UP.
# Takes 3 hits from predators and it dies.

signal ate(food: Node)
signal level_up_started(new_level: int)
signal died

const Px := preload("res://PixelArt.gd")

const CELL := 1.5
const EAT_TIME := 0.34
const DIGEST_TIME := 7.0
const FOOD_PER_LEVEL := 10

# Swimming feel.
const SWIM_ACCEL := 900.0
const STROKE_RATE := 2.6
const DRAG := 2.2
const TURN_RATE := 5.0

const NEUTRAL := Color(0.40, 0.85, 0.88)
const PLANT_DIET := Color(0.45, 0.90, 0.55)
const MEAT_DIET := Color(0.96, 0.42, 0.58)
const EYE_WHITE := Color(0.96, 1.0, 1.0)
const EYE_DARK := Color(0.05, 0.10, 0.20)
const BEAK_TOP := Color(0.97, 0.80, 0.35)
const BEAK_BOT := Color(0.82, 0.60, 0.28)

enum { S_NORMAL, S_LEVEL, S_DEAD }

var bounds := Rect2()
var radius := 11.0
var score := 0
var level := 1
var food_in_level := 0
var health := 3
var meat := 0
var plant := 0

var _state := S_NORMAL
var _t := 0.0
var _eat := 0.0
var _invuln := 0.0
var _face := Vector2(0, 1)
var _vel := Vector2.ZERO
var _swim := 0.0
var _stroke := 0.0
var _blink_cd := 3.0
var _blinking := false
var _blink_p := 0.0
var _body_col := NEUTRAL
var _belly: Array = []

# Level-up animation.
var _lvl_t := 0.0
var _lvl_dur := 2.2
var _grow_from := 15.0
var _grow_to := 21.0
var _jitter := Vector2.ZERO
var _burst_acc := 0.0

var _glow: PointLight2D
var _mouth: Area2D
var _mouth_shape: CollisionShape2D
var _motes: CPUParticles2D


func _ready() -> void:
	add_to_group("player")
	z_index = 10

	_glow = PointLight2D.new()
	_glow.texture = _make_light_texture(256)
	_glow.color = _body_col
	_glow.energy = 0.7
	_glow.texture_scale = 1.4
	add_child(_glow)

	_motes = CPUParticles2D.new()
	_motes.texture = get_parent().square_tex
	_motes.z_index = -2
	_motes.amount = 22
	_motes.lifetime = 1.6
	_motes.preprocess = 1.6
	_motes.spread = 180.0
	_motes.gravity = Vector2(0, -8)
	_motes.initial_velocity_min = 4.0
	_motes.initial_velocity_max = 16.0
	_motes.scale_amount_min = 1.0
	_motes.scale_amount_max = 2.5
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = radius * 0.9
	var mg := Gradient.new()
	mg.set_color(0, Color(0.7, 1.0, 1.0, 0.9))
	mg.set_color(1, Color(0.7, 1.0, 1.0, 0.0))
	_motes.color_ramp = mg
	add_child(_motes)

	_mouth = Area2D.new()
	_mouth.collision_layer = 2
	_mouth.collision_mask = 1
	_mouth_shape = CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = radius
	_mouth_shape.shape = circ
	_mouth.add_child(_mouth_shape)
	add_child(_mouth)
	_mouth.area_entered.connect(_on_mouth_entered)


func _process(delta: float) -> void:
	_t += delta
	match _state:
		S_NORMAL:
			_process_normal(delta)
		S_LEVEL:
			_process_level(delta)
		S_DEAD:
			pass
	queue_redraw()


func _process_normal(delta: float) -> void:
	if _eat > 0.0:
		_eat = max(_eat - delta, 0.0)
	if _invuln > 0.0:
		_invuln = max(_invuln - delta, 0.0)

	# --- swimming: thrust pulses on the tail's power stroke, then glide ---
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if dir != Vector2.ZERO:
		_face = _face.lerp(dir.normalized(), clamp(delta * TURN_RATE, 0.0, 1.0)).normalized()
		_swim += delta * STROKE_RATE * TAU
		_stroke = maxf(sin(_swim), 0.0)
		_vel += _face * SWIM_ACCEL * _stroke * delta
	else:
		_stroke = lerp(_stroke, 0.0, clamp(delta * 4.0, 0.0, 1.0))
	_vel = _vel.lerp(Vector2.ZERO, clamp(delta * DRAG, 0.0, 1.0))
	position += _vel * delta

	_resolve_solids()

	if bounds.size != Vector2.ZERO:
		position.x = clamp(position.x, bounds.position.x + radius, bounds.position.x + bounds.size.x - radius)
		position.y = clamp(position.y, bounds.position.y + radius, bounds.position.y + bounds.size.y - radius)

	# Diet colour.
	var total := meat + plant
	var target := NEUTRAL if total == 0 else PLANT_DIET.lerp(MEAT_DIET, float(meat) / total)
	_body_col = _body_col.lerp(target, clamp(delta * 1.5, 0.0, 1.0))
	_glow.color = _body_col.lerp(Color(1, 1, 1), 0.35)

	# Digest belly food.
	for i in range(_belly.size() - 1, -1, -1):
		if _t - _belly[i]["born"] > DIGEST_TIME:
			_belly.remove_at(i)

	# Blinking.
	if _blinking:
		_blink_p += delta / 0.14
		if _blink_p >= 1.0:
			_blinking = false
			_blink_cd = randf_range(2.5, 5.5)
	else:
		_blink_cd -= delta
		if _blink_cd <= 0.0:
			_blinking = true
			_blink_p = 0.0


# Push the player back out of any solid cell body it has entered, and kill the
# velocity heading into it, so cells feel like impassable obstacles.
func _resolve_solids() -> void:
	for n in get_tree().get_nodes_in_group("solid"):
		var cell := n as Node2D
		if not is_instance_valid(cell) or not cell.has_method("solid_radius"):
			continue
		var to := position - cell.global_position
		var d := to.length()
		if d < 0.001:
			continue
		var surf: float = cell.solid_radius(to.angle()) + radius
		if d < surf:
			var nrm := to / d
			position = cell.global_position + nrm * surf
			var into := _vel.dot(-nrm)
			if into > 0.0:
				_vel += nrm * into
			# Bump it: the cell jiggles and floats off the way we pushed.
			if cell.has_method("shove"):
				cell.shove(-nrm, clampf(_vel.length(), 0.0, 260.0) + 30.0)


func _process_level(delta: float) -> void:
	_lvl_t += delta
	var f := clampf(_lvl_t / _lvl_dur, 0.0, 1.0)
	rotation = f * f * TAU * 4.0                       # accelerating spin
	radius = lerp(_grow_from, _grow_to, smoothstep(0.0, 1.0, f))
	(_mouth_shape.shape as CircleShape2D).radius = radius
	_motes.emission_sphere_radius = radius * 0.9
	_jitter = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 3.0

	_burst_acc += delta
	if _burst_acc > 0.05:
		_burst_acc = 0.0
		get_parent().spawn_burst(global_position, _body_col, 10)

	if _lvl_t >= _lvl_dur:
		_state = S_NORMAL
		level += 1
		food_in_level = 0
		rotation = 0.0
		_jitter = Vector2.ZERO


func set_night_glow(darkness: float) -> void:
	if _glow:
		_glow.energy = lerp(0.6, 2.4, darkness)
		_glow.texture_scale = lerp(1.2, 2.1, darkness)


# Called by predators when they ram us.
func take_hit(from_dir: Vector2) -> void:
	if _state != S_NORMAL or _invuln > 0.0:
		return
	health -= 1
	_invuln = 1.2
	_vel += from_dir.normalized() * 260.0
	if health <= 0:
		_state = S_DEAD
		died.emit()


func _on_mouth_entered(area: Area2D) -> void:
	if _state != S_NORMAL or not area.is_in_group("food"):
		return
	ate.emit(area)
	score += 1
	food_in_level += 1
	_eat = EAT_TIME
	radius = min(radius + 0.25, 60.0)
	(_mouth_shape.shape as CircleShape2D).radius = radius

	var col: Color = area.food_color() if area.has_method("food_color") else Color.WHITE
	if area.is_in_group("prey"):
		meat += 1
	else:
		plant += 1
	_belly.append({
		"col": col, "ox": randf_range(-0.6, 0.6), "oy": randf_range(-0.6, 0.6),
		"ph": randf() * TAU, "born": _t,
	})
	while _belly.size() > 8:
		_belly.pop_front()

	if area.has_method("eaten"):
		area.eaten()

	if food_in_level >= FOOD_PER_LEVEL:
		_start_level_up()


func _start_level_up() -> void:
	_state = S_LEVEL
	_lvl_t = 0.0
	_vel = Vector2.ZERO
	_grow_from = radius
	_grow_to = min(radius * 1.4, 60.0)
	level_up_started.emit(level + 1)


# --- drawing --------------------------------------------------------------

func _draw() -> void:
	var t := _t
	var flash := 1.0
	if _state == S_NORMAL and _invuln > 0.0 and int(_invuln * 12) % 2 == 0:
		flash = 0.25
	if _state == S_LEVEL:
		draw_set_transform(_jitter, 0.0, Vector2.ONE)

	var pulse := sin((1.0 - _eat / EAT_TIME) * PI) if _eat > 0.0 else 0.0
	var breathe := sin(t * 2.2) * 0.06 + sin(t * 5.0) * 0.03
	var perp := Vector2(-_face.y, _face.x)
	var bc := _body_col

	# Body (bigger) sits slightly back; sways with the swim stroke.
	var sway := perp * (sin(_swim) * radius * 0.12 * _stroke)
	var body_c := -_face * (radius * 0.15) + sway
	var brx := radius * 1.12 * (1.0 + breathe + 0.18 * pulse)
	var bry := radius * 0.96 * (1.0 - breathe * 0.7 - 0.14 * pulse)
	# Head (smaller) leads at the front.
	var head_c := _face * (radius * 0.95)
	var hr := radius * 0.62 * (1.0 + breathe * 0.5)

	var g := _glow.color
	draw_circle(body_c, maxf(brx, bry) * 1.9, Color(g.r, g.g, g.b, 0.07 * flash))
	draw_circle(body_c, maxf(brx, bry) * 1.35, Color(g.r, g.g, g.b, 0.12 * flash))

	# Tail behind the body — wags harder on the power stroke.
	var back := -_face
	Px.chain(self, body_c + back * (brx * 0.8), back, 6, CELL * 1.5, CELL * 3.0,
		radius * 0.5 * (0.4 + _stroke), t, Color(bc.r, bc.g, bc.b, 0.8 * flash))

	# Translucent body + denser core.
	Px.fill_ellipse(self, body_c, brx, bry, CELL, Color(bc.r, bc.g, bc.b, 0.45 * flash))
	Px.fill_ellipse(self, body_c, brx * 0.6, bry * 0.6, CELL, Color(bc.r, bc.g, bc.b, 0.22 * flash))

	# Belly food.
	for item in _belly:
		var ph: float = item["ph"]
		var bob := Vector2(sin(t * 2.0 + ph), cos(t * 1.7 + ph)) * (radius * 0.07)
		var fp := body_c + Vector2(float(item["ox"]) * brx * 0.7, float(item["oy"]) * bry * 0.7) + bob
		var fc: Color = item["col"]
		Px.square(self, fp, CELL * 1.5, Color(fc.r, fc.g, fc.b, 0.95 * flash))

	# Head (more opaque so the face reads).
	Px.fill_ellipse(self, head_c, hr, hr, CELL, Color(bc.r, bc.g, bc.b, 0.85 * flash))
	Px.fill_ellipse(self, head_c + Vector2(-hr * 0.3, -hr * 0.3), hr * 0.3, hr * 0.3, CELL, Color(1, 1, 1, 0.3 * flash))

	# Beak.
	_draw_beak(head_c + _face * (hr * 0.7), _face, flash)

	# Big eyes on the head, looking the way we swim.
	var eating := _eat > 0.0
	var happy := eating or _blinking
	var openness := 1.0
	if _blinking:
		openness = 1.0 - sin(_blink_p * PI)
	var look := _face * (radius * 0.12)
	var er := hr * 0.55
	_draw_eye(head_c + perp * (hr * 0.5) - _face * (hr * 0.1), look, openness, happy, er, flash)
	_draw_eye(head_c - perp * (hr * 0.5) - _face * (hr * 0.1), look, openness, happy, er, flash)


func _draw_beak(tip: Vector2, dir: Vector2, flash: float) -> void:
	var perp := Vector2(-dir.y, dir.x)
	for i in 3:
		var row := tip - dir * (i * CELL)
		for j in range(-i, i + 1):
			var col := BEAK_TOP if j <= 0 else BEAK_BOT
			Px.square(self, row + perp * (j * CELL), CELL, Color(col.r, col.g, col.b, flash))


func _draw_eye(center: Vector2, look: Vector2, openness: float, happy: bool, er: float, flash: float) -> void:
	if happy:
		Px.square(self, center + Vector2(0, -er * 0.30), CELL, Color(EYE_DARK.r, EYE_DARK.g, EYE_DARK.b, flash))
		Px.square(self, center + Vector2(-er * 0.45, er * 0.05), CELL, Color(EYE_DARK.r, EYE_DARK.g, EYE_DARK.b, flash))
		Px.square(self, center + Vector2(er * 0.45, er * 0.05), CELL, Color(EYE_DARK.r, EYE_DARK.g, EYE_DARK.b, flash))
		return
	Px.fill_ellipse(self, center, er, er * openness, CELL, Color(EYE_WHITE.r, EYE_WHITE.g, EYE_WHITE.b, flash))
	if openness > 0.25:
		var pc := center + look
		Px.fill_ellipse(self, pc, er * 0.5, er * 0.5 * openness, CELL, Color(EYE_DARK.r, EYE_DARK.g, EYE_DARK.b, flash))
		Px.square(self, pc + Vector2(-er * 0.22, -er * 0.22), CELL, Color(1, 1, 1, 0.95 * flash))


func _make_light_texture(size: int) -> Texture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size
	gt.height = size
	return gt
