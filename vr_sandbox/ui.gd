class_name GameUI
extends CanvasLayer
## Every 2D screen: title, level select, sandbox map select, settings, pause,
## spawn grid and level results, plus the in-game HUD (help text, crosshair,
## level goal, toasts). Works with mouse, keyboard and touch; touch is
## hit-tested by hand because touch does not emulate the mouse here.

var main: Node
var font_size := 18

# HUD
var hud: Control
var help: Label
var crosshair: Label
var goal_panel: PanelContainer
var goal_title: Label
var goal_status: Label
var goal_time: Label
var toast_label: Label
var _toast_tween: Tween
var intro_panel: PanelContainer
var _intro_tween: Tween

# Screens
var overlay: Control
var center: CenterContainer
var screen := ""
var _panel: Control
var _back := Callable()
var _touch_down := {}
var _reset_armed := false


class StarIcon extends Control:
	var lit := false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI / 2.0 + i * PI / 5.0
			var rr := r if i % 2 == 0 else r * 0.45
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, Color(1, 0.8, 0.15) if lit else Color(0.3, 0.3, 0.35))
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.6), 2.0)


func setup(m: Node) -> void:
	main = m
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	m.get_tree().quit_on_go_back = false
	var vh: float = m.get_viewport().get_visible_rect().size.y
	font_size = clampi(int(vh * (0.04 if m.touch_mode else 0.026)), 16, 64)
	var theme := Theme.new()
	theme.default_font_size = font_size

	hud = Control.new()
	hud.theme = theme
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	help = _label("", int(font_size * 0.62))
	help.position = Vector2(14, 10)
	hud.add_child(help)
	crosshair = _label("+", int(font_size * 1.6))
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hud.add_child(crosshair)

	goal_panel = _box_panel(Color(0.05, 0.06, 0.09, 0.7))
	goal_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	goal_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	goal_panel.position.y = 10
	hud.add_child(goal_panel)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 2)
	goal_panel.add_child(gv)
	goal_title = _label("", int(font_size * 0.8), Color(1, 0.85, 0.3))
	goal_status = _label("", int(font_size * 0.8))
	goal_time = _label("", int(font_size * 0.7), Color(0.8, 0.85, 0.95))
	for l in [goal_title, goal_status, goal_time]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gv.add_child(l)
	goal_panel.visible = false

	toast_label = _label("", int(font_size * 1.5), Color(1, 0.9, 0.35))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.position.y -= vh * 0.18
	toast_label.modulate.a = 0.0
	hud.add_child(toast_label)

	intro_panel = _box_panel(Color(0.05, 0.06, 0.09, 0.85))
	intro_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	intro_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	intro_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	intro_panel.visible = false
	hud.add_child(intro_panel)

	overlay = Control.new()
	overlay.theme = theme
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)


# ---------------------------------------------------------------- widgets

