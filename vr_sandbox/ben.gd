class_name Ben
extends RigidBody3D
## Ben: the game's NPC, the Talking Ben model (models/ben.obj). Bens idle, wander, run away
## from noise, chase the player in some levels, get knocked over and stand up,
## catch fire, get dizzy, take damage and die.

signal hurt(amount: float, kind: String)
signal died(kind: String)

enum Mode { IDLE, WANDER, FLEE, CHASE, KNOCKED, GETUP, DIZZY, DEAD }

const BULLET_DAMAGE := 34.0

var main: Node
var height := 1.2
var max_hp := 100.0
var hp := 100.0
var hits := 0
var mode := Mode.IDLE
var timer := 0.0
var goal := Vector3.ZERO
var flee_from := Vector3.ZERO
var walk_speed := 0.8
## Levels can stop Bens from wandering off (they still flee and chase).
var stay_put := false
var burning := 0.0
var last_hit_kind := ""

var pivot: Node3D          # the whole model; tilts for the walk wobble
var body_mat: StandardMaterial3D
var base_color: Color
var label: Label3D
var _arms: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _pupils: Array[Node3D] = []
var _x_eyes: Array[Node3D] = []
var _dizzy_stars: Node3D
var _flames: CPUParticles3D
var _walk_phase := 0.0
var _hit_cooldown := {}
var _last_voice := -1000
var _was_held := false
var _flash: Tween
## Ragdoll: the model in pieces (part name -> MeshInstance3D), their resting
## transforms inside pivot, and the limb bodies while Ben is floppy.
var _pieces := {}
var _piece_xf := {}
var _parts: Array = []
var _limp := false
var _stand_shapes: Array[CollisionShape3D] = []
var _torso_shape: CollisionShape3D
var _full_mass := 25.0
var _last_hit_pos := Vector3.ZERO


func setup(main_node: Node, h: float, _color := Color(0, 0, 0, 0)) -> void:
	main = main_node
	height = h
	base_color = Color.WHITE   # Ben keeps his own texture colours
	add_to_group("grabbable")
	add_to_group("target")
	add_to_group("npc")
	collision_layer = 1
	collision_mask = 1 | 2
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.15
	physics_material_override = pm
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false
	angular_damp = 1.0
	var k := h / 1.2
	mass = maxf(25.0 * pow(k, 3.0), 0.3)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.35 * k, 0)
	walk_speed = 0.8 * clampf(k, 0.35, 1.8)

	pivot = Node3D.new()
	pivot.scale = Vector3.ONE * k
	add_child(pivot)
	_build_model()

	var body := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33 * k
	cap.height = 1.08 * k
	body.shape = cap
	body.position.y = 0.54 * k
	add_child(body)
	_stand_shapes.append(body)
	# Flat base so it stands up until it's knocked over.
	var bs := CollisionShape3D.new()
	var base := CylinderShape3D.new()
	base.radius = 0.24 * k
	base.height = 0.04 * k
	bs.shape = base
	bs.position.y = 0.02 * k
	add_child(bs)
	_stand_shapes.append(bs)
	# Used instead of the two above while Ben is a floppy ragdoll.
	_torso_shape = CollisionShape3D.new()
	var tb := BoxShape3D.new()
	tb.size = Ragdoll.TORSO_BOX[0] * 1.2 * k
	_torso_shape.shape = tb
	_torso_shape.position = Ragdoll.TORSO_BOX[1] * 1.2 * k
	_torso_shape.disabled = true
	add_child(_torso_shape)
	_full_mass = mass

	label = Label3D.new()
	label.top_level = true
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 64
	label.outline_size = 14
	label.pixel_size = 0.0025 * maxf(k, 0.35)
	label.modulate = Color(1, 0.85, 0.2)
	add_child(label)

	_stand_locks(true)
	_idle()


# ---------------------------------------------------------------- model

