extends Node3D
## benbox: a physics playground full of Bens. Runs the title screen, the
## sandbox and the levels on PC (mouse + keyboard), phones (touch) and VR.
## Maps are in maps.gd, levels in levels.gd, screens in ui.gd, sounds in
## sfx.gd, saved progress in game.gd, test runs in tests.gd.

const PALETTE := [
	Color("ef476f"), Color("ffd166"), Color("06d6a0"), Color("118ab2"),
	Color("8338ec"), Color("ff7b00"), Color("3a86ff"), Color("f15bb5"),
]

## Everything the spawn menus can make (see spawn_item()).
const ITEMS := ["Ben", "Big Ben", "Gun", "Grenade", "Barrel", "Bat", "Crate",
		"Ball", "Block", "Beach ball", "Trampoline", "Fan", "Toy"]

const SLOWMO_SCALE := 0.3
const BLAST_RADIUS := 4.5

var xr_interface: XRInterface
var vr_active := false
var vr_ui: VRUI
var origin: XROrigin3D
var camera: XRCamera3D
var hands: Array = []

## "title", "sandbox" or "level".
var mode := ""
var map_name := "room"
var map_info := {}
var world: Node3D           # the map's static geometry
var toys: Node3D            # everything that moves
var level_id := ""
var challenge: Challenge
var ui: GameUI
var sfx: Sfx
var juice: Juice

var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var night := false
var slowmo := false

var selected_item := 0
var wrist_label: Label3D
var explosions := 0
var _last_explosion_ms := -100000
var _cleanup_timer := 0.0
var _shake := 0.0
var _last_shove := 0
var _title_angle := 0.0
var _fall_speed := 0.0
var _last_boost := 0.0
## How high a ledge the PC / phone player steps up onto without jumping.
const STEP_UP := 0.6
## Seated mode (VR) raises the player this much.
const SEATED_BOOST := 0.45
## How far a VR hand can pull things from.
const PULL_RANGE := 4.0
## VR aim help: how far past a Ben's edge (metres per metre of distance) still hits.
const AIM_HELP := 0.04

# PC simulator / phone
var desktop := false
var shot_mode := false
var touch_mode := false
var touch: TouchUI
var yaw := 0.0
var pitch := deg_to_rad(-12.0)
var reach := 0.45


func _ready() -> void:
	randomize()
	xr_interface = XRServer.find_interface("OpenXR")
	var args := OS.get_cmdline_user_args()
	shot_mode = args.has("--shot")
	vr_active = xr_interface != null and xr_interface.is_initialized()
	if vr_active:
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr_interface.session_begun.connect(_on_session_begun)
	vr_active = vr_active or args.has("--vr-sim")   # test runs: fake headset, see tests.gd
	sfx = Sfx.new()
	add_child(sfx)
	juice = Juice.new()
	add_child(juice)
	juice.setup(self)
	_build_environment()
	_build_player()
	world = Node3D.new()
	add_child(world)
	toys = Node3D.new()
	add_child(toys)

	if vr_active:
		_setup_vr()
	else:
		_setup_desktop()

	var li := args.find("--level")
	var si := args.find("--sandbox")
	if li >= 0 and li + 1 < args.size():
		start_level(args[li + 1])
	elif si >= 0:
		start_sandbox(args[si + 1] if si + 1 < args.size() and not args[si + 1].begins_with("--") else "room")
	elif args.has("--shot"):
		start_sandbox("room")
	else:
		go_title("title")
	var shot := args.find("--shot")
	if shot >= 0 and shot + 1 < args.size():
		var t := Tests.new()
		add_child(t)
		t.run(self, args[shot + 1], args)


func _on_session_begun() -> void:
	var rates: Array = xr_interface.get_available_display_refresh_rates()
	if rates.has(90.0):
		xr_interface.display_refresh_rate = 90.0
	var rate: float = xr_interface.display_refresh_rate
	if rate > 0.0:
		Engine.physics_ticks_per_second = roundi(rate)


# ---------------------------------------------------------------- setup

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = Color(0.35, 0.05, 0.04)
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25.0
	add_child(sun)
	_set_day(true)


func _build_player() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	camera.near = 0.02
	origin.add_child(camera)
	for left in [true, false]:
		var hand := VRHand.new()
		origin.add_child(hand)
		hand.setup(left, self)
		hands.append(hand)


