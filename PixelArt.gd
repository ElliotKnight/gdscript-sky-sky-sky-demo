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