func _mat(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static var _mesh: Mesh
static var _tex: Texture2D


## The Ben model, scaled to 1.2 m tall, facing +Z, feet at y = 0; pivot scales it.
func _build_model() -> void:
	if _mesh == null:
		_mesh = load("res://models/ben.obj")
		_tex = load("res://models/ben.png")
	var aabb := _mesh.get_aabb()
	var s := 1.2 / aabb.size.y
	body_mat = StandardMaterial3D.new()
	body_mat.albedo_texture = _tex
	body_mat.albedo_color = base_color
	body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	body_mat.roughness = 0.9
	var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(-(aabb.position.x + aabb.size.x * 0.5),
			-aabb.position.y, -(aabb.position.z + aabb.size.z * 0.5)) * s)
	# One piece per body part, so the limbs can come loose when Ben goes floppy.
	var pieces := Ragdoll.pieces(_mesh)
	for part in pieces:
		var mi := MeshInstance3D.new()
		mi.mesh = pieces[part]
		mi.transform = xf
		mi.material_override = body_mat
		pivot.add_child(mi)
		_pieces[part] = mi
		_piece_xf[part] = xf

	# Dizzy stars (hidden until bonked).
	_dizzy_stars = Node3D.new()
	_dizzy_stars.position.y = 1.32
	_dizzy_stars.visible = false
	pivot.add_child(_dizzy_stars)
	var star_mat := _mat(Color(1, 0.9, 0.2))
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var star := SphereMesh.new()
	star.radius = 0.035
	star.height = 0.07
	for i in 3:
		var a := TAU * i / 3.0
		var sm := MeshInstance3D.new()
		sm.mesh = star
		sm.material_override = star_mat
		sm.position = Vector3(cos(a) * 0.22, 0, sin(a) * 0.22)
		_dizzy_stars.add_child(sm)


# ---------------------------------------------------------------- state

func _stand_locks(on: bool) -> void:
	axis_lock_angular_x = on
	axis_lock_angular_z = on
	# Standing: frictionless (it steers itself). Fallen: normal physics.
	physics_material_override.friction = 0.0 if on else 0.8


func is_alive() -> bool:
	return mode != Mode.DEAD


func is_standing() -> bool:
	return mode in [Mode.IDLE, Mode.WANDER, Mode.FLEE, Mode.CHASE, Mode.DIZZY]


func _is_held() -> bool:
	if main.is_held(self):
		return true
	for p in _parts:
		if is_instance_valid(p) and main.is_held(p):
			return true
	return false


# ---------------------------------------------------------------- ragdoll

## Go floppy: the head, arms and legs become their own bodies on joints.
func _go_limp() -> void:
	if _limp or not is_inside_tree():
		return
	_limp = true
	pivot.rotation = Vector3.ZERO
	var k := height / 1.2
	var parent := get_parent()
	for sh in _stand_shapes:
		sh.disabled = true
	_torso_shape.disabled = false
	mass = _full_mass * Ragdoll.TORSO_MASS
	center_of_mass = Ragdoll.TORSO_BOX[1] * 1.2 * k
	var bodies: Array = [self]
	for part_name in Ragdoll.PARTS:
		if not _pieces.has(part_name):
			continue
		var d: Dictionary = Ragdoll.PARTS[part_name]
		var pivot_local: Vector3 = d.pivot * 1.2 * k
		var at := global_transform * pivot_local
		var part := Ragdoll.Part.new()
		part.ben = self
		part.part_name = part_name
		part.mass = maxf(_full_mass * d.mass, 0.2)
		parent.add_child(part)
		part.global_transform = Transform3D(global_basis, at)
		part.linear_velocity = linear_velocity
		part.angular_velocity = angular_velocity
		var cs := CollisionShape3D.new()
		var hang: Vector3
		if d.has("box"):
			var bx := BoxShape3D.new()
			bx.size = d.box[0] * 1.2 * k
			cs.shape = bx
			cs.position = (d.box[1] - d.pivot) * 1.2 * k
			hang = d.axis
		else:
			var e: Vector3 = (d.end - d.pivot) * 1.2 * k
			var cap := CapsuleShape3D.new()
			cap.radius = d.radius * 1.2 * k
			cap.height = e.length() + cap.radius * 2.0
			cs.shape = cap
			cs.position = e * 0.5
			cs.basis = Basis(Quaternion(Vector3.UP, e.normalized()))
			hang = e
		part.add_child(cs)
		_pieces[part_name].reparent(part)
		var j := ConeTwistJoint3D.new()
		parent.add_child(j)
		j.global_transform = Transform3D(global_basis * Ragdoll.basis_along(hang), at)
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(d.swing))
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(d.twist))
		j.node_a = j.get_path_to(self)
		j.node_b = j.get_path_to(part)
		part.joint = j
		_parts.append(part)
		bodies.append(part)
	for a in bodies:
		for b in bodies:
			if a != b:
				a.add_collision_exception_with(b)


## Back to one solid body (before standing up).
func _end_limp() -> void:
	if not _limp:
		return
	_limp = false
	for part in _parts:
		if not is_instance_valid(part):
			continue
		var mi: MeshInstance3D = _pieces[part.part_name]
		mi.reparent(pivot, false)
		mi.transform = _piece_xf[part.part_name]
		if is_instance_valid(part.joint):
			part.joint.queue_free()
		part.queue_free()
	_parts.clear()
	for sh in _stand_shapes:
		sh.disabled = false
	_torso_shape.disabled = true
	mass = _full_mass
	center_of_mass = Vector3(0, 0.35 * height / 1.2, 0)


