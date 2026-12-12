class_name BenNPC
extends ShootTarget
## A living Ben: idles, wanders, runs away from gunshots and explosions,
## gets knocked over (and stands back up), takes damage and can die.

enum Mode { IDLE, WANDER, FLEE, KNOCKED, GETUP, DEAD }

const MAX_HP := 100.0
const BULLET_DAMAGE := 34.0
## Yaw added so the model's face points where it walks.
const FACING := 0.0

var main: Node
var hp := MAX_HP
var mode := Mode.IDLE
var timer := 0.0
var goal := Vector3.ZERO
var flee_from := Vector3.ZERO
var walk_speed := 0.8
var _walk_phase := 0.0
var _hit_cooldown := {}   # collider instance id -> msec of last damage
var _last_oof := -1000
var _flash: Tween


func setup_npc(main_node: Node, mesh: Mesh, tex: Texture2D, h: float) -> void:
	main = main_node
	setup(mesh, tex, h)
	add_to_group("npc")
	walk_speed = 0.8 * clampf(h / 1.2, 0.35, 1.8)
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false
	angular_damp = 1.0
	_stand_locks(true)
	label.text = ""
	_idle()


## Standing: upright and frictionless (we steer it); fallen: normal physics.
func _stand_locks(on: bool) -> void:
	axis_lock_angular_x = on
	axis_lock_angular_z = on
	physics_material_override.friction = 0.0 if on else 0.8


func is_alive() -> bool:
	return mode != Mode.DEAD


func _is_held() -> bool:
	for h in main.hands:
		if h.held == self:
			return true
	return false


# ---------------------------------------------------------------- behaviour

func _idle() -> void:
	mode = Mode.IDLE
	timer = randf_range(1.0, 3.0)


func _wander() -> void:
	mode = Mode.WANDER
	timer = 6.0
	var a := randf() * TAU
	goal = global_position + Vector3(cos(a), 0, sin(a)) * randf_range(1.5, 4.0)
	goal.x = clampf(goal.x, -15.0, 15.0)
	goal.z = clampf(goal.z, -15.0, 15.0)


## Run away from a point (a gunshot or an explosion) for a few seconds.
func flee(from: Vector3) -> void:
	if mode in [Mode.IDLE, Mode.WANDER, Mode.FLEE]:
		mode = Mode.FLEE
		timer = 3.0
		flee_from = from


## Grabbed, thrown or blasted: fall over, stand up again later.
func knock() -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.KNOCKED
	timer = 1.5
	_stand_locks(false)
	pivot.rotation = Vector3.ZERO


func _physics_process(delta: float) -> void:
	timer -= delta
	if mode != Mode.DEAD and mode != Mode.KNOCKED and _is_held():
		knock()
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
		Mode.KNOCKED:
			if _is_held():
				timer = 1.5
			elif timer <= 0.0 and linear_velocity.length() < 1.0:
				mode = Mode.GETUP
				timer = 2.5
				linear_velocity.y += 1.2
		Mode.GETUP:
			var up := global_basis.y.normalized()
			var angle := up.angle_to(Vector3.UP)
			if angle < 0.08 or timer <= 0.0:
				var yaw := global_rotation.y
				global_basis = Basis(Vector3.UP, yaw)
				angular_velocity = Vector3.ZERO
				_stand_locks(true)
				_idle()
			else:
				var axis := up.cross(Vector3.UP)
				if axis.length() < 0.001:
					axis = global_basis.x
				angular_velocity = axis.normalized() * minf(angle * 4.0, 5.0)


## Walk with a velocity on x/z, turn to face it and wobble while walking.
func _steer(v: Vector3, delta: float) -> void:
	var k := minf(1.0, delta * 10.0)
	var lv := linear_velocity
	lv.x = lerpf(lv.x, v.x, k)
	lv.z = lerpf(lv.z, v.z, k)
	linear_velocity = lv
	var speed := v.length()
	if speed > 0.05:
		var want := atan2(v.x, v.z) + FACING
		var diff := wrapf(want - global_rotation.y, -PI, PI)
		angular_velocity = Vector3(0, diff * 6.0, 0)
		_walk_phase += delta * (6.0 + speed * 4.0) / clampf(height / 1.2, 0.5, 2.0)
		pivot.rotation.z = sin(_walk_phase) * 0.07
	else:
		angular_velocity = Vector3(0, angular_velocity.y * 0.8, 0)
		pivot.rotation.z = lerpf(pivot.rotation.z, 0.0, k)


# ---------------------------------------------------------------- damage

func on_shot(hit_pos: Vector3) -> void:
	hits += 1
	take_damage(BULLET_DAMAGE)
	flee(hit_pos - (hit_pos - main.camera.global_position).normalized())


## Called by main.explode(): amount already includes the distance falloff.
func on_blast(amount: float, from: Vector3) -> void:
	take_damage(amount)
	knock()
	flee_from = from


func take_damage(amount: float) -> void:
	if mode == Mode.DEAD or amount <= 0.0:
		return
	hp -= amount
	if _flash:
		_flash.kill()
	mat.albedo_color = Color(1, 0.25, 0.25)
	if hp <= 0.0:
		_die()
		return
	label.text = "HP %d" % ceili(hp)
	_flash = create_tween()
	_flash.tween_property(mat, "albedo_color", Color.WHITE, 0.3)
	var now := Time.get_ticks_msec()
	if now - _last_oof > 350:
		_last_oof = now
		main.play_sfx("oof", global_position + Vector3.UP * height * 0.8, -4.0, 1.0 / clampf(height / 1.2, 0.6, 2.0))


func _die() -> void:
	hp = 0.0
	mode = Mode.DEAD
	_stand_locks(false)
	pivot.rotation = Vector3.ZERO
	mat.albedo_color = Color(0.45, 0.45, 0.48)
	label.text = "RIP"
	label.modulate = Color(0.85, 0.85, 0.9)
	var side := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	apply_impulse(side * mass * 0.6, Vector3.UP * height * 0.8)
	main.play_sfx("die", global_position + Vector3.UP * height * 0.8, 0.0)


## Hits from thrown things, bats, falls and (in VR) punches.
func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if mode == Mode.DEAD or st.get_contact_count() == 0:
		return
	var now := Time.get_ticks_msec()
	for hit in Impact.hits(st, mass):
		var b: Object = hit.body
		if b == null:
			continue
		var key := b.get_instance_id()
		if now - int(_hit_cooldown.get(key, -10000)) < 300:
			continue
		var dmg := 0.0
		var knocks := false
		if b is AnimatableBody3D and b.get_parent() is VRHand:
			var pv: float = b.get_parent().palm_velocity.length()
			if pv > 2.5:
				dmg = (pv - 2.5) * 14.0
				knocks = pv > 5.0
		elif b is RigidBody3D:
			var speed: float = hit.speed
			if main.is_held(b):
				speed = maxf(speed, hit.point_speed)
			if speed > 4.0:
				var mult: float = b.get_meta("damage_mult", 1.0)
				dmg = (speed - 4.0) * 5.0 * clampf(b.mass, 0.3, 4.0) * mult
				knocks = dmg > 15.0
		elif hit.speed > 6.0:
			# Falling or being thrown into the floor or a wall.
			dmg = (hit.speed - 6.0) * 12.0
		if dmg > 1.0:
			_hit_cooldown[key] = now
			call_deferred("take_damage", dmg)
			if knocks:
				call_deferred("knock")
