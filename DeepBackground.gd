extends Node2D
# Full-screen blurred-artwork background (the "microcosm" plates in backgrounds/).
# Lives as a child of the camera so it always fills the view. Each time the
# player levels up it switches to the next image, with a soft crossfade. The
# day/night CanvasModulate still tints it, so the deep darkens at night too.

const BG_PATHS := [
	"res://backgrounds/bg1.png",
	"res://backgrounds/bg2.png",
	"res://backgrounds/bg3.png",
]

const FADE_SPEED := 0.6              # crossfade rate (~1.6s)
# Show the plate zoomed in 50%. The background is fixed — it does not move.
const ZOOM_IN := 1.5

var _textures: Array[Texture2D] = []
var _img_size := Vector2(1600, 1000)
var _current: Sprite2D
var _prev: Sprite2D
var _fade := 1.0                     # crossfade progress 0..1 (1 = settled)
var _idx := 0
var _t := 0.0


func _ready() -> void:
	# Force this behind everything regardless of the camera's z.
	z_as_relative = false
	z_index = -100
	_load_textures()

	_prev = _make_layer()
	_current = _make_layer()
	add_child(_prev)
	add_child(_current)

	if not _textures.is_empty():
		_current.texture = _textures[0]
		_img_size = _current.texture.get_size()
	_apply_transform()
	queue_redraw()


func set_level(level: int) -> void:
	if _textures.is_empty():
		return
	var next := (level - 1) % _textures.size()
	if next == _idx:
		return
	_idx = next
	# Slide the settled image into the "prev" layer and fade the new one in.
	_prev.texture = _current.texture
	_prev.modulate.a = 1.0
	_current.texture = _textures[_idx]
	_current.modulate.a = 0.0
	_fade = 0.0
	_apply_transform()


func _process(delta: float) -> void:
	_t += delta
	if _fade < 1.0:
		_fade = minf(_fade + delta * FADE_SPEED, 1.0)
		_current.modulate.a = _fade
		_prev.modulate.a = 1.0 - _fade
	_apply_transform()


# A dark base behind the image, in case a plate has soft (faded) edges or fails
# to load — so the view never shows through to the clear colour.
func _draw() -> void:
	draw_rect(Rect2(Vector2(-2400, -1600), Vector2(4800, 3200)), Color(0.02, 0.03, 0.06))


# Scale both layers to cover the viewport (zoomed in 50%). The plate is pinned
# dead centre on the camera, so the background never moves.
func _apply_transform() -> void:
	if _img_size.x <= 0.0 or _img_size.y <= 0.0:
		return
	var cam := get_parent() as Camera2D
	var zoom := cam.zoom if cam != null else Vector2.ONE
	var vis := get_viewport_rect().size / zoom

	var cover := maxf(vis.x / _img_size.x, vis.y / _img_size.y) * 1.08 * ZOOM_IN
	var sc := Vector2.ONE * cover
	_current.scale = sc
	_prev.scale = sc
	_current.position = Vector2.ZERO
	_prev.position = Vector2.ZERO


func _make_layer() -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = true
	s.texture_filter = TEXTURE_FILTER_LINEAR
	return s


func _load_textures() -> void:
	for p in BG_PATHS:
		var tex := _load_tex(p)
		if tex != null:
			_textures.append(tex)


# Prefer the imported resource (works once the editor has imported the pngs);
# fall back to reading the source file directly so it still works before then.
func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r := load(path)
		if r is Texture2D:
			return r as Texture2D
	var img := Image.new()
	if img.load(path) == OK:
		return ImageTexture.create_from_image(img)
	return null
