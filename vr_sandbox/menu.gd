class_name GameMenu
extends CanvasLayer
## PC and phone menus: Esc (or MENU / Android back) opens the pause menu,
## Tab (or SPAWN) opens a grid of items to spawn. The game is paused while
## either is open. Touch is hit-tested by hand because touch does not
## emulate the mouse in this project.

var main: Node
var root: Control
var pause_panel: Control
var spawn_panel: Control
var _buttons: Array[Button] = []
var _slow_btn: Button
var _night_btn: Button
var _touch_down := {}   # touch index -> Button under the finger when it went down


func setup(m: Node) -> void:
	main = m
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	m.get_tree().quit_on_go_back = false

	var vh: float = m.get_viewport().get_visible_rect().size.y
	var theme := Theme.new()
	theme.default_font_size = clampi(int(vh * (0.04 if m.touch_mode else 0.026)), 16, 64)

	root = Control.new()
	root.theme = theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var btn_w: float = theme.default_font_size * 11.0
	var btn_h: float = theme.default_font_size * 2.2

	# Pause menu.
	var pv := _panel(center, "PAUSED")
	pause_panel = pv.get_parent()
	_button(pv, "Resume", close, btn_w, btn_h)
	_button(pv, "Spawn item...", open_spawn, btn_w, btn_h)
	_slow_btn = _button(pv, "", _on_slow, btn_w, btn_h)
	_night_btn = _button(pv, "", _on_night, btn_w, btn_h)
	_button(pv, "Clear all", _on_clear, btn_w, btn_h)
	_button(pv, "Reset scene", _on_reset, btn_w, btn_h)
	_button(pv, "Quit game", _on_quit, btn_w, btn_h)

	# Spawn grid.
	var sv := _panel(center, "SPAWN")
	spawn_panel = sv.get_parent()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", int(btn_h * 0.2))
	grid.add_theme_constant_override("v_separation", int(btn_h * 0.2))
	sv.add_child(grid)
	for item in main.ITEMS:
		_button(grid, item, _spawn.bind(item), btn_w * 0.62, btn_h * 1.3)
	_button(sv, "Close", close, btn_w, btn_h)


func _panel(parent: Control, title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.14, 0.94)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(24)
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	vb.add_child(l)
	return vb


func _button(parent: Control, text: String, action: Callable, w: float, h: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.pressed.connect(action)
	parent.add_child(b)
	_buttons.append(b)
	return b


func _on_slow() -> void:
	main.toggle_slowmo()
	_refresh()


func _on_night() -> void:
	main.toggle_night()
	_refresh()


func _on_clear() -> void:
	close()
	main.clear_all()


func _on_reset() -> void:
	close()
	main.reset_scene()


func _on_quit() -> void:
	main.get_tree().quit()


func _refresh() -> void:
	_slow_btn.text = "Slow-mo: ON" if main.slowmo else "Slow-mo: OFF"
	_night_btn.text = "Make it day" if main.night else "Make it night"


func is_open() -> bool:
	return root.visible


func open_pause() -> void:
	_open(pause_panel)


func open_spawn() -> void:
	_open(spawn_panel)


func _open(panel: Control) -> void:
	pause_panel.visible = panel == pause_panel
	spawn_panel.visible = panel == spawn_panel
	root.visible = true
	_refresh()
	_touch_down.clear()
	main.get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if main.touch:
		main.touch.clear_touches()
	elif not main.touch_mode:
		# Keyboard navigation for PC: arrows + Enter work too.
		for b in _buttons:
			if b.is_visible_in_tree():
				b.grab_focus()
				break


func close() -> void:
	if not root.visible:
		return
	root.visible = false
	main.get_tree().paused = false
	if not main.touch_mode and not main.shot_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _spawn(item: String) -> void:
	close()
	main.spawn_in_front(item)


func _input(event: InputEvent) -> void:
	if main.shot_mode:
		return  # automated test runs drive the menu themselves
	# Keys act on release: a key that is already held when the window opens
	# (or a stuck one) sends presses but never a release.
	if event is InputEventKey and not event.pressed:
		match event.physical_keycode:
			KEY_ESCAPE:
				if is_open():
					close()
				else:
					open_pause()
				get_viewport().set_input_as_handled()
			KEY_TAB:
				if is_open():
					if spawn_panel.visible:
						close()
				else:
					open_spawn()
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
		get_viewport().set_input_as_handled()  # the press: wait for the release
	elif is_open() and event is InputEventScreenTouch:
		# A button fires when the same finger goes down and comes up on it.
		if event.pressed:
			_touch_down[event.index] = _button_at(event.position)
		else:
			var b: Button = _touch_down.get(event.index)
			_touch_down.erase(event.index)
			if b and b == _button_at(event.position):
				b.pressed.emit()
		get_viewport().set_input_as_handled()


func _button_at(pos: Vector2) -> Button:
	for b in _buttons:
		if b.is_visible_in_tree() and b.get_global_rect().has_point(pos):
			return b
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and main:
		if is_open():
			close()
		else:
			open_pause()
