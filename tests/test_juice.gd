extends SceneTree
## Headless check of the juice infrastructure. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_juice.gd
## HitStop: every restore path, overlapping requests, clamping, refusals, the hero-death block, a
## mutation of GameFlow._change_scene without its restore (the scene-change check must catch it),
## the quit path last (it ends the run). GameEvents: every gameplay emit on level_1.
## Stage 2: particle budgets, the Effects switch in SaveGame (version-safe), FxDirector pools,
## prewarm, which events stop time, and that switching OFF mid-play restores everything at once.
## Stage 3: the shared overlay material, no resource per hit, telegraph and hit flash side by side.
## Stage 4: post-processing ON/OFF (original Environment back), vignette layer and input, camera
## shake in real time, cleared on pause and OFF, is_on_screen() unchanged by the shake.
## Autoloads are reached through root.get_node (a -s script compiles before they exist).
## Follow-up: the toned-down explosion (caps, gameplay data unchanged), pickup sparkle colours.
## Uses user://test_juice_save.json; quit_game writes it once more at the very end.

const TEST_SAVE: String = "user://test_juice_save.json"
const GAME_FLOW_PATH: String = "res://scripts/game_flow.gd"
const HIT_STOP_PATH: String = "res://scripts/autoload/hit_stop.gd"
const RESTORE_LINE: String = "\tHitStop.restore()\n"
const SCRIPTS_DIR: String = "res://scripts"
const TIME_SCALE_WRITE: String = "Engine.time_scale ="
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const SETTLE_FRAMES: int = 6
## Real seconds; a stop of SHORT_SEC must be over after SHORT_SEC + MARGIN_SEC.
const SHORT_SEC: float = 0.05
const MARGIN_SEC: float = 0.1
const USEC_PER_SEC: float = 1000000.0
const LONG_REQUEST_SEC: float = 10.0
const DROP_HEIGHT: float = 2.0
const LANDING_FRAMES: int = 120
## Level.EXIT_DELAY / RESTART_DELAY plus a margin.
const RESULT_WAIT_SEC: float = 2.5
const LEVEL_3_INDEX: int = 2
const FX_NODE: NodePath = ^"FxDirector"
## More bursts than any pool holds, to see the pool is reused instead of grown.
const OVERFLOW_BURSTS: int = 10
const OVERLAY_MATERIAL: String = "res://resources/materials/enemy_overlay.tres"
const HITS_FOR_ALLOC_CHECK: int = 20
const TELEGRAPH_PEAK: float = 0.7
const LIGHTING_SCENE: String = "res://scenes/systems/lighting.tscn"
## Sweep across the screen edge for the is_on_screen check (m, along the camera's right vector).
const EDGE_SWEEP_HALF_M: float = 20.0
const EDGE_SWEEP_STEP_M: float = 0.25
const SHAKE_WAIT_SEC: float = 0.2
const SLOW_LANDING: float = 1.0
const FAST_LANDING: float = 8.0
const EXPLOSION_SCENE: String = "res://scenes/fx/explosion_burst.tscn"
## Toned-down explosion (follow-up): caps so it cannot grow back over the fire-rain marker.
const EXPLOSION_MAX_AMOUNT: int = 24
const EXPLOSION_MAX_LIFETIME: float = 0.4
const EXPLOSION_MAX_SPEED: float = 3.0
const EXPLOSION_MIN_FALL: float = 8.0
const EXPLOSION_MAX_SPREAD: float = 90.0
const EXPLOSION_MAX_ENERGY: float = 2.0
const EXPLOSION_MAX_RANGE: float = 3.0
const EXPLOSION_MAX_FLASH_SEC: float = 0.2
## Gameplay values the explosion change must not touch (resources/hazards/*.tres).
const FIRE_RAIN_DATA: String = "res://resources/hazards/fire_rain_drop.tres"
const BOMB_DATA: String = "res://resources/hazards/bomb.tres"
const PICKUP_KINDS: Array[StringName] = [&"coin", &"key", &"sword", &"potion"]

