extends SceneTree
## Before / after screenshots of the juice pass: the same frozen moment of level 1 with Effects ON
## and then OFF. Needs a window (not --headless). Run from the project folder, e.g.:
##   Godot --path . --rendering-method mobile -s res://tools/capture_juice.gd -- --out=/tmp/juice --device=notch_19_5_9
## The moment: the Shooter aiming its laser at the hero (telegraph tint on), a fire-rain marker with
## an explosion on it, a pickup sparkle, a death puff, the hero hurt, an enemy hit flash. The tree is
## then paused, so both shots show the same frame. --tonemap=N overrides JuiceData.tonemap_mode
## (0 Linear, 2 Filmic) for the comparison; the file names carry it. Debug labels and vision lines
## are hidden. Writes <out>/<device>_tm<N>_on.png and _off.png; uses user://capture_juice_save.json.

const SAVE_PATH: String = "user://capture_juice_save.json"
const MARKER_SCENE: String = "res://scenes/fx/telegraph_marker.tscn"
const EXPLOSION_SCENE: String = "res://scenes/fx/explosion_burst.tscn"
const OUT_ARG: String = "--out="
const DEVICE_ARG: String = "--device="
const TONEMAP_ARG: String = "--tonemap="
const DEFAULT_DEVICE: String = "desktop"
const SETTLE_SEC: float = 2.5
const BURST_SPREAD_SEC: float = 0.15
const SWITCH_FRAMES: int = 4
const USEC_PER_SEC: float = 1000000.0
## Same look as a fire-rain drop's warning (fire_rain_drop.gd marker_color, show_mark).
const MARKER_COLOR: Color = Color(0.9, 0.12, 0.05, 0.5)
const MARKER_RADIUS: float = 1.0
const MARKER_OFFSET: Vector3 = Vector3(2.5, 0.05, 1.5)
const PICKUP_OFFSET: Vector3 = Vector3(-2.0, 0.3, 0.5)
const DEATH_OFFSET: Vector3 = Vector3(1.5, 0.0, -1.5)
const TELEGRAPH_PEAK: float = 0.7

var _save: Node

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_save.save_path = SAVE_PATH
	var out_dir: String = ""
	var device: String = DEFAULT_DEVICE
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(OUT_ARG):
			out_dir = arg.trim_prefix(OUT_ARG)
		elif arg.begins_with(DEVICE_ARG):
			device = arg.trim_prefix(DEVICE_ARG)
		elif arg.begins_with(TONEMAP_ARG):
			JuiceData.get_data().tonemap_mode = arg.trim_prefix(TONEMAP_ARG).to_int()
	if out_dir.is_empty() or DirAccess.make_dir_recursive_absolute(out_dir) != OK:
		printerr("capture_juice: give a writable --out=<dir>")
		_finish(1)
		return
	_save.set_effects_enabled(true)
	if root.get_node("GameFlow").start_level(0) != OK:
		printerr("capture_juice: cannot start level 1")
		_finish(1)
		return
	await _real_wait(SETTLE_SEC)
	_hide_debug()
	_stage_moment()
	await _real_wait(BURST_SPREAD_SEC)
	paused = true
	var prefix: String = "%s/%s_tm%d" % [out_dir, device, JuiceData.get_data().tonemap_mode]
	await _frames(SWITCH_FRAMES)
	_shot(prefix + "_on.png")
	_save.set_effects_enabled(false)
	await _frames(SWITCH_FRAMES)
	_shot(prefix + "_off.png")
	print("capture_juice: wrote %s_on.png / _off.png" % prefix)
	_finish(0)

func _stage_moment() -> void:
	var hero: Node3D = get_first_node_in_group("player") as Node3D
	var events: Node = root.get_node("GameEvents")
	var at: Vector3 = hero.global_position
	for node in get_nodes_in_group("enemy"):
		if not node.has_method("get_model_flash"):
			continue
		node.set_physics_process(false)
		if node.has_method("_aim_at"):
			# the Shooter mid-aim: its laser runs to the hero, its body tinted
			node.call("_aim_at", hero)
			node.call("get_model_flash").call("_set_telegraph", TELEGRAPH_PEAK)
		else:
			events.emit_signal(&"enemy_hit", (node as Node3D).global_position, node, false)
	var marker: Node3D = (load(MARKER_SCENE) as PackedScene).instantiate() as Node3D
	marker.set("radius", MARKER_RADIUS)
	marker.set("color", MARKER_COLOR)
	marker.set("show_mark", true)
	current_scene.add_child(marker)
	marker.global_position = at + MARKER_OFFSET
	var explosion: Node3D = (load(EXPLOSION_SCENE) as PackedScene).instantiate() as Node3D
	current_scene.add_child(explosion)
	explosion.global_position = at + MARKER_OFFSET
	events.emit_signal(&"pickup_collected", at + PICKUP_OFFSET, &"coin")
	events.emit_signal(&"enemy_died", at + DEATH_OFFSET, null)
	events.emit_signal(&"hero_hurt", at, 1)

func _hide_debug() -> void:
	for node in get_nodes_in_group("enemy"):
		for child in (node as Node).get_children():
			if child is Label3D or child.get_class() == "MeshInstance3D" and child.get_script() != null:
				(child as Node3D).visible = false

func _shot(path: String) -> void:
	var image: Image = root.get_viewport().get_texture().get_image()
	if image == null or image.save_png(path) != OK:
		printerr("capture_juice: cannot write %s" % path)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _real_wait(seconds: float) -> void:
	var end_usec: int = Time.get_ticks_usec() + int(seconds * USEC_PER_SEC)
	while Time.get_ticks_usec() < end_usec:
		await process_frame

func _finish(code: int) -> void:
	paused = false
	root.get_node("MusicPlayer").stop_all()
	root.get_node("GameFlow").stop_all_sounds()
	await _frames(SWITCH_FRAMES)
	# the switch queued a debounced save: write it now, then remove the file
	_save.save_game()
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	quit(code)
