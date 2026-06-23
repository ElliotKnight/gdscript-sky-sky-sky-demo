extends Node2D
# Main world for sky-sky-sky.
# Player, food, predators, the day/night cycle, the deep-ocean background, level
# progression and UI. Everything is built in code so the whole game lives in a
# few readable files.

const WORLD := Rect2(0, 0, 2400, 1600)
const DAY_LENGTH := 80.0
const PLANT_COUNT := 24
const PREY_COUNT := 14
const PREDATOR_COUNT := 2

const PlayerScript := preload("res://Player.gd")
const PreyScript := preload("res://Prey.gd")
const PlantScript := preload("res://Plant.gd")
const PredatorScript := preload("res://Predator.gd")
const MeatScript := preload("res://Meat.gd")
const DeepBackgroundScript := preload("res://DeepBackground.gd")

const DAY_TINT := Color(0.62, 0.85, 0.95)
const NIGHT_TINT := Color(0.07, 0.11, 0.26)

var day_time := 0.18
var player: Node2D
var canvas_mod: CanvasModulate
var deep_bg: Node2D
var square_tex: Texture2D
var creature_scale := 1.0
var _dead := false

var level_label: Label
var food_label: Label
var hp_label: Label
var time_label: Label
var center_label: Label


func _ready() -> void:
	randomize()
	_setup_input()
	square_tex = _make_square_tex()

	canvas_mod = CanvasModulate.new()
	add_child(canvas_mod)

	for i in PLANT_COUNT:
		_spawn_plant()
	for i in PREY_COUNT:
		_spawn_prey()
	for i in PREDATOR_COUNT:
		_spawn_predator()

	player = PlayerScript.new()
	player.bounds = WORLD
	player.position = WORLD.size * 0.5
	player.ate.connect(_on_player_ate)
	player.level_up_started.connect(_on_level_up_started)
	player.died.connect(_on_player_died)
	add_child(player)

	var cam := Camera2D.new()
	cam.zoom = Vector2(1.4, 1.4)
	cam.position_smoothing_enabled = true
	cam.limit_left = int(WORLD.position.x)
	cam.limit_top = int(WORLD.position.y)
	cam.limit_right = int(WORLD.position.x + WORLD.size.x)
	cam.limit_bottom = int(WORLD.position.y + WORLD.size.y)
	player.add_child(cam)
	cam.make_current()

	deep_bg = DeepBackgroundScript.new()
	cam.add_child(deep_bg)
	cam.add_child(_make_marine_snow())

	_setup_ui()


func _process(delta: float) -> void:
	day_time = fmod(day_time + delta / DAY_LENGTH, 1.0)
	var brightness := (sin(day_time * TAU) + 1.0) * 0.5
	var darkness := 1.0 - brightness
	canvas_mod.color = NIGHT_TINT.lerp(DAY_TINT, brightness)
	if player:
		player.set_night_glow(darkness)
		level_label.text = "Level %d" % player.level
		food_label.text = "Food %d/%d" % [player.food_in_level, PlayerScript.FOOD_PER_LEVEL]
		hp_label.text = "HP %s" % ("<3 ".repeat(max(player.health, 0))).strip_edges()
	time_label.text = "Night" if darkness > 0.6 else ("Day" if darkness < 0.4 else "Dusk")

	if _dead and Input.is_key_pressed(KEY_R):
		get_tree().reload_current_scene()


# --- level progression ----------------------------------------------------

func _on_level_up_started(new_level: int) -> void:
	# Everything else shrinks while the player swells, and the deep changes hue.
	creature_scale *= 0.82
	for n in get_tree().get_nodes_in_group("creature"):
		if is_instance_valid(n):
			var node := n as Node2D
			create_tween().tween_property(node, "scale", node.scale * 0.82, 2.0)
	if deep_bg:
		deep_bg.set_level(new_level)
	_spawn_predator()


# --- particle bursts ------------------------------------------------------

