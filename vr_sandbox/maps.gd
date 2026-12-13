class_name Maps
## The maps the sandbox and levels are played on, and each map's sandbox
## layout. Static world geometry is on collision layers 1 (things hit it) and
## 4 (the PC player can't walk through it); player-only walls are layer 4 only.

const NAMES := ["yard", "room", "rooftop", "warehouse", "playground"]
const TITLES := {"yard": "The Yard", "room": "Room", "rooftop": "Rooftop", "warehouse": "Warehouse", "playground": "Playground"}
const PLAYER_LAYER := 4


## Builds the map under parent and returns its info:
## spawn (floor point for the player), yaw, bounds (Rect2 on x/z that Bens
## stay inside), kill_y (below this things are gone / fell off).
static func build(name: String, main: Node, parent: Node3D) -> Dictionary:
	match name:
		"rooftop":
			return _rooftop(main, parent)
		"warehouse":
			return _warehouse(main, parent)
		"playground":
			return _playground(main, parent)
		"yard":
			return _yard(main, parent)
		_:
			return _room(main, parent)


# ---------------------------------------------------------------- helpers

static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_y := 0.0, rough := 0.8) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1 | PLAYER_LAYER
	body.position = pos
	body.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mi.material_override = mat
	body.add_child(mi)
	parent.add_child(body)
	return body


## Invisible wall that only stops the PC player.
static func player_wall(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PLAYER_LAYER
	body.collision_mask = 0
	body.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


## Player walls around a rectangle (x/z), from y0 up 4 m.
static func fence_player(parent: Node3D, rect: Rect2, y0: float) -> void:
	var c := rect.get_center()
	player_wall(parent, Vector3(rect.size.x, 4, 0.2), Vector3(c.x, y0 + 2, rect.position.y))
	player_wall(parent, Vector3(rect.size.x, 4, 0.2), Vector3(c.x, y0 + 2, rect.end.y))
	player_wall(parent, Vector3(0.2, 4, rect.size.y), Vector3(rect.position.x, y0 + 2, c.y))
	player_wall(parent, Vector3(0.2, 4, rect.size.y), Vector3(rect.end.x, y0 + 2, c.y))


static func floor_plane(parent: Node3D, size: Vector2, y: float, a: Color, b: Color, tiles: float) -> void:
	var img := Image.create(256, 256, true, Image.FORMAT_RGB8)
	img.fill(a)
	img.fill_rect(Rect2i(0, 0, 128, 128), b)
	img.fill_rect(Rect2i(128, 128, 128, 128), b)
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.uv1_scale = Vector3(tiles, tiles * size.y / size.x, 1)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.9
	var body := StaticBody3D.new()
	body.collision_layer = 1 | PLAYER_LAYER
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 1, size.y)
	cs.shape = shape
	cs.position.y = y - 0.5
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	mi.mesh = plane
	mi.material_override = mat
	mi.position.y = y
	body.add_child(mi)
	parent.add_child(body)


static func make_sign(parent: Node3D, text: String, pos: Vector3, rot_y: float, px := 0.0014) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 56
	l.outline_size = 12
	l.pixel_size = px
	l.position = pos
	l.rotation.y = rot_y
	parent.add_child(l)
	return l


static func tree(parent: Node3D, pos: Vector3, h: float) -> void:
	var trunk := StaticBody3D.new()
	trunk.collision_layer = 1 | PLAYER_LAYER
	trunk.position = pos
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.18
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	trunk.add_child(cs)
	var tm := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.14
	cm.bottom_radius = 0.2
	cm.height = h
	tm.mesh = cm
	tm.position.y = h * 0.5
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.42, 0.28, 0.17)
	tm.material_override = bark
	trunk.add_child(tm)
	var leaves := StandardMaterial3D.new()
	leaves.albedo_color = Color(0.28, 0.6, 0.25)
	leaves.roughness = 0.9
	for o in [Vector3(0, h + 0.3, 0), Vector3(0.55, h - 0.1, 0.2), Vector3(-0.5, h, -0.25), Vector3(0.1, h - 0.05, -0.55)]:
		var lm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.75
		sm.height = 1.4
		lm.mesh = sm
		lm.material_override = leaves
		lm.position = o
		trunk.add_child(lm)
	parent.add_child(trunk)


