extends Node2D
# A large alien "plant cell" the player grazes on — bigger than the player.
#
# The BODY is baked once into a chunky-pixel texture: an irregular membrane with
# vivid-green edges and cilia, an opaque cytoplasm holding a nucleus (with a hot
# red nucleolus), mitochondria, and bright vacuole cores.
#
# The DENDRITES are live, not baked: long glowing filaments (inspired by the
# microcosm artwork) that sway in the water. When one filament's tip touches a
# free filament tip on another cell, the two STICK together and start pulsing,
# and glowing motes flow along them from the cell with the smaller nucleus to
# the one with the bigger nucleus. The edible flowers ride along the filaments.
#
# A cell despawns once it has drifted off-screen for >5s (after being seen).

signal despawned

const FlowerScene := preload("res://Flower.gd")
const Px := preload("res://PixelArt.gd")

const CELL := 1.0                    # art-pixel size of the baked body (high-def)
const OFFSCREEN_DESPAWN := 5.0
const CRUISE := 11.0                 # gentle drift speed it settles back to
const SHOVE_MAX := 240.0             # cap on bump-induced velocity

# Dendrite linking.
const STICK_DIST := 28.0             # tips within this (world px) stick together
const SCAN_INTERVAL := 0.15          # how often a cell looks for tips to link
const PULSE_INTERVAL := 0.85         # gap between glowing motes sent down a link
const PULSE_TRAVEL := 1.7            # seconds for a mote to cross a link

# Palette (alien greens).
const CYTO_BASE := Color(0.15, 0.39, 0.27)
const CYTO_LIGHT := Color(0.30, 0.64, 0.43)
const MEMBRANE := Color(0.42, 0.92, 0.40)
const NUC_FILL := Color(0.10, 0.31, 0.22)
const NUC_RING := Color(0.34, 0.80, 0.42)
const NUCLEOLUS := Color(0.94, 0.26, 0.44)     # hot magenta-red nucleolus (confocal look)
const VACUOLE := Color(0.86, 1.0, 0.93)        # bright white-green vacuole cores
const MITO_OUTER := Color(0.21, 0.37, 0.22)    # outer membrane
const MITO_INNER := Color(0.40, 0.62, 0.30)    # inner membrane ring
const MITO_MATRIX := Color(0.66, 0.87, 0.46)   # bright matrix
const MITO_CRISTA := Color(0.30, 0.50, 0.22)   # folded cristae

var radius := 60.0                   # kept for any external scaling references
var bounds := Rect2()                # world rect the cell drifts within

var _base_r := 60.0
var _half := 80.0                    # half-size of the baked body image, local px
var _img_w := 40                     # baked image size, in art-pixels
var _tex: Texture2D
var _harm: Array = []                # membrane harmonics: [{k, a, p}]
var _nucleus_r := 0.0                # nucleus radius (drives pulse direction)

var _dendrites: Array = []           # live, swaying filaments (see _make_dendrites)
var _flowers: Array = []             # [{node, dend, f}] flowers riding the filaments

var _t := 0.0
var _scan_cd := 0.0
var _notifier: VisibleOnScreenNotifier2D
var _seen := false
var _off_t := 0.0
var _vel := Vector2.ZERO
var _jiggle := 0.0                   # bump wobble, decays to 0
var _jiggle_phase := 0.0


func _ready() -> void:
	add_to_group("creature")
	add_to_group("solid")                # the player can't swim through cells
	z_index = 1
	texture_filter = TEXTURE_FILTER_NEAREST

	_base_r = randf_range(46.0, 74.0)
	radius = _base_r
	_vel = Vector2.RIGHT.rotated(randf() * TAU) * randf_range(6.0, 16.0)

	_make_harmonics()
	_size_body()
	_make_dendrites()
	_bake_body()
	_add_halos()
	_spawn_flowers()

	_notifier = VisibleOnScreenNotifier2D.new()
	_notifier.rect = Rect2(Vector2(-_half, -_half), Vector2(_half * 2.0, _half * 2.0))
	add_child(_notifier)

	queue_redraw()


