extends Node3D
## benbox: a VR sandbox, a room full of physics toys you can grab, throw and stack.

const PALETTE := [
	Color("ef476f"), Color("ffd166"), Color("06d6a0"), Color("118ab2"),
	Color("8338ec"), Color("ff7b00"), Color("3a86ff"), Color("f15bb5"),
]

var xr_interface: XRInterface
var vr_active := false
var origin: XROrigin3D
var camera: XRCamera3D
var hands: Array = []
var toys: Node3D
var _cleanup_timer := 0.0

## Kept from _build_environment() for the day / night switch.
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var night := false
var slowmo := false
const SLOWMO_SCALE := 0.3

## Everything the spawn menus can make (see spawn_item()).
const ITEMS := ["Ben", "Big Ben", "Gun", "Grenade", "Barrel", "Bat", "Crate",
		"Ball", "Block", "Beach ball", "Toy"]
## VR: item the A button spawns; X cycles it (shown on the left wrist).
var selected_item := 0
var wrist_label: Label3D


func _ready() -> void:
	randomize()
	xr_interface = XRServer.find_interface("OpenXR")
	vr_active = xr_interface != null and xr_interface.is_initialized()
	if vr_active:
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr_interface.session_begun.connect(_on_session_begun)
	else:
		print("OpenXR not active: running desktop preview")

	_build_environment()
	_build_world()
	_build_player()
	toys = Node3D.new()
	toys.name = "Toys"
	add_child(toys)
	spawn_layout()

	if vr_active:
		_build_wrist_label()
	else:
		_setup_desktop_preview()


func _on_session_begun() -> void:
	# Run at 90 Hz when the headset supports it and keep physics in step.
	var rates: Array = xr_interface.get_available_display_refresh_rates()
	if rates.has(90.0):
		xr_interface.display_refresh_rate = 90.0
	var rate: float = xr_interface.display_refresh_rate
	if rate > 0.0:
		Engine.physics_ticks_per_second = roundi(rate)


# ---------------------------------------------------------------- world

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.55, 0.92)
	sky_mat.sky_horizon_color = Color(0.75, 0.85, 0.95)
	sky_mat.ground_horizon_color = Color(0.75, 0.85, 0.95)
	sky_mat.ground_bottom_color = Color(0.3, 0.35, 0.3)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_density = 0.0
	env.fog_light_color = Color(0.35, 0.05, 0.04)
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 15.0
	add_child(sun)


func _build_world() -> void:
	# Checkered floor, 1 m squares.
	var img := Image.create(256, 256, true, Image.FORMAT_RGB8)
	img.fill(Color(0.55, 0.58, 0.6))
	img.fill_rect(Rect2i(0, 0, 128, 128), Color(0.38, 0.42, 0.46))
	img.fill_rect(Rect2i(128, 128, 128, 128), Color(0.38, 0.42, 0.46))
	img.generate_mipmaps()
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = ImageTexture.create_from_image(img)
	floor_mat.uv1_scale = Vector3(20, 20, 1)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	floor_mat.roughness = 0.9
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	floor_shape.shape = box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	floor_mesh.material_override = floor_mat
	floor_body.add_child(floor_mesh)
	add_child(floor_body)

	# Table in front of the player (top surface at 0.75 m).
	var wood := Color(0.55, 0.36, 0.22)
	make_static_box(Vector3(1.4, 0.05, 0.8), Vector3(0, 0.725, -0.8), wood)
	for x in [-0.65, 0.65]:
		for z in [-1.15, -0.45]:
			make_static_box(Vector3(0.05, 0.7, 0.05), Vector3(x, 0.35, z), wood)

	# A ramp to roll things down.
	var ramp := make_static_box(Vector3(2.0, 0.1, 1.0), Vector3(2.6, 0.33, -2.2), Color(0.4, 0.45, 0.5))
	ramp.rotation.z = 0.33

	# Instructions sign.
	var sign := Label3D.new()
	sign.text = "BENBOX\n\nGrip / Trigger: grab & throw\nGun: hold grip, trigger shoots\nBat: hold grip and swing\nGrenade: let go to arm (2.5 s)\nX: pick item (left wrist)\nA: spawn it    B / Y: reset\nRight stick click: slow-mo\nLeft stick: move\nRight stick: turn"
	sign.font_size = 56
	sign.outline_size = 12
	sign.pixel_size = 0.0014
	sign.position = Vector3(-1.25, 1.45, -1.3)
	sign.rotation.y = deg_to_rad(35)
	add_child(sign)


