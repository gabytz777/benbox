class_name Challenge
extends Node
## Base class for a level. A level builds its scene on top of a map, keeps
## checking its goal, and ends with win(stars) or lose(reason).
## Levels live in levels.gd.

var main: Node
var id := ""
var title := ""
var goal := ""           # one line for the intro card and the level list
var map := "room"
var time_limit := 0.0    # seconds, 0 = no limit
## Time-based stars: [max time for 3 stars, max time for 2 stars].
var star_times: Array = []
## Optional area (x/z) Bens stay inside instead of the whole map.
var bounds := Rect2()
var elapsed := 0.0
var finished := false


func begin(m: Node) -> void:
	main = m
	name = "Challenge"
	build()


## Spawn the level's things. The map is already built (main.world).
func build() -> void:
	pass


## Progress line shown under the goal, e.g. "Bens left: 3".
func status() -> String:
	return ""


## Called every physics tick while the level runs.
func check() -> void:
	pass


func on_timeout() -> void:
	lose("Out of time!")


func star_rules() -> String:
	if star_times.size() == 2:
		return "3 stars: under %d s    2 stars: under %d s" % [star_times[0], star_times[1]]
	return ""


func stars_for_time() -> int:
	if star_times.size() < 2:
		return 3
	if elapsed <= star_times[0]:
		return 3
	if elapsed <= star_times[1]:
		return 2
	return 1


func time_left() -> float:
	return maxf(time_limit - elapsed, 0.0) if time_limit > 0.0 else -1.0


func win(stars := -1) -> void:
	if finished:
		return
	finished = true
	main.level_finished(true, stars if stars >= 0 else stars_for_time(), "")


func lose(reason: String) -> void:
	if finished:
		return
	finished = true
	main.level_finished(false, 0, reason)


func _physics_process(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	if time_limit > 0.0 and elapsed >= time_limit:
		on_timeout()
		return
	check()


# ---------------------------------------------------------------- helpers

func count_dead(bens: Array) -> int:
	var n := 0
	for b in bens:
		if not is_instance_valid(b) or not b.is_alive():
			n += 1
	return n


func spawn_bens(points: Array, h := 1.2, keep_still := false) -> Array:
	var out := []
	for p in points:
		var b: Ben = main.spawn_ben(p, h)
		b.stay_put = keep_still
		out.append(b)
	return out


## Turn a Ben (or anything) to face the player.
func face_player(n: Node3D) -> void:
	var d: Vector3 = main.player_position() - n.global_position
	n.rotation.y = atan2(d.x, d.z)
