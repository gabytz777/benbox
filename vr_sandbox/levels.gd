class_name Levels
## Every level, in play order. A level unlocks when the one before it has
## at least one star. Each level is a Challenge subclass below.

const LIST := [
	{"id": "tutorial", "title": "First Steps", "map": "room"},
	{"id": "rooftop_rumble", "title": "Rooftop Rumble", "map": "rooftop"},
	{"id": "one_shot", "title": "One Shot", "map": "warehouse"},
	{"id": "batting_cage", "title": "Batting Cage", "map": "playground"},
	{"id": "handle_with_care", "title": "Handle With Care", "map": "warehouse"},
	{"id": "bank_shot", "title": "Bank Shot", "map": "room"},
	{"id": "strike", "title": "Strike!", "map": "room"},
	{"id": "pest_control", "title": "Pest Control", "map": "playground"},
	{"id": "bounce_house", "title": "Bounce House", "map": "playground"},
	{"id": "big_ben", "title": "Big Ben", "map": "rooftop"},
]


static func create(id: String) -> Challenge:
	match id:
		"tutorial": return Tutorial.new()
		"rooftop_rumble": return RooftopRumble.new()
		"one_shot": return OneShot.new()
		"batting_cage": return BattingCage.new()
		"handle_with_care": return HandleWithCare.new()
		"bank_shot": return BankShot.new()
		"strike": return Strike.new()
		"pest_control": return PestControl.new()
		"bounce_house": return BounceHouse.new()
		"big_ben": return BigBen.new()
	return null


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return -1


static func next_id(id: String) -> String:
	var i := index_of(id)
	return LIST[i + 1].id if i >= 0 and i + 1 < LIST.size() else ""


static func is_open(id: String) -> bool:
	var i := index_of(id)
	if i <= 0 or Game.unlock_everything:
		return true
	return Game.level_stars(LIST[i - 1].id) > 0


## Goal text without starting the level (for the level list).
static func goal_of(id: String) -> String:
	var c := create(id)
	var g := c.goal
	c.free()
	return g


# ================================================================ 1
class Tutorial extends Challenge:
	var step := 0
	var block: RigidBody3D
	var gun: RigidBody3D
	var ben: Ben

	func _init() -> void:
		id = "tutorial"
		title = "First Steps"
		goal = "Learn to grab, throw and shoot."
		map = "room"

	func build() -> void:
		block = main.spawn_toy("box", Vector3(0.12, 0.12, 0.12), Vector3(-0.2, 0.82, -0.7), Color("ffd166"))
		gun = main.spawn_gun(Vector3(0.35, 0.8, -0.55), Color("3a86ff"))
		ben = main.spawn_ben(Vector3(0, 0.02, -3.5), 1.2)
		ben.stay_put = true
		face_player(ben)

	func status() -> String:
		match step:
			0: return "Look at the yellow block and %s to pick it up." % main.hint("grab")
			1: return "Now throw it: %s." % main.hint("throw")
			2: return "Great throw! Pick up the blue gun (%s)." % main.hint("grab")
			3: return "Shoot the Ben: %s." % main.hint("shoot")
			_: return "Keep going until the Ben is knocked out!"

	func check() -> void:
		match step:
			0:
				if is_instance_valid(block) and main.is_held(block):
					step = 1
			1:
				if not is_instance_valid(block):
					step = 2
				elif not main.is_held(block):
					if block.linear_velocity.length() > 2.0:
						step = 2
						main.toast("Nice!")
					else:
						step = 0
			2:
				if main.is_held(gun):
					step = 3
			3:
				if ben.hits > 0:
					step = 4
					main.toast("Bullseye!")
			_:
				if not ben.is_alive():
					win(3)


# ================================================================ 2
class RooftopRumble extends Challenge:
	var bens: Array = []

	func _init() -> void:
		id = "rooftop_rumble"
		title = "Rooftop Rumble"
		goal = "Get all 5 Bens off the roof."
		map = "rooftop"
		time_limit = 180.0
		star_times = [40, 80]

	func build() -> void:
		var y := Maps.ROOF_Y
		bens = spawn_bens([Vector3(-3, y, -3), Vector3(0, y, -4), Vector3(3, y, -3), Vector3(-3.5, y, 0.5), Vector3(3.5, y, 1)])
		for i in 3:
			main.spawn_item("Crate", Vector3(-1.2 + i * 1.2, y + 0.2, 2.0), true)
		main.spawn_item("Beach ball", Vector3(1.8, y + 0.3, 2.8), true)
		main.spawn_item("Ball", Vector3(-1.8, y + 0.15, 3.0), true)
		main.spawn_item("Bat", Vector3(0.6, y + 0.1, 3.2), true)

	func on_roof() -> int:
		var n := 0
		for b in bens:
			if is_instance_valid(b) and b.global_position.y > main.map_info.kill_y:
				n += 1
		return n

	func status() -> String:
		return "Bens still on the roof: %d" % on_roof()

	func check() -> void:
		if on_roof() == 0:
			win()