func make_static_box(size: Vector3, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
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
	mat.roughness = 0.8
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
	return body


func _build_player() -> void:
	origin = XROrigin3D.new()
	origin.name = "XROrigin3D"
	add_child(origin)
	camera = XRCamera3D.new()
	camera.name = "XRCamera3D"
	camera.near = 0.02
	origin.add_child(camera)
	for left in [true, false]:
		var hand := VRHand.new()
		origin.add_child(hand)
		hand.setup(left, self)
		hands.append(hand)


# ---------------------------------------------------------------- toys

## kind: "box" (size = full extents), "ball" (size.x = radius),
## "cyl" (size.x = radius, size.y = height)
func spawn_toy(kind: String, size: Vector3, pos: Vector3, color: Color, density := 400.0) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.add_to_group("grabbable")
	body.collision_layer = 1
	body.collision_mask = 1 | 2
	body.continuous_cd = true
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	var volume := 0.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.15
	match kind:
		"ball":
			var s := SphereShape3D.new()
			s.radius = size.x
			cs.shape = s
			var m := SphereMesh.new()
			m.radius = size.x
			m.height = size.x * 2.0
			m.radial_segments = 24
			m.rings = 12
			mi.mesh = m
			volume = 4.0 / 3.0 * PI * pow(size.x, 3)
			pm.bounce = 0.55
			body.angular_damp = 0.6
		"cyl":
			var s := CylinderShape3D.new()
			s.radius = size.x
			s.height = size.y
			cs.shape = s
			var m := CylinderMesh.new()
			m.top_radius = size.x
			m.bottom_radius = size.x
			m.height = size.y
			m.radial_segments = 20
			mi.mesh = m
			volume = PI * size.x * size.x * size.y
		_:
			var s := BoxShape3D.new()
			s.size = size
			cs.shape = s
			var m := BoxMesh.new()
			m.size = size
			mi.mesh = m
			volume = size.x * size.y * size.z
	body.physics_material_override = pm
	body.mass = clampf(volume * density, 0.05, 25.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	mi.material_override = mat
	body.add_child(cs)
	body.add_child(mi)
	toys.add_child(body)
	body.global_position = pos
	return body


func random_color() -> Color:
	return PALETTE[randi() % PALETTE.size()]


func spawn_random(pos: Vector3) -> void:
	match randi() % 4:
		3:
			spawn_grenade(pos)
		0:
			var s := randf_range(0.06, 0.14)
			spawn_toy("box", Vector3(s, s, s), pos, random_color())
		1:
			spawn_toy("ball", Vector3(randf_range(0.04, 0.09), 0, 0), pos, random_color())
		2:
			spawn_toy("cyl", Vector3(randf_range(0.03, 0.05), randf_range(0.1, 0.2), 0), pos, random_color())


func spawn_layout() -> void:
	# Pyramid of small blocks on the table.
	var c := 0.07
	for row in 4:
		for i in 4 - row:
			var x := (i - (3 - row) * 0.5) * (c + 0.002)
			spawn_toy("box", Vector3(c, c, c), Vector3(x, 0.75 + c * 0.5 + row * c, -0.7), random_color())
	# Balls and cans on the table.
	for i in 3:
		spawn_toy("ball", Vector3(0.045, 0, 0), Vector3(-0.45 + i * 0.12, 0.8, -0.95), random_color())
	for i in 2:
		spawn_toy("cyl", Vector3(0.035, 0.12, 0), Vector3(0.38 + i * 0.12, 0.81, -0.95), random_color())

	# Wall of big blocks to knock over.
	var b := 0.25
	for y in 5:
		for x in 6:
			var off := 0.0 if y % 2 == 0 else b * 0.5
			spawn_toy("box", Vector3(b, b, b), Vector3(-0.75 + x * b + off - 0.06, b * 0.5 + y * b, -4.0), random_color(), 120.0)

	# Bowling pins and a ball.
	var pin_pos := [Vector2(0, 0), Vector2(-0.12, -0.2), Vector2(0.12, -0.2),
			Vector2(-0.24, -0.4), Vector2(0, -0.4), Vector2(0.24, -0.4)]
	for p in pin_pos:
		spawn_toy("cyl", Vector3(0.04, 0.32, 0), Vector3(-2.3 + p.x, 0.16, -2.2 + p.y), Color(0.95, 0.95, 0.95), 300.0)
	spawn_toy("ball", Vector3(0.1, 0, 0), Vector3(-1.4, 0.1, -0.6), Color(0.15, 0.15, 0.2), 1500.0)

	# Crates and a big light beach ball.
	spawn_toy("box", Vector3(0.4, 0.4, 0.4), Vector3(1.5, 0.2, -1.0), Color(0.75, 0.55, 0.3), 80.0)
	spawn_toy("box", Vector3(0.4, 0.4, 0.4), Vector3(1.55, 0.6, -1.05), Color(0.75, 0.55, 0.3), 80.0)
	spawn_toy("ball", Vector3(0.25, 0, 0), Vector3(-0.9, 0.25, -2.6), Color("f15bb5"), 15.0)


	# Guns on the front of the table.
	spawn_gun(Vector3(-0.3, 0.8, -0.52), Color("ff7b00"))
	spawn_gun(Vector3(0.3, 0.8, -0.52), Color("3a86ff"))

	# Grenades on the left of the table.
	for i in 3:
		spawn_grenade(Vector3(-0.6 + i * 0.09, 0.8, -0.62))

	# Wandering Bens: two in front of the wall, a little one on the table.
	spawn_npc(Vector3(0.9, 0.02, -2.8), 1.2)
	spawn_npc(Vector3(-0.4, 0.02, -3.1), 1.2)
	spawn_npc(Vector3(0.05, 0.77, -1.05), 0.3)

	# Explosive barrels off to the right, and a bat leaning on the table.
	for p in [Vector3(3.6, 0.38, -4.2), Vector3(4.2, 0.38, -4.5), Vector3(3.9, 0.38, -5.0)]:
		spawn_barrel(p)
	var bat := spawn_bat(Vector3(0.8, 0.45, -0.5))
	bat.rotation = Vector3(-1.2, 0, 0)


# ---------------------------------------------------------------- spawning

## The one place every spawn path (keys, menus, VR buttons) goes through.
func spawn_item(item: String, pos: Vector3) -> Node3D:
	match item:
		"Ben":
			return spawn_npc(_on_ground(pos), 1.2)
		"Big Ben":
			return spawn_npc(_on_ground(pos), 2.4)
		"Gun":
			return spawn_gun(pos, random_color())
		"Grenade":
			return spawn_grenade(pos)
		"Barrel":
			return spawn_barrel(_on_ground(pos) + Vector3.UP * (ExplosiveBarrel.HEIGHT * 0.5 + 0.01))
		"Bat":
			return spawn_bat(pos)
		"Crate":
			return spawn_toy("box", Vector3(0.4, 0.4, 0.4), pos, Color(0.75, 0.55, 0.3), 80.0)
		"Ball":
			return spawn_toy("ball", Vector3(0.1, 0, 0), pos, random_color(), 1500.0)
		"Block":
			return spawn_toy("box", Vector3(0.25, 0.25, 0.25), pos, random_color(), 120.0)
		"Beach ball":
			return spawn_toy("ball", Vector3(0.25, 0, 0), pos, Color("f15bb5"), 15.0)
		_:
			spawn_random(pos)
			return null


## Spawn an item in front of the camera, further away for big things.
func spawn_in_front(item: String) -> Node3D:
	var dist: float = {"Ben": 1.6, "Big Ben": 2.6, "Barrel": 1.3, "Crate": 1.2,
			"Block": 1.1, "Beach ball": 1.2}.get(item, 0.8)
	var fwd := -camera.global_basis.z
	if dist > 1.0:
		fwd.y = 0.0
		fwd = fwd.normalized()
	return spawn_item(item, camera.global_position + fwd * dist)


## The point on the floor (or table) under pos.
func _on_ground(pos: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 10.0, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty() or r.collider is RigidBody3D:
		return Vector3(pos.x, 0.02, pos.z)
	return r.position + Vector3.UP * 0.02


func spawn_barrel(pos: Vector3) -> ExplosiveBarrel:
	var b := ExplosiveBarrel.new()
	b.setup(self)
	toys.add_child(b)
	b.global_position = pos
	return b


## A baseball bat with its handle at the origin; it points along -Z like the gun.
func spawn_bat(pos: Vector3) -> RigidBody3D:
	var bat := RigidBody3D.new()
	bat.add_to_group("grabbable")
	bat.add_to_group("bat")
	bat.collision_layer = 1
	bat.collision_mask = 1 | 2
	bat.mass = 1.0
	bat.continuous_cd = true
	bat.set_meta("damage_mult", 2.5)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.8, 0.6, 0.38)
	wood.roughness = 0.55
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.034    # top = the hitting end (-Z after the rotation)
	barrel.bottom_radius = 0.016
	barrel.height = 0.62
	barrel.radial_segments = 14
	var mi := MeshInstance3D.new()
	mi.mesh = barrel
	mi.material_override = wood
	mi.rotation.x = -PI / 2
	mi.position = Vector3(0, 0, -0.39)
	bat.add_child(mi)
	var tape := StandardMaterial3D.new()
	tape.albedo_color = Color(0.1, 0.1, 0.12)
	var handle := CylinderMesh.new()
	handle.top_radius = 0.017
	handle.bottom_radius = 0.019
	handle.height = 0.18
	handle.radial_segments = 10
	var hi := MeshInstance3D.new()
	hi.mesh = handle
	hi.material_override = tape
	hi.rotation.x = -PI / 2
	hi.position = Vector3(0, 0, 0.0)
	bat.add_child(hi)
	var knob := SphereMesh.new()
	knob.radius = 0.026
	knob.height = 0.03
	var ki := MeshInstance3D.new()
	ki.mesh = knob
	ki.material_override = tape
	ki.position = Vector3(0, 0, 0.09)
	bat.add_child(ki)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.032
	shape.height = 0.8
	cs.shape = shape
	cs.rotation.x = PI / 2
	cs.position = Vector3(0, 0, -0.3)
	bat.add_child(cs)
	toys.add_child(bat)
	bat.global_position = pos
	return bat


# ---------------------------------------------------------------- targets & guns

var _ben_mesh: Mesh
var _ben_tex: Texture2D


func spawn_npc(pos: Vector3, h: float) -> BenNPC:
	if _ben_mesh == null:
		_ben_mesh = load("res://models/ben.obj")
		_ben_tex = load("res://models/ben.png")
	var ben := BenNPC.new()
	ben.setup_npc(self, _ben_mesh, _ben_tex, h)
	toys.add_child(ben)
	ben.global_position = pos
	ben.rotation.y = randf() * TAU
	return ben


func is_held(b: Object) -> bool:
	for h in hands:
		if h.held == b:
			return true
	return false


## A loud noise at pos: Bens within radius run away from it.
func alert(pos: Vector3, radius: float) -> void:
	for b in get_tree().get_nodes_in_group("npc"):
		if b.global_position.distance_to(pos) < radius:
			b.flee(pos)


func _gun_part(gun: Node3D, mesh: Mesh, pos: Vector3, rot_x: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.x = rot_x
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.4
	mat.metallic = 0.3
	mi.material_override = mat
	gun.add_child(mi)


## A pistol whose origin is the middle of the handle; the barrel points along -Z.
func spawn_gun(pos: Vector3, accent: Color) -> RigidBody3D:
	var gun := RigidBody3D.new()
	gun.add_to_group("grabbable")
	gun.add_to_group("gun")
	gun.collision_layer = 1
	gun.collision_mask = 1 | 2
	gun.mass = 0.8
	gun.continuous_cd = true
	var dark := Color(0.12, 0.12, 0.14)

	var slide := BoxMesh.new()
	slide.size = Vector3(0.032, 0.045, 0.18)
	_gun_part(gun, slide, Vector3(0, 0.05, -0.06), 0.0, accent)
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.011
	barrel.bottom_radius = 0.011
	barrel.height = 0.06
	barrel.radial_segments = 12
	_gun_part(gun, barrel, Vector3(0, 0.055, -0.175), PI / 2, dark)
	var grip := BoxMesh.new()
	grip.size = Vector3(0.028, 0.1, 0.04)
	_gun_part(gun, grip, Vector3(0, -0.005, 0.005), 0.3, dark)
	var trig := BoxMesh.new()
	trig.size = Vector3(0.006, 0.025, 0.008)
	_gun_part(gun, trig, Vector3(0, 0.015, -0.035), 0.3, dark)
	var sight := BoxMesh.new()
	sight.size = Vector3(0.006, 0.012, 0.01)
	_gun_part(gun, sight, Vector3(0, 0.078, -0.135), 0.0, dark)

	for spec in [[Vector3(0.032, 0.045, 0.2), Vector3(0, 0.05, -0.07)],
			[Vector3(0.028, 0.1, 0.04), Vector3(0, -0.005, 0.005)]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[0]
		cs.shape = box
		cs.position = spec[1]
		gun.add_child(cs)

	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.055, -0.21)
	gun.add_child(muzzle)
	toys.add_child(gun)
	gun.global_position = pos
	gun.rotation.z = PI / 2  # lying on its side
	return gun


func fire_gun(gun: RigidBody3D, hand: VRHand) -> void:
	var now := Time.get_ticks_msec()
	if now - int(gun.get_meta("last_shot", -1000)) < 120:
		return
	gun.set_meta("last_shot", now)
	var muzzle: Node3D = gun.get_node("Muzzle")
	var from: Vector3
	var dir: Vector3
	if desktop:
		# On PC, shoot exactly where the crosshair points.
		from = camera.global_position
		dir = -camera.global_basis.z
	else:
		from = muzzle.global_position
		dir = -muzzle.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1)
	var exclude: Array[RID] = [gun.get_rid()]
	for h in hands:
		if h.held and is_instance_valid(h.held):
			exclude.append(h.held.get_rid())
	q.exclude = exclude
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var end := from + dir * 60.0
	if not r.is_empty():
		end = r.position
		var c = r.collider
		if c is RigidBody3D:
			c.sleeping = false
			c.apply_impulse(dir * clampf(c.mass * 3.0, 2.0, 22.0), r.position - c.global_position)
		if c.has_method("on_shot"):
			c.on_shot(r.position)
			_play_sound(_get_sound("boing"), end, -2.0)
		_spark(end)
	_tracer(muzzle.global_position, end)
	_muzzle_flash(muzzle.global_position)
	_play_sound(_get_sound("shot"), muzzle.global_position, 0.0)
	hand.pulse(0.9, 0.06)
	alert(muzzle.global_position, 9.0)


func spawn_grenade(pos: Vector3) -> Grenade:
	var g := Grenade.new()
	g.setup(self)
	toys.add_child(g)
	g.global_position = pos
	return g


const BLAST_RADIUS := 4.5
var explosions := 0


## power scales the blast radius and force: grenades are 1.0, barrels 1.5.
func explode(pos: Vector3, power := 1.0) -> void:
	var radius := BLAST_RADIUS * power
	for b in toys.get_children():
		if not (b is RigidBody3D) or b.is_queued_for_deletion():
			continue
		var offset: Vector3 = b.global_position - pos
		var d := offset.length()
		if d > radius:
			continue
		var falloff := 1.0 - d / radius
		if b is Grenade and d < 2.0 * power:
			b.arm(randf_range(0.12, 0.3))  # chain reaction
		var dir := (offset + Vector3.UP * 0.4).normalized()
		b.sleeping = false
		b.apply_central_impulse(dir * 14.0 * power * falloff * b.mass)
		b.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * falloff * b.mass * 0.3)
		if b.has_method("on_blast"):
			if falloff > 0.1:
				b.on_blast(120.0 * power * falloff, pos)
		elif b.has_method("on_shot") and falloff > 0.15:
			b.on_shot(b.global_position)
	alert(pos, radius * 2.5)

	# Fireball, flash and boom.
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	ball.mesh = sm
	var fire := _unshaded(Color(1, 0.6, 0.15, 0.9))
	fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball.material_override = fire
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	ball.global_position = pos
	ball.scale = Vector3.ONE * 0.1
	var tw := ball.create_tween().set_parallel()
	tw.tween_property(ball, "scale", Vector3.ONE * 1.3 * power, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(fire, "albedo_color", Color(0.3, 0.3, 0.3, 0.0), 0.45)
	tw.chain().tween_callback(ball.queue_free)

	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.65, 0.3)
	light.light_energy = 8.0
	light.omni_range = 7.0
	add_child(light)
	light.global_position = pos + Vector3.UP * 0.3
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 0.0, 0.4)
	lt.tween_callback(light.queue_free)

	_play_sound(_get_sound("boom"), pos, 8.0 + (power - 1.0) * 3.0, 12.0)
	explosions += 1
	for h in hands:
		var d: float = h.global_position.distance_to(pos)
		if d < 8.0:
			h.pulse(clampf(1.0 - d / 8.0, 0.2, 1.0), 0.25)


