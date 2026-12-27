class_name VRUI
extends Node3D
## Shows the game's 2D screens (ui.gd) inside VR: the menus on a panel in
## front of you that you point at with either hand, and the level goal and
## messages on a see-through panel that follows your head. Also handles the
## menu buttons, the comfort vignette and pausing when the headset menu opens.

const SCREEN := Vector2i(1280, 960)
const PANEL := Vector2(1.6, 1.2)
const MENU_DISTANCE := 1.7
const MENU_SCALE := 1.3
const HUD_DISTANCE := 2.2

var main: Node
var ui: GameUI
var viewport: SubViewport
var panel: MeshInstance3D
var beam: MeshInstance3D
var cursor: MeshInstance3D
## 1 while the sticks move or turn the player; fades the vignette in.
var motion := 0.0

var _mat: StandardMaterial3D
var _vignette: MeshInstance3D
var _vignette_mat: ShaderMaterial
var _vignette_amount := 0.0
var _hand := 1                # which hand points (the last one to pull its trigger)
var _pressed := false
var _was_open := false
var _head_seen := false
var _last_pos := Vector2(-10, -10)
var _prev := {}


func setup(m: Node) -> void:
	main = m
	name = "VRUI"
	process_mode = Node.PROCESS_MODE_ALWAYS
	viewport = SubViewport.new()
	viewport.size = SCREEN
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.process_mode = Node.PROCESS_MODE_ALWAYS
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	ui = GameUI.new()
	viewport.add_child(ui)

	panel = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = PANEL
	panel.mesh = quad
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.disable_fog = true
	_mat.albedo_texture = viewport.get_texture()
	_mat.render_priority = 20
	panel.material_override = _mat
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(panel)

	var bm := BoxMesh.new()
	bm.size = Vector3(0.004, 0.004, 1.0)
	beam = _solid(bm, Color(1, 0.85, 0.3))
	var sm := SphereMesh.new()
	sm.radius = 0.011
	sm.height = 0.022
	sm.radial_segments = 12
	sm.rings = 6
	cursor = _solid(sm, Color.WHITE)
	_build_vignette()


