class_name Tests
extends Node
## Scripted test runs (PC simulator, or --vr-sim for a fake headset). Start with
##   godot4.8 --path vr_sandbox -- --shot <out.png> [test flag] --fresh-save
## Each run prints "TEST ..." lines, saves screenshots next to <out.png> and quits.
## --fresh-save makes the run use its own save file, never the player's.

var main: Node
var path := ""


func run(m: Node, out: String, args: Array) -> void:
	main = m
	path = out
	process_mode = Node.PROCESS_MODE_ALWAYS
	await frames(2)
	if main.vr_active:
		await vr_test()
	elif args.has("--screens-test"):
		await screens_test()
	elif args.has("--levels-test"):
		await levels_test()
	elif args.has("--autoplay-test"):
		await autoplay_test()
	elif args.has("--vase-test"):
		await vase_test()
	elif args.has("--ragdoll-test"):
		await ragdoll_test()
	elif args.has("--npc-test"):
		await npc_test()
	elif args.has("--grenade-test"):
		await grenade_test()
	elif args.has("--yard-test"):
		await yard_test()
	elif main.touch_mode:
		await touch_test()
	else:
		await shoot_test()
	get_tree().quit()


# ---------------------------------------------------------------- helpers

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func seconds(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func look_at(p: Vector3) -> void:
	var d: Vector3 = p - main.camera.global_position
	main.yaw = atan2(-d.x, -d.z)
	main.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var p := path.get_basename() + "_" + tag + ".png"
	get_viewport().get_texture().get_image().save_png(p)
	print("Saved ", p)


func grab_with_right(target: Node3D) -> bool:
	for i in 20:
		look_at(target.global_position)
		await get_tree().physics_frame
	main.hands[1].desktop_grip = 1.0
	await physics(8)
	return main.hands[1].held == target


func let_go() -> void:
	main.hands[1].desktop_grip = 0.0
	await physics(4)


func click() -> void:
	main.hands[1].desktop_grip = 1.0
	await physics(5)
	main.hands[1].desktop_grip = 0.0
	await physics(5)


# ---------------------------------------------------------------- screens

func screens_test() -> void:
	main.go_title("title")
	await seconds(1.0)
	print("TEST title screen: ", main.ui.screen, " mode=", main.mode)
	await shot("title")
	main.ui.show_levels()
	await frames(3)
	await shot("levels")
	main.ui.show_maps()
	await frames(3)
	await shot("maps")
	main.ui.show_settings(main.ui.show_title)
	await frames(3)
	await shot("settings")
	for name in Maps.NAMES:
		main.start_sandbox(name)
		await seconds(1.5)
		print("TEST sandbox %s: %d things, mode=%s" % [name, main.toys.get_child_count(), main.mode])
		await shot("map_" + name)
	main.ui.show_pause()
	await frames(3)
	print("TEST pause: paused=", get_tree().paused)
	await shot("pause")
	main.ui.show_spawn()
	await frames(3)
	await shot("spawn")
	main.ui.close()
	await frames(2)
	print("TEST closed menu: paused=", get_tree().paused)


# ---------------------------------------------------------------- levels

func levels_test() -> void:
	for i in Levels.LIST.size():
		var info: Dictionary = Levels.LIST[i]
		print("TEST level %d %s open before: %s" % [i + 1, info.id, Levels.is_open(info.id)])
		main.start_level(info.id)
		await seconds(1.5)
		var c: Challenge = main.challenge
		print("TEST level %s: map=%s things=%d status='%s'" % [info.id, main.map_name, main.toys.get_child_count(), c.status()])
		await shot("level_%02d_%s" % [i + 1, info.id])
		c.win(2)
		await seconds(1.8)
		print("TEST   result screen=%s stars saved=%d total=%d" % [main.ui.screen, Game.level_stars(info.id), Game.total_stars()])
		if i == 0:
			await shot("results")
	main.start_level("bank_shot")
	await seconds(0.5)
	main.challenge.lose("test")
	await seconds(1.8)
	print("TEST lose screen=%s stars kept=%d" % [main.ui.screen, Game.level_stars("bank_shot")])
	await shot("fail")


# ---------------------------------------------------------------- autoplay

func autoplay_test() -> void:
	# Tutorial, played for real.
	main.start_level("tutorial")
	await seconds(0.5)
	var c = main.challenge
	print("TEST tutorial grab block: ", await grab_with_right(c.block), " step=", c.step)
	look_at(main.camera.global_position + Vector3(0, 0.2, -1))
	await physics(3)
	main.hands[1].throw_forward(-main.camera.global_basis.z)
	await physics(5)
	main.hands[1].desktop_grip = 0.0
	await physics(10)
	print("TEST tutorial threw: step=", c.step)
	print("TEST tutorial grab gun: ", await grab_with_right(c.gun), " step=", c.step)
	await let_go()
	for i in 12:
		if c.finished:
			break
		look_at(c.ben.global_position + Vector3.UP * 0.8)
		await physics(3)
		await click()
		await physics(12)
	print("TEST tutorial: step=%d ben alive=%s finished=%s" % [c.step, c.ben.is_alive(), c.finished])
	await seconds(1.8)
	print("TEST tutorial result: ", main.ui.screen, " stars=", Game.level_stars("tutorial"))

	# One Shot: shoot the barrel nearest a Ben.
	main.start_level("one_shot")
	await seconds(1.0)
	c = main.challenge
	print("TEST one_shot grab gun: ", await grab_with_right(c.gun))
	await let_go()
	var target: Node3D = null
	var best := INF
	for b in get_tree().get_nodes_in_group("barrel"):
		for ben in c.bens:
			var d: float = b.global_position.distance_to(ben.global_position)
			if d < best:
				best = d
				target = b
	look_at(target.global_position)
	await physics(3)
	await click()
	await click()
	print("TEST one_shot ammo after 2 clicks: ", c.gun.get_meta("ammo"))
	await seconds(8.0)
	print("TEST one_shot: finished=%s bens down=%d explosions=%d" % [c.finished, c.count_dead(c.bens), main.explosions])
	await seconds(1.8)
	print("TEST one_shot result: ", main.ui.screen, " stars=", Game.level_stars("one_shot"))

	# Strike: bowl both balls down the lane.
	main.start_level("strike")
	await seconds(1.0)
	c = main.challenge
	for ball in c.balls:
		print("TEST strike grab ball: ", await grab_with_right(ball))
		main.yaw = 0.0
		main.pitch = deg_to_rad(-8)
		await physics(4)
		main.hands[1].throw_forward(-main.camera.global_basis.z)
		await physics(4)
		main.hands[1].desktop_grip = 0.0
		await seconds(3.0)
	await seconds(6.0)
	print("TEST strike: thrown=%d pins down=%d finished=%s" % [c.thrown, c.down(), c.finished])
	await shot("strike")
	await seconds(1.8)
	print("TEST strike result: ", main.ui.screen, " stars=", Game.level_stars("strike"))

	# Handle With Care: the goal check (vase placed in the circle) and breaking.
	main.start_level("handle_with_care")
	await seconds(1.5)
	c = main.challenge
	print("TEST vase intact after spawn: ", is_instance_valid(c.vase))
	c.vase.global_position = c.zone + Vector3(0, 0.05, 0)
	c.vase.linear_velocity = Vector3.ZERO
	await seconds(1.5)
	print("TEST vase in circle: finished=", c.finished)
	await seconds(1.8)
	main.start_level("handle_with_care")
	await seconds(1.5)
	c = main.challenge
	c.vase.linear_velocity = Vector3(0, 0, -9)
	await seconds(1.0)
	print("TEST vase thrown at shelf: broken=%s finished=%s" % [not is_instance_valid(c.vase), c.finished])
	await seconds(1.8)

	# Batting Cage: Bens spawn and chase.
	main.start_level("batting_cage")
	await seconds(7.0)
	c = main.challenge
	var chasing := 0
	for b in c.bens:
		if is_instance_valid(b) and b.mode == Ben.Mode.CHASE:
			chasing += 1
	print("TEST batting cage: bat in hand=%s bens=%d chasing=%d" % [main.hands[1].held != null and main.hands[1].held.is_in_group("bat"), c.bens.size(), chasing])
	await shot("batting")

	# Trampoline launches things; the fan pushes them.
	main.start_sandbox("playground")
	await seconds(0.5)
	var tramp: Node3D = main.spawn_item("Trampoline", Vector3(0, 0, 2), true)
	await seconds(0.5)
	var ball: RigidBody3D = main.spawn_toy("ball", Vector3(0.1, 0, 0), Vector3(0, 3.0, 2), Color.RED, 300.0)
	var top := 0.0
	for i in 150:
		await get_tree().physics_frame
		if i > 40:
			top = maxf(top, ball.global_position.y)
	print("TEST trampoline: dropped from 3 m, bounced up to %.1f m (want > 2)" % top)
	var fan: Node3D = main.spawn_item("Fan", Vector3(-5, 0, 5), true)
	fan.rotation.y = 0.0
	var bb: RigidBody3D = main.spawn_toy("ball", Vector3(0.25, 0, 0), Vector3(-5, 0.3, 3.8), Color.YELLOW, 15.0)
	var start := bb.global_position
	await seconds(2.0)
	print("TEST fan pushed beach ball %.1f m (want > 1)" % start.distance_to(bb.global_position))


# ---------------------------------------------------------------- older runs

func shoot_test() -> void:
	var gun: Node3D = get_tree().get_nodes_in_group("gun")[1]
	var ben: Node3D = get_tree().get_nodes_in_group("target")[0]
	print("TEST holding gun: ", await grab_with_right(gun))
	await let_go()
	for i in 4:
		look_at(ben.global_position + Vector3(0, 0.6, 0))
		await physics(15)
		await click()
	print("ben hits: ", ben.hits)
	await shot("shoot")


func grenade_test() -> void:
	var gr: Node3D = get_tree().get_nodes_in_group("grenade")[2]
	var ben: Node3D = get_tree().get_nodes_in_group("target")[0]
	print("holding: ", await grab_with_right(gr))
	for i in 40:
		look_at(ben.global_position + Vector3(0, 1.6, 0))
		await get_tree().physics_frame
	main.hands[1].throw_forward(-main.camera.global_basis.z * 0.55)
	main.hands[1].desktop_grip = 0.0
	await seconds(3.5)
	print("explosions: ", main.explosions, "  ben hp: ", ben.hp)
	await shot("grenade")


func touch_test() -> void:
	main.shot_mode = false
	var gun: Node3D = get_tree().get_nodes_in_group("gun")[1]
	var ben: Node3D = get_tree().get_nodes_in_group("target")[0]
	var start: Vector3 = main.camera.global_position
	var s := get_viewport().get_visible_rect().size
	var u := s.y / 100.0
	var grab_btn := Vector2(s.x - 17 * u, s.y - 18 * u)
	var stick_at := Vector2(18 * u, s.y - 22 * u)
	for i in 220:
		if i < 30:
			look_at(gun.global_position)
		elif i == 30:
			_fake_touch(0, grab_btn, true)
		elif i == 36:
			_fake_touch(0, grab_btn, false)
			print("touch grab holds: ", main.hands[1].held)
		elif i == 40:
			_fake_touch(1, stick_at, true)
		elif i == 41:
			_fake_drag(1, stick_at + Vector2(0, -12 * u))
		elif i == 100:
			print("walked: ", start.distance_to(main.camera.global_position))
			_fake_touch(1, stick_at, false)
		elif i > 120:
			look_at(ben.global_position + Vector3(0, 0.8, 0))
			if i == 150:
				_fake_touch(0, grab_btn, true)
			elif i == 156:
				_fake_touch(0, grab_btn, false)
		await get_tree().physics_frame
	print("ben hits: ", ben.hits)
	await shot("touch")


func _fake_touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)


