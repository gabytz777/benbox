class_name Fan
extends RigidBody3D
## A big fan: blows everything in front of it (along -Z) away.
## Light things fly; Bens get pushed.

const REACH := 5.0
const STRENGTH := 14.0

var main: Node
var blades: Node3D
var area: Area3D


func setup(main_node: Node) -> void:
	main = main_node
	add_to_group("grabbable")
	add_to_group("fan")
	collision_layer = 1
	collision_mask = 1 | 2
	mass = 6.0
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.85, 0.87, 0.9)
	body_mat.metallic = 0.4
	body_mat.roughness = 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.15, 0.15, 0.18)
	# Base and post.
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.06, 0.4)
	base.mesh = bm
	base.material_override = dark
	base.position.y = -0.27
	add_child(base)
	# Housing ring facing -Z.
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.36
	ring.mesh = tm
	ring.material_override = body_mat
	ring.rotation.x = PI / 2
	ring.position.y = 0.1
	add_child(ring)
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.04
	pm.bottom_radius = 0.05
	pm.height = 0.36
	post.mesh = pm
	post.material_override = body_mat
	post.position.y = -0.1
	add_child(post)
	blades = Node3D.new()
	blades.position = Vector3(0, 0.1, -0.02)
	add_child(blades)
	var blade_mesh := BoxMesh.new()
	blade_mesh.size = Vector3(0.09, 0.27, 0.012)
	for i in 3:
		var b := MeshInstance3D.new()
		b.mesh = blade_mesh
		b.material_override = dark
		b.rotation.z = TAU * i / 3.0
		b.position = Vector3(sin(TAU * i / 3.0), cos(TAU * i / 3.0), 0) * -0.14
		b.rotation.y = 0.4
		blades.add_child(b)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.72, 0.68, 0.16)
	cs.shape = shape
	cs.position.y = 0.05
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.2, 0)

	area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	var acs := CollisionShape3D.new()
	var ashape := BoxShape3D.new()
	ashape.size = Vector3(1.1, 1.1, REACH)
	acs.shape = ashape
	acs.position = Vector3(0, 0.1, -REACH * 0.5 - 0.1)
	area.add_child(acs)
	add_child(area)


func _physics_process(delta: float) -> void:
	blades.rotation.z += delta * 25.0
	var dir := -global_basis.z.normalized()
	for b in area.get_overlapping_bodies():
		if b == self or not (b is RigidBody3D) or main.is_held(b):
			continue
		var d: float = (b.global_position - global_position).dot(dir)
		var falloff := clampf(1.0 - d / REACH, 0.15, 1.0)
		b.apply_central_force(dir * STRENGTH * falloff * clampf(b.mass, 0.1, 4.0))
