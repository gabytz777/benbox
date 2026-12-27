class_name VRHand
extends XRController3D
## One VR hand: a procedural hand model whose fingers follow the controller's
## grip and trigger, plus grabbing, throwing, spawning and locomotion input.

const GRAB_RADIUS := 0.08
const MOVE_SPEED := 2.2
const RUN_SPEED := 4.5
const SNAP_ANGLE := deg_to_rad(30.0)
const MAX_CURL := [1.25, 1.45, 0.95]

var is_left := false
var main: Node
var model: Node3D
var fingers: Array = []   # 4 fingers, each an Array of 3 joint nodes
var thumb: Array = []     # 3 thumb joint nodes
var curl_index := 0.0
var curl_rest := 0.0
var curl_thumb := 0.0

var grab_point: Node3D
var palm_body: AnimatableBody3D
var held: RigidBody3D = null
var held_offset := Transform3D.IDENTITY
var gripping := false
var prev_ax := false
var prev_stick_click := false
## How fast the palm moves (m/s); Bens take punch damage from it.
var palm_velocity := Vector3.ZERO
var _prev_palm := Vector3.ZERO
## Bats are held at this angle to the aim ray: pointing up and forward.
const BAT_GRIP := Vector3(deg_to_rad(55), 0, 0)
## On PC the bat points along the crosshair, so it sweeps through what you look at.
const BAT_GRIP_PC := Vector3.ZERO
var snap_ready := true
var trigger_armed := false
## Set when a menu opens or closes: the hand does nothing new until the grip
## and trigger are let go, so clicking a button never grabs or shoots.
var waiting := false
## The menu pointer (vr_ui.gd) has already used this trigger pull.
var trigger_held := false
var _running := false
## A far object is on its way into the hand (seconds since it was grabbed), or -1.
var _pull_time := -1.0
var _marker: MeshInstance3D
## The gun was picked up (or squeezed since) with the grip, so letting go of the
## grip drops it. Picked up with just the trigger, it stays in the hand.
var _gun_gripped := false
var _laser: MeshInstance3D
var _laser_dot: MeshInstance3D
var _laser_mat: StandardMaterial3D

## Desktop test mode (no headset): values are set from main.gd instead of the controller.
var desktop_mode := false
var desktop_grip := 0.0
var desktop_trigger := 0.0


func setup(left: bool, main_node: Node) -> void:
	is_left = left
	main = main_node
	name = "LeftHand" if left else "RightHand"
	tracker = &"left_hand" if left else &"right_hand"
	pose = &"grip"
	var sx := -1.0 if left else 1.0

	model = _build_hand_model()
	add_child(model)

	# Point (in grip space) where objects get grabbed: inside the closed fist.
	grab_point = Node3D.new()
	grab_point.name = "GrabPoint"
	grab_point.position = Vector3(0.01 * sx, -0.005, -0.02)
	add_child(grab_point)

	# Solid palm so you can push and swat things.
	palm_body = AnimatableBody3D.new()
	palm_body.name = "PalmBody"
	palm_body.sync_to_physics = true
	palm_body.collision_layer = 2
	palm_body.collision_mask = 0
	palm_body.position = Vector3(0.035 * sx, 0.025, 0.0)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.035
	shape.shape = sphere
	palm_body.add_child(shape)
	add_child(palm_body)

	# Shows what a VR hand would pull over from afar.
	_marker = MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.018
	mm.height = 0.036
	mm.radial_segments = 12
	mm.rings = 6
	_marker.mesh = mm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(1, 0.85, 0.2, 0.85)
	_marker.material_override = mat
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.top_level = true
	_marker.visible = false
	add_child(_marker)
	_build_laser()


func _build_laser() -> void:
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.disable_fog = true
	var beam := BoxMesh.new()
	beam.size = Vector3(0.003, 0.003, 1.0)
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 10
	dot.rings = 5
	_laser = MeshInstance3D.new()
	_laser.mesh = beam
	_laser_dot = MeshInstance3D.new()
	_laser_dot.mesh = dot
	for mi in [_laser, _laser_dot]:
		mi.material_override = _laser_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)


