extends SceneTree
## Headless check of chapter 3 (the castle, levels 7-9):
##   Godot --headless --path . -s res://tests/test_chapter_3.gd
## The chapter in the catalog and the level select, the forest boss unlocking the castle, every
## castle level loading with its spawns, the ballista standing still, and every jump and path of
## levels 7-8 made with real input (enemies removed first; tests/level_walker.gd).
## Uses user://test_chapter_3_save.json; the real save is not touched.

const TEST_PATH: String = "user://test_chapter_3_save.json"
const LEVEL_SELECT_SCENE: String = "res://scenes/ui/level_select.tscn"
const LevelWalker = preload("res://tests/level_walker.gd")

var _failures: int = 0
var _save: Node
var _flow: Node
var _walker: LevelWalker

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_flow = root.get_node("GameFlow")
	_save.save_path = TEST_PATH
	_cleanup()
	_save.load_game()
	_walker = LevelWalker.new(self)

	_test_catalog()
	await _test_level_select()
	await _test_levels_load()
	await _test_ballista()
	await _test_hops_level_7()
	await _test_hops_level_8()

	print("Chapter 3 tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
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

func _check_all(results: Array) -> void:
	for result in results:
		_check(result[0], result[1])

func _cleanup() -> void:
	for path in [TEST_PATH, TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _test_catalog() -> void:
	print("catalog, chapter 3")
	var catalog: LevelCatalog = _flow.catalog
	_check(catalog.validate().is_empty(), "catalog has no problems %s" % ", ".join(catalog.validate()))
	_check(catalog.chapter_count() == 3, "three chapters")
	_check(catalog.indices_in_chapter(3) == [6, 7, 8], "chapter 3 = levels 7-9")
	_check(catalog.chapter_title(3) == "CHAPTER_3_TITLE", "chapter 3 title")
	_check(_flow.get_level(&"level_6_boss").next_level_id == &"level_7", "the forest boss leads on to level_7")
	_check(catalog.ends_run(_flow.get_level(&"level_6_boss")), "the forest run still ends on the win screen")
	_check(not catalog.ends_run(_flow.get_level(&"level_7")) and not catalog.ends_run(_flow.get_level(&"level_8")), "levels 7 and 8 go on")
	_check(catalog.ends_run(_flow.get_level(&"level_9_boss")), "the throne court ends its run")
	_check(not _save.is_level_unlocked(&"level_7"), "level_7 locked on a new save")
	_save.record_level_result(&"level_6_boss", 4, 60.0)
	_check(_save.is_level_unlocked(&"level_7") and not _save.is_level_unlocked(&"level_8"), "beating the forest boss opens level_7 only")
	_save.reset()

func _test_level_select() -> void:
	print("level select, chapter 3")
	var panel: Control = (load(LEVEL_SELECT_SCENE) as PackedScene).instantiate()
	root.add_child(panel)
	await process_frame
	_save.record_level_result(&"level_6_boss", 4, 60.0)
	panel.call("open")
	await process_frame
	var list: Node = panel.get_node("%LevelList")
	var prev: Button = panel.get_node("%PrevChapterButton")
	var next: Button = panel.get_node("%NextChapterButton")
	_check(panel.get("chapter") == 3 and list.get_child_count() == 3, "opens on the castle with 3 levels")
	_check(next.disabled and not prev.disabled, "the castle is the last chapter")
	_check((panel.get_node("%TitleLabel") as Label).text == "CHAPTER_3_TITLE", "the heading is the castle's name")
	_check(not (list.get_child(0) as Button).disabled and (list.get_child(1) as Button).disabled, "level_7 open, level_8 locked")
	prev.pressed.emit()
	await process_frame
	_check(panel.get("chapter") == 2, "the back arrow goes to the forest")
	panel.queue_free()
	await process_frame
	_save.reset()

func _test_levels_load() -> void:
	for path in ["res://scenes/levels/level_7.tscn", "res://scenes/levels/level_8.tscn", "res://scenes/levels/level_9_boss.tscn"]:
		print(path)
		_check_all(await _walker.level_checks(path, 3, &"BOSS_CASTLE_NAME"))

func _test_ballista() -> void:
	print("ballista")
	await _walker.load_level("res://scenes/levels/level_7.tscn")
	var ballista: Node3D = null
	for enemy in get_nodes_in_group("enemy"):
		if enemy is Shooter and (enemy as Shooter).stats.display_name == "Баллиста":
			ballista = enemy
	_check(ballista != null, "the ballista is on level_7")
	if ballista == null:
		return
	var start: Vector3 = ballista.global_position
	var hero: CharacterBody3D = get_first_node_in_group("player")
	(hero.get_node("Health") as Health).setup(99, 0.0)
	# right next to it: a skeleton archer would back away, the ballista stays where it is
	_walker.place(hero, start + Vector3(-1.2, 0, 0))
	for i in 120:
		await physics_frame
	var moved: float = Vector2(ballista.global_position.x - start.x, ballista.global_position.z - start.z).length()
	_check(moved < 0.05, "the ballista does not move (%.2f m)" % moved)

func _hop(hero: CharacterBody3D, label: String, from: Vector3, direction: Vector2, jump_at: float,
		release_at: float, area: Rect2, floor_y: float) -> void:
	_check_all([await _walker.hop(hero, label, from, direction, jump_at, release_at, area, floor_y)])

func _test_hops_level_7() -> void:
	print("level_7 jumps")
	var hero: CharacterBody3D = await _walker.prepare("res://scenes/levels/level_7.tscn")
	var east := Vector2(1, 0)
	await _hop(hero, "bank -> bridge -> gate yard (walk)", Vector3(2, 0.1, 0), east, -1.0, 11.0, Rect2(12, -5, 12, 10), 0.1)
	await _hop(hero, "gate yard -> step (up)", Vector3(22, 0.1, 0), east, 1.4, 2.8, Rect2(24, -2, 2, 4), 0.6)
	await _hop(hero, "step -> terrace (up)", Vector3(24.6, 0.6, 0), east, 0.8, 2.4, Rect2(26, -4, 10, 8), 1.1)
	await _hop(hero, "terrace -> pillar 1 (down)", Vector3(34, 1.1, 0.3), east, 1.4, 3.6, Rect2(37, -1, 2, 2), 0.6)
	await _hop(hero, "pillar 1 -> pillar 2 (up)", Vector3(37.6, 0.6, 0.5), east, 1.0, 2.9, Rect2(40, 0, 2, 2), 1.1)
	await _hop(hero, "pillar 2 -> pillar 3 (down)", Vector3(40.6, 1.1, 0.4), east, 1.0, 2.9, Rect2(43, -1, 2, 2), 0.6)
	await _hop(hero, "pillar 3 -> exit yard", Vector3(43.6, 0.6, 0.2), east, 1.0, 2.8, Rect2(46, -3.5, 7, 7), 0.1)

func _test_hops_level_8() -> void:
	print("level_8 paths")
	var hero: CharacterBody3D = await _walker.prepare("res://scenes/levels/level_8.tscn")
	var body: Node3D = current_scene.get_node("MovingPlatform/Body")
	while body.global_position.x > 5.2:
		await physics_frame
	await _hop(hero, "start -> moving platform", Vector3(2.5, 0.1, 0), Vector2(1, 0), -1.0, 2.2, Rect2(3.5, -1, 4, 2), 0.1)
	while body.global_position.x < 8.8:
		await physics_frame
	await _hop(hero, "moving platform -> courtyard", Vector3(hero.global_position.x, 0.1, 0), Vector2(1, 0), -1.0, 3.0, Rect2(10, -6, 14, 12), 0.1)
	# before the key block: picking the key up opens the gate
	await _hop(hero, "the closed gate stops the hero", Vector3(17, 0.1, -3), Vector2(0, -1), -1.0, 8.0, Rect2(16, -9.4, 2, 6), 0.1)
	await _hop(hero, "courtyard -> key block (takes the key)", Vector3(22, 0.1, 0.8), Vector2(0, 1), 1.2, 3.0, Rect2(21, 3, 2, 2), 1.0)
	_check(current_scene.get("has_key"), "the key on the block is picked up")
	for i in 90:
		await physics_frame
	await _hop(hero, "open gate -> inner yard", Vector3(17, 0.1, -3), Vector2(0, -1), -1.0, 12.0, Rect2(11, -25, 12, 12), 0.1)
	await _hop(hero, "inner yard -> bridge -> exit yard (walk)", Vector3(21, 0.1, -19), Vector2(1, 0), -1.0, 11.5, Rect2(30, -22.5, 7, 7), 0.1)