# ================================================================ 3
class OneShot extends Challenge:
	var bens: Array = []
	var gun: RigidBody3D
	var shot_at := -1.0

	func _init() -> void:
		id = "one_shot"
		title = "One Shot"
		goal = "You have one bullet. Use the barrels."
		map = "warehouse"
		bounds = Rect2(-9, -7, 18, 5)

	func build() -> void:
		gun = main.spawn_gun(Vector3(0, 0.55, 5.2), Color("ff7b00"))
		gun.set_meta("ammo", 1)
		Maps.box(main.world, Vector3(0.6, 0.5, 0.6), Vector3(0, 0.25, 5.2), Color(0.6, 0.45, 0.3))
		var barrels := [Vector3(-8, 0, -5.5), Vector3(-7.3, 0, -6), Vector3(-4.5, 0, -4),
				Vector3(-1, 0, -5.5), Vector3(-0.3, 0, -5), Vector3(3, 0, -4),
				Vector3(6.2, 0, -5.5), Vector3(7, 0, -5)]
		for p in barrels:
			main.spawn_item("Barrel", p, true)
		bens = spawn_bens([Vector3(-7, 0, -4), Vector3(-4, 0, -5.5), Vector3(-1.5, 0, -3.5),
				Vector3(2, 0, -5.5), Vector3(4, 0, -3), Vector3(6.5, 0, -3.5)])

	func star_rules() -> String:
		return "3 stars: 6 Bens down    2 stars: 4    1 star: 2"

	func status() -> String:
		return "Bullets: %d    Bens down: %d / 6" % [int(gun.get_meta("ammo", 0)) if is_instance_valid(gun) else 0, count_dead(bens)]

	func check() -> void:
		var down := count_dead(bens)
		if down >= 6:
			win(3)
			return
		if shot_at < 0.0 and is_instance_valid(gun) and int(gun.get_meta("ammo", 0)) <= 0:
			shot_at = elapsed
		if shot_at >= 0.0 and elapsed - shot_at > 3.0 and main.seconds_since_explosion() > 2.5:
			var stars := 3 if down >= 6 else 2 if down >= 4 else 1 if down >= 2 else 0
			if stars > 0:
				win(stars)
			else:
				lose("Only %d Bens down. Wait for them to walk near a barrel!" % down)


# ================================================================ 4
class BattingCage extends Challenge:
	var score := 0
	var next_spawn := 1.0
	var bens: Array = []

	func _init() -> void:
		id = "batting_cage"
		title = "Batting Cage"
		goal = "Bens charge at you. Bat them away for 60 seconds!"
		map = "playground"
		time_limit = 60.0

	func build() -> void:
		var bat: RigidBody3D = main.spawn_item("Bat", main.player_position() + Vector3(0.3, 1.2, -0.5), true)
		main.give_to_hand(bat)

	func star_rules() -> String:
		return "3 stars: 14 hits    2 stars: 10    1 star: 6"

	func status() -> String:
		return "Hits: %d" % score

	func _on_hurt(_amount: float, kind: String, b: Ben) -> void:
		if kind == "bat" and not b.has_meta("scored"):
			b.set_meta("scored", true)
			score += 1
			main.toast("+1")

	func check() -> void:
		next_spawn -= get_physics_process_delta_time()
		var standing := 0
		for b in bens:
			if is_instance_valid(b) and b.is_alive():
				standing += 1
		if next_spawn <= 0.0 and standing < 7:
			next_spawn = 2.2 if elapsed < 30.0 else 1.6
			var pp: Vector3 = main.player_position()
			var a := randf_range(-1.0, 1.0)
			var b: Ben = main.spawn_ben(pp + Vector3(sin(a) * 10.0, 0, -cos(a) * 10.0), 1.2 if randf() < 0.75 else 0.7)
			b.hurt.connect(_on_hurt.bind(b))
			b.chase()
			bens.append(b)
		# Fallen Bens that got back up keep chasing; KO'd ones fade away.
		for b in bens:
			if not is_instance_valid(b):
				continue
			if b.mode == Ben.Mode.IDLE or b.mode == Ben.Mode.WANDER:
				b.chase()
			if not b.is_alive() and not b.has_meta("fading"):
				b.set_meta("fading", true)
				get_tree().create_timer(4.0).timeout.connect(_fade.bind(b))

	func _fade(b: Ben) -> void:
		if is_instance_valid(b):
			b.queue_free()

	func on_timeout() -> void:
		var stars := 3 if score >= 14 else 2 if score >= 10 else 1 if score >= 6 else 0
		if stars > 0:
			win(stars)
		else:
			lose("%d hits. You need 6 for a star." % score)