## Laser sight on a held gun: shows exactly where the next shot lands.
func _update_laser() -> void:
	var on: bool = not desktop_mode and _holding_gun() and _pull_time < 0.0 \
			and Game.settings.vr_laser and main.is_gameplay()
	_laser.visible = on
	_laser_dot.visible = on
	if not on:
		return
	var s: Dictionary = main.aim_shot(held, self)
	var d: Vector3 = s.end - s.from
	var length := maxf(d.length(), 0.01)
	_laser_mat.albedo_color = Color(0.3, 1.0, 0.3) if s.collider is Ben or s.collider is Ragdoll.Part else Color(1, 0.15, 0.1)
	var up := Vector3.UP if absf(s.dir.y) < 0.95 else Vector3.RIGHT
	_laser.global_transform = Transform3D(Basis.looking_at(s.dir, up) * Basis.from_scale(Vector3(1, 1, length)), (s.from + s.end) * 0.5)
	# Grow with distance so the dot stays easy to see.
	_laser_dot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * clampf(length * 0.01, 0.015, 0.15)), s.end)


## Where a held gun points in VR: straight from the hand, so the gun's own
## physics wobble never spoils a shot.
func gun_transform() -> Transform3D:
	return Transform3D(_aim_basis().orthonormalized(), grab_point.global_position)


# ---------------------------------------------------------------- input

func _grip() -> float:
	return desktop_grip if desktop_mode else get_float("grip")


func _trigger() -> float:
	return desktop_trigger if desktop_mode else get_float("trigger")


func _process(delta: float) -> void:
	var g := _grip()
	var t := _trigger()

	# Finger animation.
	var thumb_touch := not desktop_mode and (is_button_pressed("primary_touch")
			or is_button_pressed("ax_touch") or is_button_pressed("by_touch"))
	var tgt_index := t
	var tgt_rest := g
	var tgt_thumb := 0.15 + (0.45 if thumb_touch else 0.0) + g * 0.3
	if held:
		tgt_index = maxf(tgt_index, 0.55)
		tgt_rest = maxf(tgt_rest, 0.55)
		tgt_thumb = maxf(tgt_thumb, 0.55)
	var k := minf(1.0, delta * 20.0)
	curl_index = lerpf(curl_index, tgt_index, k)
	curl_rest = lerpf(curl_rest, tgt_rest, k)
	curl_thumb = lerpf(curl_thumb, clampf(tgt_thumb, 0.0, 1.0), k)
	_apply_curl()
	_update_laser()

	if desktop_mode or not main.is_gameplay():
		return

	# Sandbox buttons: X (left) picks the item, A (right) spawns it, right
	# stick click toggles slow-mo. Menu, Y and B are handled in vr_ui.gd.
	var ax := is_button_pressed("ax_button")
	if ax and not prev_ax and main.mode == "sandbox":
		if is_left:
			main.cycle_item()
		else:
			main.spawn_item(main.ITEMS[main.selected_item], grab_point.global_position - global_basis.z * 0.25)
		pulse(0.3, 0.03)
	prev_ax = ax
	var click := is_button_pressed("primary_click")
	if click and not prev_stick_click:
		if is_left:
			_running = true
		else:
			main.toggle_slowmo()
	prev_stick_click = click

	# Walking and turning stay at normal speed in slow-mo.
	delta /= Engine.time_scale

	# Sticks: left = smooth move, right = snap turn.
	var stick := get_vector2("primary")
	var origin := get_parent() as XROrigin3D
	var cam: XRCamera3D = main.camera
	if is_left:
		if stick.length() > 0.15:
			var fwd := -cam.global_basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			var right := cam.global_basis.x
			right.y = 0.0
			right = right.normalized()
			var speed := RUN_SPEED if _running else MOVE_SPEED
			main._move_player((right * stick.x + fwd * stick.y) * speed * minf(delta, 0.05))
			main.vr_ui.motion = 1.0
		else:
			_running = false
	else:
		if Game.settings.smooth_turn:
			if absf(stick.x) > 0.2:
				main.vr_ui.motion = 1.0
				var pivot := cam.global_position
				var t3 := origin.global_transform
				t3.origin -= pivot
				t3 = t3.rotated(Vector3.UP, -stick.x * 2.2 * delta)
				t3.origin += pivot
				origin.global_transform = t3
		elif snap_ready and absf(stick.x) > 0.7:
			snap_ready = false
			var pivot := cam.global_position
			var t3 := origin.global_transform
			t3.origin -= pivot
			t3 = t3.rotated(Vector3.UP, -signf(stick.x) * SNAP_ANGLE)
			t3.origin += pivot
			origin.global_transform = t3
		elif absf(stick.x) < 0.3:
			snap_ready = true