# ---------------------------------------------------------------- room

static func _room(main: Node, p: Node3D) -> Dictionary:
	floor_plane(p, Vector2(40, 40), 0.0, Color(0.55, 0.58, 0.6), Color(0.38, 0.42, 0.46), 20.0)
	var wood := Color(0.55, 0.36, 0.22)
	box(p, Vector3(1.4, 0.05, 0.8), Vector3(0, 0.725, -0.8), wood)
	for x in [-0.65, 0.65]:
		for z in [-1.15, -0.45]:
			box(p, Vector3(0.05, 0.7, 0.05), Vector3(x, 0.35, z), wood)
	var ramp := box(p, Vector3(2.0, 0.1, 1.0), Vector3(2.6, 0.33, -2.2), Color(0.4, 0.45, 0.5))
	ramp.rotation.z = 0.33
	var text := "BENBOX\n\nGrip / Trigger: grab & throw\nGun: hold grip, trigger shoots\nBat: hold grip and swing\nGrenade: let go to arm (2.5 s)\nX: pick item (left wrist)\nA: spawn it    B / Y: reset\nRight stick click: slow-mo\nLeft stick: move\nRight stick: turn"
	if not main.vr_active:
		text = "BENBOX\n\nGrab things and throw them.\nKnock Bens over.\nBlow stuff up.\n\nEsc: menu"
	make_sign(p, text, Vector3(-1.25, 1.45, -1.3), deg_to_rad(35))
	fence_player(p, Rect2(-19.5, -19.5, 39, 39), 0.0)
	return {"spawn": Vector3(0, 0, 0.35), "yaw": 0.0, "bounds": Rect2(-18, -18, 36, 36), "kill_y": -5.0}


# ---------------------------------------------------------------- rooftop

const ROOF_Y := 8.0