# ================================================================ 5
class HandleWithCare extends Challenge:
	const ZONE_RADIUS := 1.2
	var vase: Vase
	var zone := Vector3(0, 0, -7.0)
	var rest_time := 0.0

	func _init() -> void:
		id = "handle_with_care"
		title = "Handle With Care"
		goal = "Carry the vase to the green circle and set it down. Don't throw or drop it!"
		map = "warehouse"
		time_limit = 120.0
		star_times = [30, 50]
		bounds = Rect2(-8, -4, 16, 6)

	func build() -> void:
		var w: Node3D = main.world
		Maps.box(w, Vector3(0.5, 0.9, 0.5), Vector3(0, 0.45, 4.8), Color(0.85, 0.85, 0.82))
		vase = main.spawn_vase(Vector3(0, 0.92, 4.8))
		vase.broke.connect(func(): lose("The vase broke!"))
		# Shelving maze.
		var rack := Color(0.2, 0.35, 0.7)
		Maps.box(w, Vector3(9.0, 2.2, 0.8), Vector3(-3.5, 1.1, 2.2), rack)
		Maps.box(w, Vector3(9.0, 2.2, 0.8), Vector3(3.5, 1.1, -1.0), rack)
		Maps.box(w, Vector3(9.0, 2.2, 0.8), Vector3(-3.5, 1.1, -4.0), rack)
		for p in [Vector3(-1, 0.2, 0.6), Vector3(2.5, 0.2, -2.5), Vector3(-5.5, 0.2, -2.5)]:
			main.spawn_item("Crate", p, true)
		# Target circle.
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = ZONE_RADIUS
		cm.bottom_radius = ZONE_RADIUS
		cm.height = 0.02
		disc.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 1.0, 0.4, 0.6)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc.material_override = mat
		disc.position = zone + Vector3.UP * 0.012
		w.add_child(disc)
		spawn_bens([Vector3(2, 0, 0.6), Vector3(-2, 0, -2.5), Vector3(5, 0, -5.5)])

	func status() -> String:
		if not is_instance_valid(vase):
			return ""
		var d := Vector2(vase.global_position.x - zone.x, vase.global_position.z - zone.z).length()
		return "Distance to the circle: %.1f m" % d

	func check() -> void:
		if not is_instance_valid(vase):
			return
		var d := Vector2(vase.global_position.x - zone.x, vase.global_position.z - zone.z).length()
		var resting: bool = d < ZONE_RADIUS and vase.global_position.y < 0.6 and not main.is_held(vase) \
				and vase.linear_velocity.length() < 0.3
		# Any way up counts, as long as it is intact, in the circle and still.
		rest_time = rest_time + get_physics_process_delta_time() if resting else 0.0
		if rest_time > 0.6:
			win()


# ================================================================ 6
class BankShot extends Challenge:
	var bens: Array = []
	var grenades: Array = []

	func _init() -> void:
		id = "bank_shot"
		title = "Bank Shot"
		goal = "Three Bens hide behind a wall. Lob grenades over it."
		map = "room"

	func build() -> void:
		var w: Node3D = main.world
		Maps.box(w, Vector3(10, 3.0, 0.4), Vector3(0, 1.5, -6), Color(0.75, 0.42, 0.3))
		Maps.player_wall(w, Vector3(30, 4, 0.2), Vector3(0, 2, -5.4))
		bens = spawn_bens([Vector3(-2.8, 0, -8), Vector3(0.4, 0, -9.2), Vector3(3.2, 0, -7.8)], 1.2, true)
		main.spawn_item("Barrel", Vector3(1.2, 0, -8.4), true)
		for i in 4:
			grenades.append(main.spawn_grenade(Vector3(-0.6 + i * 0.1, 0.8, -0.62)))

	func star_rules() -> String:
		return "3 stars: 2 grenades or fewer    2 stars: 3    1 star: 4"

	func used() -> int:
		var n := 0
		for g in grenades:
			if not is_instance_valid(g) or g.armed:
				n += 1
		return n

	func status() -> String:
		return "Grenades left: %d    Bens down: %d / 3" % [grenades.size() - used(), count_dead(bens)]

	func check() -> void:
		var u := used()
		if count_dead(bens) >= 3:
			win(3 if u <= 2 else 2 if u == 3 else 1)
			return
		var live_armed := false
		for g in grenades:
			if is_instance_valid(g) and g.armed:
				live_armed = true
		if u >= grenades.size() and not live_armed and main.seconds_since_explosion() > 2.5:
			lose("Out of grenades!")