func play_beep(p: Vector3) -> void:
	_play_sound(_get_sound("beep"), p, -8.0)


func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m


func _tracer(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.006, 0.006, length)
	mi.mesh = box
	mi.material_override = _unshaded(Color(1, 0.9, 0.4))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(b - a), (a + b) * 0.5)
	get_tree().create_timer(0.05).timeout.connect(mi.queue_free)


func _muzzle_flash(p: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.75, 0.35)
	light.light_energy = 3.0
	light.omni_range = 2.5
	add_child(light)
	light.global_position = p
	get_tree().create_timer(0.05).timeout.connect(light.queue_free)


func _spark(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.03
	sphere.height = 0.06
	mi.mesh = sphere
	mi.material_override = _unshaded(Color(1, 0.8, 0.3))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = p
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 0.05, 0.15)
	tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- sounds (synthesized)

var _sounds := {}


func _get_sound(kind: String) -> AudioStreamWAV:
	if _sounds.has(kind):
		return _sounds[kind]
	var rate := 22050
	var dur: float = {"shot": 0.35, "boom": 1.6, "beep": 0.06, "oof": 0.32, "die": 1.0}.get(kind, 0.4)
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var s := 0.0
		if kind == "shot":
			s = (randf() * 2.0 - 1.0) * exp(-t * 25.0) * 0.9 + sin(t * TAU * 85.0) * exp(-t * 18.0) * 0.6
		elif kind == "boom":
			# Low-passed noise rumble plus a deep thump.
			lp += ((randf() * 2.0 - 1.0) - lp) * 0.08
			s = lp * 3.0 * exp(-t * 3.5) + sin(t * TAU * (55.0 - t * 20.0)) * exp(-t * 4.0) * 0.8
			if t < 0.02:
				s += (randf() * 2.0 - 1.0) * 0.8
		elif kind == "beep":
			s = sin(t * TAU * 1900.0) * 0.5
		elif kind == "oof":
			# Low-passed buzz with a falling pitch: a grunt.
			phase += (200.0 - 90.0 * t / dur) / rate
			var saw := fmod(phase, 1.0) * 2.0 - 1.0
			lp += (saw - lp) * 0.18
			s = lp * minf(t * 60.0, 1.0) * exp(-t * 7.0) * 1.6
		elif kind == "die":
			# Long sad slide down with a wobble.
			phase += TAU * (420.0 * exp(-t * 2.2) + 60.0) * (1.0 + sin(t * TAU * 7.0) * 0.03) / rate
			s = (sin(phase) * 0.6 + sin(phase * 2.0) * 0.2) * minf(t * 30.0, 1.0) * (1.0 - t / dur)
		else:
			phase += TAU * (260.0 + 520.0 * exp(-t * 9.0)) / rate
			s = sin(phase) * exp(-t * 6.0) * 0.7
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_sounds[kind] = wav
	return wav