var _failures: int = 0
var _flow: Node
var _save: Node
var _hit_stop: Node
var _events: Node
var _juice: JuiceData
var _counts: Dictionary[StringName, int] = {}
var _last_kill: bool = false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_flow = root.get_node("GameFlow")
	_save = root.get_node("SaveGame")
	_hit_stop = root.get_node("HitStop")
	_events = root.get_node("GameEvents")
	_save.save_path = TEST_SAVE
	_cleanup()
	_save.load_game()
	_juice = JuiceData.get_data()

	_test_data()
	_test_single_owner()
	await _test_requests()
	await _test_restore_paths()
	await _test_mutation()
	await _test_emits()
	_test_budgets()
	_test_explosion()
	_test_effects_save()
	await _test_fx_director()
	await _test_effects_switch()
	await _test_boss_hit_stop()
	await _test_menu_toggle()
	await _test_hit_flash()
	await _test_post_fx()
	await _test_shake()
	await _test_quit()

func _test_data() -> void:
	print("juice.tres")
	_check(_juice.validate().is_empty(), "juice.tres has no problems")
	_check(is_equal_approx(_juice.hit_stop_enemy_kill_sec, SHORT_SEC) and is_equal_approx(_juice.hit_stop_boss_hit_sec, SHORT_SEC) \
		and is_equal_approx(_juice.hit_stop_hero_hurt_sec, SHORT_SEC), "hit stops are 0.05 s")
	var broken := JuiceData.new()
	_check(not broken.validate().is_empty() and not broken.hit_stop_ok(), "an empty JuiceData reports problems")

func _test_single_owner() -> void:
	print("HitStop is the only writer of Engine.time_scale")
	var writers: Array[String] = []
	for path in _gd_files(SCRIPTS_DIR):
		if FileAccess.get_file_as_string(path).contains(TIME_SCALE_WRITE):
			writers.append(path)
	_check(writers == [HIT_STOP_PATH], "writers: %s" % [writers])

func _test_requests() -> void:
	print("requests")
	_check(Engine.time_scale == 1.0 and not _hit_stop.is_active(), "starts at exactly 1.0")
	_check(_hit_stop.request(SHORT_SEC), "request accepted")
	_check(is_equal_approx(Engine.time_scale, _juice.hit_stop_time_scale), "slowed to hit_stop_time_scale")
	await _real_wait(SHORT_SEC + MARGIN_SEC)
	_check(Engine.time_scale == 1.0 and not _hit_stop.is_active(), "ends by itself in real time, exactly 1.0")

	_hit_stop.request(SHORT_SEC)
	_hit_stop.request(_juice.hit_stop_max_sec)
	_check(_hit_stop.remaining_sec() > SHORT_SEC, "short then long: the longer end wins")
	_hit_stop.restore()
	_hit_stop.request(_juice.hit_stop_max_sec)
	_hit_stop.request(SHORT_SEC * 0.5)
	_check(_hit_stop.remaining_sec() > SHORT_SEC, "long then short: the end is not shortened")
	await _real_wait(SHORT_SEC + MARGIN_SEC * 0.2)
	_check(_hit_stop.is_active(), "overlap: still active after the short one's end")
	await _real_wait(_juice.hit_stop_max_sec + MARGIN_SEC)
	_check(Engine.time_scale == 1.0, "overlap: restored after the long one's end")

	_hit_stop.request(LONG_REQUEST_SEC)
	_check(_hit_stop.remaining_sec() <= _juice.hit_stop_max_sec, "a long request is clamped to hit_stop_max_sec")
	_hit_stop.restore()
	_check(not _hit_stop.request(0.0) and not _hit_stop.request(-1.0), "zero or negative refused")
	paused = true
	_check(not _hit_stop.request(SHORT_SEC) and Engine.time_scale == 1.0, "refused while paused")
	paused = false

