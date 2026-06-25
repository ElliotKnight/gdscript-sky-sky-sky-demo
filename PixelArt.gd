extends RefCounted
# Shared pixel-art drawing helpers. Call the static functions from inside any
# CanvasItem's _draw(), passing the item itself as `ci`. Everything is built
# from grid-aligned squares so the whole game reads as chunky pixel art.

# Fill an ellipse out of square "pixels" snapped to a `cell` grid.
static func fill_ellipse(ci: CanvasItem, center: Vector2, rx: float, ry: float, cell: float, color: Color) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var x0: float = floorf((center.x - rx) / cell) * cell
	var y0: float = floorf((center.y - ry) / cell) * cell
	var y: float = y0
	while y <= center.y + ry:
		var x: float = x0
		while x <= center.x + rx:
			var nx: float = (x + cell * 0.5 - center.x) / rx
			var ny: float = (y + cell * 0.5 - center.y) / ry
			if nx * nx + ny * ny <= 1.0:
				ci.draw_rect(Rect2(x, y, cell, cell), color)
			x += cell
		y += cell


# A single square pixel centered on `pos`.
static func square(ci: CanvasItem, pos: Vector2, size: float, color: Color) -> void:
	ci.draw_rect(Rect2(pos.x - size * 0.5, pos.y - size * 0.5, size, size), color)


# A short chain of shrinking squares (tentacle / tail / plant stalk).
static func chain(ci: CanvasItem, base: Vector2, dir: Vector2, segs: int, step: float, size: float, wob: float, t: float, color: Color) -> void:
	var perp := Vector2(-dir.y, dir.x)
	for i in segs:
		var f: float = float(i) / float(maxi(segs - 1, 1))
		var sway: float = sin(t * 6.0 - i * 0.9) * wob * f
		var p: Vector2 = base + dir * (i * step) + perp * sway
		square(ci, p, maxf(size * (1.0 - f * 0.55), 1.0), color)


# --- bloom ----------------------------------------------------------------
# A soft additive radial-glow sprite, so any creature can bloom against the
# near-black deep like the bioluminescent artwork. `glow_radius` is the visible
# glow radius in world px; `color`'s alpha sets the intensity.
static func glow_sprite(glow_radius: float, color: Color, z: int = -1) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _glow_tex()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = m
	s.modulate = color
	s.z_index = z
	s.scale = Vector2.ONE * (glow_radius / 64.0)
	return s


# One shared 128px radial-falloff texture (white core -> transparent edge).
static var _gtex: Texture2D
static func _glow_tex() -> Texture2D:
	if _gtex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_gtex = gt
	return _gtex