func _solid(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_fog = true
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _build_vignette() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
uniform float amount = 0.0;
void fragment() {
	float r = length(UV - vec2(0.5)) * 8.0;
	ALBEDO = vec3(0.0);
	ALPHA = smoothstep(0.5, 1.0, r) * amount;
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = shader
	_vignette_mat.render_priority = 100
	_vignette = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4, 4)
	_vignette.mesh = q
	_vignette.material_override = _vignette_mat
	_vignette.position.z = -0.5
	_vignette.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vignette.visible = false
	main.camera.add_child(_vignette)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	delta = minf(delta / maxf(Engine.time_scale, 0.01), 0.1)
	if not _head_seen and _head_tracked():
		# The headset only knows where you are once tracking starts.
		_head_seen = true
		main.place_player()
		place_menu()
	_buttons()

	var open := ui.is_open()
	if open and (not _was_open or _menu_lost()):
		place_menu()
	elif not open:
		_follow_head(delta, _was_open)
	_was_open = open
	_mat.no_depth_test = not open   # the goal text shows through walls, menus don't
	ui.hud.visible = not open
	panel.visible = open or ui.hud_has_content()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if panel.visible else SubViewport.UPDATE_DISABLED
	if open:
		_point()
	else:
		beam.visible = false
		cursor.visible = false
		_pressed = false

	var target := 1.0 if motion > 0.0 and Game.settings.vr_vignette else 0.0
	motion = 0.0
	_vignette_amount = move_toward(_vignette_amount, target, delta * 5.0)
	_vignette.visible = _vignette_amount > 0.01
	_vignette_mat.set_shader_parameter("amount", _vignette_amount)


func _head_tracked() -> bool:
	var tr := XRServer.get_tracker(&"head") as XRPositionalTracker
	var p := tr.get_pose(&"default") if tr else null
	return p != null and p.has_tracking_data


## Menu / Y: pause menu, or back. B: spawn menu in the sandbox, or back.
func _buttons() -> void:
	for h in main.hands:
		var menu: bool = h.is_button_pressed("menu_button") or (h.is_left and h.is_button_pressed("by_button"))
		var spawn: bool = not h.is_left and h.is_button_pressed("by_button")
		if _edge(h, "menu", menu):
			ui._on_back()
		if _edge(h, "spawn", spawn):
			if main.mode == "sandbox" and not ui.is_open():
				ui.show_spawn()
			else:
				ui._on_back()


func _edge(h: Node, key: String, down: bool) -> bool:
	var k := "%s_%s" % [h.name, key]
	var was: bool = _prev.get(k, false)
	_prev[k] = down
	return down and not was


# ---------------------------------------------------------------- panel

func _flat_forward() -> Vector3:
	var b: Basis = main.camera.global_basis
	var f := -b.z
	if absf(f.y) > 0.9:
		f = b.y * signf(-f.y)   # looking straight up or down: use the top of the head
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


## Put the menu in front of the player, closer (and smaller) if a wall is in the way.
func place_menu() -> void:
	var cam: Vector3 = main.camera.global_position
	var fwd := _flat_forward()
	var dist := MENU_DISTANCE
	var q := PhysicsRayQueryParameters3D.create(cam, cam + fwd * (dist + 0.15), Maps.PLAYER_LAYER)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		dist = clampf(cam.distance_to(r.position) - 0.15, 0.6, MENU_DISTANCE)
	_set_panel(cam + fwd * dist + Vector3.DOWN * 0.08 * dist, fwd, dist / MENU_DISTANCE * MENU_SCALE)


func _set_panel(pos: Vector3, fwd: Vector3, s: float) -> void:
	panel.global_transform = Transform3D(Basis.looking_at(fwd).scaled(Vector3.ONE * s), pos)


## The player turned around or walked away from the open menu.
func _menu_lost() -> bool:
	var to: Vector3 = panel.global_position - main.camera.global_position
	if to.length() > MENU_DISTANCE * 1.7:
		return true
	to.y = 0.0
	return to.normalized().dot(_flat_forward()) < 0.3


func _follow_head(delta: float, snap: bool) -> void:
	var fwd := _flat_forward()
	var cur := -panel.global_basis.z.normalized()
	if not snap and cur.dot(fwd) > -0.9:
		fwd = cur.slerp(fwd, minf(delta * 4.0, 1.0)).normalized()
	_set_panel(main.camera.global_position + fwd * HUD_DISTANCE, fwd, HUD_DISTANCE / MENU_DISTANCE)


# ---------------------------------------------------------------- pointing

func _point() -> void:
	for i in 2:
		if i != _hand and main.hands[i].get_float("trigger") > 0.6 and not _pressed:
			_hand = i
	var h: VRHand = main.hands[_hand]
	var ray := h.aim_transform()
	var dir := -ray.basis.z.normalized()
	var inv := panel.global_transform.affine_inverse()
	var a := inv * ray.origin
	var d := inv.basis * dir
	var on := false
	var length := 1.0
	if a.z > 0.0 and d.z < -0.0001:
		var t := -a.z / d.z
		var hit := a + d * t
		if absf(hit.x) < PANEL.x * 0.5 and absf(hit.y) < PANEL.y * 0.5:
			on = true
			length = t
			_move_mouse(Vector2(hit.x / PANEL.x + 0.5, 0.5 - hit.y / PANEL.y) * Vector2(SCREEN))
	if not on and not _pressed:
		_move_mouse(Vector2(-10, -10))
	beam.visible = h.get_is_active()
	cursor.visible = on
	var end := ray.origin + dir * length
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	beam.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis.from_scale(Vector3(1, 1, length)), (ray.origin + end) * 0.5)
	cursor.global_position = end

	var trig := h.get_float("trigger")
	if not _pressed and trig > 0.6:
		if not h.trigger_held:
			_pressed = true
			h.trigger_held = true
			if on:
				h.pulse(0.4, 0.03)
				_click(true)
	elif trig < 0.35:
		if _pressed:
			_pressed = false
			_click(false)
	for i in 2:
		if main.hands[i].get_float("trigger") < 0.35:
			main.hands[i].trigger_held = false


func _move_mouse(p: Vector2) -> void:
	if p == _last_pos:
		return
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = p - _last_pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if _pressed else 0
	_last_pos = p
	viewport.push_input(e)


func _click(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = _last_pos
	e.global_position = _last_pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	viewport.push_input(e)


# ---------------------------------------------------------------- headset

## The headset's own menu opened or it was taken off: pause.
func on_focus_lost() -> void:
	if main.is_gameplay() and not ui.is_open():
		ui.show_pause()