func _test_restore_paths() -> void:
	print("restore paths")
	await _load_level_1()
	var pause_menu: Node = current_scene.find_child("PauseMenu", true, false)
	_check(pause_menu != null, "level_1 has a pause menu")
	if pause_menu != null:
		_hit_stop.request(_juice.hit_stop_max_sec)
		pause_menu.call("set_paused", true)
		_check(Engine.time_scale == 1.0, "pause menu opened -> 1.0 at once")
		pause_menu.call("set_paused", false)

	_hit_stop.request(_juice.hit_stop_max_sec)
	paused = true
	await process_frame
	_check(Engine.time_scale == 1.0, "tree paused by anyone -> 1.0 on the next frame")
	paused = false

	for what in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_FOCUS_OUT,
			Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_hit_stop.request(_juice.hit_stop_max_sec)
		_hit_stop.notification(what)
		_check(Engine.time_scale == 1.0, "notification %d -> 1.0" % what)

	_hit_stop.request(_juice.hit_stop_max_sec)
	root.remove_child(_hit_stop)
	_check(Engine.time_scale == 1.0, "HitStop leaving the tree -> 1.0")
	root.add_child(_hit_stop)

	_hit_stop.request(_juice.hit_stop_max_sec)
	_events.hero_died.emit(Vector3.ZERO)
	_check(Engine.time_scale == 1.0, "hero death -> 1.0")
	_check(not _hit_stop.request(SHORT_SEC), "no new stop in the scene where the hero died")

	_check(_flow.restart_level() == OK, "restart_level")
	_check(Engine.time_scale == 1.0, "restart -> 1.0")
	await _settle()
	_check(_hit_stop.request(SHORT_SEC), "a new scene accepts stops again")
	_check(_flow.restart_level() == OK and Engine.time_scale == 1.0, "restart during a stop -> 1.0 at once")
	await _settle()
	_hit_stop.request(_juice.hit_stop_max_sec)
	_flow.go_to_menu()
	_check(Engine.time_scale == 1.0, "menu during a stop -> 1.0 at once")
	await _settle()
	await _load_level_1()
	_hit_stop.request(_juice.hit_stop_max_sec)
	_flow.go_to_win(0)
	_check(Engine.time_scale == 1.0, "win screen during a stop -> 1.0 at once")
	await _settle()

	# a scene change that skips GameFlow is caught by the per-frame scene check
	_hit_stop.request(_juice.hit_stop_max_sec)
	change_scene_to_file(MENU_SCENE)
	await _settle()
	_check(Engine.time_scale == 1.0, "change_scene_to_file outside GameFlow -> 1.0 within frames")

# GameFlow._change_scene without its HitStop.restore() must fail the check used above
func _test_mutation() -> void:
	print("mutation: _change_scene without HitStop.restore()")
	var source: String = FileAccess.get_file_as_string(GAME_FLOW_PATH)
	var body_start: int = source.find("func _change_scene(")
	var line_at: int = source.find(RESTORE_LINE, body_start)
	_check(body_start != -1 and line_at != -1, "the restore line is inside _change_scene")
	if body_start == -1 or line_at == -1:
		return
	var mutated := GDScript.new()
	mutated.source_code = source.substr(0, line_at) + source.substr(line_at + RESTORE_LINE.length())
	_check(mutated.reload() == OK, "mutated GameFlow compiles")
	var mutant: Node = mutated.new() as Node
	root.add_child(mutant)
	_hit_stop.request(_juice.hit_stop_max_sec)
	mutant.call("_change_scene", MENU_SCENE)
	_check(Engine.time_scale != 1.0, "mutant: still slowed right after the scene change (the check would fail)")
	mutant.queue_free()
	_hit_stop.restore()
	await _settle()

func _test_emits() -> void:
	print("GameEvents emits on level_1")
	# signal -> number of its arguments, dropped by unbind so _count only gets the name
	var arg_counts: Dictionary[StringName, int] = {
		&"enemy_hit": 3, &"enemy_died": 2, &"hero_hurt": 2, &"hero_died": 1, &"hero_landed": 2,
		&"pickup_collected": 2, &"level_won": 1, &"level_lost": 1,
	}
	for signal_name in arg_counts:
		_counts[signal_name] = 0
		_events.connect(signal_name, _count.bind(signal_name).unbind(arg_counts[signal_name]))
	_events.enemy_hit.connect(func(_p: Vector3, _e: Node3D, killed: bool) -> void: _last_kill = killed)
	await _load_level_1()
	var hero: Node3D = get_first_node_in_group("player") as Node3D
	_check(hero != null, "hero present")
	if hero == null:
		return

	hero.global_position += Vector3.UP * DROP_HEIGHT
	_counts[&"hero_landed"] = 0
	for i in LANDING_FRAMES:
		await physics_frame
		if _counts[&"hero_landed"] > 0:
			break
	_check(_counts[&"hero_landed"] == 1, "hero_landed after a drop")

	var coin: Node = get_first_node_in_group("coins")
	if coin != null:
		coin.call("_on_body_entered", hero)
	_check(_counts[&"pickup_collected"] == 1, "pickup_collected for a coin")

	# untyped: Enemy uses autoload names, which a -s script cannot compile against
	var enemy: Node3D = _first_live_enemy()
	_check(enemy != null, "an enemy on level_1")
	if enemy != null:
		enemy.call("hit_by_weapon", (enemy.get_node("Health") as Health).current)
		_check(_counts[&"enemy_hit"] == 1 and _last_kill, "enemy_hit with killed = true")
		_check(_counts[&"enemy_died"] == 1, "enemy_died once")

	var health: Health = hero.get_node("Health") as Health
	health.take_damage(1)
	_check(_counts[&"hero_hurt"] == 1, "hero_hurt")
	current_scene.set("coins_collected", 9999)
	current_scene.call("_on_exit_reached")
	_check(_counts[&"level_won"] == 1, "level_won at the exit")
	# let the level finish its own move to the next scene before replacing it
	await _real_wait(RESULT_WAIT_SEC)
	await _load_level_1()
	(get_first_node_in_group("player").get_node("Health") as Health).kill()
	_check(_counts[&"hero_died"] == 1 and _counts[&"level_lost"] == 1, "hero_died and level_lost")
	await _real_wait(RESULT_WAIT_SEC)
	_flow.go_to_menu()
	await _settle()