func _fake_drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	Input.parse_input_event(e)


## Bens walk, flee from a gunshot, die from 3 shots and from a bat; a barrel
## sets off the others.
func npc_test() -> void:
	var bens: Array = get_tree().get_nodes_in_group("npc")
	var starts: Array = bens.map(func(b): return b.global_position)
	await physics(300)
	var walked := 0.0
	for k in bens.size():
		walked = maxf(walked, starts[k].distance_to(bens[k].global_position))
	print("TEST walk: furthest Ben moved %.2f m in 5 s (want > 0.5)" % walked)
	var gun: Node3D = get_tree().get_nodes_in_group("gun")[1]
	print("TEST holding gun: ", await grab_with_right(gun))
	await let_go()
	var target: Ben = bens[0]
	var others: Array = bens.filter(func(b): return b != target and b.height > 1.0)
	for i in 12:
		if not target.is_alive():
			break
		look_at(target.global_position + Vector3.UP * 0.7)
		await physics(3)
		await click()
		if i == 0:
			print("TEST flee after first shot: ", others.map(func(b): return Ben.Mode.keys()[b.mode]))
		await physics(10)
	print("TEST shots to kill: hits=%d hp=%d mode=%s (want 3, DEAD)" % [target.hits, target.hp, Ben.Mode.keys()[target.mode]])
	await shot("dead")
	main.hands[1].release(false)
	main.hands[1].gripping = false

	# Bat: grab it off the floor and swing it through a Ben.
	main.origin.global_position = Vector3(6, 0, 4)
	main.camera.position = Vector3(0, 1.6, 0)
	var fwd := Vector3(0, 0, -1)
	var bat: RigidBody3D = main.spawn_bat(Vector3(6, 0.05, 4) + fwd * 0.9)
	bat.rotation.y = PI / 2
	await physics(30)
	print("TEST holding bat: ", await grab_with_right(bat))
	main.hands[1].desktop_grip = 0.0
	await physics(5)
	print("TEST bat stays in hand after letting go of the click: ", main.hands[1].held == bat)
	var vic: Ben = main.spawn_ben(Vector3(6, 0.02, 4) + fwd * 1.0, 1.2)
	vic.freeze = true
	await physics(20)
	vic.freeze = false
	var swings := 0
	var hp_log := []
	while vic.is_alive() and swings < 10:
		swings += 1
		vic.global_transform = Transform3D(Basis.IDENTITY, Vector3(6, 0.02, 4) + fwd * 1.0)
		vic.linear_velocity = Vector3.ZERO
		vic.angular_velocity = Vector3.ZERO
		for i in 20:
			main.yaw = lerpf(main.yaw, -1.3, 0.3)
			main.pitch = atan2(-1.0, 1.0)   # aim at the Ben's middle
			await get_tree().physics_frame
		for i in 8:
			main.yaw += 0.35
			await get_tree().physics_frame
		await physics(20)
		hp_log.append(int(vic.hp))
	print("TEST bat: HP after each swing ", hp_log, "  dead: ", not vic.is_alive())

	var barrels: Array = get_tree().get_nodes_in_group("barrel")
	var n0: int = main.explosions
	barrels[0].on_shot(barrels[0].global_position)
	await physics(80)
	print("TEST barrel chain: %d explosions from %d barrels, %d left (want %d, 0)" % [
			main.explosions - n0, barrels.size(), get_tree().get_nodes_in_group("barrel").size(), barrels.size()])