func _process(delta: float) -> void:
	_t += delta

	# Gentle meandering drift; a bump speeds it up, then it eases back to a cruise.
	_vel = _vel.rotated(randf_range(-0.4, 0.4) * delta)
	if _vel.length() > 0.001:
		_vel = _vel.normalized() * move_toward(_vel.length(), CRUISE, 45.0 * delta)
	position += _vel * delta

	if _jiggle > 0.0:
		_jiggle = maxf(_jiggle - delta * 2.2, 0.0)
		_jiggle_phase += delta

	if bounds.size != Vector2.ZERO:
		if position.x < bounds.position.x + _base_r or position.x > bounds.position.x + bounds.size.x - _base_r:
			_vel.x = -_vel.x
		if position.y < bounds.position.y + _base_r or position.y > bounds.position.y + bounds.size.y - _base_r:
			_vel.y = -_vel.y
		position.x = clampf(position.x, bounds.position.x + _base_r, bounds.position.x + bounds.size.x - _base_r)
		position.y = clampf(position.y, bounds.position.y + _base_r, bounds.position.y + bounds.size.y - _base_r)

	# Live filaments: sway, hold links, pulse; flowers ride them.
	_update_dendrites(delta)
	_update_flowers()
	_scan_cd -= delta
	if _scan_cd <= 0.0:
		_scan_cd = SCAN_INTERVAL
		_scan_connections()

	queue_redraw()

	# Recycle the cell after it has been seen and then left the view for a while.
	if _notifier.is_on_screen():
		_seen = true
		_off_t = 0.0
	elif _seen:
		_off_t += delta
		if _off_t > OFFSCREEN_DESPAWN:
			despawned.emit()
			queue_free()


# The membrane distance along a given world direction, so the player can be kept
# out of the (irregular) cell body. Cells don't rotate, so world angle == local.
func solid_radius(world_angle: float) -> float:
	return _radius_at(world_angle) * scale.x


# Called when something bumps the cell: it jiggles and floats off that way.
func shove(dir: Vector2, strength: float) -> void:
	_vel = (_vel + dir.normalized() * strength).limit_length(SHOVE_MAX)
	_jiggle = 1.0


# Flowers call this so their eat-burst goes to Main (the cell's parent).
func burst_at(pos: Vector2, color: Color, amount: int) -> void:
	var main := get_parent()
	if main and main.has_method("spawn_burst"):
		main.spawn_burst(pos, color, amount)


# --- shape --------------------------------------------------------------------

func _make_harmonics() -> void:
	_harm.clear()
	for i in 3:
		_harm.append({
			"k": float(2 + randi() % 5),     # 2..6 lobes
			"a": randf_range(0.05, 0.11),
			"p": randf() * TAU,
		})


func _radius_at(theta: float) -> float:
	var m := 1.0
	for h in _harm:
		m += float(h["a"]) * sin(float(h["k"]) * theta + float(h["p"]))
	return _base_r * clampf(m, 0.7, 1.3)


func _too_close(ang: float, used: Array, min_d: float) -> bool:
	for u in used:
		if absf(wrapf(ang - float(u), -PI, PI)) < min_d:
			return true
	return false


func _size_body() -> void:
	# The baked image only needs to hold the body + cilia (dendrites are drawn live).
	var reach := _base_r * 1.32 + 12.0
	_img_w = ceili(reach * 2.0 / CELL)
	_half = float(_img_w) * CELL * 0.5


# --- live dendrites -----------------------------------------------------------

