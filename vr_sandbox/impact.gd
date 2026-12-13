class_name Impact
## Turns contact impulses into hit speeds. A body that uses this needs
## contact_monitor = true and max_contacts_reported > 0.


## One entry per body touched during this physics step:
## {"body": Object, "speed": estimated relative impact speed in m/s,
##  "point_speed": how fast the two surfaces move against each other,
##  "pos": where they touched (global)}.
## point_speed is the better measure for things a hand is holding: the hand
## keeps setting their velocity, so the impulse says little about the hit.
static func hits(st: PhysicsDirectBodyState3D, self_mass: float) -> Array:
	var per := {}
	for i in st.get_contact_count():
		var id := st.get_contact_collider_id(i)
		var j := st.get_contact_impulse(i).length()
		var ps := (st.get_contact_collider_velocity_at_position(i)
				- st.get_contact_local_velocity_at_position(i)).length()
		if per.has(id):
			per[id].j += j
			per[id].ps = maxf(per[id].ps, ps)
		else:
			per[id] = {"body": st.get_contact_collider_object(i), "j": j, "ps": ps,
					"pos": st.get_contact_collider_position(i)}
	var out := []
	for e in per.values():
		var b = e.body
		# Impulse = reduced mass x (1 + bounce) x relative speed. Static and
		# kinematic bodies count as infinitely heavy.
		var m := self_mass
		if b is RigidBody3D:
			m = self_mass * b.mass / (self_mass + b.mass)
		out.append({"body": b, "speed": e.j / (m * 1.15), "point_speed": e.ps, "pos": e.pos})
	return out