func _exit_tree() -> void:
	# Limbs live next to Ben (so explosions push them); take them along.
	for part in _parts:
		if is_instance_valid(part):
			for h in main.hands:
				if h.held == part:
					h.release(false)
			if is_instance_valid(part.joint):
				part.joint.queue_free()
			part.queue_free()
	_parts.clear()


## A hard hit sends Ben flying (on top of the physics push).
func _launch(dir: Vector3, dv: float) -> void:
	if not is_inside_tree():
		return
	apply_central_impulse(dir * mass * dv)
	apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)) * mass * dv * 0.08)


func _idle() -> void:
	mode = Mode.IDLE
	timer = randf_range(1.0, 3.0)


func _wander() -> void:
	if stay_put:
		_idle()
		return
	mode = Mode.WANDER
	timer = 6.0
	var a := randf() * TAU
	goal = global_position + Vector3(cos(a), 0, sin(a)) * randf_range(1.5, 4.0)
	goal = main.clamp_to_map(goal)


func flee(from: Vector3) -> void:
	if mode in [Mode.IDLE, Mode.WANDER, Mode.FLEE]:
		mode = Mode.FLEE
		timer = 3.0
		flee_from = from


## Run toward the player until told otherwise (levels use this).
func chase() -> void:
	if is_standing():
		mode = Mode.CHASE


func knock() -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.KNOCKED
	timer = 1.5
	_stand_locks(false)
	pivot.rotation = Vector3.ZERO
	_dizzy_stars.visible = false
	_go_limp()


func _physics_process(delta: float) -> void:
	timer -= delta
	var held := _is_held()
	if held and not _was_held and mode != Mode.DEAD:
		_voice("whee", 0.0)
	_was_held = held
	if mode != Mode.DEAD and mode != Mode.KNOCKED and held:
		knock()
	_update_fire(delta)
	_animate_limbs(delta, held)
	match mode:
		Mode.IDLE:
			_steer(Vector3.ZERO, delta)
			if timer <= 0.0:
				_wander()
		Mode.WANDER:
			var to := goal - global_position
			to.y = 0.0
			if to.length() < 0.3 or timer <= 0.0:
				_idle()
			else:
				_steer(to.normalized() * walk_speed, delta)
		Mode.FLEE:
			var away := global_position - flee_from
			away.y = 0.0
			if away.length() < 0.01:
				away = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
			_steer(away.normalized() * walk_speed * 2.8, delta)
			if timer <= 0.0:
				_idle()
		Mode.CHASE:
			var to: Vector3 = main.player_position() - global_position
			to.y = 0.0
			if to.length() > 0.7:
				_steer(to.normalized() * walk_speed * 2.2, delta)
			else:
				_steer(Vector3.ZERO, delta)
		Mode.DIZZY:
			_steer(Vector3.ZERO, delta)
			_dizzy_stars.rotation.y += delta * 6.0
			if timer <= 0.0:
				_dizzy_stars.visible = false
				_idle()
		Mode.KNOCKED:
			if held:
				timer = 1.5
			elif timer <= 0.0 and linear_velocity.length() < 1.0:
				_end_limp()
				mode = Mode.GETUP
				timer = 2.5
				linear_velocity.y += 1.2
		Mode.GETUP:
			var up := global_basis.y.normalized()
			var angle := up.angle_to(Vector3.UP)
			if angle < 0.08 or timer <= 0.0:
				global_basis = Basis(Vector3.UP, global_rotation.y)
				angular_velocity = Vector3.ZERO
				_stand_locks(true)
				_idle()
			else:
				var axis := up.cross(Vector3.UP)
				if axis.length() < 0.001:
					axis = global_basis.x
				angular_velocity = axis.normalized() * minf(angle * 4.0, 5.0)


func _steer(v: Vector3, delta: float) -> void:
	var k := minf(1.0, delta * 10.0)
	var lv := linear_velocity
	lv.x = lerpf(lv.x, v.x, k)
	lv.z = lerpf(lv.z, v.z, k)
	linear_velocity = lv
	var speed := v.length()
	if speed > 0.05:
		var want := atan2(v.x, v.z)
		var diff := wrapf(want - global_rotation.y, -PI, PI)
		angular_velocity = Vector3(0, diff * 6.0, 0)
		_walk_phase += delta * (6.0 + speed * 4.0) / clampf(height / 1.2, 0.5, 2.0)
		pivot.rotation.z = sin(_walk_phase) * 0.07
	else:
		angular_velocity = Vector3(0, angular_velocity.y * 0.8, 0)
		pivot.rotation.z = lerpf(pivot.rotation.z, 0.0, k)


