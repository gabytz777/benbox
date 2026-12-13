class_name Ragdoll
## Cuts the Ben model into body parts (torso, head, arms, legs) so a knocked
## over Ben can go floppy. The model is one mesh with no skeleton, so each
## triangle is sorted into a part by where it sits on the body.
##
## All numbers are fractions of the model's height, with x and z centred and
## the feet at y = 0; Ben faces +Z.

const TORSO := "torso"
## Torso collision box while limp: [size, centre].
const TORSO_BOX := [Vector3(0.32, 0.42, 0.28), Vector3(0.0, 0.4, 0.02)]
const TORSO_MASS := 0.44

## Limbs: the joint point ("pivot"), the collision shape ("box": [size, centre]
## or a capsule from the pivot to "end" with "radius"), share of Ben's mass,
## and how far the joint bends ("swing") and twists, in degrees. "axis" is the
## direction the limb hangs from the joint (for capsules it is pivot -> end).
const PARTS := {
	"head": {"pivot": Vector3(0.0, 0.6, 0.0), "box": [Vector3(0.44, 0.4, 0.36), Vector3(0.0, 0.8, 0.03)],
			"mass": 0.22, "swing": 40.0, "twist": 30.0, "axis": Vector3.UP},
	"arm_l": {"pivot": Vector3(-0.1, 0.58, 0.0), "end": Vector3(-0.29, 0.35, 0.0), "radius": 0.05,
			"mass": 0.06, "swing": 100.0, "twist": 40.0},
	"arm_r": {"pivot": Vector3(0.1, 0.58, 0.0), "end": Vector3(0.29, 0.35, 0.0), "radius": 0.05,
			"mass": 0.06, "swing": 100.0, "twist": 40.0},
	"leg_l": {"pivot": Vector3(-0.075, 0.2, 0.0), "box": [Vector3(0.14, 0.2, 0.18), Vector3(-0.08, 0.1, 0.02)],
			"mass": 0.1, "swing": 60.0, "twist": 15.0, "axis": Vector3.DOWN},
	"leg_r": {"pivot": Vector3(0.075, 0.2, 0.0), "box": [Vector3(0.14, 0.2, 0.18), Vector3(0.08, 0.1, 0.02)],
			"mass": 0.1, "swing": 60.0, "twist": 15.0, "axis": Vector3.DOWN},
}

static var _pieces := {}


## Which part a point of the model belongs to.
static func classify(nx: float, ny: float) -> String:
	if ny > 0.6:
		return "head"
	if ny < 0.2:
		return "leg_l" if nx < 0.0 else "leg_r"
	# The torso widens toward the hips; arms hang outside it.
	var half := 0.1 + maxf(0.0, 0.6 - ny) * 0.28
	if nx < -half:
		return "arm_l"
	if nx > half:
		return "arm_r"
	return TORSO


## The model split into one mesh per part (same coordinates as the model).
static func pieces(mesh: Mesh) -> Dictionary:
	if not _pieces.is_empty():
		return _pieces
	var aabb := mesh.get_aabb()
	var h := aabb.size.y
	var cx := aabb.position.x + aabb.size.x * 0.5
	var out := {}
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n = arr[Mesh.ARRAY_NORMAL]
		var uv = arr[Mesh.ARRAY_TEX_UV]
		var idx = arr[Mesh.ARRAY_INDEX]
		var indexed: bool = idx != null and idx.size() > 0
		var count: int = idx.size() if indexed else v.size()
		for t in range(0, count - 2, 3):
			var ids := [t, t + 1, t + 2]
			if indexed:
				ids = [idx[t], idx[t + 1], idx[t + 2]]
			var c: Vector3 = (v[ids[0]] + v[ids[1]] + v[ids[2]]) / 3.0
			var part := classify((c.x - cx) / h, (c.y - aabb.position.y) / h)
			if not out.has(part):
				out[part] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array()}
			var b: Dictionary = out[part]
			for i in ids:
				b.v.append(v[i])
				if n != null and n.size() > 0:
					b.n.append(n[i])
				if uv != null and uv.size() > 0:
					b.uv.append(uv[i])
	for part in out:
		var b: Dictionary = out[part]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = b.v
		if b.n.size() == b.v.size():
			a[Mesh.ARRAY_NORMAL] = b.n
		if b.uv.size() == b.v.size():
			a[Mesh.ARRAY_TEX_UV] = b.uv
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_pieces[part] = am
	return _pieces


## A basis whose X axis points along dir (cone-twist joints twist around X).
static func basis_along(dir: Vector3) -> Basis:
	var x := dir.normalized()
	var helper := Vector3.FORWARD if absf(x.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var y := helper.cross(x).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


## One limb of a floppy Ben. Hits, gunshots and grabs go to the Ben it
## belongs to.
class Part extends RigidBody3D:
	var ben: Node
	var part_name := ""
	var joint: Joint3D

	func _init() -> void:
		add_to_group("grabbable")
		add_to_group("ragdoll_part")
		collision_layer = 1
		collision_mask = 1 | 2
		contact_monitor = true
		max_contacts_reported = 6
		can_sleep = true
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.1
		physics_material_override = pm
		angular_damp = 0.8

	func on_shot(hit_pos: Vector3) -> void:
		if is_instance_valid(ben):
			ben.on_shot(hit_pos)

	## Explosions already hurt the Ben through its torso; a limb only gets
	## pushed (main.explode does that), so it takes no damage here.
	func on_blast(_amount: float, _from: Vector3) -> void:
		pass

	func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
		if is_instance_valid(ben) and st.get_contact_count() > 0:
			ben.process_hits(st, mass, self)
