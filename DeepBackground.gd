extends Node2D
# A dreamy, blurry "window into the deep". Lives as a child of the camera so it
# always fills the view. Layered low-alpha circles fake a soft blur; slow drift
# plus caustic light shimmer sell the underwater depth. The day/night
# CanvasModulate still tints it, so the deep gets darker at night too.

const HALF := Vector2(440, 260)   # covers the visible area (plus margin)

# One deep palette per level; cycles if you go past the end.
const THEMES := [
	Color(0.06, 0.20, 0.28),   # teal deep
	Color(0.16, 0.08, 0.26),   # violet abyss
	Color(0.05, 0.24, 0.18),   # alien green
	Color(0.24, 0.10, 0.12),   # rusty red
	Color(0.10, 0.12, 0.30),   # midnight blue
]

var _t := 0.0
var _blobs: Array = []
var _base := THEMES[0]
var _target := THEMES[0]


func set_level(level: int) -> void:
	_target = THEMES[(level - 1) % THEMES.size()]


func _ready() -> void:
	# Force this behind everything regardless of the camera's z.
	z_as_relative = false
	z_index = -100
	for i in 11:
		_blobs.append({
			"pos": Vector2(randf_range(-HALF.x, HALF.x), randf_range(-HALF.y, HALF.y)),
			"r": randf_range(70, 180),
			"hue": randf_range(0.50, 0.62),
			"v": Vector2(randf_range(-7, 7), randf_range(-5, 5)),
		})


func _process(delta: float) -> void:
	_t += delta
	_base = _base.lerp(_target, clamp(delta * 0.7, 0.0, 1.0))
	var lim := HALF + Vector2(180, 180)
	for b in _blobs:
		b["pos"] += b["v"] * delta
		var p: Vector2 = b["pos"]
		if p.x < -lim.x: p.x = lim.x
		elif p.x > lim.x: p.x = -lim.x
		if p.y < -lim.y: p.y = lim.y
		elif p.y > lim.y: p.y = -lim.y
		b["pos"] = p
	queue_redraw()


func _draw() -> void:
	# Deep water base.
	var ext := HALF + Vector2(120, 120)
	draw_rect(Rect2(-ext, ext * 2.0), _base)
	# A soft brighter pool in the middle, like light filtering from the surface.
	var pool := _base.lerp(Color(0.5, 0.9, 1.0), 0.25)
	for k in 5:
		draw_circle(Vector2.ZERO, HALF.x * (1.1 - k * 0.16), Color(pool.r, pool.g, pool.b, 0.05))

	# Distant blurry masses (stacked soft circles = fake blur), tinted by the theme.
	for b in _blobs:
		var c := _base.lerp(Color.from_hsv(b["hue"], 0.5, 0.40), 0.5)
		for k in 4:
			var rr: float = b["r"] * (1.0 - k * 0.18)
			draw_circle(b["pos"], rr, Color(c.r, c.g, c.b, 0.05))

	# Caustic light shimmer: bright low-alpha pools drifting in sine paths.
	for i in 7:
		var a := _t * 0.3 + i * 1.1
		var p := Vector2(sin(a * 0.7 + i) * HALF.x * 0.7, cos(a * 0.5 + i * 1.3) * HALF.y * 0.7)
		var rr := 90.0 + sin(_t + i) * 22.0
		draw_circle(p, rr, Color(0.5, 0.92, 1.0, 0.035))