## Level 5 played like a person: grab the vase off the pedestal and walk it
## through the shelves to the circle.
func vase_test() -> void:
	main.start_level("handle_with_care")
	await seconds(1.5)
	var c = main.challenge
	var vase: Node3D = c.vase
	print("TEST vase grabbed: ", await grab_with_right(vase), " intact=", is_instance_valid(vase))
	await physics(30)
	print("TEST vase after holding 0.5 s: intact=", is_instance_valid(vase))
	var path := [Vector3(5, 0, 3.6), Vector3(5, 0, 0.6), Vector3(-5, 0, 0.6), Vector3(-5, 0, -2.5),
			Vector3(5, 0, -2.5), Vector3(5, 0, -6.0), Vector3(0.3, 0, -6.0)]
	for wp in path:
		for i in 400:
			if not is_instance_valid(vase):
				break
			var p: Vector3 = main.player_position()
			var d: Vector3 = wp - p
			d.y = 0
			if d.length() < 0.2:
				break
			main.yaw = atan2(-d.x, -d.z)
			main.pitch = -0.5
			main._move_player(d.normalized() * minf(2.5 / 60.0, d.length()))
			await get_tree().physics_frame
		print("TEST reached %s: player at %s vase intact=%s" % [wp, main.player_position(), is_instance_valid(vase)])
		if not is_instance_valid(vase):
			break
	if is_instance_valid(vase):
		# Stop, look down at the circle, let go.
		for i in 30:
			look_at(c.zone)
			await get_tree().physics_frame
		main.hands[1].desktop_grip = 0.0
		await seconds(2.5)
		if is_instance_valid(vase):
			print("TEST vase came to rest at %s (circle at %s)" % [vase.global_position, c.zone])
	print("TEST vase level finished=%s screen=%s stars=%d time=%.1f" % [c.finished, main.ui.screen, Game.level_stars("handle_with_care"), c.elapsed])
	await shot("vase")
	# A vase that ends up lying on its side in the circle still counts.
	main.start_level("handle_with_care")
	await seconds(1.0)
	c = main.challenge
	vase = c.vase
	vase.global_transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), c.zone + Vector3(0.3, 0.15, 0))
	vase.linear_velocity = Vector3.ZERO
	vase.angular_velocity = Vector3.ZERO
	await seconds(2.0)
	print("TEST tipped vase: up.y=%.2f intact=%s finished=%s" % [vase.global_basis.y.y if is_instance_valid(vase) else -9.0, is_instance_valid(vase), c.finished])


