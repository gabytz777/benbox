class_name ExplosiveBarrel
extends RigidBody3D
## A red barrel that explodes when shot, blasted or hit hard.

const RADIUS := 0.22
const HEIGHT := 0.75
const POWER := 1.5
const IMPACT_SPEED := 7.0

var main: Node
var _fuse := -1.0


func setup(main_node: Node) -> void:
	main = main_node
	add_to_group("grabbable")
	add_to_group("barrel")
	collision_layer = 1
	collision_mask = 1 | 2
	mass = 18.0
	contact_monitor = true
	max_contacts_reported = 6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.1
	physics_material_override = pm

	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.78, 0.1, 0.08)
	red.roughness = 0.5
	red.metallic = 0.3
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS
	cm.bottom_radius = RADIUS
	cm.height = HEIGHT
	cm.radial_segments = 20
	body.mesh = cm
	body.material_override = red
	add_child(body)

	# Two dark rims and a yellow hazard band.
	for spec in [[0.3, Color(0.2, 0.2, 0.22)], [-0.3, Color(0.2, 0.2, 0.22)], [0.0, Color(1, 0.8, 0.1)]]:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = RADIUS + 0.008
		rm.bottom_radius = RADIUS + 0.008
		rm.height = 0.04 if spec[0] != 0.0 else 0.1
		rm.radial_segments = 20
		ring.mesh = rm
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		m.roughness = 0.6
		ring.material_override = m
		ring.position.y = spec[0]
		add_child(ring)

	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	cs.shape = shape
	add_child(cs)


func on_shot(_hit_pos: Vector3) -> void:
	detonate(0.0)


## Set off by another explosion: a short random delay makes chains ripple.
func on_blast(_amount: float, _from: Vector3) -> void:
	detonate(randf_range(0.1, 0.3))


func detonate(delay: float) -> void:
	if _fuse >= 0.0:
		_fuse = minf(_fuse, delay)
	else:
		_fuse = delay


func _physics_process(delta: float) -> void:
	if _fuse < 0.0:
		return
	_fuse -= delta
	if _fuse <= 0.0 and not is_queued_for_deletion():
		var p := global_position
		queue_free()
		main.explode(p, POWER)


func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if _fuse >= 0.0 or st.get_contact_count() == 0:
		return
	for hit in Impact.hits(st, mass):
		if hit.speed > IMPACT_SPEED:
			call_deferred("detonate", 0.0)
			return