func _test_budgets() -> void:
	print("particle budgets")
	_check(_juice.particle_reserved() <= _juice.particle_total_budget,
		"pools reserve %d of %d particles" % [_juice.particle_reserved(), _juice.particle_total_budget])
	_check(_juice.landing_min_impact_speed > 0.0 and _juice.prewarm_frames > 0, "landing threshold and prewarm set")

func _test_explosion() -> void:
	print("explosion burst (both modes)")
	var burst: GPUParticles3D = (load(EXPLOSION_SCENE) as PackedScene).instantiate() as GPUParticles3D
	_check(burst != null, "explosion scene loads")
	if burst == null:
		return
	var material: ParticleProcessMaterial = burst.process_material as ParticleProcessMaterial
	_check(burst.amount <= EXPLOSION_MAX_AMOUNT and burst.lifetime <= EXPLOSION_MAX_LIFETIME,
		"fewer and shorter: %d particles, %.2f s" % [burst.amount, burst.lifetime])
	_check(material != null and material.initial_velocity_max <= EXPLOSION_MAX_SPEED \
		and material.gravity.y <= -EXPLOSION_MIN_FALL and material.spread <= EXPLOSION_MAX_SPREAD,
		"lower: slow, upward cone, falls back fast")
	var light: OmniLight3D = burst.get_node_or_null(^"Flash") as OmniLight3D
	_check(light != null and light.light_energy <= EXPLOSION_MAX_ENERGY and light.omni_range <= EXPLOSION_MAX_RANGE \
		and float(burst.get(&"flash_time")) <= EXPLOSION_MAX_FLASH_SEC, "weaker, shorter flash light")
	burst.free()
	var rain: Resource = load(FIRE_RAIN_DATA)
	_check(rain.get(&"damage") == 1 and is_equal_approx(rain.get(&"speed"), 16.0) \
		and is_equal_approx(rain.get(&"warning_time"), 1.0) and is_equal_approx(rain.get(&"impact_radius"), 1.2),
		"fire-rain damage and timings unchanged")
	var bomb: Resource = load(BOMB_DATA)
	_check(bomb.get(&"damage") == 2 and is_equal_approx(bomb.get(&"fuse_time"), 2.0) \
		and is_equal_approx(bomb.get(&"blast_radius"), 2.5), "bomb damage and timings unchanged")

func _test_effects_save() -> void:
	print("Effects switch in SaveGame")
	_check(_save.VERSION >= _save.EFFECTS_SINCE_VERSION and _save.to_dict().get("effects_enabled") == true,
		"saved since version 2, ON by default")
	_write_save({"version": 1, "player_name": "Old"})
	_save.load_game()
	_check(_save.effects_enabled == true and _save.player_name == "Old", "version-1 save without the field -> ON")
	_write_save({"version": 2, "effects_enabled": false})
	_save.load_game()
	_check(_save.effects_enabled == false, "saved OFF loads OFF")
	_write_save({"version": 2, "effects_enabled": "no"})
	_save.load_game()
	_check(_save.effects_enabled == true, "wrong type -> default ON")
	var seen: Array[bool] = []
	var listener: Callable = func(enabled: bool) -> void: seen.append(enabled)
	_save.effects_enabled_changed.connect(listener)
	_save.set_effects_enabled(false)
	_save.set_effects_enabled(false)
	_save.save_game()
	_check(seen == [false], "set_effects_enabled emits once per change")
	var on_disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	_check(on_disk is Dictionary and (on_disk as Dictionary).get("effects_enabled") == false, "OFF written to disk")
	_save.reset()
	_check(_save.effects_enabled == false, "reset progress keeps the switch")
	_save.effects_enabled_changed.disconnect(listener)
	_save.set_effects_enabled(true)

