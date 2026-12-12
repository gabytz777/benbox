class_name TouchUI
extends CanvasLayer
## On-screen controls for phones: drag on the left half to walk (floating
## joystick), drag anywhere else to look, and buttons for the hands.

var main: Node
var stick := Vector2.ZERO
var grip_r := false
var grip_l := false

var _touches := {}   # touch index -> {"role": String, "origin": Vector2}
var _buttons := {}   # name -> Panel
var _stick_base: Panel
var _stick_knob: Panel

const BUTTONS := [
	["grip_r", "GRAB\nRIGHT", Color(0.95, 0.32, 0.36)],
	["grip_l", "GRAB\nLEFT", Color(0.25, 0.5, 0.95)],
	["throw", "THROW", Color(1.0, 0.6, 0.2)],
	["reach", "REACH", Color(0.6, 0.6, 0.65)],
	["spawn", "SPAWN", Color(0.3, 0.8, 0.5)],
	["slow", "SLOW", Color(0.45, 0.55, 0.95)],
	["clear", "CLEAR", Color(0.8, 0.6, 0.35)],
	["reset", "RESET", Color(0.5, 0.5, 0.55)],
	["menu", "MENU", Color(0.35, 0.35, 0.4)],
]


## Shown only while playing (not on the title screen).
func set_active(on: bool) -> void:
	visible = on
	set_process_input(on)
	clear_touches()


func setup(m: Node) -> void:
	main = m
	layer = 10
	for spec in BUTTONS:
		_buttons[spec[0]] = _make_panel(spec[1], spec[2], 18)
	_stick_base = _make_panel("", Color(1, 1, 1), 999)
	_stick_knob = _make_panel("", Color(1, 1, 1), 999)


func _make_panel(text: String, color: Color, radius: int) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color, 0.3)
	sb.border_color = Color(1, 1, 1, 0.55)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", sb)
	p.set_meta("style", sb)
	p.set_meta("color", color)
	if text != "":
		var l := Label.new()
		l.text = text
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		p.add_child(l)
		p.set_meta("label", l)
	add_child(p)
	return p


func _lit(name: String, on: bool) -> void:
	if not _buttons.has(name):
		return
	var p: Panel = _buttons[name]
	var sb: StyleBoxFlat = p.get_meta("style")
	sb.bg_color = Color(p.get_meta("color"), 0.75 if on else 0.3)


func _process(_delta: float) -> void:
	var s := get_viewport().get_visible_rect().size
	var u := s.y / 100.0
	_place("grip_r", Rect2(s.x - 31 * u, s.y - 33 * u, 28 * u, 29 * u), u)
	_place("throw", Rect2(s.x - 31 * u, s.y - 52 * u, 28 * u, 16 * u), u)
	_place("reach", Rect2(s.x - 52 * u, s.y - 20 * u, 18 * u, 16 * u), u)
	_place("grip_l", Rect2(3 * u, 24 * u, 25 * u, 24 * u), u)
	_lit("slow", main.slowmo)
	# Sandbox-only buttons hide in levels, and locked tools stay hidden.
	var top := ["menu", "reset"]
	if main.mode == "sandbox":
		top.append("clear")
		if Game.is_unlocked("slowmo"):
			top.append("slow")
		top.append("spawn")
	for name in ["clear", "slow", "spawn"]:
		_buttons[name].visible = top.has(name)
	for i in top.size():
		_place(top[i], Rect2(s.x - (i + 1) * 20 * u, 3 * u, 18 * u, 11 * u), u)

	# Joystick: drawn where the thumb went down, or faintly at its home spot.
	var r := 14.0 * u
	var origin := Vector2(18 * u, s.y - 22 * u)
	var active := false
	for t in _touches.values():
		if t.role == "stick":
			origin = t.origin
			active = true
	_stick_base.position = origin - Vector2(r, r)
	_stick_base.size = Vector2(r, r) * 2.0
	_stick_base.modulate.a = 1.0 if active else 0.45
	var k := r * 0.45
	_stick_knob.position = origin + stick * r - Vector2(k, k)
	_stick_knob.size = Vector2(k, k) * 2.0
	_stick_knob.modulate.a = 1.0 if active else 0.45


func _place(name: String, rect: Rect2, u: float) -> void:
	var p: Panel = _buttons[name]
	p.position = rect.position
	p.size = rect.size
	var l: Label = p.get_meta("label")
	l.add_theme_font_size_override("font_size", int(3.6 * u))


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position, event.relative)


func _down(i: int, pos: Vector2) -> void:
	var s := get_viewport().get_visible_rect().size
	for name in _buttons:
		if (_buttons[name] as Panel).visible and (_buttons[name] as Panel).get_rect().has_point(pos):
			_touches[i] = {"role": name}
			_lit(name, true)
			match name:
				"grip_r": grip_r = true
				"grip_l": grip_l = true
				"throw": main.touch_throw()
				"reach": main.touch_reach()
				"reset": main.reset_scene()
				"clear": main.clear_all()
				"slow": main.toggle_slowmo()
				"spawn": main.ui.show_spawn()
				"menu": main.ui.show_pause()
			return
	if pos.x < s.x * 0.45 and pos.y > s.y * 0.45:
		_touches[i] = {"role": "stick", "origin": pos}
		stick = Vector2.ZERO
	else:
		_touches[i] = {"role": "look"}


## A menu opened: forget fingers that are down (their release goes to the menu).
func clear_touches() -> void:
	for t in _touches.values():
		_lit(t.role, false)
	_touches.clear()
	stick = Vector2.ZERO
	grip_r = false
	grip_l = false


func _drag(i: int, pos: Vector2, rel: Vector2) -> void:
	if not _touches.has(i):
		return
	var t: Dictionary = _touches[i]
	var s := get_viewport().get_visible_rect().size
	if t.role == "stick":
		stick = ((pos - t.origin) / (14.0 * s.y / 100.0)).limit_length(1.0)
	elif t.role == "look":
		main.yaw -= rel.x / s.y * 2.6
		main.pitch = clampf(main.pitch - rel.y / s.y * 2.6, -1.45, 1.45)


func _up(i: int) -> void:
	if not _touches.has(i):
		return
	var role: String = _touches[i].role
	_touches.erase(i)
	if role != "slow":
		_lit(role, false)
	match role:
		"grip_r": grip_r = false
		"grip_l": grip_l = false
		"stick": stick = Vector2.ZERO
