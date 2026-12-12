class_name Trampoline
extends RigidBody3D
## Bounces anything that lands on it back up, higher than it came down.

const RADIUS := 0.75
const LAUNCH_MIN := 6.5
const LAUNCH_MAX := 14.0

var main: Node
var pad: MeshInstance3D
var area: Area3D


func setup(main_node: Node) -> void:
	main = main_node
	add_to_group("grabbable")
	collision_layer = 1
	collision_mask = 1 | 2
	mass = 30.0
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.2, 0.45, 0.95)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.08, 0.08, 0.1)
	pad_mat.roughness = 0.9
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RADIUS - 0.08
	tm.outer_radius = RADIUS + 0.06
	ring.mesh = tm
	ring.material_override = frame_mat
	ring.position.y = 0.3
	add_child(ring)
	pad = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS - 0.05
	cm.bottom_radius = RADIUS - 0.05
	cm.height = 0.03
	pad.mesh = cm
	pad.material_override = pad_mat
	pad.position.y = 0.29
	add_child(pad)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.03
		lm.bottom_radius = 0.03
		lm.height = 0.3
		leg.mesh = lm
		leg.material_override = frame_mat
		leg.position = Vector3(cos(a) * (RADIUS - 0.05), 0.15, sin(a) * (RADIUS - 0.05))
		add_child(leg)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS + 0.05
	shape.height = 0.32
	cs.shape = shape
	cs.position.y = 0.16
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.05, 0)

	area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	var acs := CollisionShape3D.new()
	var ashape := CylinderShape3D.new()
	ashape.radius = RADIUS - 0.05
	ashape.height = 0.5
	acs.shape = ashape
	acs.position.y = 0.5
	area.add_child(acs)
	add_child(area)
	area.body_entered.connect(_on_body)


func _on_body(b: Node) -> void:
	if b == self or not (b is RigidBody3D) or main.is_held(b):
		return
	var vy: float = b.linear_velocity.y
	if vy > -1.0:
		return
	var up := global_basis.y.normalized()
	if up.y < 0.7:
		return   # tipped over
	var launch := clampf(-vy * 1.15 + 3.0, LAUNCH_MIN, LAUNCH_MAX)
	b.linear_velocity.y = launch
	if b is Ben and b.is_standing():
		b.knock()
	main.play_sfx("spring", global_position + Vector3.UP * 0.3, -2.0, randf_range(0.9, 1.15))
	var tw := create_tween()
	pad.position.y = 0.2
	tw.tween_property(pad, "position:y", 0.29, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