static func _rooftop(_main: Node, p: Node3D) -> Dictionary:
	# The street far below and buildings all around.
	floor_plane(p, Vector2(160, 160), 0.0, Color(0.32, 0.33, 0.36), Color(0.27, 0.28, 0.3), 16.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var a := TAU * i / 26.0 + rng.randf_range(-0.1, 0.1)
		var d := rng.randf_range(14.0, 34.0)
		var h := rng.randf_range(5.0, 22.0)
		var w := rng.randf_range(5.0, 9.0)
		var shade := rng.randf_range(0.45, 0.75)
		var c := Color(shade, shade * rng.randf_range(0.9, 1.05), shade * rng.randf_range(0.9, 1.15))
		box(p, Vector3(w, h, w), Vector3(cos(a) * d, h * 0.5, sin(a) * d), c, rng.randf() * PI)
	# Our building: the roof is 12 x 12 at y = 8.
	box(p, Vector3(12, ROOF_Y, 12), Vector3(0, ROOF_Y * 0.5, 0), Color(0.62, 0.55, 0.5))
	box(p, Vector3(12.02, 0.06, 12.02), Vector3(0, ROOF_Y + 0.0, 0), Color(0.35, 0.36, 0.38), 0.0, 0.95)
	# Stair hut, AC units and a little water tank.
	box(p, Vector3(2.2, 2.6, 2.2), Vector3(-4.4, ROOF_Y + 1.3, 4.4), Color(0.7, 0.66, 0.6))
	for pos in [Vector3(4.2, 0, -4.2), Vector3(4.2, 0, -2.6)]:
		box(p, Vector3(1.1, 0.9, 1.1), Vector3(pos.x, ROOF_Y + 0.45, pos.z), Color(0.75, 0.77, 0.8), 0.0, 0.4)
	box(p, Vector3(0.3, 0.3, 4.0), Vector3(-5.6, ROOF_Y + 0.15, -2.0), Color(0.5, 0.5, 0.55))
	# Player can't walk off.
	fence_player(p, Rect2(-5.85, -5.85, 11.7, 11.7), ROOF_Y)
	return {"spawn": Vector3(0, ROOF_Y, 4.2), "yaw": 0.0, "bounds": Rect2(-5.3, -5.3, 10.6, 10.6), "kill_y": ROOF_Y - 2.0}


# ---------------------------------------------------------------- warehouse

static func _warehouse(_main: Node, p: Node3D) -> Dictionary:
	floor_plane(p, Vector2(26, 18), 0.0, Color(0.5, 0.5, 0.48), Color(0.44, 0.44, 0.42), 6.5)
	var wall := Color(0.62, 0.6, 0.56)
	box(p, Vector3(26, 5, 0.4), Vector3(0, 2.5, -9.2), wall)
	box(p, Vector3(26, 5, 0.4), Vector3(0, 2.5, 9.2), wall)
	box(p, Vector3(0.4, 5, 18), Vector3(-13.2, 2.5, 0), wall)
	box(p, Vector3(0.4, 5, 18), Vector3(13.2, 2.5, 0), wall)
	# Yellow safety stripe and racks along the side walls.
	for z in [-8.9, 8.9]:
		box(p, Vector3(25.6, 0.02, 0.15), Vector3(0, 0.01, z * 0.96), Color(0.95, 0.8, 0.15))
	var rack := Color(0.2, 0.35, 0.7)
	var plank := Color(0.7, 0.55, 0.35)
	for x in [-9.0, -4.5, 4.5, 9.0]:
		for z in [-8.3, 8.3]:
			for y in [0.05, 1.0, 1.95]:
				box(p, Vector3(3.0, 0.08, 1.0), Vector3(x, y + 0.04, z), plank)
			for dx in [-1.45, 1.45]:
				box(p, Vector3(0.1, 2.4, 1.0), Vector3(x + dx, 1.2, z), rack)
	# Roof beams (just for looks).
	for x in range(-12, 13, 4):
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.4, 18)
		beam.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.3, 0.3, 0.32)
		beam.material_override = bmat
		beam.position = Vector3(x, 5.0, 0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(beam)
	return {"spawn": Vector3(0, 0, 6.5), "yaw": 0.0, "bounds": Rect2(-12.5, -7.5, 25, 15), "kill_y": -5.0}


# ---------------------------------------------------------------- playground

static func _playground(main: Node, p: Node3D) -> Dictionary:
	floor_plane(p, Vector2(40, 40), 0.0, Color(0.42, 0.68, 0.32), Color(0.38, 0.63, 0.29), 20.0)
	# Sandpit.
	box(p, Vector3(4, 0.12, 4), Vector3(-6, 0.06, -5), Color(0.92, 0.82, 0.55), 0.0, 1.0)
	# Slide: platform, ladder posts and the slide itself.
	var red := Color(0.9, 0.3, 0.25)
	box(p, Vector3(1.4, 0.12, 1.4), Vector3(6, 2.0, -6), Color(0.3, 0.5, 0.85))
	for o in [Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(-0.6, 0.6), Vector2(0.6, 0.6)]:
		box(p, Vector3(0.1, 2.0, 0.1), Vector3(6 + o.x, 1.0, -6 + o.y), Color(0.85, 0.85, 0.2))
	var slide := box(p, Vector3(1.0, 0.08, 3.6), Vector3(6, 1.0, -3.6), red, 0.0, 0.2)
	slide.rotation.x = -0.6
	# Seesaw: a real plank on a hinge.
	box(p, Vector3(0.3, 0.5, 0.3), Vector3(-6, 0.25, 3), Color(0.5, 0.5, 0.55))
	var plank := RigidBody3D.new()
	plank.collision_layer = 1
	plank.collision_mask = 1 | 2
	plank.mass = 12.0
	var pcs := CollisionShape3D.new()
	var pshape := BoxShape3D.new()
	pshape.size = Vector3(4.0, 0.1, 0.4)
	pcs.shape = pshape
	plank.add_child(pcs)
	var pmi := MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = pshape.size
	pmi.mesh = pmesh
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.95, 0.6, 0.2)
	pmi.material_override = pmat
	plank.add_child(pmi)
	plank.position = Vector3(-6, 0.56, 3)
	p.add_child(plank)
	var hinge := HingeJoint3D.new()
	hinge.position = Vector3(-6, 0.56, 3)
	# The hinge turns around its local Z axis, across the plank (which runs along X).
	p.add_child(hinge)
	hinge.node_a = hinge.get_path_to(plank)
	hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -0.3)
	hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, 0.3)
	# Climbing frame.
	for x in [3.0, 4.6]:
		for z in [3.0, 4.6]:
			box(p, Vector3(0.08, 1.6, 0.08), Vector3(x, 0.8, z), Color(0.3, 0.75, 0.4))
	box(p, Vector3(1.7, 0.08, 1.7), Vector3(3.8, 1.6, 3.8), Color(0.3, 0.75, 0.4))
	# Trees and a low fence.
	for t in [Vector3(-12, 0, -11), Vector3(11, 0, -12), Vector3(-11, 0, 10), Vector3(12, 0, 9), Vector3(0, 0, -13)]:
		tree(p, t, 2.6)
	var fence := Color(0.95, 0.95, 0.92)
	for side in [-14.5, 14.5]:
		box(p, Vector3(29, 0.6, 0.12), Vector3(0, 0.3, side), fence)
		box(p, Vector3(0.12, 0.6, 29), Vector3(side, 0.3, 0), fence)
	fence_player(p, Rect2(-14.2, -14.2, 28.4, 28.4), 0.0)
	if not main.vr_active:
		make_sign(p, "PLAYGROUND", Vector3(0, 2.2, -13.6), 0.0, 0.004)
	return {"spawn": Vector3(0, 0, 6.0), "yaw": 0.0, "bounds": Rect2(-13.5, -13.5, 27, 27), "kill_y": -5.0}