func _test_fx_director() -> void:
	print("FxDirector pools and prewarm")
	await _load_level_1()
	var fx: Node = current_scene.get_node_or_null(FX_NODE)
	_check(fx != null, "level_1 has an FxDirector")
	if fx == null:
		return
	var bursts: Array = fx.call("all_bursts")
	var expected: int = _juice.pickup_pool + _juice.death_pool + _juice.landing_pool + _juice.hurt_pool + _juice.win_pool
	_check(bursts.size() == expected, "%d pooled bursts" % expected)
	var reserved: int = 0
	for burst in bursts:
		reserved += (burst as GPUParticles3D).amount
	_check(reserved == _juice.particle_reserved(), "amounts come from juice.tres")
	_check(fx.call("is_prewarmed"), "prewarm done within the settle frames")
	_check(fx.call("visible_bursts") == 0, "nothing showing after prewarm")
	_check(fx.find_children("*", "Light3D", true, false).is_empty(), "no light left from the prewarm")

	var hero: Node3D = get_first_node_in_group("player") as Node3D
	var enemy: Node3D = _first_live_enemy()
	var children: int = fx.get_child_count()
	for i in OVERFLOW_BURSTS:
		_events.pickup_collected.emit(hero.global_position, &"coin")
	_check(fx.get_child_count() == children, "%d pickups instantiate nothing" % OVERFLOW_BURSTS)
	_check(fx.call("visible_bursts") == _juice.pickup_pool, "a full pool reuses its bursts")
	var sparkles: Array[Material] = []
	for kind in PICKUP_KINDS:
		_events.pickup_collected.emit(hero.global_position, kind)
		var shown: GPUParticles3D = fx.call("last_fired") as GPUParticles3D
		var color: Color = (shown.process_material as ParticleProcessMaterial).color if shown != null else Color.BLACK
		_check(color.is_equal_approx(_juice.pickup_color(kind)), "%s sparkle has its juice.tres colour" % kind)
		if shown != null and not sparkles.has(shown.process_material):
			sparkles.append(shown.process_material)
	_check(sparkles.size() == mini(PICKUP_KINDS.size(), _juice.pickup_pool), "each sparkle owns its material (no shared tint)")
	_check(not JuiceData.pickup_color_ok(Color(1, 0.1, 0.1)) and JuiceData.pickup_color_ok(_juice.pickup_color_coin),
		"a red sparkle colour is refused")
	_check(fx.get_child_count() == children, "coloured pickups instantiate nothing")

	_hit_stop.restore()
	_events.enemy_hit.emit(enemy.global_position, enemy, false)
	_check(not _hit_stop.is_active(), "an ordinary sword hit does not stop time")
	_events.enemy_died.emit(enemy.global_position, enemy)
	_check(_hit_stop.is_active(), "an enemy kill stops time")
	_hit_stop.restore()
	_events.hero_hurt.emit(hero.global_position, 1)
	_check(_hit_stop.is_active(), "hero hurt stops time")
	_hit_stop.restore()
	var before: int = fx.call("visible_bursts")
	_events.hero_landed.emit(hero.global_position, SLOW_LANDING)
	_check(fx.call("visible_bursts") == before, "a soft landing raises no dust")
	_events.hero_landed.emit(hero.global_position, FAST_LANDING)
	_events.level_won.emit(hero.global_position)
	_check(fx.call("visible_bursts") == before + 2, "hard landing and win burst show")