## Play one of the synthesized sounds by name ("oof", "die", "shot", ...).
func play_sfx(kind: String, p: Vector3, db := 0.0, pitch := 1.0) -> void:
	_play_sound(_get_sound(kind), p, db, 1.0, pitch)


func _play_sound(stream: AudioStream, p: Vector3, db: float, unit_size := 1.0, pitch := 1.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = db
	player.unit_size = unit_size
	player.pitch_scale = randf_range(0.92, 1.08) * pitch * Engine.time_scale
	add_child(player)
	player.global_position = p
	player.play()
	player.finished.connect(player.queue_free)


func reset_scene() -> void:
	clear_all()
	await get_tree().physics_frame
	spawn_layout()


# ---------------------------------------------------------------- sandbox tools

func clear_all() -> void:
	for h in hands:
		h.release(false)
	for t in toys.get_children():
		t.queue_free()


func toggle_slowmo() -> void:
	slowmo = not slowmo
	Engine.time_scale = SLOWMO_SCALE if slowmo else 1.0


## Tween between a sunny day and a dark red-sky night with fog.
func toggle_night() -> void:
	night = not night
	var tw := create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_ignore_time_scale(true)
	var d := 1.5
	if night:
		tw.tween_property(sky_mat, "sky_top_color", Color(0.06, 0.01, 0.02), d)
		tw.tween_property(sky_mat, "sky_horizon_color", Color(0.45, 0.06, 0.04), d)
		tw.tween_property(sky_mat, "ground_horizon_color", Color(0.45, 0.06, 0.04), d)
		tw.tween_property(sky_mat, "ground_bottom_color", Color(0.05, 0.02, 0.02), d)
		tw.tween_property(sun, "light_energy", 0.25, d)
		tw.tween_property(sun, "light_color", Color(1.0, 0.45, 0.35), d)
		tw.tween_property(env, "ambient_light_energy", 0.25, d)
		tw.tween_property(env, "fog_density", 0.06, d)
	else:
		tw.tween_property(sky_mat, "sky_top_color", Color(0.32, 0.55, 0.92), d)
		tw.tween_property(sky_mat, "sky_horizon_color", Color(0.75, 0.85, 0.95), d)
		tw.tween_property(sky_mat, "ground_horizon_color", Color(0.75, 0.85, 0.95), d)
		tw.tween_property(sky_mat, "ground_bottom_color", Color(0.3, 0.35, 0.3), d)
		tw.tween_property(sun, "light_energy", 1.1, d)
		tw.tween_property(sun, "light_color", Color.WHITE, d)
		tw.tween_property(env, "ambient_light_energy", 0.45, d)
		tw.tween_property(env, "fog_density", 0.0, d)


# ---------------------------------------------------------------- VR item picker

func _build_wrist_label() -> void:
	wrist_label = Label3D.new()
	wrist_label.font_size = 48
	wrist_label.outline_size = 10
	wrist_label.pixel_size = 0.0008
	wrist_label.position = Vector3(0.0, 0.035, 0.07)
	wrist_label.rotation_degrees = Vector3(-60, 0, 0)
	wrist_label.modulate = Color(1, 0.9, 0.4)
	hands[0].add_child(wrist_label)
	_update_wrist_label()


func cycle_item() -> void:
	selected_item = (selected_item + 1) % ITEMS.size()
	_update_wrist_label()


func _update_wrist_label() -> void:
	if wrist_label:
		wrist_label.text = "A: spawn\n< %s >" % ITEMS[selected_item]


func _physics_process(delta: float) -> void:
	_cleanup_timer += delta
	if _cleanup_timer > 1.0:
		_cleanup_timer = 0.0
		for t in toys.get_children():
			if t.global_position.y < -5.0:
				t.queue_free()


# ---------------------------------------------------------------- PC simulator

## Without a headset the game runs as a VR simulator: mouse look, WASD walk,
## the hands float in front of you and the mouse buttons grab with them.
## Pass "-- --shot <file.png>" to save a screenshot and quit (for testing).
var desktop := false
var shot_mode := false
var yaw := 0.0
var pitch := deg_to_rad(-15.0)
var reach := 0.45
var crosshair: Label
## Phone mode: on-screen touch controls instead of mouse and keyboard.
var touch_mode := false
var touch: TouchUI
## Esc pause menu and Tab spawn menu.
var menu: GameMenu


func _setup_desktop_preview() -> void:
	desktop = true
	var args := OS.get_cmdline_user_args()
	touch_mode = OS.has_feature("mobile") or args.has("--touch")
	camera.position = Vector3(0, 1.6, 0.35)
	camera.fov = 75
	for h in hands:
		h.desktop_mode = true
		h.show_when_tracked = false
		h.visible = true
	_build_hud()
	if touch_mode:
		touch = TouchUI.new()
		touch.setup(self)
		add_child(touch)
	menu = GameMenu.new()
	menu.setup(self)
	add_child(menu)

	var idx := args.find("--shot")
	if idx >= 0 and idx + 1 < args.size():
		shot_mode = true
		_take_screenshot(args[idx + 1])
	elif not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func touch_throw() -> void:
	var dir := -camera.global_basis.z
	if hands[1].held:
		hands[1].throw_forward(dir)
	elif hands[0].held:
		hands[0].throw_forward(dir)


func touch_reach() -> void:
	reach = 0.35 if reach > 0.7 else reach + 0.2


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var help := Label.new()
	if touch_mode:
		help.text = "Left side: walk   Drag: look   Aim the + at something and hold GRAB\n" + \
			"Guns: tap GRAB again to shoot   Grenades: let go or THROW, boom in 2.5 s\n" + \
			"SPAWN: pick an item   SLOW: slow-mo   MENU: pause"
	else:
		help.text = "BENBOX  -  VR simulator (no headset)\n" + \
		"Mouse: look    WASD: walk    Shift: run\n" + \
		"Left click (hold): right hand grab    Right click (hold): left hand grab\n" + \
		"Let go while flicking the mouse to throw    E / Q: throw right / left hand\n" + \
		"Guns stay in your hand: click again to SHOOT, E / Q to drop-throw\n" + \
		"Grenades: grab, then let go or press E / Q to throw. BOOM after 2.5 s\n" + \
		"Bat: hold the click and swing the mouse    Barrels explode when shot or hit hard\n" + \
		"Tab: spawn menu    F: toy    G: grenade    B: Ben    Scroll: reach\n" + \
		"T: slow-mo    C: clear all    N: day / night    R: reset    Esc: menu"
	var vh := get_viewport().get_visible_rect().size.y
	help.position = Vector2(14, 10)
	help.add_theme_font_size_override("font_size", int(vh * 0.028) if touch_mode else 15)
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 5)
	layer.add_child(help)
	crosshair = Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", int(vh * 0.05) if touch_mode else 30)
	crosshair.add_theme_color_override("font_outline_color", Color.BLACK)
	crosshair.add_theme_constant_override("outline_size", 6)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	layer.add_child(crosshair)