func spawn_burst(pos: Vector2, color: Color, amount: int = 16) -> void:
	var p := CPUParticles2D.new()
	p.texture = square_tex
	p.position = pos
	p.z_as_relative = false
	p.z_index = 30
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.6
	p.spread = 180.0
	p.direction = Vector2(0, -1)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 95.0
	p.gravity = Vector2(0, 12)
	p.damping_min = 24.0
	p.damping_max = 44.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.5
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 1.0))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = grad
	add_child(p)
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


# --- spawning -------------------------------------------------------------

func _random_point() -> Vector2:
	return Vector2(
		randf_range(WORLD.position.x + 40, WORLD.position.x + WORLD.size.x - 40),
		randf_range(WORLD.position.y + 40, WORLD.position.y + WORLD.size.y - 40))


func _spawn_plant() -> void:
	var p := PlantScript.new()
	p.position = _random_point()
	p.scale = Vector2(creature_scale, creature_scale)
	add_child(p)


func _spawn_prey() -> void:
	var p := PreyScript.new()
	p.bounds = WORLD
	p.position = _random_point()
	p.scale = Vector2(creature_scale, creature_scale)
	add_child(p)


func _spawn_predator() -> void:
	var p := PredatorScript.new()
	p.bounds = WORLD
	p.position = _random_point()
	p.scale = Vector2(creature_scale, creature_scale)
	add_child(p)


func spawn_meat(pos: Vector2) -> void:
	var m := MeatScript.new()
	m.position = pos
	m.scale = Vector2(creature_scale, creature_scale)
	add_child(m)


func _on_player_ate(food: Node) -> void:
	if food.is_in_group("meat"):
		return                     # bonus drops, no respawn
	if food.is_in_group("prey"):
		_spawn_prey()
	else:
		_spawn_plant()


func _on_player_died() -> void:
	_dead = true
	center_label.text = "You were rammed!\n\nPress R to restart"
	center_label.visible = true


# --- shared resources -----------------------------------------------------

func _make_square_tex() -> Texture2D:
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


func _make_marine_snow() -> CPUParticles2D:
	var s := CPUParticles2D.new()
	s.texture = square_tex
	s.z_as_relative = false
	s.z_index = -90
	s.amount = 80
	s.lifetime = 7.0
	s.preprocess = 7.0
	s.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	s.emission_rect_extents = Vector2(360, 220)
	s.direction = Vector2(0.25, 1.0)
	s.spread = 12.0
	s.gravity = Vector2(2, 6)
	s.initial_velocity_min = 3.0
	s.initial_velocity_max = 9.0
	s.scale_amount_min = 1.0
	s.scale_amount_max = 2.5
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 0.95, 1.0, 0.0))
	grad.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	grad.add_point(0.3, Color(0.85, 0.95, 1.0, 0.30))
	s.color_ramp = grad
	return s


# --- input ----------------------------------------------------------------

func _setup_input() -> void:
	_add_action("move_up", [KEY_W, KEY_UP])
	_add_action("move_down", [KEY_S, KEY_DOWN])
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])


func _add_action(name: String, keys: Array) -> void:
	if InputMap.has_action(name):
		InputMap.action_erase_events(name)
	else:
		InputMap.add_action(name)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(name, ev)


# --- ui -------------------------------------------------------------------

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	level_label = _make_label(Vector2(10, 6), 16)
	food_label = _make_label(Vector2(10, 26), 13)
	hp_label = _make_label(Vector2(10, 44), 13)
	time_label = _make_label(Vector2(10, 62), 11)
	layer.add_child(level_label)
	layer.add_child(food_label)
	layer.add_child(hp_label)
	layer.add_child(time_label)

	center_label = _make_label(Vector2(0, 150), 22)
	center_label.size = Vector2(640, 60)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.visible = false
	layer.add_child(center_label)


func _make_label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.9, 1.0, 1.0))
	l.add_theme_color_override("font_outline_color", Color(0, 0.05, 0.1))
	l.add_theme_constant_override("outline_size", 4)
	return l