func _test_effects_switch() -> void:
	print("Effects OFF mid-play")
	var fx: Node = current_scene.get_node(FX_NODE)
	var hero: Node3D = get_first_node_in_group("player") as Node3D
	_events.hero_hurt.emit(hero.global_position, 1)
	_check(_hit_stop.is_active() and fx.call("visible_bursts") > 0, "a stop and bursts are running")
	_save.set_effects_enabled(false)
	_check(Engine.time_scale == 1.0 and not _hit_stop.is_active(), "OFF -> time_scale 1.0 at once")
	_check(fx.call("visible_bursts") == 0, "OFF -> every burst hidden at once")
	_events.hero_hurt.emit(hero.global_position, 1)
	_events.pickup_collected.emit(hero.global_position, &"coin")
	_check(not _hit_stop.request(SHORT_SEC) and not _hit_stop.is_active(), "OFF: no hit stop")
	_check(fx.call("visible_bursts") == 0, "OFF: no bursts")

	_check(_flow.restart_level() == OK, "restart with effects OFF")
	await _settle()
	fx = current_scene.get_node(FX_NODE)
	_check(not fx.call("is_prewarmed"), "OFF at level start: no prewarm")
	hero = get_first_node_in_group("player") as Node3D
	_save.set_effects_enabled(true)
	await _settle()
	_check(fx.call("is_prewarmed") and fx.call("visible_bursts") == 0, "ON mid-level: prewarm runs, then hides")
	_events.pickup_collected.emit(hero.global_position, &"coin")
	_check(fx.call("visible_bursts") == 1, "ON again: bursts play")

func _test_boss_hit_stop() -> void:
	print("boss hit stops time")
	_save.record_level_result(&"level_2", 0, 1.0)
	_check(_flow.start_level(LEVEL_3_INDEX) == OK, "start the boss arena")
	await _settle()
	var boss: Node3D = get_first_node_in_group("boss") as Node3D
	_check(boss != null, "boss present")
	if boss != null:
		_hit_stop.restore()
		_events.enemy_hit.emit(boss.global_position, boss, false)
		_check(_hit_stop.is_active(), "boss hit (not a kill) stops time")
	_hit_stop.restore()
	_flow.go_to_menu()
	await _settle()

func _test_menu_toggle() -> void:
	print("settings toggle")
	change_scene_to_file(MENU_SCENE)
	await _settle()
	var toggle: CheckButton = current_scene.find_child("EffectsToggle", true, false) as CheckButton
	_check(toggle != null, "settings panel has the Effects toggle")
	if toggle == null:
		return
	_check(toggle.button_pressed and toggle.text == tr(&"SETTINGS_EFFECTS_ON"), "shows ON")
	toggle.button_pressed = false
	_check(_save.effects_enabled == false and toggle.text == tr(&"SETTINGS_EFFECTS_OFF"), "unticking turns effects OFF")
	_save.set_effects_enabled(true)
	_check(toggle.button_pressed and toggle.text == tr(&"SETTINGS_EFFECTS_ON"), "a change elsewhere (F4) updates the box")

