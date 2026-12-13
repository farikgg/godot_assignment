extends SceneTree
## Headless check of chapter 2 (the forest, levels 4-6) and of chapters in general:
##   Godot --headless --path . -s res://tests/test_chapter_2.gd
## Catalog chapters, unlocking across a chapter, the chapter switch of the level select, every
## forest level loading with its spawns, and every jump of levels 4-5 made with real input
## (enemies removed first). Uses user://test_chapter_2_save.json; the real save is not touched.

const TEST_PATH: String = "user://test_chapter_2_save.json"
const LEVEL_SELECT_SCENE: String = "res://scenes/ui/level_select.tscn"
const SETTLE_FRAMES: int = 20
## Longest a single hop may take before it counts as a fall.
const HOP_TIMEOUT_FRAMES: int = 240
## Height tolerance of a landing (the floor tops sit at 0.1, the deck at 1.1, pillar 2 at 0.7).
const LAND_TOLERANCE: float = 0.15
const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]

var _failures: int = 0
var _save: Node
var _flow: Node
## World direction (x, z) -> the move actions that run that way under the default camera.
var _combos: Array = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_flow = root.get_node("GameFlow")
	_save.save_path = TEST_PATH
	_cleanup()
	_save.load_game()

	_test_catalog()
	_test_unlock()
	await _test_level_select()
	await _test_levels_load()
	await _test_hops_level_4()
	await _test_hops_level_5()

	print("Chapter 2 tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	_flow.go_to_menu()
	await process_frame
	root.get_node("MusicPlayer").stop_all()
	_flow.stop_all_sounds()
	await create_timer(0.2).timeout
	_cleanup()
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _cleanup() -> void:
	for path in [TEST_PATH, TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

# --- catalog and save --------------------------------------------------------------------------

func _test_catalog() -> void:
	print("catalog chapters")
	var catalog: LevelCatalog = _flow.catalog
	_check(catalog.validate().is_empty(), "catalog has no problems %s" % ", ".join(catalog.validate()))
	_check(catalog.chapter_count() == 2, "two chapters")
	_check(catalog.indices_in_chapter(1) == [0, 1, 2], "chapter 1 = levels 1-3")
	_check(catalog.indices_in_chapter(2) == [3, 4, 5], "chapter 2 = levels 4-6")
	_check(catalog.chapter_title(2) == "CHAPTER_2_TITLE" and catalog.chapter_title(3) == "", "chapter titles")
	_check(not catalog.ends_run(_flow.get_level(&"level_2")), "level_2 goes on to the arena")
	_check(catalog.ends_run(_flow.get_level(&"level_3_boss")), "the dungeon arena still ends its run")
	_check(not catalog.ends_run(_flow.get_level(&"level_4")) and not catalog.ends_run(_flow.get_level(&"level_5")), "levels 4 and 5 go on")
	_check(catalog.ends_run(_flow.get_level(&"level_6_boss")), "the forest glade ends its run")
	_check(_flow.default_unlocked_level_ids() == [&"level_1"], "the forest is not open from the start")

	# a broken chapter setup is reported
	var broken := LevelCatalog.new()
	var level := LevelData.new()
	level.id = &"x"
	level.scene_path = "res://scenes/levels/level_1.tscn"
	level.unlocked_by_default = true
	level.chapter = 2
	broken.levels = [level]
	broken.chapter_titles = PackedStringArray(["ONLY_ONE"])
	var problems: PackedStringArray = broken.validate()
	_check(problems.size() == 2, "chapter without a title and empty chapter 1 are reported (%s)" % ", ".join(problems))

func _test_unlock() -> void:
	print("unlocking across chapters")
	_check(not _save.is_level_unlocked(&"level_4"), "level_4 locked on a new save")
	_check(_flow.start_level(3) == ERR_UNAUTHORIZED, "start_level refuses the locked forest")
	_save.record_level_result(&"level_3_boss", 4, 60.0)
	_check(_save.is_level_unlocked(&"level_4"), "beating the dungeon guardian opens level_4")
	_check(not _save.is_level_unlocked(&"level_5"), "level_5 stays locked")
	_flow.register_level("res://scenes/levels/level_3_boss.tscn")
	_check(_flow.is_last_level(), "the arena is still the last level of its run")
	_flow.register_level("res://scenes/levels/level_4.tscn")
	_check(not _flow.is_last_level(), "level_4 is not the last level")
	_flow.current_index = -1

func _test_level_select() -> void:
	print("level select chapters")
	var panel: Control = (load(LEVEL_SELECT_SCENE) as PackedScene).instantiate()
	root.add_child(panel)
	await process_frame
	_save.reset()
	panel.call("open")
	await process_frame
	var list: Node = panel.get_node("%LevelList")
	var prev: Button = panel.get_node("%PrevChapterButton")
	var next: Button = panel.get_node("%NextChapterButton")
	_check(next.visible and prev.visible, "chapter arrows shown with two chapters")
	_check(panel.get("chapter") == 1 and list.get_child_count() == 3, "a new save opens chapter 1 with 3 levels")
	_check(prev.disabled and not next.disabled, "only the forward arrow works in chapter 1")
	next.pressed.emit()
	await process_frame
	_check(panel.get("chapter") == 2 and list.get_child_count() == 3, "the arrow shows chapter 2 with 3 levels")
	_check(next.disabled and not prev.disabled, "only the back arrow works in chapter 2")
	var all_locked: bool = true
	for button in list.get_children():
		all_locked = all_locked and (button as Button).disabled
	_check(all_locked, "chapter 2 is locked on a new save")
	_check((panel.get_node("%TitleLabel") as Label).text == "CHAPTER_2_TITLE", "the heading is the chapter's name")
	panel.call("close")
	_save.record_level_result(&"level_3_boss", 4, 60.0)
	panel.call("open")
	await process_frame
	_check(panel.get("chapter") == 2, "after the dungeon the panel opens on the forest")
	_check(not (list.get_child(0) as Button).disabled and (list.get_child(1) as Button).disabled, "level_4 open, level_5 locked")
	panel.queue_free()
	await process_frame
	_save.reset()

# --- the levels --------------------------------------------------------------------------------

func _load(path: String) -> Node:
	_flow.register_level(path)
	change_scene_to_file(path)
	for i in SETTLE_FRAMES:
		await physics_frame
	return current_scene

func _test_levels_load() -> void:
	for path in ["res://scenes/levels/level_4.tscn", "res://scenes/levels/level_5.tscn", "res://scenes/levels/level_6_boss.tscn"]:
		print(path)
		var level: Node = await _load(path)
		var data: LevelData = level.get("data")
		_check(data != null and data.chapter == 2, "in the catalog, chapter 2")
		var spawned: int = 0
		for enemy in get_nodes_in_group("enemy"):
			if enemy is Enemy:
				spawned += 1
		_check(spawned == data.enemy_spawns.size(), "%d enemies spawned from LevelData" % spawned)
		if data.goal == LevelData.Goal.EXIT:
			_check(level.get("coins_total") >= data.coins_required,
				"gold %d >= required %d" % [level.get("coins_total"), data.coins_required])
			_check(get_nodes_in_group("exit").size() == 1, "one exit")
		else:
			var bosses: Array[Node] = get_nodes_in_group("boss")
			_check(bosses.size() == 1 and (bosses[0] as Boss).display_name_key == &"BOSS_FOREST_NAME", "the forest boss with its own name")
		_check(get_nodes_in_group("weapon_pickup").size() == 1, "a sword to find")
		var hero: Node3D = get_first_node_in_group("player")
		_check(hero != null and hero.global_position.y > 0.0, "hero stands on the floor")

# --- jumps with real input ---------------------------------------------------------------------

## Loads a level, removes the enemies and hazards, finds which move actions run along +X, -X, +Z, -Z.
func _prepare(path: String) -> CharacterBody3D:
	var level: Node = await _load(path)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	for child in level.get_children():
		if child.get(&"data") is SpawnerData:
			child.queue_free()
	var hero: CharacterBody3D = get_first_node_in_group("player")
	(hero.get_node("Health") as Health).setup(99, 0.0)
	await physics_frame
	if _combos.is_empty():
		await _calibrate(hero)
	return hero

func _calibrate(hero: CharacterBody3D) -> void:
	var pairs: Array = []
	for a in MOVE_ACTIONS:
		pairs.append([a])
	for a in [&"move_left", &"move_right"]:
		for b in [&"move_forward", &"move_back"]:
			pairs.append([a, b])
	for pair in pairs:
		_place(hero, Vector3(0, 0.1, 0))
		await physics_frame
		_press(pair, true)
		for i in 12:
			await physics_frame
		var v := Vector2(hero.velocity.x, hero.velocity.z)
		_press(pair, false)
		_combos.append([v.normalized(), pair])
	for i in 10:
		await physics_frame

func _actions_for(direction: Vector2) -> Array:
	var best: Array = []
	var best_dot: float = -2.0
	for combo in _combos:
		var dot: float = (combo[0] as Vector2).dot(direction.normalized())
		if dot > best_dot:
			best_dot = dot
			best = combo[1]
	return best

func _place(hero: CharacterBody3D, at: Vector3) -> void:
	hero.global_position = at
	hero.velocity = Vector3.ZERO

func _press(actions: Array, pressed: bool) -> void:
	for action in actions:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		event.strength = 1.0 if pressed else 0.0
		Input.parse_input_event(event)

## Runs from `from` along `direction`, jumps after `jump_at` metres (negative = no jump), lets go
## of the stick after `release_at` metres and checks the hero comes to rest inside `area`
## (x/z rectangle) at the floor height `floor_y`.
func _hop(hero: CharacterBody3D, label: String, from: Vector3, direction: Vector2, jump_at: float,
		release_at: float, area: Rect2, floor_y: float) -> void:
	_place(hero, from)
	for i in 6:
		await physics_frame
	var actions: Array = _actions_for(direction)
	var start := Vector2(from.x, from.z)
	var jumped: bool = jump_at < 0.0
	var holding: bool = true
	var airborne_seen: bool = false
	_press(actions, true)
	for i in HOP_TIMEOUT_FRAMES:
		await physics_frame
		var travelled: float = (Vector2(hero.global_position.x, hero.global_position.z) - start).dot(direction.normalized())
		if not jumped and travelled >= jump_at:
			_press([&"jump"], true)
			await physics_frame
			_press([&"jump"], false)
			jumped = true
		if holding and travelled >= release_at:
			_press(actions, false)
			holding = false
		if not hero.is_on_floor():
			airborne_seen = true
		if not holding and hero.is_on_floor() and hero.velocity.length() < 0.05:
			break
		if hero.global_position.y < -3.0:
			break
	if holding:
		_press(actions, false)
	var at := Vector2(hero.global_position.x, hero.global_position.z)
	var ok: bool = area.has_point(at) and absf(hero.global_position.y - floor_y) < LAND_TOLERANCE
	if jump_at >= 0.0:
		ok = ok and airborne_seen
	_check(ok, "%s: ends at (%.2f, %.2f, %.2f)" % [label, hero.global_position.x, hero.global_position.y, hero.global_position.z])
	for i in 4:
		await physics_frame

func _test_hops_level_4() -> void:
	print("level_4 jumps")
	var hero: CharacterBody3D = await _prepare("res://scenes/levels/level_4.tscn")
	var east := Vector2(1, 0)
	await _hop(hero, "start -> orc meadow", Vector3(1, 0.1, 0), east, 2.6, 7.2, Rect2(6.5, -4, 9, 8), 0.1)
	await _hop(hero, "orc meadow -> bridge -> clearing (walk)", Vector3(13, 0.1, 0), east, -1.0, 12.0, Rect2(22.5, -5, 11, 10), 0.1)
	await _hop(hero, "clearing -> lookout deck", Vector3(26, 0.1, 0.6), Vector2(0, -1), 1.4, 3.3, Rect2(24.7, -4.3, 2.6, 2.6), 1.1)
	await _hop(hero, "clearing -> pillar 1", Vector3(31.5, 0.1, 1), east, 1.8, 3.6, Rect2(34.5, 0, 2, 2), 0.1)
	await _hop(hero, "pillar 1 -> pillar 2 (up)", Vector3(35.2, 0.1, 0.5), east, 1.0, 2.9, Rect2(37.5, -1, 2, 2), 0.7)
	await _hop(hero, "pillar 2 -> pillar 3", Vector3(38.2, 0.7, -0.4), east, 1.1, 2.9, Rect2(40.5, -2, 2, 2), 0.1)
	await _hop(hero, "pillar 3 -> exit meadow", Vector3(41.2, 0.1, -0.5), east, 1.1, 2.8, Rect2(43, -4, 8, 8), 0.1)

func _test_hops_level_5() -> void:
	print("level_5 paths")
	var hero: CharacterBody3D = await _prepare("res://scenes/levels/level_5.tscn")
	var body: Node3D = current_scene.get_node("MovingPlatform/Body")
	while body.global_position.x > 5.2:
		await physics_frame
	await _hop(hero, "start -> moving platform", Vector3(2.5, 0.1, 0), Vector2(1, 0), -1.0, 2.2, Rect2(3.5, -1, 4, 2), 0.1)
	while body.global_position.x < 8.8:
		await physics_frame
	await _hop(hero, "moving platform -> camp", Vector3(hero.global_position.x, 0.1, 0), Vector2(1, 0), -1.0, 3.0, Rect2(10, -6, 12, 12), 0.1)
	# before the key deck: the key lies there and picking it up opens the gate
	await _hop(hero, "the closed gate stops the hero", Vector3(16, 0.1, -4), Vector2(0, -1), -1.0, 8.0, Rect2(15, -9.4, 2, 4), 0.1)
	await _hop(hero, "camp -> key deck (takes the key)", Vector3(20, 0.1, 0.4), Vector2(0, 1), 1.3, 3.4, Rect2(18.7, 2.7, 2.6, 2.6), 1.1)
	_check(current_scene.get("has_key"), "the key on the deck is picked up")
	for i in 90:
		await physics_frame
	await _hop(hero, "open gate -> clearing", Vector3(16, 0.1, -4), Vector2(0, -1), -1.0, 12.0, Rect2(10, -25, 12, 12), 0.1)
	await _hop(hero, "clearing -> bridge -> exit meadow (walk)", Vector3(20, 0.1, -19), Vector2(1, 0), -1.0, 10.5, Rect2(29, -22.5, 7, 7), 0.1)