# ================================================================ 7
class Strike extends Challenge:
	var pins: Array = []
	var pin_start: Array = []
	var balls: Array = []
	var thrown := 0
	var settle := -1.0

	func _init() -> void:
		id = "strike"
		title = "Strike!"
		goal = "Bowling! Knock down all 10 pins with two balls."
		map = "room"

	func build() -> void:
		var w: Node3D = main.world
		Maps.box(w, Vector3(1.6, 0.04, 15), Vector3(0, 0.02, -8.3), Color(0.85, 0.68, 0.45), 0.0, 0.25)
		for x in [-0.86, 0.86]:
			Maps.box(w, Vector3(0.12, 0.18, 15), Vector3(x, 0.09, -8.3), Color(0.3, 0.3, 0.35))
		Maps.box(w, Vector3(2.4, 1.2, 0.3), Vector3(0, 0.6, -16.0), Color(0.2, 0.2, 0.25))
		Maps.box(w, Vector3(1.6, 0.005, 0.05), Vector3(0, 0.045, -1.2), Color(0.9, 0.1, 0.1))
		Maps.player_wall(w, Vector3(4, 4, 0.2), Vector3(0, 2, -0.9))
		Maps.player_wall(w, Vector3(0.2, 4, 3), Vector3(-1.2, 2, 0.6))
		Maps.player_wall(w, Vector3(0.2, 4, 3), Vector3(1.2, 2, 0.6))
		var row_z := -13.0
		for row in 4:
			for i in row + 1:
				var x := (i - row * 0.5) * 0.3
				var p := Vector3(x, 0.04 + 0.19, row_z - row * 0.26)
				var pin: RigidBody3D = main.spawn_toy("cyl", Vector3(0.06, 0.38, 0), p, Color(0.97, 0.97, 0.97), 350.0)
				pins.append(pin)
				pin_start.append(p)
		for x in [-0.35, 0.35]:
			balls.append(main.spawn_toy("ball", Vector3(0.11, 0, 0), Vector3(x, 0.8, -0.6), Color(0.15, 0.2, 0.6) if x < 0 else Color(0.6, 0.1, 0.15), 1500.0))

	func star_rules() -> String:
		return "3 stars: all 10 pins    2 stars: 7    1 star: 4"

	func down() -> int:
		var n := 0
		for i in pins.size():
			var p = pins[i]
			if not is_instance_valid(p) or p.global_basis.y.y < 0.7 \
					or Vector2(p.global_position.x - pin_start[i].x, p.global_position.z - pin_start[i].z).length() > 0.25:
				n += 1
		return n

	func status() -> String:
		return "Balls left: %d    Pins down: %d / 10" % [balls.size() - thrown, down()]

	func check() -> void:
		var t := 0
		for b in balls:
			if not is_instance_valid(b) or b.global_position.z < -2.0:
				t += 1
		if t > thrown:
			thrown = t
			settle = elapsed
		if thrown == 0:
			return
		var d := down()
		var waited := elapsed - settle
		if d >= 10 and waited > 2.0:
			win(3)
		elif thrown >= balls.size() and waited > 7.0:
			var stars := 3 if d >= 10 else 2 if d >= 7 else 1 if d >= 4 else 0
			if stars > 0:
				win(stars)
			else:
				lose("Only %d pins. Aim down the middle!" % d)


# ================================================================ 8
class PestControl extends Challenge:
	var bens: Array = []

	func _init() -> void:
		id = "pest_control"
		title = "Pest Control"
		goal = "Ten Bens took over the playground. Knock them all out!"
		map = "playground"
		time_limit = 90.0
		star_times = [35, 60]

	func build() -> void:
		var pts := []
		for i in 10:
			var a := TAU * i / 10.0
			pts.append(Vector3(cos(a) * randf_range(4.0, 10.0), 0, sin(a) * randf_range(4.0, 10.0) - 3.0))
		for p in pts:
			bens.append(main.spawn_ben(p, 1.2 if randf() < 0.7 else 0.7))
		var pp: Vector3 = main.player_position()
		main.spawn_gun(pp + Vector3(-0.4, 0.1, -0.8), Color("ff7b00"))
		main.spawn_gun(pp + Vector3(0.4, 0.1, -0.8), Color("3a86ff"))
		for i in 6:
			main.spawn_grenade(pp + Vector3(-0.3 + i * 0.12, 0.05, -1.2))
		main.spawn_item("Bat", pp + Vector3(1.0, 0.1, -0.8), true)

	func status() -> String:
		return "Bens left: %d" % (bens.size() - count_dead(bens))

	func check() -> void:
		if count_dead(bens) >= bens.size():
			win()


