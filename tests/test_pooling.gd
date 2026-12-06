extends SceneTree
## Headless check of NodePool and the pooled shots / markers. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_pooling.gd
## reuse gives back the same node with every field as just instantiated; release on a wall hit, on
## lifetime and after leaving the screen; parked nodes are inert (no flight, no hits, no timer, no
## stale marker signal); no growth after many cycles; pooling off = instantiate / free as before;
## the real Shooter fires through the level's pool.

const BOLT_SCENE: PackedScene = preload("res://scenes/projectiles/bone_bolt.tscn")
const FIREBALL_SCENE: PackedScene = preload("res://scenes/projectiles/fireball.tscn")
const RAIN_SCENE: PackedScene = preload("res://scenes/projectiles/fire_rain_drop.tscn")
const MARKER_SCENE: PackedScene = preload("res://scenes/fx/telegraph_marker.tscn")
const CYCLES: int = 200
const WALL_X: float = 4.0

var _failures: int = 0
var _arena: Node3D
var _pool: NodePool

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	await _new_arena()
	await _test_reuse_resets()
	await _test_release_on_hit()
	await _test_release_on_timeout()
	await _test_release_off_screen()
	await _test_rain_drop_and_marker()
	await _test_no_growth()
	await _test_pooling_off()
	_arena.queue_free()
	await process_frame
	await _test_level_shooter()
	print("Pooling tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	root.get_node("MusicPlayer").call("stop_all")
	if current_scene != null:
		current_scene.queue_free()
	await create_timer(0.2).timeout
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

## Real seconds (headless frame deltas run ahead of the clock right after start-up).
func _wait_sec(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await physics_frame

# a floor and one wall at -X; +X stays open for the off-screen check
func _new_arena() -> void:
	_arena = Node3D.new()
	_arena.name = "PoolArena"
	_pool = NodePool.new()
	_arena.add_child(_pool)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.0
	camera.position = Vector3(0.0, 20.0, 0.01)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_arena.add_child(camera)
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0))
	_add_box(Vector3(-WALL_X, 1.5, 0.0), Vector3(0.5, 3.0, 40.0))
	root.add_child(_arena)
	current_scene = _arena
	camera.make_current()
	await _frames(2)

func _add_box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_arena.add_child(body)

func _fire(scene: PackedScene, dir: Vector3, speed: float = 10.0) -> Projectile:
	var shot: Projectile = NodePool.take(_arena, scene, _arena) as Projectile
	shot.impact_fx = null
	shot.speed = speed
	shot.damage = 1
	shot.launch(Vector3(0.0, 1.0, 0.0), dir)
	return shot

func _parked(node: Node3D) -> bool:
	return node.get_meta(NodePool.META_PARKED, false) and not node.visible \
		and node.global_position.is_equal_approx(NodePool.PARK_POSITION)

func _timer(shot: Projectile) -> Timer:
	return shot.get_node("LifetimeTimer") as Timer

# --- tests ---------------------------------------------------------------------------------------

func _test_reuse_resets() -> void:
	print("reuse: same node, state as just instantiated")
	NodePool.reset_counters()
	var shot: Projectile = _fire(FIREBALL_SCENE, Vector3.RIGHT, 7.0)
	_check(shot.get_parent() == _pool and NodePool.instantiated == 1, "a new shot lives under the pool")
	shot.set("_seen_on_screen", true)
	NodePool.give_back(shot)
	await _frames(2)
	_check(_parked(shot) and shot.is_spent() and shot.process_mode == Node.PROCESS_MODE_DISABLED
		and not shot.monitoring and _timer(shot).is_stopped(), "parked: hidden, spent, not processing, not monitoring, timer stopped")
	var pos: Vector3 = shot.global_position
	await _frames(3)
	_check(shot.global_position == pos, "a parked shot does not fly")
	NodePool.give_back(shot)
	_check(NodePool.released == 1 and _pool.free_count(FIREBALL_SCENE) == 1, "a second give_back is ignored")
	var again: Projectile = NodePool.take(_arena, FIREBALL_SCENE, _arena) as Projectile
	_check(again == shot and NodePool.reused == 1 and NodePool.instantiated == 1, "the parked node is reused, nothing instantiated")
	_check(not again.is_spent() and again.speed == 0.0 and again.damage == 0 and again.direction == Vector3.FORWARD
		and not again.get("_seen_on_screen") and again.visible, "fields reset: not spent, speed 0, damage 0, direction, screen flag")
	_check(not _timer(again).is_stopped() and is_equal_approx(_timer(again).time_left, again.lifetime), "lifetime timer restarted in full")
	await _frames(2)
	_check(again.monitoring and again.process_mode == Node.PROCESS_MODE_INHERIT, "monitoring and processing back on")
	NodePool.give_back(again)
	await _frames(2)