## Bens go floppy when hit, get back up, and a grenade in a crowd gives a
## multi-KO with slow-mo. Saves screenshots along the way.
func ragdoll_test() -> void:
	main.start_sandbox("playground")
	await seconds(1.0)
	main.clear_all()
	await physics(5)
	main.origin.global_position = Vector3(0, 0, 4)
	main.camera.position = Vector3(0, 1.6, 0)
	main.yaw = 0.0
	main.pitch = -0.25
	# 1. A thrown crate knocks a Ben over: limbs come loose, then he gets up.
	var ben: Ben = main.spawn_ben(Vector3(0, 0.02, 1.0), 1.2)
	await seconds(1.0)
	var crate: RigidBody3D = main.spawn_item("Crate", Vector3(-2.0, 1.0, 1.0), true)
	crate.linear_velocity = Vector3(7.5, 1.0, 0)
	var shot_taken := false
	var max_parts := 0
	for i in 120:
		await get_tree().physics_frame
		max_parts = maxi(max_parts, get_tree().get_nodes_in_group("ragdoll_part").size())
		if not shot_taken and ben._limp and i > 30:
			shot_taken = true
			await shot("ragdoll_hit")
	print("TEST crate hit: mode=%s limp=%s limbs=%d hp=%d" % [Ben.Mode.keys()[ben.mode], ben._limp, max_parts, ben.hp])
	var got_up := false
	for i in 8:
		await seconds(1.0)
		if ben.is_standing():
			got_up = true
			break
	print("TEST got back up: %s limbs left=%d upright=%.2f" % [got_up, get_tree().get_nodes_in_group("ragdoll_part").size(), ben.global_basis.y.y])
	await shot("ragdoll_upright")

	# 2. Grab a floppy Ben by the arm and drag him.
	main.clear_all()
	await physics(5)
	ben = main.spawn_ben(Vector3(0, 0.02, 2.4), 1.2)
	ben.rotation.y = PI / 2
	await seconds(0.5)
	ben.knock()
	await physics(60)
	var arm: Node3D = null
	for p in get_tree().get_nodes_in_group("ragdoll_part"):
		if p.part_name == "arm_r" and p.ben == ben:
			arm = p
	var aim: Node3D = arm.get_child(0)   # the arm's collision capsule
	for i in 20:
		look_at(aim.global_position)
		await get_tree().physics_frame
	main.hands[1].desktop_grip = 1.0
	await physics(8)
	print("TEST grab an arm: ", main.hands[1].held == arm, " ben held=", ben._is_held())
	var start := ben.global_position
	for i in 60:
		main.yaw -= 0.02
		await get_tree().physics_frame
	print("TEST dragged ben by the arm %.1f m" % start.distance_to(ben.global_position))
	await let_go()
	await physics(20)
	main.origin.global_position = Vector3(0, 0, 5.5)
	look_at(ben.global_position)
	await physics(2)
	await shot("ragdoll_drag")

	# 3. Grenade in a crowd: multi-KO, slow-mo, popups.
	main.clear_all()
	await physics(5)
	var crowd := []
	for k in 4:
		var b: Ben = main.spawn_ben(Vector3(-0.9 + k * 0.6, 0.02, 0.0), 1.2)
		b.stay_put = true
		b.hp = 40
		crowd.append(b)
	await seconds(0.8)
	main.origin.global_position = Vector3(0, 0, 6)
	look_at(Vector3(0, 0.5, 0))
	main.explode(Vector3(0, 0.3, 0.3), 0.55)
	await physics(12)
	print("TEST grenade crowd: KO=%d slow_scale=%.2f time_scale=%.2f" % [crowd.filter(func(b): return not b.is_alive()).size(),
			main.juice.slow_scale, Engine.time_scale])
	await physics(10)
	await shot("multi_ko")
	await seconds(2.5)
	print("TEST after slow-mo: time_scale=%.2f" % Engine.time_scale)
	await shot("ko_pile")


