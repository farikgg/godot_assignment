extends RefCounted
## Shared by the chapter tests (test_chapter_2.gd, test_chapter_3.gd): loads a level of the
## catalog, checks what every level needs, and plays jumps with real input events.
##   var walker = preload("res://tests/level_walker.gd").new(self)
## Every check returns [ok: bool, label: String]; the test counts the failures itself.

const SETTLE_FRAMES: int = 20
## Longest a single hop may take before it counts as a fall.
const HOP_TIMEOUT_FRAMES: int = 240
## Height tolerance of a landing.
const LAND_TOLERANCE: float = 0.15
const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]

var tree: SceneTree
## World direction (x, z) -> the move actions that run that way under the default camera.
var _combos: Array = []

func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree

func load_level(path: String) -> Node:
	tree.root.get_node("GameFlow").register_level(path)
	tree.change_scene_to_file(path)
	for i in SETTLE_FRAMES:
		await tree.physics_frame
	return tree.current_scene

## Loads the level and returns the checks every level of a chapter must pass: in the catalog with
## that chapter, all spawns made, a sword, gold for the exit (or a boss named `boss_key`).
func level_checks(path: String, chapter: int, boss_key: StringName) -> Array:
	var checks: Array = []
	var level: Node = await load_level(path)
	var data: LevelData = level.get("data")
	checks.append([data != null and data.chapter == chapter, "in the catalog, chapter %d" % chapter])
	if data == null:
		return checks
	var spawned: int = 0
	for enemy in tree.get_nodes_in_group("enemy"):
		if enemy is Enemy:
			spawned += 1
	checks.append([spawned == data.enemy_spawns.size(), "%d enemies spawned from LevelData" % spawned])
	if data.goal == LevelData.Goal.EXIT:
		checks.append([level.get("coins_total") >= data.coins_required,
			"gold %d >= required %d" % [level.get("coins_total"), data.coins_required]])
		checks.append([tree.get_nodes_in_group("exit").size() == 1, "one exit"])
	else:
		var bosses: Array[Node] = tree.get_nodes_in_group("boss")
		checks.append([bosses.size() == 1 and (bosses[0] as Boss).display_name_key == boss_key,
			"the boss, named %s" % boss_key])
	checks.append([tree.get_nodes_in_group("weapon_pickup").size() == 1, "a sword to find"])
	var hero: Node3D = tree.get_first_node_in_group("player")
	checks.append([hero != null and hero.global_position.y > 0.0, "hero stands on the floor"])
	return checks

## Loads a level, removes the enemies and hazard spawners, gives the hero 99 hearts and, the first
## time, finds which move actions run along each world direction.
func prepare(path: String) -> CharacterBody3D:
	var level: Node = await load_level(path)
	for enemy in tree.get_nodes_in_group("enemy"):
		enemy.queue_free()
	for child in level.get_children():
		if child.get(&"data") is SpawnerData:
			child.queue_free()
	var hero: CharacterBody3D = tree.get_first_node_in_group("player")
	(hero.get_node("Health") as Health).setup(99, 0.0)
	await tree.physics_frame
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
	var origin: Vector3 = hero.global_position
	for pair in pairs:
		place(hero, origin)
		await tree.physics_frame
		press(pair, true)
		for i in 12:
			await tree.physics_frame
		var v := Vector2(hero.velocity.x, hero.velocity.z)
		press(pair, false)
		_combos.append([v.normalized(), pair])
		for i in 10:
			await tree.physics_frame

func _actions_for(direction: Vector2) -> Array:
	var best: Array = []
	var best_dot: float = -2.0
	for combo in _combos:
		var dot: float = (combo[0] as Vector2).dot(direction.normalized())
		if dot > best_dot:
			best_dot = dot
			best = combo[1]
	return best

func place(hero: CharacterBody3D, at: Vector3) -> void:
	hero.global_position = at
	hero.velocity = Vector3.ZERO

func press(actions: Array, pressed: bool) -> void:
	for action in actions:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		event.strength = 1.0 if pressed else 0.0
		Input.parse_input_event(event)

## Runs from `from` along `direction`, jumps after `jump_at` metres (negative = no jump), lets go
## of the stick after `release_at` metres; ok when the hero comes to rest inside `area` (x/z
## rectangle) at the floor height `floor_y`.
func hop(hero: CharacterBody3D, label: String, from: Vector3, direction: Vector2, jump_at: float,
		release_at: float, area: Rect2, floor_y: float) -> Array:
	place(hero, from)
	for i in 6:
		await tree.physics_frame
	var actions: Array = _actions_for(direction)
	var start := Vector2(from.x, from.z)
	var jumped: bool = jump_at < 0.0
	var holding: bool = true
	var airborne_seen: bool = false
	press(actions, true)
	for i in HOP_TIMEOUT_FRAMES:
		await tree.physics_frame
		var travelled: float = (Vector2(hero.global_position.x, hero.global_position.z) - start).dot(direction.normalized())
		if not jumped and travelled >= jump_at:
			press([&"jump"], true)
			await tree.physics_frame
			press([&"jump"], false)
			jumped = true
		if holding and travelled >= release_at:
			press(actions, false)
			holding = false
		if not hero.is_on_floor():
			airborne_seen = true
		if not holding and hero.is_on_floor() and hero.velocity.length() < 0.05:
			break
		if hero.global_position.y < -3.0:
			break
	if holding:
		press(actions, false)
	var at := Vector2(hero.global_position.x, hero.global_position.z)
	var ok: bool = area.has_point(at) and absf(hero.global_position.y - floor_y) < LAND_TOLERANCE
	if jump_at >= 0.0:
		ok = ok and airborne_seen
	for i in 4:
		await tree.physics_frame
	return [ok, "%s: ends at (%.2f, %.2f, %.2f)" % [label, hero.global_position.x, hero.global_position.y, hero.global_position.z]]