func _setup_desktop() -> void:
	desktop = true
	touch_mode = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")
	camera.fov = 75
	for h in hands:
		h.desktop_mode = true
		h.show_when_tracked = false
	if touch_mode:
		touch = TouchUI.new()
		touch.setup(self)
		add_child(touch)
	ui = GameUI.new()
	add_child(ui)
	ui.setup(self)


func _setup_vr() -> void:
	vr_ui = VRUI.new()
	add_child(vr_ui)
	vr_ui.setup(self)
	ui = vr_ui.ui
	ui.setup(self)
	_build_wrist_label()
	if get_viewport().use_xr:
		xr_interface.session_visible.connect(vr_ui.on_focus_lost)


# ---------------------------------------------------------------- modes

func _load_map(name: String) -> void:
	for h in hands:
		h.release(false)
	slowmo = false
	juice.reset()
	apply_time_scale()
	if night:
		_set_day(true)
	if challenge:
		challenge.queue_free()
		challenge = null
	world.queue_free()
	toys.queue_free()
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	toys = Node3D.new()
	toys.name = "Toys"
	add_child(toys)
	map_name = name
	map_info = Maps.build(name, self, world)
	place_player()
	if desktop:
		yaw = map_info.yaw
		pitch = deg_to_rad(-12.0)


## Stand the player on the map's start point. In VR the head ends up there,
## facing the map, wherever in their room the player really is.
func place_player() -> void:
	_fall_speed = 0.0
	if desktop:
		origin.global_position = map_info.spawn
		camera.position = Vector3(0, 1.6, 0)
		return
	var b := Basis(Vector3.UP, map_info.yaw - camera.basis.get_euler().y)
	var head := b * camera.position
	_last_boost = height_boost()
	origin.global_transform = Transform3D(b, map_info.spawn + Vector3(-head.x, height_boost(), -head.z))


## How far the VR player's feet are above their real floor (seated mode).
func height_boost() -> float:
	return SEATED_BOOST if vr_active and Game.settings.vr_seated else 0.0


func go_title(screen := "title") -> void:
	pause_game(false)
	mode = "title"
	level_id = ""
	_load_map("room")
	Maps.layout("room", self)
	_set_gameplay_visible(false)
	sfx.play_music("title")
	match screen:
		"levels":
			ui.show_levels()
		"maps":
			ui.show_maps()
		_:
			ui.show_title()


func start_sandbox(name: String) -> void:
	pause_game(false)
	mode = "sandbox"
	level_id = ""
	_load_map(name)
	Maps.layout(name, self)
	_enter_gameplay()


func start_level(id: String) -> void:
	var c := Levels.create(id)
	if c == null:
		push_error("No level " + id)
		return
	pause_game(false)
	mode = "level"
	level_id = id
	_load_map(c.map)
	challenge = c
	add_child(c)
	c.begin(self)
	_enter_gameplay()
	if ui:
		ui.intro(c)


func restart_level() -> void:
	start_level(level_id)


func _enter_gameplay() -> void:
	if ui and ui.is_open():
		ui.overlay.visible = false
		ui.screen = ""
	_set_gameplay_visible(true)
	sfx.play_music("play")
	if desktop and not touch_mode and not shot_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _set_gameplay_visible(on: bool) -> void:
	for h in hands:
		h.visible = on or vr_active
		h.process_mode = Node.PROCESS_MODE_INHERIT if (on or vr_active) else Node.PROCESS_MODE_DISABLED
	if wrist_label:
		wrist_label.visible = on and mode == "sandbox"
	if not on:
		for h in hands:
			h.wait_for_release()
	if ui:
		ui.set_hud(on)
		ui.help.text = help_text()
	if touch:
		touch.set_active(on)
	if not on and desktop:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_gameplay() -> bool:
	return mode == "sandbox" or mode == "level"


func pause_game(p: bool) -> void:
	get_tree().paused = p
	for h in hands:
		h.wait_for_release()
	if p:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if touch:
			touch.clear_touches()


## The UI closed its last screen.
func on_overlay_closed() -> void:
	pause_game(false)
	if is_gameplay() and desktop and not touch_mode and not shot_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_settings_changed() -> void:
	if vr_active:
		origin.global_position.y += height_boost() - _last_boost
		_last_boost = height_boost()
	if ui:
		ui.set_hud(is_gameplay())
		ui.help.text = help_text()