## The toy under the crosshair (within 3 m) that no hand is holding, or null.
func desktop_pick() -> RigidBody3D:
	var from := camera.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 3.0, 1)
	var exclude: Array[RID] = []
	for h in hands:
		if h.held and is_instance_valid(h.held):
			exclude.append(h.held.get_rid())
	q.exclude = exclude
	var space := get_world_3d().direct_space_state
	var r := space.intersect_ray(q)
	if r.is_empty():
		return null
	if r.collider is RigidBody3D and r.collider.is_in_group("grabbable"):
		return r.collider
	# Forgiving aim: take the nearest toy within 10 cm of where the ray landed.
	var sp := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.1
	sp.shape = s
	sp.transform = Transform3D(Basis.IDENTITY, r.position)
	sp.collision_mask = 1
	sp.exclude = exclude
	var best: RigidBody3D = null
	var best_d := INF
	for h in space.intersect_shape(sp, 16):
		var c = h.collider
		if c is RigidBody3D and c.is_in_group("grabbable"):
			var d: float = c.global_position.distance_to(r.position)
			if d < best_d:
				best_d = d
				best = c
	return best


func _process(delta: float) -> void:
	if not desktop:
		return
	camera.rotation = Vector3(pitch, yaw, 0)

	# The player keeps normal speed in slow-mo.
	delta /= Engine.time_scale
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir.z -= 1
	if Input.is_physical_key_pressed(KEY_S): dir.z += 1
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1
	if dir != Vector3.ZERO:
		var speed := 5.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 2.5
		camera.position += Basis(Vector3.UP, yaw) * dir.normalized() * speed * delta
	if touch and touch.stick != Vector2.ZERO:
		var st := Vector3(touch.stick.x, 0, touch.stick.y)
		camera.position += Basis(Vector3.UP, yaw) * st * 3.0 * delta

	# Hands float in front of the camera, pushed out by "reach".
	for h in hands:
		var side := -1.0 if h.is_left else 1.0
		var local := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-25), 0, 0)),
				Vector3(0.17 * side, -0.2, -reach))
		h.global_transform = camera.global_transform * local

	if touch_mode and not shot_mode:
		hands[1].desktop_grip = 1.0 if touch.grip_r else 0.0
		hands[0].desktop_grip = 1.0 if touch.grip_l else 0.0
	elif not shot_mode:
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		hands[1].desktop_grip = 1.0 if captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0.0
		hands[0].desktop_grip = 1.0 if captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else 0.0
	crosshair.modulate = Color(1, 0.85, 0.2) if desktop_pick() else Color.WHITE