## Walks the player to p on the yard, following the ground like real play.
func walk_to(p: Vector3, speed := 4.0) -> void:
	for i in 900:
		var d: Vector3 = p - main.player_position()
		d.y = 0
		if d.length() < 0.2:
			break
		main.yaw = atan2(-d.x, -d.z)
		main._move_player(d.normalized() * minf(speed / 60.0, d.length()))
		main._follow_ground(1.0 / 60.0)
		await get_tree().physics_frame


## The Yard: everything spawns, the player can climb ramps and fall off
## edges, and the pool floats things.
func yard_test() -> void:
	main.start_sandbox("yard")
	await seconds(2.0)
	main.pitch = -0.15
	print("TEST yard: bens=%d toys=%d" % [get_tree().get_nodes_in_group("npc").size(), main.toys.get_child_count()])
	await shot("yard_spawn")
	# Up the launch tower ramp.
	await walk_to(Vector3(22, 0, 4))
	await walk_to(Vector3(22, 0, -18.5))
	print("TEST tower top: player y=%.2f (want ~8)" % main.player_position().y)
	look_at(Vector3(0, 0, 5))
	main.pitch = -0.35
	await physics(5)
	await shot("yard_tower")
	# Step off the side and fall.
	await walk_to(Vector3(26.5, 0, -19))
	for i in 120:
		main._follow_ground(1.0 / 60.0)
		await get_tree().physics_frame
	print("TEST after walking off: player y=%.2f (want 0)" % main.player_position().y)
	# Up the ramp onto the workshop roof.
	await walk_to(Vector3(-1, 0, -11))
	await walk_to(Vector3(-17, 0, -11))
	await walk_to(Vector3(-22, 0, -14))
	print("TEST workshop roof: player y=%.2f (want ~4)" % main.player_position().y)
	look_at(Vector3(0, 0, 0))
	main.pitch = -0.3
	await physics(5)
	await shot("yard_roof")
	# Drop a crate in the pool: it should float.
	var crate: Node3D = main.spawn_item("Crate", Vector3(-20, 3.0, 16))
	await seconds(4.0)
	print("TEST pool crate y=%.2f (floats if between 0.3 and 1.2)" % crate.global_position.y)
	# Look at the halfpipe and pool from the pad.
	main.origin.global_position = Vector3(0, 0, 12)
	main.camera.position = Vector3(0, 1.6, 0)
	look_at(Vector3(-20, 0, 16))
	main.pitch = -0.2
	await physics(5)
	await shot("yard_pool")
	look_at(Vector3(22, 0, 16))
	main.pitch = -0.2
	await physics(5)
	await shot("yard_halfpipe")


