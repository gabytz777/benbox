class_name Juice
extends Node
## Hit feedback: a short freeze on big hits, camera kick, sparks, floating
## damage numbers, "KO!" popups, KO combos and a slow-mo moment when one blast
## takes out several Bens at once.

const COMBO_WINDOW_MS := 2500
const MULTI_KO_WINDOW_MS := 450
const HEAVY_KINDS := ["bat", "punch", "impact", "fall"]

var main: Node
## Multiplies Engine.time_scale (main.apply_time_scale combines it with slow-mo).
var stop_scale := 1.0
var slow_scale := 1.0
var _stop_until := 0
var _slow_until := 0
var _kos: Array[int] = []


func setup(m: Node) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS


func reset() -> void:
	_stop_until = 0
	_slow_until = 0
	_kos.clear()
	stop_scale = 1.0
	slow_scale = 1.0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var stop := 0.05 if now < _stop_until else 1.0
	var slow := 0.3 if now < _slow_until else 1.0
	if stop != stop_scale or slow != slow_scale:
		stop_scale = stop
		slow_scale = slow
		main.apply_time_scale()


## Freeze the action for a moment (real seconds). Not in VR: it's unsettling there.
func hitstop(seconds: float) -> void:
	if main.vr_active:
		return
	_stop_until = maxi(_stop_until, Time.get_ticks_msec() + int(seconds * 1000.0))


## Slow everything down for a moment (real seconds).
func slow_moment(seconds: float) -> void:
	_slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(seconds * 1000.0))


# ---------------------------------------------------------------- events

## A Ben got hurt.
func on_hit(pos: Vector3, amount: float, kind: String) -> void:
	if amount < 3.0:
		return
	var col := Color(1, 1, 1)
	if amount >= 50.0:
		col = Color(1, 0.45, 0.15)
	elif amount >= 20.0:
		col = Color(1, 0.85, 0.2)
	popup(pos + Vector3.UP * 0.15, "-%d" % roundi(amount), col, clampf(0.8 + amount / 80.0, 0.8, 1.8))
	if kind in HEAVY_KINDS:
		sparks(pos, Color(1, 0.9, 0.55), clampi(int(amount / 3.0), 6, 30))
		if amount >= 20.0:
			main.play_sfx("thud", pos, clampf(-8.0 + amount / 10.0, -8.0, 2.0))
		if amount >= 25.0:
			hitstop(0.05 + minf(amount, 100.0) / 100.0 * 0.07)
	if amount >= 20.0 and pos.distance_to(main.player_position()) < 8.0:
		main.shake(clampf(amount / 150.0, 0.06, 0.35))


## A Ben was knocked out.
func on_ko(ben: Node3D, kind: String) -> void:
	var head: Vector3 = ben.global_position + Vector3.UP * ben.height
	popup(head + Vector3.UP * 0.2, "KO!", Color(1, 0.25, 0.2), 2.4)
	sparks(head, Color(1, 0.85, 0.3), 24)
	main.play_sfx("pop", head, 0.0)
	if kind != "blast":
		hitstop(0.12)
	var now := Time.get_ticks_msec()
	_kos.append(now)
	while not _kos.is_empty() and now - _kos[0] > COMBO_WINDOW_MS:
		_kos.pop_front()
	var n := _kos.size()
	var together := 0
	for t in _kos:
		if now - t <= MULTI_KO_WINDOW_MS:
			together += 1
	if together >= 3:
		slow_moment(1.6)
		main.toast("MEGA KO x%d!" % together)
		main.play_ui("win", -6.0)
	elif n >= 2:
		main.toast({2: "DOUBLE KO!", 3: "TRIPLE KO!"}.get(n, "MULTI KO x%d!" % n))
		main.play_ui("star", -6.0)


## A Ben got bonked dizzy.
func on_bonk(ben: Node3D) -> void:
	popup(ben.global_position + Vector3.UP * (ben.height + 0.1), "BONK!", Color(0.55, 0.85, 1), 1.3)


# ---------------------------------------------------------------- effects

## Floating text that pops up, rises and fades.
func popup(pos: Vector3, text: String, color: Color, size := 1.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.font_size = 72
	l.outline_size = 18
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.modulate = color
	l.pixel_size = 0.0022 * size
	l.render_priority = 10
	l.outline_render_priority = 9
	main.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15))
	l.scale = Vector3.ONE * 1.6
	var tw := l.create_tween().set_ignore_time_scale(true)
	tw.set_parallel()
	tw.tween_property(l, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position", l.global_position + Vector3.UP * 0.7, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)


## A burst of bright sparks.
func sparks(pos: Vector3, color: Color, amount := 14) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(amount, 2)
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5
	p.damping_min = 1.0
	p.damping_max = 2.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var m := BoxMesh.new()
	m.size = Vector3(0.03, 0.03, 0.03)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	m.material = mat
	p.mesh = m
	main.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2, true, false, true).timeout.connect(p.queue_free)