# ================================================================ 9
class BounceHouse extends Challenge:
	var area: Area3D

	func _init() -> void:
		id = "bounce_house"
		title = "Bounce House"
		goal = "Get 5 balls into the basket on top of the tower."
		map = "playground"
		time_limit = 180.0
		star_times = [45, 90]

	func build() -> void:
		var w: Node3D = main.world
		var top := 4.0
		Maps.box(w, Vector3(1.2, top, 1.2), Vector3(0, top * 0.5, -6), Color(0.3, 0.5, 0.85))
		var c := Color(0.95, 0.75, 0.2)
		Maps.box(w, Vector3(1.8, 0.08, 1.8), Vector3(0, top + 0.04, -6), c)
		for spec in [[Vector3(1.8, 0.6, 0.08), Vector3(0, top + 0.3, -6.86)], [Vector3(1.8, 0.6, 0.08), Vector3(0, top + 0.3, -5.14)],
				[Vector3(0.08, 0.6, 1.8), Vector3(-0.86, top + 0.3, -6)], [Vector3(0.08, 0.6, 1.8), Vector3(0.86, top + 0.3, -6)]]:
			Maps.box(w, spec[0], spec[1], c)
		area = Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 1
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.6, 0.6, 1.6)
		cs.shape = shape
		area.add_child(cs)
		area.position = Vector3(0, top + 0.38, -6)
		w.add_child(area)
		main.spawn_item("Trampoline", Vector3(-1.3, 0, -3.6), true)
		main.spawn_item("Trampoline", Vector3(1.3, 0, -3.6), true)
		var pp: Vector3 = main.player_position()
		for i in 7:
			var ball: RigidBody3D = main.spawn_toy("ball", Vector3(0.12, 0, 0), pp + Vector3(-1.2 + i * 0.4, 0.15, -1.2), main.random_color(), 200.0)
			ball.add_to_group("bh_ball")
			ball.physics_material_override.bounce = 0.7

	func in_basket() -> int:
		var n := 0
		for b in area.get_overlapping_bodies():
			if b.is_in_group("bh_ball"):
				n += 1
		return n

	func status() -> String:
		return "Balls in the basket: %d / 5" % in_basket()

	func check() -> void:
		if in_basket() >= 5:
			win()


# ================================================================ 10
class BigBen extends Challenge:
	var boss: Ben

	func _init() -> void:
		id = "big_ben"
		title = "Big Ben"
		goal = "A giant Ben is on the roof. Bring it down!"
		map = "rooftop"
		time_limit = 180.0
		star_times = [45, 90]

	func build() -> void:
		var y := Maps.ROOF_Y
		boss = main.spawn_ben(Vector3(0, y, -3.5), 2.4, Color("8e5bd6"))
		boss.max_hp = 500.0
		boss.hp = 500.0
		face_player(boss)
		main.spawn_gun(Vector3(-0.5, y + 0.1, 3.2), Color("ff7b00"))
		main.spawn_gun(Vector3(0.5, y + 0.1, 3.2), Color("3a86ff"))
		for i in 6:
			main.spawn_grenade(Vector3(-0.4 + i * 0.12, y + 0.05, 3.6))
		for p in [Vector3(-3.5, y, -1), Vector3(3.5, y, -1.5), Vector3(-2, y, -4.5)]:
			main.spawn_item("Barrel", p, true)
		main.spawn_item("Bat", Vector3(1.4, y + 0.1, 3.2), true)

	func status() -> String:
		if not is_instance_valid(boss):
			return ""
		return "Big Ben HP: %d / 500" % ceili(maxf(boss.hp, 0.0))

	func check() -> void:
		if not is_instance_valid(boss) or not boss.is_alive() or boss.global_position.y < main.map_info.kill_y:
			win()
			return
		if elapsed > 2.0 and (boss.mode == Ben.Mode.IDLE or boss.mode == Ben.Mode.WANDER):
			boss.chase()
		# Getting too close gets you shoved.
		var d: Vector3 = main.player_position() - boss.global_position
		d.y = 0.0
		if boss.is_standing() and d.length() < 1.3:
			main.shove_player(d.normalized() * 2.0)
