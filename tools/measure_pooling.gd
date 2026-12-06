extends SceneTree
## Same scripted burst with pooling off and on; prints Performance monitors and NodePool counters.
##   Godot --path . --rendering-method mobile -s res://tools/measure_pooling.gd [-- --shots=300 --runs=3]
## (works headless too; times then mean little). Two scenarios, each with pooling off and on:
##   dense  - 6 shots every physics frame: nearly all 300 alive at once (worst case for a pool);
##   steady - 1 shot every 3 physics frames (20 shots/s, about a boss fan plus two shooters):
##            few alive at once, so most shots reuse a parked one.
##
## The arena is built here: four walls around an orthographic camera, the real bone_bolt, fireball
## and fire_rain_drop scenes (each drop with its telegraph marker), fired SHOTS_PER_FRAME per physics
## frame in a ring so every shot hits a wall; rain drops land on the floor. Impact bursts are switched
## off on the measured shots (they are FX scenes that free themselves, the same in both modes, and
## would only add noise). Each mode runs in a fresh arena; a discarded warm-up run loads everything first.

const BOLT_SCENE: PackedScene = preload("res://scenes/projectiles/bone_bolt.tscn")
const FIREBALL_SCENE: PackedScene = preload("res://scenes/projectiles/fireball.tscn")
const RAIN_SCENE: PackedScene = preload("res://scenes/projectiles/fire_rain_drop.tscn")
const SHOTS_ARG: String = "--shots="
const RUNS_ARG: String = "--runs="
## Scenario name -> [shots per firing frame, physics frames between firing frames].
const SCENARIOS: Dictionary = {"dense": [6, 1], "steady": [1, 3]}
## Every fifth shot is a rain drop (with a marker), the rest alternate bolt / fireball.
const RAIN_EVERY: int = 5
const ARENA_HALF: float = 6.0
const SHOT_SPEED: float = 12.0
const SETTLE_FRAMES: int = 30
const MAX_WAIT_FRAMES: int = 1200

var _shots: int = 300
var _runs: int = 3
# time spent inside NodePool.take() only (the rest of _fire is the same set-up in both modes)
var _take_only_usec: int = 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(SHOTS_ARG):
			_shots = maxi(arg.trim_prefix(SHOTS_ARG).to_int(), 1)
		elif arg.begins_with(RUNS_ARG):
			_runs = maxi(arg.trim_prefix(RUNS_ARG).to_int(), 1)
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("measure_pooling: %d shots per run, renderer %s, %d runs per mode" % [
		_shots, RenderingServer.get_current_rendering_method(), _runs])
	await _burst(true, SCENARIOS["dense"])  # warm-up: loads scenes, shaders and shapes; not printed
	for scenario: String in SCENARIOS:
		var results: Dictionary = {false: [], true: []}
		for run in _runs:
			for pooled: bool in [false, true]:
				(results[pooled] as Array).append(await _burst(pooled, SCENARIOS[scenario]))
		for pooled: bool in [false, true]:
			_print_mode(scenario, pooled, results[pooled])
	quit(0)

func _monitors() -> Dictionary:
	return {
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	}