func _test_hit_flash() -> void:
	print("hit flash and telegraph (shared overlay)")
	await _load_level_1()
	var enemies: Array[Node3D] = []
	for node in get_nodes_in_group("enemy"):
		if node.has_method("get_model_flash"):
			enemies.append(node as Node3D)
	_check(enemies.size() >= 2, "level_1 has at least two real enemies")
	if enemies.size() < 2:
		return
	var a: Node3D = enemies[0]
	var b: Node3D = enemies[1]
	var flash_a: Node = a.call("get_model_flash")
	var flash_b: Node = b.call("get_model_flash")
	_check(not flash_a.call("is_overlay_attached"), "idle after prewarm: no overlay attached")

	_events.enemy_hit.emit(a.global_position, a, false)
	_events.enemy_hit.emit(b.global_position, b, false)
	var shared: Material = load(OVERLAY_MATERIAL) as Material
	var mesh_a: GeometryInstance3D = a.get_node("Visual").find_children("*", "MeshInstance3D", true, false)[0]
	var mesh_b: GeometryInstance3D = b.get_node("Visual").find_children("*", "MeshInstance3D", true, false)[0]
	_check(shared != null and mesh_a.material_overlay == shared and mesh_b.material_overlay == shared,
		"both enemies draw the one shared overlay material")
	_check(is_equal_approx(flash_a.call("flash_amount"), _juice.hit_flash_peak), "a hit flashes at hit_flash_peak")

	var resources_before: float = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	for i in HITS_FOR_ALLOC_CHECK:
		_events.enemy_hit.emit(a.global_position, a, false)
	_check(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT) == resources_before,
		"%d hits create no material or mesh" % HITS_FOR_ALLOC_CHECK)

	flash_a.call("play", Color.RED, TELEGRAPH_PEAK, 0.0)
	await process_frame
	await process_frame
	_check(is_equal_approx(flash_a.call("telegraph_amount"), TELEGRAPH_PEAK), "telegraph at its peak")
	_events.enemy_hit.emit(a.global_position, a, false)
	_check(is_equal_approx(flash_a.call("telegraph_amount"), TELEGRAPH_PEAK) and flash_a.call("flash_amount") > 0.0,
		"a hit during the wind-up keeps the telegraph")
	_save.set_effects_enabled(false)
	_check(flash_a.call("flash_amount") == 0.0 and flash_b.call("flash_amount") == 0.0, "OFF clears every hit flash at once")
	_check(is_equal_approx(flash_a.call("telegraph_amount"), TELEGRAPH_PEAK) and flash_a.call("is_overlay_attached"),
		"OFF keeps the telegraph (gameplay)")
	_events.enemy_hit.emit(b.global_position, b, false)
	_check(flash_b.call("flash_amount") == 0.0, "OFF: hits do not flash")
	_save.set_effects_enabled(true)
	flash_a.call("stop")
	_check(not flash_a.call("is_overlay_attached"), "telegraph over, no flash: overlay detached")
	_events.enemy_hit.emit(b.global_position, b, false)
	await _real_wait(_juice.hit_flash_sec + MARGIN_SEC)
	_check(flash_b.call("flash_amount") == 0.0 and not flash_b.call("is_overlay_attached"), "the flash fades and detaches")
	_flow.go_to_menu()
	await _settle()

func _test_post_fx() -> void:
	print("post-processing and vignette")
	await _load_level_1()
	var post: Node = current_scene.get_node(FX_NODE).call("get_post_fx")
	var world: WorldEnvironment = current_scene.find_children("*", "WorldEnvironment", true, false)[0]
	var lighting: Node = (load(LIGHTING_SCENE) as PackedScene).instantiate()
	var pristine: Environment = (lighting.get_node("WorldEnvironment") as WorldEnvironment).environment
	lighting.free()
	_check(post != null and post.call("is_applied"), "Effects ON: the juiced Environment is in use")
	_check(is_equal_approx(world.environment.glow_hdr_threshold, _juice.glow_hdr_threshold)
		and world.environment.adjustment_enabled
		and is_equal_approx(world.environment.adjustment_saturation, _juice.adjustment_saturation)
		and world.environment.tonemap_mode == _juice.tonemap_mode, "glow, adjustments and tonemap from juice.tres")
	_check(not pristine.adjustment_enabled, "the shared lighting.tscn Environment itself is untouched")
	var vignette: CanvasLayer = post.call("get_vignette")
	var hud: CanvasLayer = current_scene.get_node("HUD") as CanvasLayer
	_check(vignette != null and vignette.visible and vignette.layer < hud.layer, "vignette shown, under the HUD layer")
	var shade: ColorRect = vignette.get_node("Shade") as ColorRect
	_check(shade.mouse_filter == Control.MOUSE_FILTER_IGNORE, "vignette ignores touches")
	_save.set_effects_enabled(false)
	_check(world.environment == pristine or (not world.environment.adjustment_enabled
		and world.environment.glow_hdr_threshold == pristine.glow_hdr_threshold
		and world.environment.glow_intensity == pristine.glow_intensity
		and world.environment.tonemap_mode == pristine.tonemap_mode), "OFF: the pre-assignment Environment is back")
	_check(not post.call("is_applied") and not vignette.visible, "OFF: no juiced look, no vignette")
	_save.set_effects_enabled(true)
	_check(post.call("is_applied") and vignette.visible, "ON again: look and vignette back")