func pulse(amp: float, dur: float) -> void:
	if not desktop_mode:
		trigger_haptic_pulse("haptic", 0.0, amp, dur, 0.0)


# ---------------------------------------------------------------- grabbing

func _holding_gun() -> bool:
	return held != null and is_instance_valid(held) and held.is_in_group("gun")


## On PC and phones, guns and bats stay in the hand until thrown (E / Q).
func _sticky() -> bool:
	return desktop_mode and held != null and is_instance_valid(held) \
			and (held.is_in_group("gun") or held.is_in_group("bat"))


## Guns and bats are held in a fixed pose along the aim ray.
func _fixed_pose(b: Node) -> bool:
	return b.is_in_group("gun") or b.is_in_group("bat")


## Direction the hand points: the controller's aim ray in VR, the camera on PC.
func _aim_basis() -> Basis:
	if desktop_mode:
		return main.camera.global_basis
	return aim_transform().basis


## The controller's aim ray in the world (-Z is forward).
func aim_transform() -> Transform3D:
	var tr := XRServer.get_tracker(tracker) as XRPositionalTracker
	if tr:
		var p := tr.get_pose(&"aim")
		if p and p.has_tracking_data:
			return (get_parent() as Node3D).global_transform * p.get_adjusted_transform()
	return global_transform


## Ignore the buttons until they are let go (menus call this).
func wait_for_release() -> void:
	waiting = not desktop_mode
	trigger_armed = false
	_marker.visible = false


## A far toy this empty VR hand points at. Not Bens: fists should punch them.
func _far_pick() -> RigidBody3D:
	var ray := aim_transform()
	return main.pick_along(ray.origin, -ray.basis.z.normalized(), main.PULL_RANGE, false)


func _physics_process(delta: float) -> void:
	var pp := palm_body.global_position
	if _prev_palm != Vector3.ZERO:
		palm_velocity = (pp - _prev_palm) / maxf(delta, 0.0001)
	_prev_palm = pp
	var want := maxf(_grip(), _trigger())
	if waiting and want < 0.35:
		waiting = false
	if not desktop_mode:
		var far: RigidBody3D = null
		if held == null and not gripping and not waiting and main.is_gameplay():
			far = _far_pick()
		_marker.visible = far != null
		if far:
			_marker.global_position = far.global_position
	if waiting or (not desktop_mode and not main.is_gameplay()):
		pass
	elif _sticky() and not _holding_gun():
		# PC bat: stays in hand; clicks do nothing.
		if want > 0.6:
			gripping = true
		elif want < 0.35:
			gripping = false
	elif _holding_gun():
		if desktop_mode:
			# PC: the gun stays in hand; each new click shoots.
			if want > 0.6 and not gripping:
				gripping = true
				main.fire_gun(held, self)
			elif want < 0.35:
				gripping = false
		else:
			# VR: the trigger shoots, letting go of the grip drops it.
			var t := _trigger()
			if _grip() > 0.6:
				_gun_gripped = true
			if _gun_gripped and _grip() < 0.35:
				gripping = t > 0.35   # a pulled trigger mustn't grab it right back
				release(true)
			elif t < 0.3:
				trigger_armed = true
			elif t > 0.55 and trigger_armed:
				trigger_armed = false
				main.fire_gun(held, self)
	elif not gripping and want > 0.6:
		gripping = true
		if held == null:
			_try_grab()
	elif gripping and want < 0.35:
		gripping = false
		release(true)

	if held:
		if not is_instance_valid(held):
			held = null
		else:
			_drive_held(delta)


## Put body straight into this hand (levels hand you a bat, for example).
func force_grab(best: RigidBody3D) -> void:
	for other in main.hands:
		if other != self and other.held == best:
			other.release(false)
	release(false)
	held = best
	trigger_armed = false
	_gun_gripped = false
	_pull_time = -1.0
	held_offset = Transform3D.IDENTITY
	best.gravity_scale = 0.0
	best.sleeping = false
	_ignore_palms(best)
	gripping = desktop_grip > 0.6