func _animate_limbs(delta: float, held: bool) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if mode == Mode.DEAD or _limp:
		return
	if _feet.is_empty():
		# The Ben model has no separate limbs: wiggle the whole body instead.
		if held or burning > 0.0:
			pivot.rotation.z = sin(t * 18.0) * 0.18
			pivot.rotation.x = sin(t * 13.0) * 0.1
		return
	if held or burning > 0.0:
		# Kicking and flailing.
		for i in 2:
			var s := 1.0 if i == 1 else -1.0
			_feet[i].rotation.x = sin(t * 18.0 + i * PI) * 0.7
			_arms[i].rotation.z = s * (0.9 + sin(t * 16.0 + i) * 0.7)
	elif is_standing() and linear_velocity.length() > 0.2:
		for i in 2:
			_feet[i].rotation.x = sin(_walk_phase + i * PI) * 0.5
			_arms[i].rotation.x = -sin(_walk_phase + i * PI) * 0.5
			_arms[i].rotation.z = (0.35 if i == 1 else -0.35)
	else:
		var k := minf(1.0, delta * 8.0)
		for i in 2:
			_feet[i].rotation.x = lerpf(_feet[i].rotation.x, 0.0, k)
			_arms[i].rotation.x = lerpf(_arms[i].rotation.x, 0.0, k)
			_arms[i].rotation.z = lerpf(_arms[i].rotation.z, 0.35 if i == 1 else -0.35, k)


func _process(_delta: float) -> void:
	label.global_position = global_position + Vector3(0, height + 0.18 * height, 0)


# ---------------------------------------------------------------- fire

func ignite(seconds := 5.0) -> void:
	if mode == Mode.DEAD:
		return
	if burning <= 0.0:
		_voice("aah", 2.0)
		if _flames == null:
			_flames = CPUParticles3D.new()
			_flames.amount = 40
			_flames.lifetime = 0.6
			_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			_flames.emission_sphere_radius = 0.3 * height / 1.2
			_flames.direction = Vector3.UP
			_flames.spread = 15.0
			_flames.gravity = Vector3(0, 2.5, 0)
			_flames.initial_velocity_min = 0.3
			_flames.initial_velocity_max = 0.9
			_flames.scale_amount_min = 0.6
			_flames.scale_amount_max = 1.2
			var quad := SphereMesh.new()
			quad.radius = 0.06 * height / 1.2
			quad.height = quad.radius * 2.0
			quad.radial_segments = 6
			quad.rings = 3
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.vertex_color_use_as_albedo = true
			quad.material = fm
			_flames.mesh = quad
			var grad := Gradient.new()
			grad.set_color(0, Color(1, 0.9, 0.3))
			grad.set_color(1, Color(0.8, 0.15, 0.05))
			_flames.color_ramp = grad
			_flames.position.y = 0.6 * height
			add_child(_flames)
		_flames.emitting = true
	burning = maxf(burning, seconds)