# ---------------------------------------------------------------- VR

var _trackers := {}


## Fake headset and controllers, fed into the same trackers OpenXR would use.
func _vr_pose(which: StringName, pose: StringName, t: Transform3D) -> void:
	if not _trackers.has(which):
		var tr = XRServer.get_tracker(which)
		if tr == null:
			tr = XRPositionalTracker.new() if which == &"head" else XRControllerTracker.new()
			tr.type = XRServer.TRACKER_HEAD if which == &"head" else XRServer.TRACKER_CONTROLLER
			tr.name = which
			if which != &"head":
				tr.hand = XRPositionalTracker.TRACKER_HAND_LEFT if which == &"left_hand" else XRPositionalTracker.TRACKER_HAND_RIGHT
			XRServer.add_tracker(tr)
		_trackers[which] = tr
	_trackers[which].set_pose(pose, t, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## Head pose in play-space coordinates.
func vr_head(pos: Vector3, yaw := 0.0, pitch := 0.0) -> void:
	_vr_pose(&"head", &"default", Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), pos))


## Put a hand at a world position, pointing at a world target.
func vr_hand(left: bool, pos: Vector3, target: Vector3) -> void:
	var w := Transform3D(Basis.looking_at(target - pos), pos)
	var l: Transform3D = main.origin.global_transform.affine_inverse() * w
	var which := &"left_hand" if left else &"right_hand"
	# Real controllers: the handle tilts back about 50 degrees from the aim ray.
	_vr_pose(which, &"grip", l * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(50)), Vector3.ZERO))
	_vr_pose(which, &"aim", l)


func vr_input(left: bool, input: StringName, v) -> void:
	_trackers[&"left_hand" if left else &"right_hand"].set_input(input, v)


func vr_press(left: bool, input: StringName) -> void:
	vr_input(left, input, true)
	await frames(4)
	vr_input(left, input, false)
	await frames(4)


## Point the right hand at a menu button by its text and pull the trigger.
func vr_click(text: String) -> bool:
	await frames(4)
	for c in main.ui._all_controls(main.ui._panel):
		if c is Button and c.text == text and c.is_visible_in_tree():
			var p: Vector2 = c.get_global_rect().get_center() / Vector2(VRUI.SCREEN)
			var at: Vector3 = main.vr_ui.panel.global_transform * Vector3((p.x - 0.5) * VRUI.PANEL.x, (0.5 - p.y) * VRUI.PANEL.y, 0)
			vr_hand(false, main.camera.global_position + main.camera.global_basis * Vector3(0.2, -0.35, -0.3), at)
			await frames(3)
			vr_input(false, &"trigger", 1.0)
			await frames(3)
			vr_input(false, &"trigger", 0.0)
			await frames(6)
			return true
	print("TEST FAIL no button ", text)
	return false


func check(what: String, ok: bool) -> void:
	print("TEST %s %s" % ["ok  " if ok else "FAIL", what])


## Frames are only drawn for screenshots, to keep the run short. That needs
## --fixed-fps 60, and would have to go if the game gets GPU particles.
func vr_shot(tag: String) -> void:
	RenderingServer.render_loop_enabled = true
	await frames(5)
	await shot(tag)
	RenderingServer.render_loop_enabled = false