## Held things pass through the hand. Guns and bats pass through the other one
## too, so it can support them.
func _ignore_palms(b: RigidBody3D) -> void:
	for h in main.hands:
		if h == self or _fixed_pose(b):
			b.add_collision_exception_with(h.palm_body)


func _try_grab() -> void:
	var params := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = GRAB_RADIUS
	params.shape = s
	params.transform = Transform3D(Basis.IDENTITY, grab_point.global_position)
	params.collision_mask = 1
	var hits := get_world_3d().direct_space_state.intersect_shape(params, 16)
	var best: RigidBody3D = null
	var best_d := INF
	for h in hits:
		var c = h.collider
		if c is RigidBody3D and c.is_in_group("grabbable"):
			# Steadying a gun or bat with the other hand doesn't snatch it.
			if not desktop_mode and _fixed_pose(c) and main.is_held(c):
				continue
			var d: float = c.global_position.distance_to(grab_point.global_position)
			if d < best_d:
				best_d = d
				best = c
	var pulled := false
	if best == null and not desktop_mode:
		best = _far_pick()
		pulled = best != null
	elif best == null:
		# PC simulator: grab what the crosshair points at; it flies into the hand.
		best = main.desktop_pick()
		pulled = true
	if best == null:
		return
	for other in main.hands:
		if other != self and other.held == best:
			other.release(false)
	held = best
	trigger_armed = false
	_gun_gripped = false
	_pull_time = 0.0 if pulled and not desktop_mode else -1.0
	if _fixed_pose(best):
		held_offset = Transform3D.IDENTITY  # held by the handle, see _drive_held
	elif pulled:
		held_offset = Transform3D(grab_point.global_basis.inverse() * best.global_basis.orthonormalized(), Vector3.ZERO)
	else:
		held_offset = grab_point.global_transform.affine_inverse() * best.global_transform
	best.gravity_scale = 0.0
	best.sleeping = false
	_ignore_palms(best)
	pulse(0.6, 0.05)


## Held objects stay fully physical: each tick we set their velocity so they
## reach the hand's pose. They collide with the world and fly when let go.
func _drive_held(delta: float) -> void:
	var target := grab_point.global_transform * held_offset
	if held.is_in_group("gun"):
		target = gun_transform()
	elif held.is_in_group("bat"):
		var grip := BAT_GRIP_PC if desktop_mode else BAT_GRIP
		target = Transform3D(_aim_basis().orthonormalized() * Basis.from_euler(grip), grab_point.global_position)
	var cur := held.global_transform
	if not desktop_mode:
		var gap := cur.origin.distance_to(target.origin)
		if _pull_time >= 0.0:
			_pull_time = -1.0 if gap < 0.2 else _pull_time + delta
		# Things snagged on the world slip out of the hand. The vase lags
		# behind quick hands on purpose, so it gets a longer leash.
		var leash := 1.6 if held.has_meta("max_hold_speed") else 0.6
		if (_pull_time < 0.0 and gap > leash) or _pull_time > 2.0:
			release(false)
			return
	var v := (target.origin - cur.origin) / delta
	var max_speed := 12.0 if (desktop_mode or _pull_time >= 0.0) and not held.is_in_group("bat") else 25.0
	# Fragile things (the vase) are moved gently, so carrying them can't smash them.
	max_speed = minf(max_speed, held.get_meta("max_hold_speed", INF))
	if v.length() > max_speed:
		v = v.normalized() * max_speed
	held.linear_velocity = v
	var q := (target.basis.orthonormalized() * cur.basis.orthonormalized().inverse()).get_rotation_quaternion()
	var ang := q.get_angle()
	if ang > PI:
		ang -= TAU
	if absf(ang) > 0.0001:
		held.angular_velocity = q.get_axis().normalized() * ang / delta
	else:
		held.angular_velocity = Vector3.ZERO


## PC simulator: fling whatever this hand holds in a direction.
func throw_forward(dir: Vector3) -> void:
	if held and is_instance_valid(held):
		var b := held
		release(false)
		b.linear_velocity = dir * 10.0 + Vector3.UP * 1.5
		b.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
		if b is Grenade:
			b.arm()
		gripping = true  # require letting go of the button before grabbing again


