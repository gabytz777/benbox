extends Node
## Autoload "Game": saved progress (stars per level), unlocks and settings.
## Saved to user://save.cfg (test runs with --fresh-save use save_test.cfg).

var save_path := "user://save.cfg"

## What stars unlock. Items show up in the spawn menu, maps in the sandbox
## map list, and "slowmo" / "night" turn on those sandbox tools.
const UNLOCKS := [
	{"key": "Grenade", "stars": 2, "kind": "item"},
	{"key": "Bat", "stars": 3, "kind": "item"},
	{"key": "Barrel", "stars": 5, "kind": "item"},
	{"key": "slowmo", "stars": 6, "kind": "tool", "label": "Slow-mo"},
	{"key": "rooftop", "stars": 7, "kind": "map", "label": "Rooftop map"},
	{"key": "Big Ben", "stars": 10, "kind": "item"},
	{"key": "night", "stars": 11, "kind": "tool", "label": "Night mode"},
	{"key": "warehouse", "stars": 12, "kind": "map", "label": "Warehouse map"},
	{"key": "Trampoline", "stars": 14, "kind": "item"},
	{"key": "Fan", "stars": 15, "kind": "item"},
	{"key": "playground", "stars": 17, "kind": "map", "label": "Playground map"},
]

var stars := {}          # level id -> best stars (0..3)
var best_times := {}     # level id -> best time in seconds
var settings := {
	"master_volume": 0.8,
	"music_volume": 0.5,
	"sfx_volume": 0.9,
	"mouse_sensitivity": 1.0,
	"smooth_turn": false,
	"show_help": true,
	"fullscreen": false,
}
## Set by --unlock-all (tests) or in VR, where levels are not playable yet.
var unlock_everything := false


func _ready() -> void:
	_make_buses()
	if OS.get_cmdline_user_args().has("--fresh-save"):
		save_path = "user://save_test.cfg"   # test runs never touch the real save
		DirAccess.remove_absolute(save_path)
	load_game()
	if OS.get_cmdline_user_args().has("--unlock-all"):
		unlock_everything = true
	apply_settings()


func _make_buses() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")


## Stars from the current levels only (old saves may hold removed levels).
func total_stars() -> int:
	var n := 0
	for l in Levels.LIST:
		n += level_stars(l.id)
	return n


func level_stars(id: String) -> int:
	return int(stars.get(id, 0))


func is_unlocked(key: String) -> bool:
	if unlock_everything:
		return true
	for u in UNLOCKS:
		if u.key == key:
			return total_stars() >= u.stars
	return true  # not in the table: always available


func stars_needed(key: String) -> int:
	for u in UNLOCKS:
		if u.key == key:
			return u.stars
	return 0


## Store a level result. Returns the unlocks this result just earned.
func record(id: String, got: int, time: float) -> Array:
	var before := total_stars()
	if got > level_stars(id):
		stars[id] = got
	if got > 0 and (not best_times.has(id) or time < best_times[id]):
		best_times[id] = time
	save_game()
	var after := total_stars()
	var fresh := []
	for u in UNLOCKS:
		if u.stars > before and u.stars <= after:
			fresh.append(u.get("label", u.key))
	return fresh


func set_setting(key: String, value) -> void:
	settings[key] = value
	apply_settings()
	save_game()


func apply_settings() -> void:
	_set_bus_volume("Master", settings.master_volume)
	_set_bus_volume("Music", settings.music_volume)
	_set_bus_volume("SFX", settings.sfx_volume)
	if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		# Only touch the window when going into or out of fullscreen.
		var mode := DisplayServer.window_get_mode()
		var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if settings.fullscreen and not is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not settings.fullscreen and is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _set_bus_volume(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


func save_game() -> void:
	var cf := ConfigFile.new()
	for k in stars:
		cf.set_value("stars", k, stars[k])
	for k in best_times:
		cf.set_value("times", k, best_times[k])
	for k in settings:
		cf.set_value("settings", k, settings[k])
	cf.save(save_path)


func load_game() -> void:
	var cf := ConfigFile.new()
	if cf.load(save_path) != OK:
		return
	if cf.has_section("stars"):
		for k in cf.get_section_keys("stars"):
			stars[k] = int(cf.get_value("stars", k))
	if cf.has_section("times"):
		for k in cf.get_section_keys("times"):
			best_times[k] = float(cf.get_value("times", k))
	if cf.has_section("settings"):
		for k in cf.get_section_keys("settings"):
			if settings.has(k):
				settings[k] = cf.get_value("settings", k)


func reset_progress() -> void:
	stars.clear()
	best_times.clear()
	save_game()