func vr_test() -> void:
	RenderingServer.render_loop_enabled = false
	# Standing off-centre in the real room and turned around, on purpose.
	vr_head(Vector3(0.7, 1.65, -0.4), 2.0)
	vr_hand(true, Vector3(-0.2, 1.2, 0), Vector3(-0.2, 1.2, -5))
	vr_hand(false, Vector3(0.2, 1.2, 0), Vector3(0.2, 1.2, -5))
	main.go_title("title")
	await frames(10)
	var cam: Camera3D = main.camera
	check("start point: head over spawn", Vector2(cam.global_position.x, cam.global_position.z - 0.35).length() < 0.02)
	check("start point: facing the map", (-cam.global_basis.z).dot(Vector3.FORWARD) > 0.99)
	await vr_shot("vr_title")
	vr_hand(true, cam.global_position + Vector3(-0.15, -0.12, -0.4), cam.global_position + Vector3(-0.15, -0.12, -5))
	vr_hand(false, cam.global_position + Vector3(0.15, -0.12, -0.4), cam.global_position + Vector3(0.15, -0.12, -5))
	await vr_shot("vr_hands")
	for left in [true, false]:
		vr_input(left, &"grip", 1.0)
	await frames(30)
	await vr_shot("vr_fists")
	for left in [true, false]:
		vr_input(left, &"grip", 0.0)
	await vr_click("Controls")
	check("controls screen", main.ui.screen == "controls")
	await vr_shot("vr_controls")
	await vr_click("Back")
	await vr_click("Settings")
	check("settings screen", main.ui.screen == "settings")
	await vr_click("Playing seated (makes you taller)")
	check("seated mode raises the head", absf(cam.global_position.y - 2.1) < 0.02)
	await vr_shot("vr_settings")
	await vr_click("Playing seated (makes you taller)")
	check("seated mode off again", absf(cam.global_position.y - 1.65) < 0.02)
	await vr_click("Back")
	await vr_click("Play")
	await vr_shot("vr_levels")
	await vr_click("1. First Steps")
	await seconds(0.8)
	check("level started", main.mode == "level" and main.challenge.id == "tutorial" and not main.ui.is_open())
	await vr_shot("vr_level")

	# Play the tutorial: pull the block over, throw it, then shoot the Ben.
	var tut = main.challenge
	var hp := Vector3(0.2, 1.3, 0.1)
	for i in 10:
		vr_hand(false, hp, tut.block.global_position)
		await physics(1)
	check("far marker shows", main.hands[1]._marker.visible)
	vr_input(false, &"grip", 1.0)
	await physics(40)
	check("pulled the block into the hand", main.hands[1].held == tut.block
			and tut.block.global_position.distance_to(main.hands[1].grab_point.global_position) < 0.15)
	await vr_shot("vr_held")
	for i in 12:
		vr_hand(false, hp + Vector3(0, 0, -0.05 * i), hp + Vector3(0, 0, -9))
		await physics(1)
	vr_input(false, &"grip", 0.0)
	await physics(20)
	check("threw the block", tut.step == 2)
	for i in 10:
		vr_hand(false, hp, tut.gun.global_position)
		await physics(1)
	vr_input(false, &"grip", 1.0)
	await physics(50)
	check("holding the gun", main.hands[1].held == tut.gun and tut.step == 3)
	# Steady it with the other hand: that must not take or knock the gun.
	vr_hand(true, hp + Vector3(-0.05, -0.02, 0), tut.ben.global_position)
	vr_input(true, &"grip", 1.0)
	await physics(20)
	check("two-handed hold keeps the gun", main.hands[1].held == tut.gun and main.hands[0].held == null)
	vr_input(true, &"grip", 0.0)
	vr_hand(true, Vector3(-0.2, 1.3, 0), Vector3(-0.2, 1.3, -5))
	# Drop it, then pick it up with the trigger only: it stays and still shoots.
	vr_input(false, &"grip", 0.0)
	await physics(40)
	check("letting go of the grip drops the gun", main.hands[1].held == null)
	for i in 10:
		vr_hand(false, hp, tut.gun.global_position)
		await physics(1)
	vr_input(false, &"trigger", 1.0)
	await physics(50)
	vr_input(false, &"trigger", 0.0)
	await physics(20)
	check("trigger pick-up stays in the hand", main.hands[1].held == tut.gun)
	# Aim just past his side: the aim help should still hit.
	var no_help: Array[RID] = [tut.gun.get_rid()]
	var off := 0.0
	while off < 1.0:
		off += 0.03
		vr_hand(false, hp, tut.ben.global_position + Vector3(off, 0.6, 0))
		await physics(3)
		var g: Transform3D = main.hands[1].gun_transform()
		if main._shot_ray(g * Vector3(0, 0.055, -0.21), -g.basis.z, no_help).collider != tut.ben:
			break
	check("near miss (%.2f m off centre) hits" % off, main.aim_shot(tut.gun, main.hands[1]).collider == tut.ben)
	vr_hand(false, hp, tut.ben.global_position + Vector3(1.5, 0.6, 0))
	await physics(5)
	check("wide miss misses", main.aim_shot(tut.gun, main.hands[1]).collider != tut.ben)
	vr_hand(false, hp + Vector3(-0.1, 0.12, -0.35), tut.ben.global_position + Vector3(0, 0.6, 0))
	vr_hand(true, Vector3(-0.25, 1.42, -0.25), Vector3(-0.25, 1.42, -5))
	await physics(10)
	await vr_shot("vr_gun")
	for i in 40:
		if not is_instance_valid(tut) or not tut.ben.is_alive():
			break
		# The barrel sits a little above the hand.
		vr_hand(false, hp, tut.ben.global_position + Vector3(0, 0.55, 0))
		vr_input(false, &"trigger", 1.0)
		await physics(8)
		if i == 0:
			await vr_shot("vr_shoot")
		vr_input(false, &"trigger", 0.0)
		await physics(8)
	await seconds(2.2)
	check("won the tutorial with stars", main.ui.screen == "results" and Game.level_stars("tutorial") == 3)
	vr_input(false, &"grip", 0.0)
	await vr_shot("vr_results")
	await vr_click("Level select")
	check("level 2 unlocked", Levels.is_open("rooftop_rumble") and main.ui.screen == "levels")
	await vr_click("4. Locked")
	check("locked level stays shut", main.mode == "title")
	await vr_click("Back")

	# Batting cage hands you a bat, and the menu click must not drop it.
	main.start_level("batting_cage")
	await seconds(0.5)
	check("bat in hand", main.hands[1].held != null and main.hands[1].held.is_in_group("bat"))
	vr_input(false, &"grip", 1.0)
	await physics(10)
	check("still holding the bat after gripping", main.hands[1].held != null)
	await vr_shot("vr_bat")
	await vr_press(true, &"menu_button")
	check("menu button pauses", get_tree().paused and main.ui.screen == "pause")
	await vr_shot("vr_pause")
	await vr_click("Resume")
	check("resumed", not get_tree().paused and main.hands[1].held != null)
	vr_input(false, &"grip", 0.0)
	await physics(10)
	check("bat dropped", main.hands[1].held == null)

	# Sandbox: walking, walls, turning, falling, the spawn buttons.
	main.start_sandbox("yard")
	await seconds(0.5)
	var from: Vector3 = main.player_position()
	vr_input(true, &"primary", Vector2(0, 1))
	await seconds(1.0)
	vr_input(true, &"primary", Vector2.ZERO)
	check("walked forward %.1f m" % from.distance_to(main.player_position()), main.player_position().z < from.z - 1.0)
	await vr_shot("vr_yard")
	var at: Vector3 = main.player_position()
	var yaw0: float = cam.global_basis.get_euler().y
	vr_input(false, &"primary", Vector2(1, 0))
	await frames(5)
	vr_input(false, &"primary", Vector2.ZERO)
	await frames(5)
	check("snap turn 30 degrees on the spot", absf(angle_difference(yaw0, cam.global_basis.get_euler().y) + VRHand.SNAP_ANGLE) < 0.01
			and at.distance_to(main.player_position()) < 0.05)
	var n: int = main.toys.get_child_count()
	await vr_press(false, &"ax_button")
	check("A spawns the wrist item", main.toys.get_child_count() == n + 1)
	await vr_press(false, &"by_button")
	check("B opens the spawn menu", main.ui.screen == "spawn")
	await vr_shot("vr_spawn")
	n = main.toys.get_child_count()
	await vr_click("Crate")
	check("spawned a crate from the menu", main.toys.get_child_count() == n + 1 and not main.ui.is_open())
	main.start_sandbox("rooftop")
	await seconds(0.3)
	main._shift_player(Vector3(60, 0, 0))
	await seconds(0.5)
	check("falls off the edge", main.player_position().y < Maps.ROOF_Y - 0.5)
	await seconds(4.0)
	check("comes back after falling", main.player_position().distance_to(main.map_info.spawn) < 0.1)
	main.vr_ui.on_focus_lost()
	check("headset menu pauses", get_tree().paused)
	await vr_click("Quit to title")
	check("back at the title", main.mode == "title" and not get_tree().paused)

	# Every level loads, runs and finishes in VR.
	Game.unlock_everything = true
	for info in Levels.LIST:
		main.start_level(info.id)
		await seconds(0.8)
		var c: Challenge = main.challenge
		await vr_shot("vr_level_" + info.id)
		check("%s runs: %s" % [info.id, c.status()], not c.finished)
		c.win(1)
		await seconds(1.6)
		check("%s results" % info.id, main.ui.screen == "results")