func _burst(pooled: bool, rate: Array) -> Dictionary:
	var per_frame: int = rate[0]
	var gap: int = rate[1]
	NodePool.enabled = pooled
	var arena: Node3D = _make_arena()
	root.add_child(arena)
	current_scene = arena
	for i in SETTLE_FRAMES:
		await physics_frame
	NodePool.reset_counters()
	_take_only_usec = 0
	var before: Dictionary = _monitors()
	var peak_nodes: float = before["nodes"]
	var peak_objects: float = before["objects"]
	var take_usec: int = 0
	var frame_usec: Array[float] = []
	var live: Array = []
	var fired: int = 0
	var frames: int = 0
	while fired < _shots or live.any(_is_flying):
		if fired < _shots and frames % gap == 0:
			for i in mini(per_frame, _shots - fired):
				var t0: int = Time.get_ticks_usec()
				live.append(_fire(arena, fired))
				take_usec += Time.get_ticks_usec() - t0
				fired += 1
		await physics_frame
		# the engine's own time for the last physics step (scripts, physics, area callbacks), in s
		frame_usec.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1_000_000.0)
		peak_nodes = maxf(peak_nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		peak_objects = maxf(peak_objects, Performance.get_monitor(Performance.OBJECT_COUNT))
		frames += 1
		if frames > MAX_WAIT_FRAMES:
			push_warning("measure_pooling: shots still flying after %d frames" % MAX_WAIT_FRAMES)
			break
	for i in SETTLE_FRAMES:
		await process_frame
	var after: Dictionary = _monitors()
	var result: Dictionary = {
		"before": before, "after": after, "peak_nodes": peak_nodes, "peak_objects": peak_objects,
		"instantiated": NodePool.instantiated, "freed": NodePool.freed, "reused": NodePool.reused,
		"released": NodePool.released, "take_usec": take_usec, "take_only_usec": _take_only_usec, "frames": frames,
		"frame_ms": _mean(frame_usec) / 1000.0, "frame_p95_ms": _p95(frame_usec) / 1000.0,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
	}
	current_scene = null
	arena.queue_free()
	for i in 3:
		await process_frame
	NodePool.enabled = true
	return result

func _is_flying(shot: Variant) -> bool:
	return is_instance_valid(shot) and not (shot as Projectile).is_spent()

func _fire(arena: Node3D, index: int) -> Projectile:
	var angle: float = TAU * float(index % 36) / 36.0
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	if index % RAIN_EVERY == RAIN_EVERY - 1:
		var t0: int = Time.get_ticks_usec()
		var drop: FireRainDrop = NodePool.take(arena, RAIN_SCENE, arena) as FireRainDrop
		_take_only_usec += Time.get_ticks_usec() - t0
		drop.impact_fx = null
		drop.drop_at(dir * ARENA_HALF * 0.5)
		return drop
	var scene: PackedScene = BOLT_SCENE if index % 2 == 0 else FIREBALL_SCENE
	var t1: int = Time.get_ticks_usec()
	var shot: Projectile = NodePool.take(arena, scene, arena) as Projectile
	_take_only_usec += Time.get_ticks_usec() - t1
	shot.impact_fx = null
	shot.speed = SHOT_SPEED
	shot.damage = 1
	shot.launch(Vector3(0.0, 1.0, 0.0), dir)
	return shot

func _make_arena() -> Node3D:
	var arena := Node3D.new()
	arena.name = "PoolingArena"
	arena.add_child(NodePool.new())
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ARENA_HALF * 2.4
	camera.position = Vector3(0.0, 20.0, 0.01)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	arena.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	arena.add_child(light)
	# floor + four walls on the world layer (1), which shots collide with
	_add_box(arena, Vector3(0.0, -0.5, 0.0), Vector3(ARENA_HALF * 2.0, 1.0, ARENA_HALF * 2.0))
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var size := Vector3(0.5, 3.0, ARENA_HALF * 2.0) if side.x != 0.0 else Vector3(ARENA_HALF * 2.0, 3.0, 0.5)
		_add_box(arena, side * ARENA_HALF + Vector3.UP * 1.5, size)
	return arena

func _add_box(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	body.add_child(mesh)
	parent.add_child(body)

func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for v in values:
		total += v
	return total / values.size()

func _p95(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * 0.95), sorted.size() - 1)]

func _print_mode(scenario: String, pooled: bool, runs: Array) -> void:
	print("")
	print("%s, pooling %s (%d runs; per run: before -> peak -> after)" % [scenario, "ON" if pooled else "OFF", runs.size()])
	for r: Dictionary in runs:
		var b: Dictionary = r["before"]
		var a: Dictionary = r["after"]
		print(("  nodes %d -> %d -> %d | objects %d -> %d -> %d | orphans %d -> %d | static %.2f -> %.2f MB"
			+ " | instantiated %d, freed %d, reused %d, released %d | fire %.1f us/shot, of it take() %.1f | physics step %.3f ms (p95 %.3f) over %d frames") % [
			b["nodes"], r["peak_nodes"], a["nodes"], b["objects"], r["peak_objects"], a["objects"],
			b["orphans"], a["orphans"], b["static_mb"], a["static_mb"],
			r["instantiated"], r["freed"], r["reused"], r["released"],
			float(r["take_usec"]) / _shots, float(r["take_only_usec"]) / _shots, r["frame_ms"], r["frame_p95_ms"], r["frames"]])