func _make_dendrites() -> void:
	_dendrites.clear()
	var n := 2 + randi() % 3                  # 2..4 reaching filaments
	var used: Array = []
	for i in n:
		var ang := randf() * TAU
		var tries := 0
		while tries < 8 and _too_close(ang, used, 0.6):
			ang = randf() * TAU
			tries += 1
		used.append(ang)
		_dendrites.append({
			"angle": ang,
			"len": _base_r * randf_range(2.4, 4.0),
			"seg": 10 + randi() % 5,           # 10..14 segments
			"width": randf_range(3.0, 5.0),
			"curl": randf_range(-0.7, 0.7),
			"phase": randf() * TAU,
			"sway": randf_range(0.22, 0.42),   # sway amplitude (radians)
			"speed": randf_range(0.7, 1.5),
			"waves": randf_range(1.2, 2.6),
			"hue": randf_range(0.30, 0.50),    # green -> cyan
			"pts": PackedVector2Array(),
			"conn": false,
			"partner": null,
			"pidx": -1,
			"stuck": Vector2.ZERO,
			"src": false,
			"pulses": [],
			"emit_cd": 0.0,
		})


func _dendrite_root(d: Dictionary) -> Vector2:
	return Vector2.RIGHT.rotated(float(d["angle"])) * (_radius_at(float(d["angle"])) * 0.98)


func _update_dendrites(delta: float) -> void:
	for i in _dendrites.size():
		var d: Dictionary = _dendrites[i]

		# Maintain an existing link: drop it if the partner is gone or out of reach,
		# otherwise keep the shared junction at the midpoint of the two roots.
		if bool(d["conn"]):
			if not is_instance_valid(d["partner"]):
				_reset_dendrite(d)
			else:
				var partner: Node2D = d["partner"]
				var my_root_w := to_global(_dendrite_root(d))
				var pr_w: Vector2 = partner.dendrite_root_world(int(d["pidx"]))
				var reach: float = float(d["len"]) + partner.dendrite_len(int(d["pidx"]))
				if my_root_w.distance_to(pr_w) > reach * 0.95:
					_detach(i)
				else:
					d["stuck"] = (my_root_w + pr_w) * 0.5

		# Build the swaying point chain (a travelling wave down the filament).
		var pts := PackedVector2Array()
		var root := _dendrite_root(d)
		var seg := int(d["seg"])
		var step := float(d["len"]) / float(seg)
		var pos := root
		pts.append(pos)
		for s in range(1, seg + 1):
			var f := float(s) / float(seg)
			var sway := float(d["sway"]) * f * sin(_t * float(d["speed"]) + float(d["phase"]) + f * float(d["waves"]) * PI)
			var a := float(d["angle"]) + float(d["curl"]) * f + sway
			pos += Vector2.RIGHT.rotated(a) * step
			pts.append(pos)

		# If linked, bend the filament so its tip meets the shared junction.
		if bool(d["conn"]) and is_instance_valid(d["partner"]):
			var stuck_local := to_local(d["stuck"])
			var err := stuck_local - pts[pts.size() - 1]
			for j in range(pts.size()):
				var ft := float(j) / float(pts.size() - 1)
				pts[j] += err * ft
		d["pts"] = pts

		# Glowing motes flow along a link, emitted by the source (smaller-nucleus) side.
		var pulses: Array = d["pulses"]
		if bool(d["conn"]) and bool(d["src"]) and is_instance_valid(d["partner"]):
			d["emit_cd"] = float(d["emit_cd"]) - delta
			if float(d["emit_cd"]) <= 0.0:
				d["emit_cd"] = PULSE_INTERVAL
				pulses.append(0.0)
			for k in range(pulses.size() - 1, -1, -1):
				pulses[k] = float(pulses[k]) + delta / PULSE_TRAVEL
				if float(pulses[k]) >= 1.0:
					pulses.remove_at(k)
		elif not pulses.is_empty():
			pulses.clear()