func level_finished(won: bool, stars: int, reason: String) -> void:
	var time: float = challenge.elapsed if challenge else 0.0
	if won:
		Game.record(level_id, stars, time)
	play_ui("win" if won else "fail")
	if won:
		toast("LEVEL COMPLETE!")
	await get_tree().create_timer(1.2, true, false, true).timeout
	if mode != "level":
		return
	if ui:
		ui.show_results(won, stars, time, reason)
	for i in stars:
		await get_tree().create_timer(0.25, true, false, true).timeout
		play_ui("star")


func toast(text: String) -> void:
	if ui:
		ui.toast(text)


## Short instruction for the current controls.
func hint(action: String) -> String:
	if vr_active:
		return {"grab": "point at it and squeeze the grip", "throw": "swing and let go", "shoot": "pull the trigger"}.get(action, "")
	if touch_mode:
		return {"grab": "hold GRAB RIGHT", "throw": "press THROW", "shoot": "tap GRAB again"}.get(action, "")
	return {"grab": "hold LEFT CLICK", "throw": "flick the mouse as you let go, or press E", "shoot": "click"}.get(action, "")


func help_text() -> String:
	if vr_active:
		return "Grip or trigger: grab. Point at far things to pull them to you.\n" + \
			"Swing and let go: throw    Fists: punch\n" + \
			"Gun: pull the trigger, let go of the grip to drop    Bat: hold the grip and swing\n" + \
			"Grenade: let go or throw, BOOM after 2.5 s\n" + \
			"Left stick: walk (click: run)    Right stick: turn\n" + \
			"Menu button or Y: pause\n\n" + \
			"Sandbox:\nB: spawn menu    A: spawn the item shown on your left wrist\n" + \
			"X: next item    Right stick click: slow-mo"
	if touch_mode:
		if mode == "level":
			return "Left side: walk   Drag: look   Aim the + and hold GRAB   THROW: throw   MENU: pause"
		return "Left side: walk   Drag: look   Aim the + and hold GRAB   Guns: tap GRAB to shoot\nSPAWN: items   SLOW: slow-mo   CLEAR   RESET   MENU: pause"
	var t := "Mouse: look    WASD: walk    Shift: run\n" + \
		"Hold left / right click: grab with right / left hand\n" + \
		"Flick the mouse as you let go, or E / Q: throw\n" + \
		"Guns and bats stay in your hand: click to shoot, swing the mouse to bat, E / Q to throw\n" + \
		"Grenades: let go or throw, BOOM after 2.5 s    Scroll: reach"
	if mode == "level":
		return t + "\nR: restart    Esc: menu"
	return t + "\nTab: spawn menu    F: toy    G: grenade    B: Ben    C: clear all    R: reset" + \
		"    T: slow-mo    N: night    Esc: menu"


## Where the player stands (feet).
func player_position() -> Vector3:
	var p := camera.global_position
	p.y = origin.global_position.y - height_boost()
	return p


## Keep a point inside the level's or map's area (Bens use this).
func clamp_to_map(p: Vector3) -> Vector3:
	var r: Rect2 = map_info.get("bounds", Rect2(-18, -18, 36, 36))
	if challenge and challenge.bounds.has_area():
		r = challenge.bounds
	p.x = clampf(p.x, r.position.x, r.end.x)
	p.z = clampf(p.z, r.position.y, r.end.y)
	return p