func _test_release_on_hit() -> void:
	print("release on a wall hit")
	NodePool.reset_counters()
	var shot: Projectile = _fire(BOLT_SCENE, Vector3.LEFT, 12.0)
	await _wait_sec(0.6)
	_check(shot.is_spent() and _parked(shot) and NodePool.released == 1, "the shot that hit the wall is parked")
	var next: Projectile = _fire(BOLT_SCENE, Vector3.LEFT, 12.0)
	_check(next == shot, "and fired again")
	await _wait_sec(0.6)
	_check(_parked(next) and NodePool.instantiated <= 1, "hit again, still one node")

func _test_release_on_timeout() -> void:
	print("release after the lifetime (pause-aware timer)")
	var shot: Projectile = _fire(BOLT_SCENE, Vector3.UP, 0.0)  # hangs in the air, hits nothing
	NodePool.give_back(shot)
	var original_lifetime: float = shot.lifetime
	shot.lifetime = 0.3
	var again: Projectile = _fire(BOLT_SCENE, Vector3.UP, 0.0)
	_check(again == shot, "same node with a 0.3 s lifetime")
	await _wait_sec(0.15)
	_check(not again.is_spent(), "alive before its lifetime")
	await _wait_sec(0.35)
	_check(_parked(again), "parked after its lifetime")
	again.lifetime = original_lifetime

func _test_release_off_screen() -> void:
	print("release after leaving the screen")
	var shot: Projectile = _fire(BOLT_SCENE, Vector3.RIGHT, 30.0)
	await _wait_sec(0.6)
	# the visible half-width is about 9 m at this window; 0.6 s at 30 m/s is 18 m, so off the screen
	_check(shot.is_spent() and _parked(shot), "parked once it was seen and left the screen (+25 %)")
	var outside: Projectile = _fire(BOLT_SCENE, Vector3.RIGHT, 5.0)
	outside.launch(Vector3(60.0, 1.0, 0.0), Vector3.RIGHT)
	await _wait_sec(0.3)
	_check(not outside.is_spent(), "a shot never seen on screen keeps flying (it may still come into view)")
	NodePool.give_back(outside)
	await _frames(2)