# Find a free filament tip on another cell and link our tip `my_idx` to it.
func _scan_connections() -> void:
	for i in _dendrites.size():
		var d: Dictionary = _dendrites[i]
		var pts: PackedVector2Array = d["pts"]
		if bool(d["conn"]) or pts.is_empty():
			continue
		var tip_w := to_global(pts[pts.size() - 1])
		for o in get_tree().get_nodes_in_group("solid"):
			var other := o as Node2D
			if other == self or not is_instance_valid(other):
				continue
			if not other.has_method("get_free_dendrite_near"):
				continue
			var idx: int = other.get_free_dendrite_near(tip_w, STICK_DIST)
			if idx >= 0:
				_form_connection(i, other, idx)
				break


func _form_connection(my_idx: int, other: Node2D, other_idx: int) -> void:
	var d: Dictionary = _dendrites[my_idx]
	var my_pts: PackedVector2Array = d["pts"]
	var my_tip := to_global(my_pts[my_pts.size() - 1])
	var their_tip: Vector2 = other.dendrite_tip_world(other_idx)
	var mid := (my_tip + their_tip) * 0.5

	# Smaller nucleus is the pulse source (ties broken by id for determinism).
	var their_nuc: float = other.nucleus_radius()
	var i_am_source := _nucleus_r < their_nuc or (is_equal_approx(_nucleus_r, their_nuc) and get_instance_id() < other.get_instance_id())

	d["conn"] = true
	d["partner"] = other
	d["pidx"] = other_idx
	d["stuck"] = mid
	d["src"] = i_am_source
	d["emit_cd"] = 0.0
	other.accept_connection(other_idx, self, my_idx, mid, not i_am_source)


# --- link API (called by other cells) -----------------------------------------

func nucleus_radius() -> float:
	return _nucleus_r


func dendrite_len(idx: int) -> float:
	if idx < 0 or idx >= _dendrites.size():
		return 0.0
	return float(_dendrites[idx]["len"])


func dendrite_root_world(idx: int) -> Vector2:
	if idx < 0 or idx >= _dendrites.size():
		return global_position
	return to_global(_dendrite_root(_dendrites[idx]))


func dendrite_tip_world(idx: int) -> Vector2:
	if idx < 0 or idx >= _dendrites.size():
		return global_position
	var d: Dictionary = _dendrites[idx]
	var pts: PackedVector2Array = d["pts"]
	if pts.is_empty():
		return to_global(_dendrite_root(d))
	return to_global(pts[pts.size() - 1])


func get_free_dendrite_near(world_pos: Vector2, dist: float) -> int:
	var best := -1
	var bd := dist
	for i in _dendrites.size():
		var d: Dictionary = _dendrites[i]
		var pts: PackedVector2Array = d["pts"]
		if bool(d["conn"]) or pts.is_empty():
			continue
		var tip_w := to_global(pts[pts.size() - 1])
		var dd := tip_w.distance_to(world_pos)
		if dd < bd:
			bd = dd
			best = i
	return best


func accept_connection(idx: int, partner: Node2D, pidx: int, mid: Vector2, is_src: bool) -> void:
	if idx < 0 or idx >= _dendrites.size():
		return
	var d: Dictionary = _dendrites[idx]
	d["conn"] = true
	d["partner"] = partner
	d["pidx"] = pidx
	d["stuck"] = mid
	d["src"] = is_src
	d["emit_cd"] = 0.0


func detach_partner(idx: int) -> void:
	if idx < 0 or idx >= _dendrites.size():
		return
	_reset_dendrite(_dendrites[idx])


func _detach(i: int) -> void:
	var d: Dictionary = _dendrites[i]
	var partner: Node2D = d["partner"]
	var pidx := int(d["pidx"])
	_reset_dendrite(d)
	if is_instance_valid(partner) and partner.has_method("detach_partner"):
		partner.detach_partner(pidx)


func _reset_dendrite(d: Dictionary) -> void:
	d["conn"] = false
	d["partner"] = null
	d["pidx"] = -1
	d["src"] = false
	(d["pulses"] as Array).clear()


# --- baking -------------------------------------------------------------------

func _px_of(lx: float, ly: float) -> Vector2i:
	return Vector2i(floori((lx + _half) / CELL), floori((ly + _half) / CELL))