## Big Ben knocks the player back.
func shove_player(v: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_shove < 800:
		return
	_last_shove = now
	shake(0.6)
	play_sfx("thud", player_position() + Vector3.UP, 0.0)
	_move_player(v)


func seconds_since_explosion() -> float:
	return (Time.get_ticks_msec() - _last_explosion_ms) / 1000.0


func is_held(b: Object) -> bool:
	for h in hands:
		if h.held == b:
			return true
	return false


## Put something straight into the right hand.
func give_to_hand(body: RigidBody3D, right := true) -> void:
	var h: VRHand = hands[1 if right else 0]
	if desktop:
		_process(0.0)   # place the hands first
	body.global_position = h.grab_point.global_position
	h.force_grab(body)


# ---------------------------------------------------------------- spawning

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
	match randi() % 3:
		0:
			var s := randf_range(0.06, 0.14)
			spawn_toy("box", Vector3(s, s, s), pos, random_color())
		1:
			spawn_toy("ball", Vector3(randf_range(0.04, 0.09), 0, 0), pos, random_color())
		_:
			spawn_toy("cyl", Vector3(randf_range(0.03, 0.05), randf_range(0.1, 0.2), 0), pos, random_color())


## The one place every spawn path goes through. Locked items return null
## unless force is set (levels force their own items).
func spawn_item(item: String, pos: Vector3, force := false) -> Node3D:
	match item:
		"Ben":
			return spawn_ben(_on_ground(pos), 1.2)
		"Big Ben":
			return spawn_ben(_on_ground(pos), 2.4)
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
		"Trampoline":
			var t := Trampoline.new()
			t.setup(self)
			toys.add_child(t)
			t.global_position = _on_ground(pos)
			return t
		"Fan":
			var f := Fan.new()
			f.setup(self)
			toys.add_child(f)
			f.global_position = _on_ground(pos) + Vector3.UP * 0.31
			return f
		_:
			spawn_random(pos)
			return null


## Spawn an item in front of the camera, further away for big things.
func spawn_in_front(item: String) -> Node3D:
	var dist: float = {"Ben": 1.6, "Big Ben": 2.6, "Barrel": 1.3, "Crate": 1.2, "Block": 1.1,
			"Beach ball": 1.2, "Trampoline": 1.8, "Fan": 1.3}.get(item, 0.8)
	var fwd := -camera.global_basis.z
	if dist > 1.0:
		fwd.y = 0.0
		fwd = fwd.normalized()
	var n := spawn_item(item, camera.global_position + fwd * dist)
	if n is Fan:
		n.rotation.y = atan2(-fwd.x, -fwd.z)   # its -Z (the wind) points away from the player
	return n


## The point on the floor (or table) under pos.
func _on_ground(pos: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 20.0, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty() or r.collider is RigidBody3D:
		return Vector3(pos.x, map_info.get("spawn", Vector3.ZERO).y + 0.02, pos.z)
	return r.position + Vector3.UP * 0.02


func spawn_ben(pos: Vector3, h: float, color := Color(0, 0, 0, 0)) -> Ben:
	var b := Ben.new()
	b.setup(self, h, color)
	toys.add_child(b)
	b.global_position = pos
	b.rotation.y = randf() * TAU
	return b


func spawn_barrel(pos: Vector3) -> ExplosiveBarrel:
	var b := ExplosiveBarrel.new()
	b.setup(self)
	toys.add_child(b)
	b.global_position = pos
	return b


func spawn_vase(pos: Vector3) -> Vase:
	var v := Vase.new()
	v.setup(self)
	toys.add_child(v)
	v.global_position = pos
	return v


func spawn_grenade(pos: Vector3) -> Grenade:
	var g := Grenade.new()
	g.setup(self)
	toys.add_child(g)
	g.global_position = pos
	return g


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
	barrel.top_radius = 0.034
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
## Optional meta "ammo" limits the shots (levels use it).
func spawn_gun(pos: Vector3, accent: Color) -> RigidBody3D:
	var gun := RigidBody3D.new()
	gun.add_to_group("grabbable")
	gun.add_to_group("gun")
	gun.collision_layer = 1
	gun.collision_mask = 1 | 2
	gun.mass = 0.8
	gun.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM   # turn around the handle
	gun.center_of_mass = Vector3.ZERO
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
	gun.rotation.z = PI / 2
	return gun


## Where a shot fired now would go: {from, dir, end, collider (or null)}.
## In VR a shot that would only just miss a standing Ben bends towards him.
func aim_shot(gun: RigidBody3D, hand: VRHand) -> Dictionary:
	var from := camera.global_position
	var dir := -camera.global_basis.z
	if not desktop:
		var t := hand.gun_transform()
		from = t * (gun.get_node("Muzzle") as Node3D).position
		dir = -t.basis.z
	var exclude: Array[RID] = [gun.get_rid()]
	for h in hands:
		if h.held and is_instance_valid(h.held):
			exclude.append(h.held.get_rid())
	var s := _shot_ray(from, dir, exclude)
	if desktop or s.collider is RigidBody3D:
		return s
	var best_miss := INF
	for b in get_tree().get_nodes_in_group("npc"):
		if not b.is_standing():
			continue
		var to: Vector3 = b.global_position + Vector3.UP * b.height * 0.55 - from
		var along := to.dot(dir)
		var miss := (to - dir * along).length()
		if along < 0.3 or miss > b.height * 0.25 + along * AIM_HELP or miss > best_miss:
			continue
		var helped := _shot_ray(from, to.normalized(), exclude)
		if helped.collider == b:
			best_miss = miss
			s = helped
	return s


func _shot_ray(from: Vector3, dir: Vector3, exclude: Array[RID]) -> Dictionary:
	var end := from + dir * 60.0
	var q := PhysicsRayQueryParameters3D.create(from, end, 1)
	q.exclude = exclude
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return {"from": from, "dir": dir, "end": end if r.is_empty() else r.position, "collider": null if r.is_empty() else r.collider}


func fire_gun(gun: RigidBody3D, hand: VRHand) -> void:
	var now := Time.get_ticks_msec()
	if now - int(gun.get_meta("last_shot", -1000)) < 120:
		return
	gun.set_meta("last_shot", now)
	var muzzle: Node3D = gun.get_node("Muzzle")
	var ammo := int(gun.get_meta("ammo", -1))
	if ammo == 0:
		play_sfx("click", muzzle.global_position, 0.0)
		toast("Out of ammo")
		return
	if ammo > 0:
		gun.set_meta("ammo", ammo - 1)
	var s := aim_shot(gun, hand)
	var dir: Vector3 = s.dir
	var end: Vector3 = s.end
	if s.collider:
		var c = s.collider
		if c is RigidBody3D:
			c.sleeping = false
			c.apply_impulse(dir * clampf(c.mass * 3.0, 2.0, 22.0), end - c.global_position)
		if c.has_method("on_shot"):
			c.on_shot(end)
			play_sfx("boing", end, -2.0)
		_spark(end)
	_tracer(muzzle.global_position, end)
	_muzzle_flash(muzzle.global_position)
	play_sfx("shot", muzzle.global_position, 0.0)
	hand.pulse(0.9, 0.06)
	shake(0.08)
	alert(muzzle.global_position, 9.0)


## A loud noise at pos: Bens within radius run away from it.
func alert(pos: Vector3, radius: float) -> void:
	for b in get_tree().get_nodes_in_group("npc"):
		if b.global_position.distance_to(pos) < radius:
			b.flee(pos)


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
			b.arm(randf_range(0.12, 0.3))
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
	_last_explosion_ms = Time.get_ticks_msec()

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
	_debris(pos, power)
	puff(pos, Color(0.35, 0.33, 0.32), int(24 * power), 0.35 * power)

	play_sfx("boom", pos, 8.0 + (power - 1.0) * 3.0, 1.0, 12.0)
	explosions += 1
	var pd := player_position().distance_to(pos)
	shake(clampf(1.2 - pd / 10.0, 0.1, 1.0) * power)
	for h in hands:
		var d: float = h.global_position.distance_to(pos)
		if d < 8.0:
			h.pulse(clampf(1.0 - d / 8.0, 0.2, 1.0), 0.25)


func play_beep(p: Vector3) -> void:
	play_sfx("beep", p, -8.0)


# ---------------------------------------------------------------- effects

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
	puff(p, Color(0.8, 0.8, 0.75), 6, 0.06)


## A one-shot cloud of dust or smoke.
func puff(pos: Vector3, color: Color, amount := 12, size := 0.12) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(amount, 2)
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.5
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.2 + size * 3.0
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var m := SphereMesh.new()
	m.radius = size * 0.5
	m.height = size
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	m.material = mat
	p.mesh = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


func _debris(pos: Vector3, power: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(18 * power)
	p.lifetime = 1.4
	p.direction = Vector3.UP
	p.spread = 70.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.0 * power
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	var m := BoxMesh.new()
	m.size = Vector3(0.05, 0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.18, 0.16)
	m.material = mat
	p.mesh = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


## Shake the PC camera (0..1).
func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


# ---------------------------------------------------------------- sounds

func play_sfx(kind: String, p: Vector3, db := 0.0, pitch := 1.0, unit_size := 1.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = sfx.get_sound(kind)
	player.volume_db = db
	player.unit_size = unit_size
	player.bus = "SFX"
	player.pitch_scale = maxf(randf_range(0.92, 1.08) * pitch * sound_time_scale(), 0.05)
	add_child(player)
	player.global_position = p
	player.play()
	player.finished.connect(player.queue_free)


## Interface sound (not positional, plays while paused).
func play_ui(kind: String, db := -4.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = sfx.get_sound(kind)
	player.volume_db = db
	player.bus = "SFX"
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


# ---------------------------------------------------------------- sandbox tools

func reset_scene() -> void:
	if mode == "level":
		restart_level()
	elif mode == "sandbox":
		start_sandbox(map_name)


func clear_all() -> void:
	for h in hands:
		h.release(false)
	for t in toys.get_children():
		t.queue_free()


func toggle_slowmo() -> void:
	if mode != "sandbox":
		return
	slowmo = not slowmo
	apply_time_scale()
	toast("Slow-mo " + ("on" if slowmo else "off"))


## Game speed: sandbox slow-mo times the hit effects' freeze and slow moments.
func apply_time_scale() -> void:
	Engine.time_scale = sound_time_scale() * juice.stop_scale


## Game speed without hit freezes (a freeze would drop sounds to a growl).
func sound_time_scale() -> float:
	return (SLOWMO_SCALE if slowmo else 1.0) * juice.slow_scale


func toggle_night() -> void:
	if mode != "sandbox":
		return
	night = not night
	var tw := create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_ignore_time_scale(true)
	var d := 1.5
	var target := _sky_values(not night)
	for k in target:
		var parts: PackedStringArray = k.split(":")
		var obj: Object = {"sky": sky_mat, "sun": sun, "env": env}[parts[0]]
		tw.tween_property(obj, parts[1], target[k], d)


func _sky_values(day: bool) -> Dictionary:
	if day:
		return {"sky:sky_top_color": Color(0.32, 0.55, 0.92), "sky:sky_horizon_color": Color(0.75, 0.85, 0.95),
				"sky:ground_horizon_color": Color(0.75, 0.85, 0.95), "sky:ground_bottom_color": Color(0.3, 0.35, 0.3),
				"sun:light_energy": 1.1, "sun:light_color": Color.WHITE, "env:ambient_light_energy": 0.45, "env:fog_density": 0.0}
	return {"sky:sky_top_color": Color(0.06, 0.01, 0.02), "sky:sky_horizon_color": Color(0.45, 0.06, 0.04),
			"sky:ground_horizon_color": Color(0.45, 0.06, 0.04), "sky:ground_bottom_color": Color(0.05, 0.02, 0.02),
			"sun:light_energy": 0.25, "sun:light_color": Color(1.0, 0.45, 0.35), "env:ambient_light_energy": 0.25, "env:fog_density": 0.06}


func _set_day(day: bool) -> void:
	night = not day
	var v := _sky_values(day)
	for k in v:
		var parts: PackedStringArray = k.split(":")
		var obj: Object = {"sky": sky_mat, "sun": sun, "env": env}[parts[0]]
		obj.set(parts[1], v[k])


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


# ---------------------------------------------------------------- PC simulator

func touch_throw() -> void:
	var dir := -camera.global_basis.z
	if hands[1].held:
		hands[1].throw_forward(dir)
	elif hands[0].held:
		hands[0].throw_forward(dir)


func touch_reach() -> void:
	reach = 0.35 if reach > 0.7 else reach + 0.2


## The toy under the crosshair (within 3 m) that no hand is holding, or null.
func desktop_pick() -> RigidBody3D:
	if not is_gameplay():
		return null
	return pick_along(camera.global_position, -camera.global_basis.z, 3.0)


## The nearest free toy along a ray (or right next to where it lands), or null.
func pick_along(from: Vector3, dir: Vector3, reach_m: float, bens := true) -> RigidBody3D:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach_m, 1)
	var exclude: Array[RID] = []
	for h in hands:
		if h.held and is_instance_valid(h.held):
			exclude.append(h.held.get_rid())
	q.exclude = exclude
	var space := get_world_3d().direct_space_state
	var r := space.intersect_ray(q)
	if r.is_empty():
		return null
	if _can_pick(r.collider, bens):
		return r.collider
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
		if _can_pick(c, bens):
			var d: float = c.global_position.distance_to(r.position)
			if d < best_d:
				best_d = d
				best = c
	return best


func _can_pick(c: Object, bens: bool) -> bool:
	return c is RigidBody3D and c.is_in_group("grabbable") and (bens or not (c is Ben or c.is_in_group("ragdoll_part")))


## Walk the player, sliding along walls (collision layer 4).
func _move_player(motion: Vector3) -> void:
	if motion.length() < 0.00001:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.25
	q.shape = s
	q.collision_mask = Maps.PLAYER_LAYER
	var from := camera.global_position
	from.y = player_position().y + 0.9
	for m in [motion, Vector3(motion.x, 0, 0), Vector3(0, 0, motion.z)]:
		q.transform = Transform3D(Basis.IDENTITY, from)
		q.motion = m
		var res := space.cast_motion(q)
		if res.is_empty() or res[0] >= 1.0:
			_shift_player(m)
			return
		if res[0] > 0.01 and m == motion:
			_shift_player(m * res[0] * 0.95)
			return


## In VR the headset owns the camera, so the whole play space moves instead.
func _shift_player(m: Vector3) -> void:
	if desktop:
		camera.global_position += m
	else:
		origin.global_position += m


## The floor height under a point near the player's feet (-INF: nothing there).
func _floor_at(feet: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * STEP_UP, feet + Vector3.DOWN * 60.0, Maps.PLAYER_LAYER)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return r.position.y if not r.is_empty() else -INF


## Keeps the player standing on whatever is under them: walks up
## ramps and low steps, and falls off edges. Falling off the map respawns.
func _follow_ground(dt: float) -> void:
	var feet := player_position()
	var floor_y := _floor_at(feet)
	if vr_active and floor_y < feet.y - STEP_UP and _fall_speed == 0.0:
		# Leaning your head over an edge isn't stepping off it.
		for o in [Vector3(0.3, 0, 0), Vector3(-0.3, 0, 0), Vector3(0, 0, 0.3), Vector3(0, 0, -0.3)]:
			floor_y = maxf(floor_y, _floor_at(feet + o))
	var up := height_boost()
	if floor_y >= feet.y - 0.03:
		_fall_speed = 0.0
		# Ease up steps so the camera doesn't pop.
		origin.global_position.y = up + (lerpf(feet.y, floor_y, minf(dt * 18.0, 1.0)) if floor_y - feet.y > 0.05 else floor_y)
	else:
		_fall_speed = minf(_fall_speed + 9.8 * dt, 30.0)
		origin.global_position.y = up + maxf(feet.y - _fall_speed * dt, floor_y)
		if vr_ui:
			vr_ui.motion = 1.0
	if origin.global_position.y < float(map_info.get("kill_y", -5.0)) - 3.0:
		place_player()
		toast("Whoops!")


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	if vr_active:
		if is_gameplay() and not get_tree().paused:
			_follow_ground(minf(real_delta, 0.05))
		return
	if mode == "title":
		# Slow orbit around the room behind the menus.
		_title_angle += real_delta * 0.07
		camera.global_position = Vector3(sin(_title_angle) * 4.2, 1.9, cos(_title_angle) * 4.2 - 2.0)
		camera.look_at(Vector3(0, 0.7, -2.0))
		return
	camera.rotation = Vector3(pitch, yaw, 0)
	if _shake > 0.0:
		_shake = maxf(_shake - real_delta * 2.5, 0.0)
		var a := _shake * _shake * 0.12
		camera.h_offset = randf_range(-a, a)
		camera.v_offset = randf_range(-a, a)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	if not get_tree().paused:
		var dir := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W): dir.z -= 1
		if Input.is_physical_key_pressed(KEY_S): dir.z += 1
		if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
		if Input.is_physical_key_pressed(KEY_D): dir.x += 1
		if dir != Vector3.ZERO and not shot_mode:
			var speed := 5.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 2.5
			_move_player(Basis(Vector3.UP, yaw) * dir.normalized() * speed * real_delta)
		if touch and touch.stick != Vector2.ZERO:
			_move_player(Basis(Vector3.UP, yaw) * Vector3(touch.stick.x, 0, touch.stick.y) * 3.0 * real_delta)
		if not shot_mode:
			_follow_ground(real_delta)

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


func _physics_process(delta: float) -> void:
	_cleanup_timer += delta
	if _cleanup_timer > 1.0:
		_cleanup_timer = 0.0
		for t in toys.get_children():
			if t.global_position.y < -5.0:
				t.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not desktop or not is_gameplay() or (ui and ui.is_open()) or touch_mode:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var sens: float = 0.0025 * float(Game.settings.mouse_sensitivity)
	if event is InputEventMouseMotion and captured:
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if not captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			reach = minf(reach + 0.05, 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			reach = maxf(reach - 0.05, 0.25)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E:
				hands[1].throw_forward(-camera.global_basis.z)
			KEY_Q:
				hands[0].throw_forward(-camera.global_basis.z)
			KEY_R:
				reset_scene()
		if mode != "sandbox":
			return
		match event.physical_keycode:
			KEY_F:
				spawn_in_front("Toy")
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