func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(size / 4, 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box_panel(bg: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(maxi(font_size, 14))
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc


func _stars_row(n: int, size: float) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var s := StarIcon.new()
		s.lit = i < n
		s.custom_minimum_size = Vector2(size, size)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(s)
	return hb


## Start a fresh screen: returns the VBox to fill.
func _begin(title: String, title_size := 0) -> VBoxContainer:
	if _panel:
		_panel.queue_free()
	var pc := _box_panel(Color(0.1, 0.11, 0.14, 0.95))
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(pc)
	_panel = pc
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", int(font_size * 0.5))
	pc.add_child(vb)
	if title != "":
		var l := _label(title, title_size if title_size > 0 else int(font_size * 1.2), Color(1, 0.85, 0.3))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(l)
	overlay.visible = true
	_touch_down.clear()
	return vb


func _button(parent: Control, text: String, action: Callable, w := 11.0, h := 2.2, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(font_size * w, font_size * h)
	b.disabled = not enabled
	b.pressed.connect(func():
		main.play_ui("pop")
		action.call())
	parent.add_child(b)
	return b


func _focus_first() -> void:
	if main.touch_mode:
		return
	await get_tree().process_frame
	for b in _all_controls(_panel):
		if b is BaseButton and not b.disabled and b.is_visible_in_tree():
			b.grab_focus()
			return


func _all_controls(n: Node) -> Array:
	var out := []
	if n == null:
		return out
	for c in n.get_children():
		if c is Control:
			out.append(c)
		out.append_array(_all_controls(c))
	return out


# ---------------------------------------------------------------- screens

func is_open() -> bool:
	return overlay.visible


func close() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	overlay.visible = false
	screen = ""
	main.on_overlay_closed()


func show_title() -> void:
	screen = "title"
	var vb := _begin("")
	var t := _label("benbox", font_size * 4, Color(1, 0.8, 0.3))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var sub := _label("a physics playground full of Bens", int(font_size * 0.9), Color(0.85, 0.9, 1))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	var stars := HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	var si := StarIcon.new()
	si.lit = true
	si.custom_minimum_size = Vector2(font_size * 1.2, font_size * 1.2)
	stars.add_child(si)
	stars.add_child(_label(" %d / %d" % [Game.total_stars(), Levels.LIST.size() * 3], font_size))
	vb.add_child(stars)
	var nu := _next_unlock_text()
	if nu != "":
		var l := _label(nu, int(font_size * 0.7), Color(0.75, 0.8, 0.9))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(l)
	_button(vb, "Play", show_levels)
	_button(vb, "Sandbox", show_maps)
	_button(vb, "Settings", show_settings.bind(show_title))
	if not OS.has_feature("web"):
		_button(vb, "Quit", func(): main.get_tree().quit())
	_focus_first()


func _next_unlock_text() -> String:
	if Game.unlock_everything:
		return ""
	var have := Game.total_stars()
	for u in Game.UNLOCKS:
		if u.stars > have:
			return "Next unlock at %d stars: %s" % [u.stars, u.get("label", u.key)]
	return "Everything unlocked!"


func show_levels() -> void:
	screen = "levels"
	var vb := _begin("LEVELS")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(font_size * 0.6))
	grid.add_theme_constant_override("v_separation", int(font_size * 0.4))
	vb.add_child(grid)
	for i in Levels.LIST.size():
		var info: Dictionary = Levels.LIST[i]
		var open: bool = Levels.is_open(info.id)
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 0)
		var text: String = "%d. %s" % [i + 1, info.title] if open else "%d. Locked" % (i + 1)
		var b := _button(card, text, main.start_level.bind(info.id), 13.0, 1.9, open)
		b.tooltip_text = Levels.goal_of(info.id) if open else "Get a star on the level before."
		card.add_child(_stars_row(Game.level_stars(info.id), font_size * 0.9))
		grid.add_child(card)
	_button(vb, "Back", show_title)
	_back = show_title
	_focus_first()


func show_maps() -> void:
	screen = "maps"
	var vb := _begin("SANDBOX")
	var sub := _label("Pick a map. Earn stars in the levels to unlock more.", int(font_size * 0.75))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	for name in Maps.NAMES:
		var open: bool = name == "room" or Game.is_unlocked(name)
		var text: String = Maps.TITLES[name] if open else "%s  (needs %d stars)" % [Maps.TITLES[name], Game.stars_needed(name)]
		_button(vb, text, main.start_sandbox.bind(name), 14.0, 2.2, open)
	_button(vb, "Back", show_title)
	_back = show_title
	_focus_first()


func show_settings(back: Callable) -> void:
	screen = "settings"
	_back = back
	_reset_armed = false
	var vb := _begin("SETTINGS")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", font_size)
	vb.add_child(grid)
	for spec in [["Master volume", "master_volume", 0.0, 1.0], ["Music", "music_volume", 0.0, 1.0],
			["Effects", "sfx_volume", 0.0, 1.0], ["Mouse sensitivity", "mouse_sensitivity", 0.3, 3.0]]:
		if spec[1] == "mouse_sensitivity" and main.touch_mode:
			spec[0] = "Look sensitivity"
		grid.add_child(_label(spec[0], font_size))
		var sl := HSlider.new()
		sl.min_value = spec[2]
		sl.max_value = spec[3]
		sl.step = 0.05
		sl.value = Game.settings[spec[1]]
		sl.custom_minimum_size = Vector2(font_size * 10, font_size * 1.6)
		sl.value_changed.connect(func(v): Game.set_setting(spec[1], v))
		grid.add_child(sl)
	var checks := [["Show controls help", "show_help"]]
	if not OS.has_feature("mobile"):
		checks.append(["Fullscreen", "fullscreen"])
	checks.append(["Smooth turning (VR)", "smooth_turn"])
	for spec in checks:
		var cb := CheckButton.new()
		cb.text = spec[0]
		cb.button_pressed = bool(Game.settings[spec[1]])
		cb.toggled.connect(func(on): Game.set_setting(spec[1], on); main.on_settings_changed())
		vb.add_child(cb)
	var reset := _button(vb, "Reset progress", func(): pass, 11.0, 2.0)
	reset.pressed.connect(func():
		if _reset_armed:
			Game.reset_progress()
			reset.text = "Progress reset"
			reset.disabled = true
		else:
			_reset_armed = true
			reset.text = "Tap again to erase all stars")
	_button(vb, "Back", func(): back.call())
	_focus_first()


func show_pause() -> void:
	screen = "pause"
	_back = Callable()
	var vb := _begin("PAUSED")
	_button(vb, "Resume", close)
	if main.mode == "level":
		_button(vb, "Restart level", main.restart_level)
		_button(vb, "Settings", show_settings.bind(show_pause))
		_button(vb, "Level select", main.go_title.bind("levels"))
	else:
		_button(vb, "Spawn item...", show_spawn)
		if Game.is_unlocked("slowmo"):
			_button(vb, "Slow-mo: ON" if main.slowmo else "Slow-mo: OFF", func():
				main.toggle_slowmo()
				show_pause())
		if Game.is_unlocked("night"):
			_button(vb, "Make it day" if main.night else "Make it night", func():
				main.toggle_night()
				show_pause())
		_button(vb, "Clear all", func():
			close()
			main.clear_all())
		_button(vb, "Reset map", func():
			close()
			main.reset_scene())
		_button(vb, "Change map", main.go_title.bind("maps"))
		_button(vb, "Settings", show_settings.bind(show_pause))
	_button(vb, "Quit to title", main.go_title.bind("title"))
	main.pause_game(true)
	_focus_first()


func show_spawn() -> void:
	screen = "spawn"
	_back = Callable()
	var vb := _begin("SPAWN")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", int(font_size * 0.4))
	grid.add_theme_constant_override("v_separation", int(font_size * 0.4))
	vb.add_child(grid)
	for item in main.ITEMS:
		var open: bool = Game.is_unlocked(item)
		var text: String = item if open else "%s\n%d stars" % [item, Game.stars_needed(item)]
		_button(grid, text, func():
			close()
			main.spawn_in_front(item), 7.0, 2.8, open)
	_button(vb, "Close", close)
	main.pause_game(true)
	_focus_first()


func show_results(won: bool, stars: int, time: float, reason: String, unlocks: Array) -> void:
	screen = "results"
	_back = Callable()
	var vb := _begin("LEVEL COMPLETE!" if won else "NOT QUITE...", int(font_size * 1.6))
	vb.add_child(_stars_row(stars, font_size * 3.0))
	var info := "Time: %.1f s" % time
	if won and Game.best_times.has(main.level_id):
		info += "    Best: %.1f s" % Game.best_times[main.level_id]
	if reason != "":
		info = reason + "\n" + info
	var l := _label(info, font_size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(l)
	if not unlocks.is_empty():
		var u := _label("Unlocked: " + ", ".join(unlocks) + "!", font_size, Color(0.4, 1, 0.5))
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(u)
	var next := Levels.next_id(main.level_id)
	if won and next != "":
		_button(vb, "Next level", main.start_level.bind(next))
	_button(vb, "Retry", main.restart_level)
	_button(vb, "Level select", main.go_title.bind("levels"))
	main.pause_game(true)
	_focus_first()


# ---------------------------------------------------------------- HUD

func set_hud(gameplay: bool) -> void:
	help.visible = gameplay and bool(Game.settings.show_help)
	crosshair.visible = gameplay and not main.vr_active
	goal_panel.visible = gameplay and main.mode == "level"
	if not gameplay:
		intro_panel.visible = false


func toast(text: String) -> void:
	toast_label.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast_label.modulate.a = 1.0
	toast_label.scale = Vector2.ONE * 1.2
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_label, "scale", Vector2.ONE, 0.15)
	_toast_tween.tween_interval(0.9)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.4)