func _set_px(img: Image, ix: int, iy: int, color: Color) -> void:
	if ix >= 0 and iy >= 0 and ix < _img_w and iy < _img_w:
		img.set_pixel(ix, iy, color)


# A green shade for a wall/cilia pixel. `f` is 0 (inner) .. 1 (outer). 70% of the
# time the brightness follows f; the other 30% is a fully random green shimmer.
func _edge_green(f: float) -> Color:
	var val: float
	if randf() < 0.7:
		val = lerpf(0.32, 1.0, clampf(f, 0.0, 1.0)) * randf_range(0.9, 1.05)
	else:
		val = randf_range(0.28, 1.0)
	return Color.from_hsv(randf_range(0.24, 0.44), randf_range(0.45, 1.0), clampf(val, 0.0, 1.0))


func _bake_body() -> void:
	var img := Image.create(_img_w, _img_w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Cytoplasm + a dense, multi-shade green membrane.
	var band := 3.5
	var bmax := _base_r * 1.32
	var lo := maxi(floori((_half - bmax) / CELL), 0)
	var hi := mini(ceili((_half + bmax) / CELL), _img_w - 1)
	for iy in range(lo, hi + 1):
		for ix in range(lo, hi + 1):
			var lx := (float(ix) + 0.5) * CELL - _half
			var ly := (float(iy) + 0.5) * CELL - _half
			var d := sqrt(lx * lx + ly * ly)
			var re := _radius_at(atan2(ly, lx))
			if d <= re:
				var col: Color
				if d >= re - band:
					col = _edge_green(clampf((d - (re - band)) / band, 0.0, 1.0))
				else:
					var f := clampf(1.0 - d / re, 0.0, 1.0)
					col = CYTO_BASE.lerp(CYTO_LIGHT, f * 0.6)
					col = col.lerp(CYTO_BASE, randf() * 0.08)   # subtle mottle
				img.set_pixel(ix, iy, col)

	_paint_vacuoles(img)
	_paint_nucleus(img)
	_paint_mitochondria(img)
	_paint_cilia(img)

	_tex = ImageTexture.create_from_image(img)


func _paint_nucleus(img: Image) -> void:
	var c := Vector2.RIGHT.rotated(randf() * TAU) * (_base_r * randf_range(0.10, 0.30))
	var rn := _base_r * randf_range(0.30, 0.40)
	_nucleus_r = rn
	var nucleolus := c + Vector2.RIGHT.rotated(randf() * TAU) * (rn * randf_range(0.1, 0.4))
	var rnl := rn * randf_range(0.28, 0.40)

	var y := c.y - rn
	while y <= c.y + rn:
		var x := c.x - rn
		while x <= c.x + rn:
			var dd := Vector2(x - c.x, y - c.y).length()
			if dd <= rn and sqrt(x * x + y * y) <= _radius_at(atan2(y, x)) - CELL:
				var col := NUC_RING if dd >= rn - CELL * 1.4 else NUC_FILL
				if Vector2(x, y).distance_to(nucleolus) <= rnl:
					col = NUCLEOLUS
				var ipx := _px_of(x, y)
				_set_px(img, ipx.x, ipx.y, col)
			x += CELL
		y += CELL

	# A few chromatin specks.
	for s in 5:
		var sp := c + Vector2.RIGHT.rotated(randf() * TAU) * (rn * randf_range(0.2, 0.8))
		var ipx := _px_of(sp.x, sp.y)
		_set_px(img, ipx.x, ipx.y, NUCLEOLUS)


func _paint_mitochondria(img: Image) -> void:
	var count := 3 + randi() % 3               # 3..5 (bigger, more detailed)
	for m in count:
		var theta := randf() * TAU
		var c := Vector2.RIGHT.rotated(theta) * (_base_r * randf_range(0.28, 0.74))
		var edge_r := _radius_at(atan2(c.y, c.x))
		if c.length() > edge_r * 0.80:
			c = c.normalized() * (edge_r * 0.76)
		var mrx := _base_r * randf_range(0.18, 0.26)
		_paint_mito(img, c, mrx, mrx * randf_range(0.46, 0.60), randf() * TAU)


# A detailed mitochondrion: double membrane, bright matrix, and several folded
# cristae (phase-shifted wavy lines) running its length.
func _paint_mito(img: Image, c: Vector2, rx: float, ry: float, ang: float) -> void:
	var ca := cos(-ang)
	var sa := sin(-ang)
	var ext := maxf(rx, ry)
	var folds := 2 + randi() % 3               # 2..4 crista waves
	var freq := randf_range(2.0, 3.0) / rx
	var y := c.y - ext
	while y <= c.y + ext:
		var x := c.x - ext
		while x <= c.x + ext:
			var dx := x - c.x
			var dy := y - c.y
			var lxr := dx * ca - dy * sa
			var lyr := dx * sa + dy * ca
			var nx := lxr / rx
			var ny := lyr / ry
			var dd := nx * nx + ny * ny
			if dd <= 1.0:
				var col: Color
				if dd >= 0.86:
					col = MITO_OUTER                       # outer membrane
				elif dd >= 0.70:
					col = MITO_INNER                       # inner membrane
				else:
					col = MITO_MATRIX
					for w in folds:
						var amp := 0.62 - float(w) * 0.12
						var ph := float(w) * 1.7
						if absf(ny - amp * sin(lxr * freq + ph)) < 0.12:
							col = MITO_CRISTA              # folded cristae
							break
				var ipx := _px_of(x, y)
				_set_px(img, ipx.x, ipx.y, col)
			x += CELL
		y += CELL


# Bright white-green vacuoles — the luminous round cores seen in the cell art.
func _paint_vacuoles(img: Image) -> void:
	var count := 2 + randi() % 3               # 2..4
	for v in count:
		var ang := randf() * TAU
		var c := Vector2.RIGHT.rotated(ang) * (_base_r * randf_range(0.12, 0.52))
		var rv := _base_r * randf_range(0.12, 0.22)
		var y := c.y - rv
		while y <= c.y + rv:
			var x := c.x - rv
			while x <= c.x + rv:
				var dd := Vector2(x - c.x, y - c.y).length()
				if dd <= rv and sqrt(x * x + y * y) <= _radius_at(atan2(y, x)) - CELL:
					var f := clampf(1.0 - dd / rv, 0.0, 1.0)
					var col := VACUOLE.lerp(Color(1, 1, 1), f * 0.7)
					var ipx := _px_of(x, y)
					_set_px(img, ipx.x, ipx.y, col)
				x += CELL
			y += CELL


# Fine cilia hairs fringing the membrane (the granular, hairy rim in the art).
func _paint_cilia(img: Image) -> void:
	for i in 110:
		var ang := randf() * TAU
		var re := _radius_at(ang)
		var dir := Vector2.RIGHT.rotated(ang)
		var hl := randf_range(3.0, 9.0)        # hair length, art-px
		var steps := int(maxf(hl / CELL, 1.0))
		for s in range(steps):
			var p := dir * (re + float(s) * CELL)
			var f := 1.0 - float(s) / float(steps) * 0.7
			var ipx := _px_of(p.x, p.y)
			_set_px(img, ipx.x, ipx.y, _edge_green(clampf(f, 0.3, 1.0)))


# --- glow ---------------------------------------------------------------------

# Additive bloom behind (and, for some, in front of) the cell, so it glows
# against the near-black deep like the bioluminescent art.
func _add_halos() -> void:
	add_child(Px.glow_sprite(_base_r * 2.6, Color(MEMBRANE.r, MEMBRANE.g, MEMBRANE.b, 0.5), -1))
	# ~1 in 3 cells get a hot white core — the fluorescent "starburst" focal cells.
	if randf() < 0.34:
		add_child(Px.glow_sprite(_base_r * 0.85, Color(0.80, 1.0, 0.95, 0.7), 2))


# --- flowers ------------------------------------------------------------------

func _spawn_flowers() -> void:
	# Fruit grows along the outer half of the filaments; it rides their sway.
	_flowers.clear()
	for i in _dendrites.size():
		var count := 1 + (1 if randf() < 0.5 else 0)
		for k in count:
			var fl := FlowerScene.new()
			add_child(fl)
			_flowers.append({"node": fl, "dend": i, "f": randf_range(0.45, 0.95)})


func _update_flowers() -> void:
	for item in _flowers:
		var fl: Node2D = item["node"]
		if not is_instance_valid(fl):
			continue
		fl.position = _point_on_dendrite(_dendrites[int(item["dend"])], float(item["f"]))


func _point_on_dendrite(d: Dictionary, f: float) -> Vector2:
	var pts: PackedVector2Array = d["pts"]
	if pts.is_empty():
		return Vector2.ZERO
	var fi := clampf(f, 0.0, 1.0) * float(pts.size() - 1)
	var i0 := int(floor(fi))
	var i1 := mini(i0 + 1, pts.size() - 1)
	return pts[i0].lerp(pts[i1], fi - float(i0))


# --- drawing ------------------------------------------------------------------

func _draw() -> void:
	if _tex == null:
		return

	# Body, with optional squash-and-stretch wobble after a bump.
	if _jiggle > 0.0:
		var w := sin(_jiggle_phase * 26.0) * _jiggle
		draw_set_transform(Vector2.ZERO, w * 0.08, Vector2(1.0 + w * 0.18, 1.0 - w * 0.18))
	var sz := float(_img_w) * CELL
	draw_texture_rect(_tex, Rect2(Vector2(-_half, -_half), Vector2(sz, sz)), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)   # filaments aren't wobbled

	for d: Dictionary in _dendrites:
		_draw_dendrite(d)
	for d: Dictionary in _dendrites:
		_draw_pulses(d)


func _draw_dendrite(d: Dictionary) -> void:
	var pts: PackedVector2Array = d["pts"]
	if pts.size() < 2:
		return
	var col := Color.from_hsv(float(d["hue"]), 0.65, 1.0)
	var glow := 1.0
	if bool(d["conn"]):
		glow = 0.85 + 0.4 * sin(_t * 6.0 + float(d["phase"]))   # linked -> pulsing bright
	var w := float(d["width"])
	# Layered strokes: soft wide bloom down to a bright core.
	draw_polyline(pts, Color(col.r, col.g, col.b, 0.10 * glow), w * 2.6)
	draw_polyline(pts, Color(col.r, col.g, col.b, 0.22 * glow), w * 1.5)
	draw_polyline(pts, Color(col.r, col.g, col.b, 0.85 * glow), w * 0.6)
	# Bright tip node.
	var tip := pts[pts.size() - 1]
	draw_circle(tip, w * 0.85, Color(col.r, col.g, col.b, 0.85 * glow))
	draw_circle(tip, w * 0.35, Color(1, 1, 1, 0.85 * glow))


func _draw_pulses(d: Dictionary) -> void:
	if not bool(d["conn"]) or not bool(d["src"]) or not is_instance_valid(d["partner"]):
		return
	var partner: Node2D = d["partner"]
	var c0 := Vector2.ZERO                            # my centre (smaller nucleus)
	var junction := to_local(d["stuck"])
	var cp := to_local(partner.global_position)      # partner centre (bigger nucleus)
	for pv in d["pulses"]:
		var p := float(pv)
		var pos := c0.lerp(junction, p * 2.0) if p < 0.5 else junction.lerp(cp, (p - 0.5) * 2.0)
		draw_circle(pos, 6.0, Color(0.7, 1.0, 0.85, 0.22))
		draw_circle(pos, 3.0, Color(0.85, 1.0, 0.9, 0.55))
		draw_circle(pos, 1.6, Color(1, 1, 1, 0.95))