func _update_fire(delta: float) -> void:
	if burning <= 0.0:
		return
	burning -= delta
	take_damage(9.0 * delta, "fire", true)
	if is_standing() and mode != Mode.FLEE:
		flee(global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
	if mode == Mode.FLEE and randf() < delta * 2.0:
		flee_from = global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	if burning <= 0.0 or mode == Mode.DEAD:
		burning = 0.0
		if _flames:
			_flames.emitting = false
		body_mat.albedo_color = base_color if mode != Mode.DEAD else body_mat.albedo_color


# ---------------------------------------------------------------- damage

func on_shot(hit_pos: Vector3) -> void:
	hits += 1
	take_damage(BULLET_DAMAGE, "bullet")
	flee(hit_pos - (hit_pos - main.camera.global_position).normalized())


func on_blast(amount: float, from: Vector3) -> void:
	take_damage(amount, "blast")
	knock()
	flee_from = from
	if amount > 30.0 and randf() < 0.6:
		ignite(4.0)


func take_damage(amount: float, kind := "impact", quiet := false) -> void:
	if mode == Mode.DEAD or amount <= 0.0:
		return
	hp -= amount
	last_hit_kind = kind
	hurt.emit(amount, kind)
	if hp <= 0.0:
		_die(kind)
		return
	label.text = "HP %d" % ceili(hp)
	if not quiet:
		var at := _last_hit_pos
		if at == Vector3.ZERO or at.distance_to(global_position) > height * 2.0:
			at = global_position + global_basis.y * height * 0.6
		main.juice.on_hit(at, amount, kind)
	_last_hit_pos = Vector3.ZERO
	if quiet:
		body_mat.albedo_color = base_color.darkened(0.45)
		return
	if _flash:
		_flash.kill()
	body_mat.albedo_color = Color(1, 0.25, 0.25)
	_flash = create_tween()
	_flash.tween_property(body_mat, "albedo_color", base_color, 0.3)
	_voice("oof", -4.0)


func _voice(kind: String, db: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_voice < 350:
		return
	_last_voice = now
	main.play_sfx(kind, global_position + Vector3.UP * height * 0.8, db, 1.0 / clampf(height / 1.2, 0.6, 2.0))


func _die(kind: String) -> void:
	hp = 0.0
	mode = Mode.DEAD
	burning = 0.0
	if _flames:
		_flames.emitting = false
	_stand_locks(false)
	pivot.rotation = Vector3.ZERO
	_dizzy_stars.visible = false
	if _flash:
		_flash.kill()
	body_mat.albedo_color = base_color.lerp(Color(0.45, 0.45, 0.48), 0.75)
	for p in _pupils:
		p.visible = false
	for x in _x_eyes:
		x.visible = true
	label.text = "RIP"
	label.modulate = Color(0.85, 0.85, 0.9)
	_go_limp()
	main.juice.on_ko(self, kind)
	var side := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	apply_impulse(side * mass * 0.6, Vector3.UP * height * 0.8)
	main.play_sfx("die", global_position + Vector3.UP * height * 0.8, 0.0, 1.0 / clampf(height / 1.2, 0.6, 2.0))
	died.emit(kind)


func _bonk() -> void:
	if not is_standing():
		return
	mode = Mode.DIZZY
	timer = 1.8
	main.juice.on_bonk(self)
	_dizzy_stars.visible = true
	main.play_sfx("bonk", global_position + Vector3.UP * height, -2.0)


## Hits from thrown things, bats, falls, punches; fire spreads by touch.
func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if st.get_contact_count() > 0:
		process_hits(st, mass, self)


## Turns contacts on Ben (or one of his limbs, part) into damage.
func process_hits(st: PhysicsDirectBodyState3D, self_mass: float, part: RigidBody3D) -> void:
	if mode == Mode.DEAD:
		return
	var now := Time.get_ticks_msec()
	for hit in Impact.hits(st, self_mass):
		var b: Object = hit.body
		if b == null:
			continue
		if b is Ben and b.burning > 0.0 and burning <= 0.0:
			call_deferred("ignite", 3.0)
		var key := b.get_instance_id()
		if now - int(_hit_cooldown.get(key, -10000)) < 300:
			continue
		var dmg := 0.0
		var knocks := false
		var kind := "impact"
		if b is AnimatableBody3D and b.get_parent() is VRHand:
			var pv: float = b.get_parent().palm_velocity.length()
			if pv > 2.5:
				dmg = (pv - 2.5) * 14.0
				knocks = pv > 5.0
				kind = "punch"
		elif b is RigidBody3D:
			var speed: float = hit.speed
			if main.is_held(b):
				speed = maxf(speed, hit.point_speed)
			if b.is_in_group("bat"):
				kind = "bat"
			if speed > 3.0 and b.mass < 1.5 and not b.is_in_group("bat"):
				# Light things (beach balls, small toys) just bonk.
				_hit_cooldown[key] = now
				call_deferred("_bonk")
				continue
			if speed > 4.0:
				var mult: float = b.get_meta("damage_mult", 1.0)
				dmg = (speed - 4.0) * 5.0 * clampf(b.mass, 0.3, 4.0) * mult
				knocks = dmg > 15.0
		elif hit.speed > 6.0:
			dmg = (hit.speed - 6.0) * 12.0
			kind = "fall"
		if dmg > 1.0:
			_hit_cooldown[key] = now
			_last_hit_pos = hit.pos
			call_deferred("take_damage", dmg, kind)
			if knocks:
				call_deferred("knock")
			if kind in ["bat", "punch"] or (knocks and b is RigidBody3D):
				# Send Ben flying away from what hit him.
				var away: Vector3 = part.global_position - (b as Node3D).global_position
				away.y = 0.0
				var dir := (away.normalized() + Vector3.UP * 0.6).normalized()
				call_deferred("_launch", dir, clampf(dmg * 0.06, 1.0, 6.0))