func _test_shake() -> void:
	print("camera shake")
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	var rig: Node3D = camera.get_parent() as Node3D
	var hero: Node3D = get_first_node_in_group("player") as Node3D
	_check(rig.has_method("add_trauma"), "the camera's parent is the CameraRig")
	rig.call("clear_shake")
	var rotation_before: Vector3 = camera.global_rotation
	_events.hero_hurt.emit(hero.global_position, 1)
	_check(is_equal_approx(rig.call("get_trauma"), _juice.shake_trauma_hero_hurt), "hero hurt adds its trauma")
	await process_frame
	await process_frame
	_check(camera.h_offset != 0.0 or camera.v_offset != 0.0, "the camera offset moves")
	_check(camera.global_rotation.is_equal_approx(rotation_before), "rotation untouched (input reads it)")
	_hit_stop.restore()
	rig.call("clear_shake")
	rig.call("add_trauma", 1.0)
	_hit_stop.request(_juice.hit_stop_max_sec)
	await _real_wait(SHAKE_WAIT_SEC)
	_check(rig.call("get_trauma") < 1.0 - _juice.shake_decay_per_sec * SHAKE_WAIT_SEC * 0.5,
		"trauma decays in real time during a hit stop")
	_hit_stop.restore()
	paused = true
	await process_frame
	_check(camera.h_offset == 0.0 and camera.v_offset == 0.0 and rig.call("get_trauma") == 0.0, "pause clears the shake")
	paused = false
	rig.call("add_trauma", 1.0)
	await process_frame
	_save.set_effects_enabled(false)
	_check(camera.h_offset == 0.0 and camera.v_offset == 0.0 and rig.call("get_trauma") == 0.0, "OFF clears the shake at once")
	rig.call("add_trauma", 1.0)
	_check(rig.call("get_trauma") == 0.0, "OFF: no new shake")
	_save.set_effects_enabled(true)

	var enemy: Node3D = _first_live_enemy()
	enemy.set_physics_process(false)
	var right: Vector3 = camera.global_basis.x
	var flips: int = 0
	var steps: int = int(EDGE_SWEEP_HALF_M * 2.0 / EDGE_SWEEP_STEP_M)
	for i in steps + 1:
		enemy.global_position = hero.global_position + right * (-EDGE_SWEEP_HALF_M + EDGE_SWEEP_STEP_M * i)
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		var calm: bool = enemy.call("is_on_screen")
		camera.h_offset = _juice.shake_max_offset_m
		camera.v_offset = -_juice.shake_max_offset_m
		if enemy.call("is_on_screen") != calm:
			flips += 1
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	_check(flips == 0, "is_on_screen() is the same with the largest shake (%d positions across both edges)" % (steps + 1))
	_flow.go_to_menu()
	await _settle()

func _write_save(data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		_check(false, "cannot write %s" % TEST_SAVE)
		return
	file.store_string(JSON.stringify(data))
	file.close()

func _test_quit() -> void:
	print("quit_game (last: it ends the run)")
	var code: int = 1 if _failures > 0 else 0
	_hit_stop.request(_juice.hit_stop_max_sec)
	_flow.quit_game(code)
	var ok: bool = Engine.time_scale == 1.0
	_check(ok, "quit_game -> 1.0 at once")
	print("Juice tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	if not ok:
		# ends the main loop before GameFlow's own quit(code) can report success
		quit(1)

func _count(signal_name: StringName) -> void:
	_counts[signal_name] += 1

func _load_level_1() -> void:
	_check(_flow.start_level(0) == OK, "start level_1")
	await _settle()

func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame

# wall-clock seconds, like HitStop: a SceneTreeTimer counts frame delta, which right after start-up
# can jump far ahead of real time; plus one frame, since a stop ends on HitStop's next _process
func _real_wait(seconds: float) -> void:
	var end_usec: int = Time.get_ticks_usec() + int(seconds * USEC_PER_SEC)
	while Time.get_ticks_usec() < end_usec:
		await process_frame
	await process_frame

# group "enemy" also holds static props (scenes/props/enemy.tscn): take one with Health
func _first_live_enemy() -> Node3D:
	for node in get_nodes_in_group("enemy"):
		if node.has_method("hit_by_weapon") and node.get_node_or_null("Health") is Health:
			return node as Node3D
	return null

func _gd_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		_check(false, "cannot open %s" % dir_path)
		return found
	for file in dir.get_files():
		if file.get_extension() == "gd":
			found.append(dir_path.path_join(file))
	for sub in dir.get_directories():
		found.append_array(_gd_files(dir_path.path_join(sub)))
	return found

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _cleanup() -> void:
	for path in [TEST_SAVE, TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
