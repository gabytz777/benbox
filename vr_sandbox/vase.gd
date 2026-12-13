class_name Vase
extends RigidBody3D
## A fragile porcelain vase: it shatters if it hits anything too hard.
## A hand only moves it at max_hold_speed, under BREAK_SPEED, so carrying it
## and bumping things is safe; throwing it or dropping it from high up is not.

signal broke

const BREAK_SPEED := 6.0
const HOLD_SPEED := 4.0
## Letting go sets it down rather than tossing it.
const RELEASE_SPEED := 1.5

var main: Node
var _broken := false
var _armed_at := 0


func setup(main_node: Node) -> void:
	main = main_node
	add_to_group("grabbable")
	add_to_group("vase")
	set_meta("max_hold_speed", HOLD_SPEED)
	set_meta("max_release_speed", RELEASE_SPEED)
	collision_layer = 1
	collision_mask = 1 | 2
	mass = 1.6
	contact_monitor = true
	max_contacts_reported = 6
	continuous_cd = true
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.96, 1.0)
	white.roughness = 0.15
	white.metallic_specular = 0.8
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.15, 0.3, 0.8)
	blue.roughness = 0.15
	var belly := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.26
	belly.mesh = sm
	belly.material_override = white
	belly.position.y = 0.12
	add_child(belly)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.123
	bm.bottom_radius = 0.123
	bm.height = 0.04
	band.mesh = bm
	band.material_override = blue
	band.position.y = 0.13
	add_child(band)
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.07
	nm.bottom_radius = 0.05
	nm.height = 0.14
	neck.mesh = nm
	neck.material_override = white
	neck.position.y = 0.3
	add_child(neck)
	var lip := MeshInstance3D.new()
	var lm := TorusMesh.new()
	lm.inner_radius = 0.055
	lm.outer_radius = 0.08
	lip.mesh = lm
	lip.material_override = blue
	lip.position.y = 0.37
	add_child(lip)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.11
	shape.height = 0.38
	cs.shape = shape
	cs.position.y = 0.19
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.1, 0)
	_armed_at = Time.get_ticks_msec() + 500   # settle after spawning


func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if _broken or st.get_contact_count() == 0 or Time.get_ticks_msec() < _armed_at:
		return
	var held: bool = main.is_held(self)
	for hit in Impact.hits(st, mass):
		var speed: float = hit.speed
		if held:
			speed = maxf(speed, hit.point_speed)
		if speed > BREAK_SPEED:
			call_deferred("shatter")
			return


func shatter() -> void:
	if _broken:
		return
	_broken = true
	for h in main.hands:
		if h.held == self:
			h.release(false)
	var p := global_position
	for i in 10:
		var s := randf_range(0.03, 0.06)
		var shard = main.spawn_toy("box", Vector3(s, s * 0.4, s), p + Vector3(randf_range(-0.1, 0.1), randf_range(0.05, 0.3), randf_range(-0.1, 0.1)),
				Color(0.95, 0.96, 1.0) if i % 3 else Color(0.15, 0.3, 0.8), 600.0)
		shard.linear_velocity = Vector3(randf_range(-2, 2), randf_range(1, 3), randf_range(-2, 2))
	main.play_sfx("break", p, 2.0)
	broke.emit()
	queue_free()