func intro(c: Challenge) -> void:
	for ch in intro_panel.get_children():
		ch.queue_free()
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	intro_panel.add_child(vb)
	var t := _label(c.title, int(font_size * 2.0), Color(1, 0.85, 0.3))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var g := _label(c.goal, font_size)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(g)
	var rules := c.star_rules()
	if rules != "":
		var r := _label(rules, int(font_size * 0.75), Color(0.8, 0.85, 0.95))
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(r)
	intro_panel.visible = true
	intro_panel.modulate.a = 1.0
	if _intro_tween:
		_intro_tween.kill()
	_intro_tween = create_tween()
	_intro_tween.tween_interval(3.0)
	_intro_tween.tween_property(intro_panel, "modulate:a", 0.0, 0.5)
	_intro_tween.tween_callback(func(): intro_panel.visible = false)


func _process(_delta: float) -> void:
	if main == null:
		return
	if goal_panel.visible and main.challenge:
		var c: Challenge = main.challenge
		goal_title.text = c.title + ":  " + c.goal
		goal_status.text = c.status()
		var left := c.time_left()
		goal_time.text = ("Time left: %d s" % ceili(left)) if left >= 0.0 else ("Time: %.0f s" % c.elapsed)
		goal_time.modulate = Color(1, 0.4, 0.3) if left >= 0.0 and left < 10.0 else Color.WHITE
	if crosshair.visible:
		crosshair.modulate = Color(1, 0.85, 0.2) if main.desktop_pick() else Color.WHITE


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if main == null or main.shot_mode:
		return
	# Keys act on release: a key that is already held when the window opens
	# (or a stuck one) sends presses but never a release.
	if event is InputEventKey and event.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
		get_viewport().set_input_as_handled()
		if event.pressed:
			return
		if event.physical_keycode == KEY_ESCAPE:
			_on_back()
		elif main.mode == "sandbox":
			if screen == "spawn":
				close()
			elif not is_open():
				show_spawn()
	elif is_open() and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_touch(event)
		get_viewport().set_input_as_handled()


func _on_back() -> void:
	match screen:
		"title", "results":
			pass
		"":
			if main.mode in ["sandbox", "level"]:
				show_pause()
		"pause", "spawn":
			close()
		_:
			if _back.is_valid():
				_back.call()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and main:
		_on_back()


func _touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var c := _control_at(event.position)
		if event.pressed:
			_touch_down[event.index] = c
			if c is HSlider:
				_slide(c, event.position)
		else:
			var down = _touch_down.get(event.index)
			_touch_down.erase(event.index)
			if down and down == c and c is BaseButton and not c.disabled:
				if c is CheckButton:
					c.button_pressed = not c.button_pressed
				else:
					c.pressed.emit()
	elif event is InputEventScreenDrag:
		var down = _touch_down.get(event.index)
		if down is HSlider:
			_slide(down, event.position)


func _slide(s: HSlider, pos: Vector2) -> void:
	var r := s.get_global_rect()
	s.value = lerpf(s.min_value, s.max_value, clampf((pos.x - r.position.x) / r.size.x, 0.0, 1.0))


func _control_at(pos: Vector2) -> Control:
	for c in _all_controls(_panel):
		if (c is BaseButton or c is HSlider) and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return c
	return null
