class_name ShootTarget
extends RigidBody3D
## A physics target built from an imported model: flashes red and counts
## hits when shot, and can be grabbed, knocked over or thrown.

var height := 1.2
var hits := 0
var mat: StandardMaterial3D
var label: Label3D
## Holds the mesh; NPCs tilt it for a walk wobble.
var pivot: Node3D
var mesh_inst: MeshInstance3D


func setup(mesh: Mesh, tex: Texture2D, h: float) -> void:
	height = h
	add_to_group("grabbable")
	add_to_group("target")
	collision_layer = 1
	collision_mask = 1 | 2
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.1
	physics_material_override = pm

	# Scale the model to the wanted height, feet on y = 0, centred on x/z.
	var aabb := mesh.get_aabb()
	var s := h / aabb.size.y
	var off := Vector3(-(aabb.position.x + aabb.size.x * 0.5), -aabb.position.y,
			-(aabb.position.z + aabb.size.z * 0.5)) * s

	pivot = Node3D.new()
	add_child(pivot)
	var mi := MeshInstance3D.new()
	mesh_inst = mi
	mi.mesh = mesh
	mi.scale = Vector3.ONE * s
	mi.position = off
	mat = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	mi.material_override = mat
	pivot.add_child(mi)

	var pts := PackedVector3Array()
	for v in mesh.get_faces():
		pts.append(v * s + off)
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)

	# Hidden flat base so it stands up until it's knocked over.
	var base := CylinderShape3D.new()
	base.radius = h * 0.2
	base.height = h * 0.03
	var bs := CollisionShape3D.new()
	bs.shape = base
	bs.position = Vector3(0, h * 0.015, 0)
	add_child(bs)

	mass = maxf(25.0 * pow(h / 1.2, 3.0), 0.3)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, h * 0.3, 0)

	label = Label3D.new()
	label.top_level = true
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 64
	label.outline_size = 14
	label.pixel_size = 0.0025 * maxf(h / 1.2, 0.35)
	label.modulate = Color(1, 0.85, 0.2)
	add_child(label)


func on_shot(_hit_pos: Vector3) -> void:
	hits += 1
	label.text = "HIT x%d" % hits
	mat.albedo_color = Color(1, 0.25, 0.25)
	create_tween().tween_property(mat, "albedo_color", Color.WHITE, 0.3)


func _process(_delta: float) -> void:
	label.global_position = global_position + Vector3(0, height + 0.15, 0)