func _unhandled_input(event: InputEvent) -> void:
	if not desktop:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		yaw -= event.relative.x * 0.0025
		pitch = clampf(pitch - event.relative.y * 0.0025, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if not captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			reach = minf(reach + 0.05, 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			reach = maxf(reach - 0.05, 0.25)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F:
				spawn_in_front("Toy")
			KEY_R:
				reset_scene()
			KEY_G:
				spawn_in_front("Grenade")
			KEY_B:
				spawn_in_front("Ben")
			KEY_T:
				toggle_slowmo()
			KEY_C:
				clear_all()
			KEY_N:
				toggle_night()
			KEY_E:
				hands[1].throw_forward(-camera.global_basis.z)
			KEY_Q:
				hands[0].throw_forward(-camera.global_basis.z)


func _fake_touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)


func _fake_drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	Input.parse_input_event(e)


func _look_at_point(p: Vector3) -> void:
	var d := p - camera.global_position
	yaw = atan2(-d.x, -d.z)
	pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _take_screenshot(path: String) -> void:
	var gun: Node3D = get_tree().get_nodes_in_group("gun")[1]
	var ben: Node3D = get_tree().get_nodes_in_group("target")[0]
	if OS.get_cmdline_user_args().has("--view-ben"):
		# Just look at a frozen Ben from close up.
		ben.freeze = true
		ben.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.6))
		for i in 30:
			_look_at_point(ben.global_position + Vector3(0, 0.6, 0))
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(path)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--npc-test"):
		await _npc_test(path)
		return
	if OS.get_cmdline_user_args().has("--menu-test"):
		await _menu_test(path)
		return
	if touch_mode:
		# Simulated fingers: tap GRAB RIGHT on a gun, walk with the stick, shoot a Ben.
		shot_mode = false
		var start := camera.global_position
		var s := get_viewport().get_visible_rect().size
		var u := s.y / 100.0
		var grab_btn := Vector2(s.x - 17 * u, s.y - 18 * u)
		var stick_at := Vector2(18 * u, s.y - 22 * u)
		for i in 220:
			if i < 30:
				_look_at_point(gun.global_position)
			elif i == 30:
				_fake_touch(0, grab_btn, true)
			elif i == 36:
				_fake_touch(0, grab_btn, false)
				print("touch grab holds: ", hands[1].held)
			elif i == 40:
				_fake_touch(1, stick_at, true)
			elif i == 41:
				_fake_drag(1, stick_at + Vector2(0, -12 * u))
			elif i == 100:
				print("walked: ", start.distance_to(camera.global_position))
			elif i > 120:
				_look_at_point(ben.global_position + Vector3(0, 0.8, 0))
				if i == 150:
					_fake_touch(0, grab_btn, true)
				elif i == 156:
					_fake_touch(0, grab_btn, false)
			await get_tree().physics_frame
		get_viewport().get_texture().get_image().save_png(path)
		print("ben hits: ", ben.hits)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--grenade-test"):
		# Grab a grenade, throw it at the big Ben, screenshot the explosion.
		var gr: Node3D = get_tree().get_nodes_in_group("grenade")[2]
		var ben_start := ben.global_position
		for i in 400:
			if i < 30:
				_look_at_point(gr.global_position)
			elif i == 30:
				hands[1].desktop_grip = 1.0
			elif i == 45:
				print("holding: ", hands[1].held, " is grenade: ", hands[1].held is Grenade)
			elif i < 90:
				_look_at_point(ben.global_position + Vector3(0, 1.6, 0))
			elif i == 90:
				hands[1].throw_forward(-camera.global_basis.z * 0.55)
				hands[1].desktop_grip = 0.0
			elif explosions > 0:
				for k in 6:
					await get_tree().process_frame
				break
			await get_tree().physics_frame
		get_viewport().get_texture().get_image().save_png(path)
		for k in 60:
			await get_tree().physics_frame
		print("explosions: ", explosions, "  ben hits: ", ben.hits, "  ben moved: ", ben_start.distance_to(ben.global_position))
		get_tree().quit()
		return
	# Test sequence: pick up the right gun, aim at the big Ben, shoot 4 times.
	for i in 200:
		if i < 40:
			_look_at_point(gun.global_position)
		elif i == 40:
			print("crosshair target: ", desktop_pick())
			hands[1].desktop_grip = 1.0
		elif i == 50:
			hands[1].desktop_grip = 0.0
			print("right hand holds: ", hands[1].held)
		elif i > 60:
			_look_at_point(ben.global_position + Vector3(0, 0.8, 0))
			if i in [100, 120, 140, 160]:
				hands[1].desktop_grip = 1.0
			elif i in [105, 125, 145, 165]:
				hands[1].desktop_grip = 0.0
		await get_tree().physics_frame
	print("ben hits: ", ben.hits, "  ben pos: ", ben.global_position)
	get_viewport().get_texture().get_image().save_png(path)
	print("Saved screenshot to ", path)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _save_shot(path: String, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var p := path.get_basename() + "_" + tag + ".png"
	get_viewport().get_texture().get_image().save_png(p)
	print("Saved ", p)


## --npc-test: Bens walk, flee from a gunshot, die from 3 shots and from a
## bat, and a barrel sets off the others.
func _npc_test(path: String) -> void:
	var bens: Array = get_tree().get_nodes_in_group("npc")
	var starts: Array = bens.map(func(b): return b.global_position)
	await _frames(300)
	var walked := 0.0
	for k in bens.size():
		walked = maxf(walked, starts[k].distance_to(bens[k].global_position))
	print("TEST walk: furthest Ben moved %.2f m in 5 s (want > 0.5)" % walked)

	# Pick up a gun, then shoot the first big Ben until it dies.
	var gun: Node3D = get_tree().get_nodes_in_group("gun")[1]
	for i in 40:
		_look_at_point(gun.global_position)
		await get_tree().physics_frame
	hands[1].desktop_grip = 1.0
	await _frames(10)
	hands[1].desktop_grip = 0.0
	await _frames(5)
	print("TEST holding gun: ", hands[1].held == gun)
	var target: BenNPC = bens[0]
	var others: Array = bens.filter(func(b): return b != target and b.height > 1.0)
	for i in 400:
		if not target.is_alive():
			break
		_look_at_point(target.global_position + Vector3.UP * 0.7)
		if i % 25 == 5:
			hands[1].desktop_grip = 1.0
		elif i % 25 == 10:
			hands[1].desktop_grip = 0.0
		if i == 12:
			print("TEST flee after first shot: ", others.map(func(b): return BenNPC.Mode.keys()[b.mode]))
		await get_tree().physics_frame
	print("TEST shots to kill: hits=%d hp=%d mode=%s (want 3, DEAD)" % [target.hits, target.hp, BenNPC.Mode.keys()[target.mode]])
	await _frames(30)
	await _save_shot(path, "dead")
	hands[1].desktop_grip = 0.0
	await _frames(5)
	hands[1].release(false)
	hands[1].gripping = false

	# Bat: pick one up off the floor and swing it through a Ben in front of us.
	camera.position = Vector3(6, 1.6, 4)
	var fwd := Vector3(0, 0, -1)
	var bat := spawn_bat(Vector3(6, 0.05, 4) + fwd * 0.9)
	bat.rotation.y = PI / 2
	await _frames(30)
	for i in 30:
		_look_at_point(bat.global_position + bat.global_basis.z * -0.3)
		await get_tree().physics_frame
	hands[1].desktop_grip = 1.0
	await _frames(15)
	print("TEST holding bat: ", hands[1].held == bat)
	var vic := spawn_npc(Vector3(6, 0.02, 4) + fwd * 1.0, 1.2)
	vic.freeze = true
	await _frames(20)
	vic.freeze = false
	var swings := 0
	var hp_log := []
	while vic.is_alive() and swings < 10:
		swings += 1
		# Stand it back up in the same spot for the next swing.
		vic.global_transform = Transform3D(Basis.IDENTITY, Vector3(6, 0.02, 4) + fwd * 1.0)
		vic.linear_velocity = Vector3.ZERO
		vic.angular_velocity = Vector3.ZERO
		# Wind up to the right, then a fast sweep to the left.
		for i in 20:
			yaw = lerpf(yaw, -1.3, 0.3)
			pitch = -0.8
			await get_tree().physics_frame
		for i in 8:
			yaw += 0.35
			await get_tree().physics_frame
			if swings == 1 and i == 3:
				await _save_shot(path, "swing")
		await _frames(20)
		hp_log.append(int(vic.hp))
	print("TEST bat: HP after each swing ", hp_log, "  dead: ", not vic.is_alive())
	hands[1].desktop_grip = 0.0
	await _frames(5)

	# Barrels: shoot one, the blast should set off the others.
	var barrels: Array = get_tree().get_nodes_in_group("barrel")
	camera.position = Vector3(1.5, 1.8, -0.5)
	_look_at_point(barrels[0].global_position)
	await _frames(5)
	var n0 := explosions
	barrels[0].on_shot(barrels[0].global_position)
	await _frames(12)
	await _save_shot(path, "barrels")
	await _frames(60)
	print("TEST barrel chain: %d explosions from %d barrels, %d left (want %d, 0)" % [
			explosions - n0, barrels.size(), get_tree().get_nodes_in_group("barrel").size(), barrels.size()])
	get_tree().quit()


## --menu-test: the pause and spawn menus, slow-mo and night.
func _menu_test(path: String) -> void:
	await _frames(30)
	menu.open_pause()
	await _frames(2)
	print("TEST paused: ", get_tree().paused)
	await _save_shot(path, "pause")
	menu._on_slow()
	menu._on_night()
	print("TEST slow-mo: time_scale=", Engine.time_scale)
	menu.open_spawn()
	await RenderingServer.frame_post_draw
	await _save_shot(path, "spawn")
	var before := toys.get_child_count()
	menu._spawn("Barrel")
	await _frames(2)
	print("TEST spawn from menu: paused=%s toys %d -> %d" % [get_tree().paused, before, toys.get_child_count()])
	for i in 120:
		await get_tree().process_frame
	await _save_shot(path, "night")
	get_tree().quit()