func release(throw: bool) -> void:
	if held and is_instance_valid(held):
		var b := held
		b.gravity_scale = 1.0
		if throw:
			b.linear_velocity *= 2.2 if desktop_mode else 1.15
			if b is Grenade:
				b.arm()  # letting go of a grenade pulls the pin
		# Fragile things (the vase) are let go gently, never flung.
		var gentle: float = b.get_meta("max_release_speed", INF)
		if b.linear_velocity.length() > gentle:
			b.linear_velocity = b.linear_velocity.normalized() * gentle
		# Let it clear the palm before the palm can collide with it again.
		var wb: WeakRef = weakref(b)   # b may be freed before the timer fires (map change)
		get_tree().create_timer(0.3).timeout.connect(func():
			var body = wb.get_ref()
			if body and not main.is_held(body):
				for h in main.hands:
					body.remove_collision_exception_with(h.palm_body))
	held = null


# ---------------------------------------------------------------- hand model

## OpenXR grip space, right hand: -Z runs along the controller's handle from
## the little finger to the thumb, the palm faces -X, so open fingers point
## along -Y and the arm comes in from +Y. The parts below are laid out with
## the fingers along +Y, which the root's Y flip turns round. The left hand is
## the mirror image.
func _build_hand_model() -> Node3D:
	var root := Node3D.new()
	root.name = "HandModel"
	root.scale = Vector3(-1 if is_left else 1, -1, 1)

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.96, 0.78, 0.64)
	skin.roughness = 0.65
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.25, 0.5, 0.95) if is_left else Color(0.95, 0.32, 0.36)
	sleeve_mat.roughness = 0.8

	var hand := Node3D.new()
	hand.position = Vector3(0.03, -0.03, 0.01)
	hand.rotation.x = -0.45
	root.add_child(hand)

	var palm := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.026, 0.09, 0.082)
	palm.mesh = pm
	palm.material_override = skin
	hand.add_child(palm)

	var sleeve := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.032
	sm.bottom_radius = 0.036
	sm.height = 0.08
	sleeve.mesh = sm
	sleeve.material_override = sleeve_mat
	sleeve.position = Vector3(0, -0.08, 0)
	hand.add_child(sleeve)

	# [z position along knuckle line, segment lengths, radius]
	var defs := [
		[-0.029, [0.042, 0.026, 0.021], 0.0088],  # index
		[-0.0095, [0.046, 0.029, 0.022], 0.0090], # middle
		[0.0095, [0.043, 0.027, 0.021], 0.0086],  # ring
		[0.029, [0.034, 0.021, 0.018], 0.0078],   # pinky
	]
	fingers.clear()
	for i in defs.size():
		var d: Array = defs[i]
		var base := Node3D.new()
		base.position = Vector3(0, 0.041, d[0])
		base.rotation.x = (i - 1.5) * 0.06
		hand.add_child(base)
		fingers.append(_build_chain(base, d[1], d[2], skin))

	var thumb_base := Node3D.new()
	thumb_base.position = Vector3(-0.008, -0.022, -0.036)
	thumb_base.rotation = Vector3(-1.1, 0.0, 0.5)
	hand.add_child(thumb_base)
	thumb = _build_chain(thumb_base, [0.032, 0.028, 0.024], 0.0098, skin)
	return root


func _build_chain(base: Node3D, lens: Array, radius: float, mat: Material) -> Array:
	var joints := []
	var node := base
	for k in lens.size():
		if k > 0:
			var j := Node3D.new()
			j.position = Vector3(0, lens[k - 1], 0)
			node.add_child(j)
			node = j
		var r := radius * (1.0 - 0.08 * k)
		var seg := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = r
		cm.height = maxf(lens[k] + r, 2.0 * r + 0.001)
		cm.radial_segments = 10
		cm.rings = 3
		seg.mesh = cm
		seg.material_override = mat
		seg.position = Vector3(0, lens[k] * 0.5, 0)
		node.add_child(seg)
		joints.append(node)
	return joints


func _apply_curl() -> void:
	for i in fingers.size():
		var c := curl_index if i == 0 else curl_rest
		for k in 3:
			fingers[i][k].rotation.z = c * MAX_CURL[k]
	if thumb.size() == 3:
		thumb[0].rotation.z = 0.5 + curl_thumb * 0.35
		thumb[1].rotation.z = curl_thumb * 0.6
		thumb[2].rotation.z = curl_thumb * 0.5