# ---------------------------------------------------------------- the yard

## A sloped plank from a (low end) to b (high end); the top surface runs
## between the two points.
static func ramp(parent: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> StaticBody3D:
	var d := b - a
	var length := d.length()
	var body := box(parent, Vector3(width, 0.3, length), Vector3.ZERO, color)
	var fwd := d.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd)
	body.global_transform = Transform3D(Basis(right, up, -fwd), (a + b) * 0.5 - up * 0.15)
	return body


## Water: floats whatever falls in and slows it down.
class Water extends Area3D:
	var top := 0.0

	func _physics_process(_delta: float) -> void:
		for b in get_overlapping_bodies():
			if b is RigidBody3D and not b.freeze:
				var depth := clampf((top - b.global_position.y) / 0.5 + 0.5, 0.0, 1.5)
				b.apply_central_force(Vector3.UP * b.mass * 9.8 * 1.35 * depth)
				b.linear_velocity *= 0.97
				b.angular_velocity *= 0.97


static func water(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var w := Water.new()
	w.collision_layer = 0
	w.collision_mask = 1
	w.top = pos.y + size.y * 0.5
	w.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	w.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.55, 0.95, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(mi)
	parent.add_child(w)


const TOWER_Y := 8.0
const ROOF2_Y := 4.0


static func _yard(main: Node, p: Node3D) -> Dictionary:
	floor_plane(p, Vector2(110, 110), 0.0, Color(0.42, 0.66, 0.33), Color(0.39, 0.62, 0.3), 55.0)
	# Concrete build pad with a grid on it.
	box(p, Vector3(26, 0.06, 26), Vector3(0, 0.03, 0), Color(0.6, 0.6, 0.58), 0.0, 0.95)
	for i in range(-13, 14, 2):
		box(p, Vector3(26, 0.004, 0.05), Vector3(0, 0.062, i), Color(0.42, 0.42, 0.42))
		box(p, Vector3(0.05, 0.004, 26), Vector3(i, 0.062, 0), Color(0.42, 0.42, 0.42))

	# Two-floor building, open at the front, with a ramp up to its roof.
	var wall := Color(0.86, 0.84, 0.78)
	var bx := -22.0
	var bz := -14.0
	box(p, Vector3(14, ROOF2_Y, 0.4), Vector3(bx, ROOF2_Y * 0.5, bz - 5), wall)
	box(p, Vector3(0.4, ROOF2_Y, 10), Vector3(bx - 7, ROOF2_Y * 0.5, bz), wall)
	box(p, Vector3(0.4, ROOF2_Y, 10), Vector3(bx + 7, ROOF2_Y * 0.5, bz), wall)
	box(p, Vector3(4, ROOF2_Y, 0.4), Vector3(bx - 5, ROOF2_Y * 0.5, bz + 5), wall)
	box(p, Vector3(14.4, 0.3, 10.4), Vector3(bx, ROOF2_Y - 0.15, bz), Color(0.6, 0.6, 0.62))
	box(p, Vector3(14.4, 1.0, 0.25), Vector3(bx, ROOF2_Y + 0.5, bz - 5.1), wall)
	box(p, Vector3(0.25, 1.0, 10.4), Vector3(bx - 7.1, ROOF2_Y + 0.5, bz), wall)
	ramp(p, Vector3(-3.0, 0.0, -11.0), Vector3(bx + 7.2, ROOF2_Y, -11.0), 3.0, Color(0.55, 0.55, 0.6))
	if not main.vr_active:
		make_sign(p, "WORKSHOP", Vector3(bx, ROOF2_Y - 0.8, bz + 5.25), 0.0, 0.005)

	# Launch tower: a long ramp up to a platform 8 m in the air.
	var tx := 22.0
	var tz := -20.0
	box(p, Vector3(6, 0.3, 6), Vector3(tx, TOWER_Y - 0.15, tz), Color(0.85, 0.45, 0.2))
	for o in [Vector2(-2.7, -2.7), Vector2(2.7, -2.7), Vector2(-2.7, 2.7), Vector2(2.7, 2.7)]:
		box(p, Vector3(0.4, TOWER_Y - 0.3, 0.4), Vector3(tx + o.x, (TOWER_Y - 0.3) * 0.5, tz + o.y), Color(0.45, 0.45, 0.5))
	box(p, Vector3(6, 1.0, 0.2), Vector3(tx, TOWER_Y + 0.5, tz - 3.0), Color(0.95, 0.8, 0.2))
	ramp(p, Vector3(tx, 0.0, 2.0), Vector3(tx, TOWER_Y, tz + 3.0), 3.0, Color(0.85, 0.45, 0.2))
	if not main.vr_active:
		make_sign(p, "LAUNCH TOWER", Vector3(tx, TOWER_Y + 1.6, tz - 3.0), 0.0, 0.005)

	# Halfpipe: two curved walls facing each other.
	var hx := 22.0
	var hz := 16.0
	var r := 3.0
	var segs := 6
	for side: float in [-1.0, 1.0]:
		for i in segs:
			var a0 := (PI / 2.0) * i / segs
			var a1 := (PI / 2.0) * (i + 1) / segs
			var p0 := Vector3(hx + side * (3.0 + r * sin(a0)), r - r * cos(a0), hz)
			var p1 := Vector3(hx + side * (3.0 + r * sin(a1)), r - r * cos(a1), hz)
			var seg := box(p, Vector3((p1 - p0).length() + 0.05, 0.2, 6.0), Vector3.ZERO, Color(0.35, 0.6, 0.9), 0.0, 0.3)
			var mid := (p0 + p1) * 0.5
			var ang: float = atan2(p1.y - p0.y, absf(p1.x - p0.x)) * side
			seg.global_transform = Transform3D(Basis(Vector3.BACK, ang), mid + Vector3(0.1 * sin(ang), -0.1 * cos(ang), 0))
	box(p, Vector3(6.2, 0.1, 6.0), Vector3(hx, 0.05, hz), Color(0.35, 0.6, 0.9), 0.0, 0.3)

	# Pool: low walls with water that floats things.
	var px := -20.0
	var pz := 16.0
	var rim := Color(0.92, 0.92, 0.95)
	box(p, Vector3(11, 0.8, 0.3), Vector3(px, 0.4, pz - 4), rim)
	box(p, Vector3(11, 0.8, 0.3), Vector3(px, 0.4, pz + 4), rim)
	box(p, Vector3(0.3, 0.8, 8.3), Vector3(px - 5.5, 0.4, pz), rim)
	box(p, Vector3(0.3, 0.8, 8.3), Vector3(px + 5.5, 0.4, pz), rim)
	box(p, Vector3(10.7, 0.02, 7.7), Vector3(px, 0.01, pz), Color(0.3, 0.7, 0.95))
	water(p, Vector3(10.7, 0.7, 7.7), Vector3(px, 0.35, pz))

	# Trees around the edge, a fence, and the sign.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 22:
		var a := TAU * i / 22.0 + rng.randf_range(-0.08, 0.08)
		var d := rng.randf_range(40.0, 47.0)
		tree(p, Vector3(cos(a) * d, 0, sin(a) * d), rng.randf_range(2.6, 4.0))
	var fence := Color(0.95, 0.95, 0.92)
	for side in [-50.0, 50.0]:
		box(p, Vector3(100, 0.6, 0.12), Vector3(0, 0.3, side), fence)
		box(p, Vector3(0.12, 0.6, 100), Vector3(side, 0.3, 0), fence)
	fence_player(p, Rect2(-49.5, -49.5, 99, 99), 0.0)
	if not main.vr_active:
		make_sign(p, "THE YARD", Vector3(0, 3.0, -14), 0.0, 0.008)
	return {"spawn": Vector3(0, 0, 10.0), "yaw": 0.0, "bounds": Rect2(-48, -48, 96, 96), "kill_y": -5.0}


# ---------------------------------------------------------------- sandbox layouts

## Toys for free play on each map. Locked items are skipped by spawn_item().
static func layout(name: String, m: Node) -> void:
	match name:
		"rooftop":
			for i in 4:
				m.spawn_item("Crate", Vector3(-2.5 + i * 1.2, ROOF_Y + 0.2, -1.5))
			m.spawn_item("Beach ball", Vector3(2.0, ROOF_Y + 0.3, 1.0))
			m.spawn_item("Ball", Vector3(1.0, ROOF_Y + 0.15, 2.5))
			m.spawn_gun(Vector3(0.4, ROOF_Y + 0.1, 3.0), Color("ff7b00"))
			m.spawn_item("Bat", Vector3(-0.6, ROOF_Y + 0.1, 3.0))
			for i in 3:
				m.spawn_item("Grenade", Vector3(-1.4 + i * 0.12, ROOF_Y + 0.05, 3.2))
			m.spawn_item("Barrel", Vector3(3.5, ROOF_Y, -1.0))
			for pos in [Vector3(-2, ROOF_Y, -3.5), Vector3(1.5, ROOF_Y, -4), Vector3(3, ROOF_Y, 0)]:
				m.spawn_ben(pos, 1.2)
		"warehouse":
			for row in 3:
				for i in 3 - row:
					m.spawn_item("Crate", Vector3(-6 + i * 0.42 + row * 0.21, 0.2 + row * 0.4, -3))
			for pos in [Vector3(5, 0, -4), Vector3(5.6, 0, -4.4), Vector3(5.3, 0, -5.0), Vector3(-2, 0, -6)]:
				m.spawn_item("Barrel", pos)
			m.spawn_gun(Vector3(-0.4, 0.1, 4.8), Color("3a86ff"))
			m.spawn_gun(Vector3(0.4, 0.1, 4.8), Color("ff7b00"))
			m.spawn_item("Bat", Vector3(1.2, 0.1, 4.8))
			for i in 4:
				m.spawn_item("Grenade", Vector3(-1.5 + i * 0.12, 0.05, 4.9))
			for pos in [Vector3(-3, 0, -1), Vector3(2, 0, -2), Vector3(0, 0, -5), Vector3(7, 0, 0)]:
				m.spawn_ben(pos, 1.2)
			m.spawn_item("Big Ben", Vector3(-8, 0, 2))
		"playground":
			m.spawn_item("Trampoline", Vector3(-2, 0, -2))
			m.spawn_item("Fan", Vector3(2.5, 0.3, 0))
			for i in 4:
				m.spawn_item("Ball", Vector3(-1 + i * 0.5, 0.2, 3))
			m.spawn_item("Beach ball", Vector3(0, 0.3, -1))
			m.spawn_item("Beach ball", Vector3(-4, 0.3, 0))
			m.spawn_item("Bat", Vector3(0.6, 0.1, 4.2))
			m.spawn_gun(Vector3(-0.4, 0.1, 4.2), Color("06d6a0"))
			for pos in [Vector3(-6, 0.12, -5), Vector3(-4, 0, 1), Vector3(5, 0, -2), Vector3(3, 0, 3), Vector3(-1, 0, -6)]:
				m.spawn_ben(pos, 1.2 if randf() < 0.7 else 0.6)
		"yard":
			_yard_layout(m)
		_:
			_room_layout(m)


static func _room_layout(m: Node) -> void:
	var c := 0.07
	for row in 4:
		for i in 4 - row:
			var x := (i - (3 - row) * 0.5) * (c + 0.002)
			m.spawn_toy("box", Vector3(c, c, c), Vector3(x, 0.75 + c * 0.5 + row * c, -0.7), m.random_color())
	for i in 3:
		m.spawn_toy("ball", Vector3(0.045, 0, 0), Vector3(-0.45 + i * 0.12, 0.8, -0.95), m.random_color())
	for i in 2:
		m.spawn_toy("cyl", Vector3(0.035, 0.12, 0), Vector3(0.38 + i * 0.12, 0.81, -0.95), m.random_color())
	var b := 0.25
	for y in 5:
		for x in 6:
			var off := 0.0 if y % 2 == 0 else b * 0.5
			m.spawn_toy("box", Vector3(b, b, b), Vector3(-0.75 + x * b + off - 0.06, b * 0.5 + y * b, -4.0), m.random_color(), 120.0)
	var pin_pos := [Vector2(0, 0), Vector2(-0.12, -0.2), Vector2(0.12, -0.2),
			Vector2(-0.24, -0.4), Vector2(0, -0.4), Vector2(0.24, -0.4)]
	for pp in pin_pos:
		m.spawn_toy("cyl", Vector3(0.04, 0.32, 0), Vector3(-2.3 + pp.x, 0.16, -2.2 + pp.y), Color(0.95, 0.95, 0.95), 300.0)
	m.spawn_toy("ball", Vector3(0.1, 0, 0), Vector3(-1.4, 0.1, -0.6), Color(0.15, 0.15, 0.2), 1500.0)
	m.spawn_toy("box", Vector3(0.4, 0.4, 0.4), Vector3(1.5, 0.2, -1.0), Color(0.75, 0.55, 0.3), 80.0)
	m.spawn_toy("box", Vector3(0.4, 0.4, 0.4), Vector3(1.55, 0.6, -1.05), Color(0.75, 0.55, 0.3), 80.0)
	m.spawn_toy("ball", Vector3(0.25, 0, 0), Vector3(-0.9, 0.25, -2.6), Color("f15bb5"), 15.0)
	m.spawn_gun(Vector3(-0.3, 0.8, -0.52), Color("ff7b00"))
	m.spawn_gun(Vector3(0.3, 0.8, -0.52), Color("3a86ff"))
	for i in 3:
		m.spawn_item("Grenade", Vector3(-0.6 + i * 0.09, 0.8, -0.62))
	m.spawn_ben(Vector3(0.9, 0.02, -2.8), 1.2)
	m.spawn_ben(Vector3(-0.4, 0.02, -3.1), 1.2)
	m.spawn_ben(Vector3(0.05, 0.77, -1.05), 0.3)
	for pos in [Vector3(3.6, 0, -4.2), Vector3(4.2, 0, -4.5), Vector3(3.9, 0, -5.0)]:
		m.spawn_item("Barrel", pos)
	var bat = m.spawn_item("Bat", Vector3(0.8, 0.45, -0.5))
	if bat:
		bat.rotation = Vector3(-1.2, 0, 0)


static func _yard_layout(m: Node) -> void:
	# Weapons table by the spawn.
	m.spawn_gun(Vector3(-0.6, 0.15, 8.0), Color("3a86ff"))
	m.spawn_gun(Vector3(0.2, 0.15, 8.0), Color("ff7b00"))
	m.spawn_item("Bat", Vector3(1.0, 0.15, 8.0))
	for i in 4:
		m.spawn_item("Grenade", Vector3(-1.6 + i * 0.12, 0.1, 8.2))
	# Crate pyramid and a domino run on the pad.
	for row in 4:
		for i in 4 - row:
			m.spawn_item("Crate", Vector3(-6 + i * 0.42 + row * 0.21, 0.26 + row * 0.4, -4))
	for i in 24:
		var t := i / 23.0
		var pos := Vector3(lerpf(2.0, 10.0, t), 0.0, -2.0 - sin(t * PI) * 4.0)
		var nxt := Vector3(lerpf(2.0, 10.0, t + 0.01), 0.0, -2.0 - sin((t + 0.01) * PI) * 4.0)
		var d: Node3D = m.spawn_toy("box", Vector3(0.1, 0.8, 0.4), pos + Vector3.UP * 0.47, Color.from_hsv(t, 0.7, 0.95))
		d.look_at(nxt + Vector3.UP * 0.47, Vector3.UP)
		d.rotate_object_local(Vector3.UP, PI / 2.0)
	# Toys around the place.
	m.spawn_item("Trampoline", Vector3(22, 0, -12))
	m.spawn_item("Fan", Vector3(4, 0.3, 4))
	for i in 3:
		m.spawn_item("Barrel", Vector3(21 + i * 0.9, 8.0, -21))
	for pos in [Vector3(-20, 1.0, 15), Vector3(-18, 1.0, 17)]:
		m.spawn_item("Beach ball", pos)
	for i in 5:
		m.spawn_item("Ball", Vector3(20 + i * 0.6, 0.3, 16))
	for i in 3:
		m.spawn_item("Crate", Vector3(-24 + i * 1.5, 0.2, -16))
	# Bens everywhere, and one big one.
	for pos in [Vector3(-3, 0, -1), Vector3(4, 0, -8), Vector3(-8, 0, 3), Vector3(10, 0, 6),
			Vector3(-22, ROOF2_Y, -14), Vector3(-20, 0, -12), Vector3(22, TOWER_Y, -19), Vector3(-17, 0, 10), Vector3(18, 0, 18)]:
		m.spawn_ben(pos, 1.2)
	m.spawn_item("Big Ben", Vector3(-6, 0, -18))