func _test_rain_drop_and_marker() -> void:
	print("fire-rain drop and its marker")
	NodePool.reset_counters()
	var drop: FireRainDrop = NodePool.take(_arena, RAIN_SCENE, _arena) as FireRainDrop
	drop.impact_fx = null
	drop.drop_at(Vector3(1.0, 0.0, 0.0))
	var marker: TelegraphMarker = drop.get("_marker")
	_check(marker != null and marker.get_parent() == _pool and marker.is_growing() and not drop.is_falling(), "marker from the pool, growing; drop waits")
	# hand the drop back mid-warning: the marker goes back too and its old tween must never start a fall
	NodePool.give_back(drop)
	await _frames(2)
	_check(_parked(drop) and _parked(marker) and drop.get("_marker") == null, "drop and marker parked together")
	_check(not marker.is_growing() and marker.finished.get_connections().is_empty(), "marker: tween killed, no connection left")
	await _wait_sec(1.2)  # longer than warning_time
	_check(not drop.is_falling() and not drop.visible, "no stale fall after the warning time")
	var again: FireRainDrop = NodePool.take(_arena, RAIN_SCENE, _arena) as FireRainDrop
	_check(again == drop and not again.is_falling() and not again.visible and again.speed > 0.0 and again.damage == 1,
		"reused drop: waiting, hidden, speed and damage from its HazardData")
	await _frames(2)
	_check(not again.monitoring, "reused drop does not monitor (damage only from the impact check)")
	again.impact_fx = null
	again.drop_at(Vector3(-1.0, 0.0, 1.0))
	var marker2: TelegraphMarker = again.get("_marker")
	_check(marker2 == marker and marker2.visible and marker2.scale == Vector3.ONE and marker2.is_growing(), "the same marker is reused, visible and growing")
	await _wait_sec(1.6)
	_check(_parked(again) and _parked(marker2), "after the impact both are parked")
	_check(NodePool.instantiated == 2, "one drop and one marker for two drops (%d)" % NodePool.instantiated)
	# the cave-in spawner connects its own handler to the shadow; parking must drop it
	var shadow: TelegraphMarker = NodePool.take(_arena, MARKER_SCENE, _arena) as TelegraphMarker
	shadow.configure(0.9, Color.BLACK, false)
	var landed: Array[int] = [0]
	shadow.finished.connect(func() -> void: landed[0] += 1)
	shadow.grow(0.2)
	NodePool.give_back(shadow)
	var reused: TelegraphMarker = NodePool.take(_arena, MARKER_SCENE, _arena) as TelegraphMarker
	reused.grow(0.1)
	await _wait_sec(0.4)
	_check(reused == shadow and landed[0] == 0 and reused.finished.get_connections().is_empty(),
		"a parked marker keeps no outside handler (the old one never fires)")
	NodePool.give_back(reused)

func _test_no_growth() -> void:
	print("no growth after %d cycles" % CYCLES)
	var shot: Projectile = _fire(BOLT_SCENE, Vector3.UP, 0.0)
	NodePool.give_back(shot)
	await _frames(2)
	NodePool.reset_counters()
	var children: int = _pool.get_child_count()
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	var orphans: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in CYCLES:
		var s: Projectile = _fire(BOLT_SCENE, Vector3.UP, 0.0)
		var d: FireRainDrop = NodePool.take(_arena, RAIN_SCENE, _arena) as FireRainDrop
		d.drop_at(Vector3.ZERO)
		await physics_frame
		NodePool.give_back(s)
		NodePool.give_back(d)
	await _frames(3)
	_check(NodePool.instantiated == 0 and NodePool.reused == CYCLES * 3, "nothing instantiated, %d reuses" % NodePool.reused)
	_check(_pool.get_child_count() == children, "pool children unchanged (%d)" % children)
	var grew: float = Performance.get_monitor(Performance.OBJECT_COUNT) - objects
	_check(grew <= 2.0, "objects grew by %d" % grew)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "no orphan nodes")

func _test_pooling_off() -> void:
	print("pooling off: instantiate and free as before")
	NodePool.enabled = false
	NodePool.reset_counters()
	var shot: Projectile = _fire(BOLT_SCENE, Vector3.LEFT, 12.0)
	_check(shot.get_parent() == _arena and NodePool.instantiated == 1, "new shot under the scene")
	await _wait_sec(0.6)
	_check(not is_instance_valid(shot) and NodePool.freed == 1, "freed on the hit")
	NodePool.enabled = true

func _test_level_shooter() -> void:
	print("level 1: the Shooter fires through the level's pool")
	var flow: Node = root.get_node("GameFlow")
	flow.call("start_level", 0)
	await _frames(8)
	var pool: NodePool = NodePool.find(self)
	_check(pool != null and pool.get_parent() == current_scene, "the level has a NodePool")
	var shooter: Node = null
	for enemy in get_nodes_in_group("enemy"):
		if enemy is Shooter:
			shooter = enemy
	_check(shooter != null, "level 1 has a Shooter")
	if pool == null or shooter == null:
		return
	NodePool.reset_counters()
	shooter.call("_fire")
	var bolt: Projectile = null
	for child in pool.get_children():
		if child is Projectile and not (child as Projectile).is_spent():
			bolt = child
	_check(bolt != null and is_equal_approx(bolt.speed, (shooter.get("stats") as Resource).get("bolt_speed")) and NodePool.instantiated == 1,
		"its bolt comes from the pool with the Shooter's speed")
