class_name Level
extends Node3D
## Shared logic of every level: spawns its enemies and cave-in from the LevelData, gold, key and
## gate, HUD, exit (or boss) to the next level, death and restart.

const MESSAGE_DURATION: float = 2.0
const TITLE_DURATION: float = 2.5
## Toast texts are translation keys, translated with tr() when shown.
const LEVEL_DONE_KEY: StringName = &"MSG_LEVEL_DONE"
const WIN_KEY: StringName = &"WIN_TITLE"
const GATE_OPEN_KEY: StringName = &"MSG_GATE_OPEN"
const GATE_CLOSED_KEY: StringName = &"MSG_GATE_CLOSED"
const EXIT_OPEN_KEY: StringName = &"MSG_EXIT_OPEN"
const GAME_OVER_KEY: StringName = &"MSG_GAME_OVER"
## The sword hint names the controls the player actually has (see uses_touch_controls()).
const SWORD_TOUCH_KEY: StringName = &"MSG_SWORD_TOUCH"
## A template: {keys} becomes the attack bindings the player has now ("J or Left click").
const SWORD_KEYS_KEY: StringName = &"MSG_SWORD_KEYS"
const ATTACK_ACTION: StringName = &"attack"
const SWORD_HINT_DURATION: float = 3.0
const RESTART_DELAY: float = 1.5
## Pause between reaching the exit and loading the next level, so the toast can be read.
const EXIT_DELAY: float = 1.5
const BOSS_AWAKE_KEY: StringName = &"MSG_BOSS_AWAKE"
const BOSS_ENRAGED_KEY: StringName = &"MSG_BOSS_ENRAGED"
const BOSS_DEFEATED_KEY: StringName = &"MSG_BOSS_DEFEATED"
const NEED_GOLD_KEY: StringName = &"MSG_NEED_GOLD"
const CAM_FPS_KEY: StringName = &"MSG_CAM_FPS"
const CAM_DEFAULT_KEY: StringName = &"MSG_CAM_DEFAULT"
const STORY_DELAY: float = 0.35
const STORY_DURATION: float = 6.8
const STORY_BEATS: Dictionary[StringName, Array] = {
	&"level_1": [&"STORY_CH1_TITLE", &"STORY_CH1"],
	&"level_3_boss": [&"STORY_CH1_BOSS_TITLE", &"STORY_CH1_BOSS"],
	&"level_4": [&"STORY_CH2_TITLE", &"STORY_CH2"],
	&"level_6_boss": [&"STORY_CH2_BOSS_TITLE", &"STORY_CH2_BOSS"],
	&"level_7": [&"STORY_CH3_TITLE", &"STORY_CH3"],
	&"level_9_boss": [&"STORY_CH3_BOSS_TITLE", &"STORY_CH3_BOSS"],
}
const SPAWNER_SCENE: PackedScene = preload("res://scenes/systems/spawner.tscn")
## Spawned enemies go under this node when the scene has it (level 1 bakes navigation from it).
const ENEMIES_NODE: NodePath = ^"Enemies"
const FX_DIRECTOR_NODE: NodePath = ^"FxDirector"

## Played when the exit is reached and when the boss falls.
@export var win_sound: AudioStream
## Played when the hero dies, before the restart.
@export var lose_sound: AudioStream

@onready var hud: Hud = $HUD

var coins_collected: int = 0
var coins_total: int = 0
var has_key: bool = false
var _has_won: bool = false
var _game_over: bool = false
var _exit_was_ready: bool = false
## Seconds played in this attempt; stops at the win and while the game is paused.
var elapsed_sec: float = 0.0
## This level's LevelData; null for a scene that is not in the catalog (nothing is spawned).
var data: LevelData

func _ready() -> void:
	assert(hud != null, "Level needs a HUD instance (scenes/ui/hud.tscn)")
	GameFlow.register_level(scene_file_path)
	data = GameFlow.current_level()
	if data == null:
		push_warning("Level: %s is not in the level catalog, no enemies are spawned" % scene_file_path)
	else:
		_spawn_content()
	_add_fx_director()
	_add_node_pool()
	var chapter: int = data.chapter if data != null else 1
	MusicPlayer.play_level(data != null and data.goal == LevelData.Goal.BOSS, chapter)
	AdService.set_screen(AdPolicy.Screen.LEVEL)
	hud.apply_chapter_theme(chapter)
	_apply_pause_theme(chapter)
	hud.set_player_name(Profile.player_name)
	var rig: CameraRig = find_child("CameraPivot", true, false) as CameraRig
	if rig != null:
		rig.set_chapter_mode(chapter, data != null and data.goal == LevelData.Goal.BOSS)
		hud.set_first_person(rig.is_first_person())
		hud.camera_mode_pressed.connect(rig.toggle_first_person)
		rig.mode_changed.connect(_on_camera_mode_changed)

	# the score is gold, not coins: each coin is worth its PickupData.value
	for coin in get_tree().get_nodes_in_group("coins"):
		if coin.has_signal("collected") and coin.has_method("get_value"):
			coins_total += coin.call("get_value") as int
			coin.connect("collected", _on_coin_collected)
	if data != null and data.goal == LevelData.Goal.EXIT and data.coins_required > coins_total:
		push_error("Level %s: coins_required %d but the coins are worth %d, the exit can never open"
			% [data.id, data.coins_required, coins_total])

	for key in get_tree().get_nodes_in_group("key"):
		if key.has_signal("collected"):
			key.connect("collected", _on_key_collected)

	for exit_node in get_tree().get_nodes_in_group("exit"):
		if exit_node.has_signal("reached") and not exit_node.is_connected("reached", _on_exit_reached):
			exit_node.connect("reached", _on_exit_reached)

	for pickup in get_tree().get_nodes_in_group("weapon_pickup"):
		if pickup.has_signal("picked_up"):
			pickup.connect("picked_up", _on_weapon_picked_up)

	for hint in get_tree().get_nodes_in_group("gate_hint"):
		if hint is Area3D:
			(hint as Area3D).body_entered.connect(_on_gate_hint_body_entered)

	var health: Health = _find_player_health()
	if health != null:
		health.changed.connect(hud.set_hearts)
		health.died.connect(_on_player_died)
		hud.set_hearts(health.current, health.max_hp)

	for boss in get_tree().get_nodes_in_group("boss"):
		_connect_boss(boss as Boss)

	hud.set_coins(coins_collected, coins_total)
	hud.set_key(has_key)
	_refresh_exit_state(false)
	# the title lives in the level's LevelData (resources/levels/)
	if data != null and not data.title.is_empty():
		hud.show_message(tr(data.title), TITLE_DURATION)
	if data != null and STORY_BEATS.has(data.id):
		var beat: Array = STORY_BEATS[data.id]
		_schedule_story_banner(beat[0] as StringName, beat[1] as StringName)

# --- spawning from LevelData ----------------------------------------------------------------

func _spawn_content() -> void:
	var parent: Node3D = get_node_or_null(ENEMIES_NODE) as Node3D
	if parent == null:
		parent = self
	for spawn in data.enemy_spawns:
		if spawn != null:
			_spawn_enemy(spawn, parent)
	if data.spawner != null:
		_spawn_cave_in()
	# a goal the scene cannot satisfy would leave the level unwinnable: say so loudly
	match data.goal:
		LevelData.Goal.BOSS:
			if get_tree().get_nodes_in_group("boss").is_empty():
				push_error("Level %s: goal BOSS, but no boss was spawned" % data.id)
		LevelData.Goal.EXIT:
			if get_tree().get_nodes_in_group("exit").is_empty():
				push_error("Level %s: goal EXIT, but the scene has no exit" % data.id)

# particles and hit stops of this level; a scene may also place its own FxDirector node
func _add_fx_director() -> void:
	if get_node_or_null(FX_DIRECTOR_NODE) != null:
		return
	var director := FxDirector.new()
	director.name = String(FX_DIRECTOR_NODE)
	add_child(director)

# reusable shots, fire-rain drops and telegraph markers of this level
func _add_node_pool() -> void:
	if NodePool.find(get_tree()) == null:
		add_child(NodePool.new())

func _spawn_enemy(spawn: EnemySpawn, parent: Node3D) -> void:
	var problems: PackedStringArray = spawn.validate()
	var marker: Marker3D = _find_marker(spawn.marker)
	if marker == null:
		problems.append("no Marker3D named '%s' in the scene" % spawn.marker)
	if not problems.is_empty():
		push_error("Level %s: enemy spawn skipped: %s" % [data.id, ", ".join(problems)])
		return
	var node: Node = spawn.scene.instantiate()
	var enemy: Enemy = node as Enemy
	if enemy == null:
		push_error("Level %s: %s is not an Enemy, skipped" % [data.id, spawn.scene.resource_path])
		node.free()
		return
	# set before add_child: the enemy reads them in its _ready
	enemy.data = spawn.data
	enemy.start_yaw_degrees = spawn.start_yaw_degrees
	if enemy is Minion:
		(enemy as Minion).patrol_offset = spawn.patrol_offset
	enemy.position = parent.to_local(marker.global_position)
	parent.add_child(enemy, true)

func _spawn_cave_in() -> void:
	var marker: Marker3D = _find_marker(data.spawner_marker)
	if marker == null:
		push_error("Level %s: no Marker3D named '%s' for the cave-in" % [data.id, data.spawner_marker])
		return
	var spawner: Node3D = SPAWNER_SCENE.instantiate() as Node3D
	spawner.set(&"data", data.spawner)
	spawner.position = to_local(marker.global_position)
	add_child(spawner, true)

func _find_marker(marker_name: StringName) -> Marker3D:
	if marker_name == &"":
		return null
	var found: Array[Node] = find_children(String(marker_name), "Marker3D", true, false)
	return found[0] as Marker3D if not found.is_empty() else null

func _process(delta: float) -> void:
	if not _has_won and not _game_over:
		elapsed_sec += delta

func _on_coin_collected(value: int) -> void:
	coins_collected += value
	hud.set_coins(coins_collected, coins_total)
	_refresh_exit_state(true)

func _on_key_collected() -> void:
	has_key = true
	hud.set_key(true)
	get_tree().call_group("locked_gate", "open")
	_show_timed(tr(GATE_OPEN_KEY))
	_refresh_exit_state(true)

func _apply_pause_theme(chapter: int) -> void:
	var pause_menu: Node = find_child("PauseMenu", true, false)
	if pause_menu != null and pause_menu.has_method("apply_chapter_theme"):
		pause_menu.call("apply_chapter_theme", chapter)

func _on_camera_mode_changed(mode: CameraRig.Mode) -> void:
	var is_fps: bool = mode == CameraRig.Mode.FIRST_PERSON
	hud.set_first_person(is_fps)
	_show_timed(tr(CAM_FPS_KEY if is_fps else CAM_DEFAULT_KEY))

func _is_exit_ready() -> bool:
	var required: int = data.coins_required if data != null else 0
	var gold_ok: bool = coins_collected >= required
	var gate_ok: bool = has_key or get_tree().get_nodes_in_group("locked_gate").is_empty()
	return gold_ok and gate_ok

func _refresh_exit_state(announce_open: bool) -> void:
	var required: int = data.coins_required if data != null else 0
	hud.set_gold_ready(coins_collected >= required)
	var ready: bool = _is_exit_ready()
	for exit_node in get_tree().get_nodes_in_group("exit"):
		if exit_node.has_method("set_unlocked"):
			exit_node.call("set_unlocked", ready)
	if announce_open and ready and not _exit_was_ready:
		_show_timed(tr(EXIT_OPEN_KEY))
	_exit_was_ready = ready

func _on_gate_hint_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and not has_key and not _has_won:
		_show_timed(tr(GATE_CLOSED_KEY))

func _on_weapon_picked_up() -> void:
	if not _has_won and not _game_over:
		hud.show_message(sword_hint_text(), SWORD_HINT_DURATION)

## Touch text on phones and real touch screens, keyboard / mouse text elsewhere.
static func sword_hint_key() -> StringName:
	return SWORD_TOUCH_KEY if uses_touch_controls() else SWORD_KEYS_KEY

## The hint as shown: the touch text, or the keys text naming the current attack bindings.
static func sword_hint_text() -> String:
	if sword_hint_key() == SWORD_TOUCH_KEY:
		return TranslationServer.translate(SWORD_TOUCH_KEY)
	return sword_keys_text()

## The keyboard / mouse hint with the attack bindings InputBindings holds now (keys and mouse
## buttons only; gamepad buttons are not stored there).
static func sword_keys_text() -> String:
	return TranslationServer.translate(SWORD_KEYS_KEY).format(
		{"keys": BindingLabels.join(InputBindings.get_slots(ATTACK_ACTION))})

# the project emulates touch from the mouse, and then a desktop reports a touch screen too
static func uses_touch_controls() -> bool:
	return OS.has_feature("mobile") or (DisplayServer.is_touchscreen_available()
		and not Input.is_emulating_touch_from_mouse())

func _find_player_health() -> Health:
	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null:
		push_error("Level: no node in group \"player\"")
		return null
	var health: Health = player.get_node_or_null("Health") as Health
	if health == null:
		push_error("Level: player has no Health child")
	return health

# the arena: HP bar on the HUD, toasts for the phases, the win screen after the defeat
func _connect_boss(boss: Boss) -> void:
	if boss == null:
		return
	hud.show_boss_bar(boss.display_name_key, boss.health.current, boss.health.max_hp)
	boss.health.changed.connect(hud.set_boss_hp)
	boss.awakened.connect(_show_timed_key.bind(BOSS_AWAKE_KEY))
	boss.enraged.connect(_show_timed_key.bind(BOSS_ENRAGED_KEY))
	boss.enraged.connect(hud.pulse_boss_enraged)
	boss.died.connect(_on_boss_died)
	boss.defeated.connect(_on_boss_defeated)

func _on_boss_died() -> void:
	if _game_over:
		return
	# the hero can no longer lose: nothing restarts the level from here
	_has_won = true
	hud.hide_story()
	GameEventBus.get_bus().level_won.emit(_hero_position())
	Sfx.play(win_sound, self)
	hud.show_message(tr(BOSS_DEFEATED_KEY))

func _on_boss_defeated() -> void:
	if _game_over:
		return
	_record_result()
	GameFlow.go_to_win(coins_collected)

func _on_player_died() -> void:
	if _game_over or _has_won:
		return
	_game_over = true
	hud.hide_story()
	GameEventBus.get_bus().level_lost.emit(_hero_position())
	Sfx.play(lose_sound, self)
	hud.show_message(tr(GAME_OVER_KEY))
	# process_always = false: the countdown waits while the game is paused
	await get_tree().create_timer(RESTART_DELAY, false).timeout
	GameFlow.restart_level()

func _on_exit_reached() -> void:
	# after the exit is reached it is inert, so re-entering can't trigger the move twice
	if _has_won or _game_over:
		return
	var required: int = data.coins_required if data != null else 0
	if coins_collected < required:
		_show_timed(tr(NEED_GOLD_KEY) % [coins_collected, required])
		return
	_has_won = true
	hud.hide_story()
	GameEventBus.get_bus().level_won.emit(_hero_position())
	Sfx.play(win_sound, self)
	hud.show_message(tr(WIN_KEY if GameFlow.is_last_level() else LEVEL_DONE_KEY))
	await get_tree().create_timer(EXIT_DELAY, false).timeout
	_record_result()
	GameFlow.next_level(coins_collected)

# where effects for the level result play; the level origin when there is no hero
func _hero_position() -> Vector3:
	var hero: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	return hero.global_position if hero != null else global_position

# a level opened with F6 that is not in GameFlow's list has no id and records nothing
func _record_result() -> void:
	var level_id: StringName = GameFlow.current_level_id()
	if level_id != &"":
		SaveGame.record_level_result(level_id, coins_collected, elapsed_sec)

## Short hint toast for props (e.g. MSG_FULL_HEALTH from a potion); `text` is already translated.
func show_hint(text: String) -> void:
	_show_timed(text)

# translated when the signal fires, not when it was connected
func _show_timed_key(key: StringName) -> void:
	_show_timed(tr(key))

# short-lived hint; never covers the exit / game-over text
func _show_timed(text: String) -> void:
	if not _has_won and not _game_over:
		hud.show_message(text, MESSAGE_DURATION)

func _schedule_story_banner(title_key: StringName, body_key: StringName) -> void:
	var timer: SceneTreeTimer = get_tree().create_timer(STORY_DELAY, false)
	timer.timeout.connect(func() -> void:
		if not is_inside_tree() or _has_won or _game_over:
			return
		var title: String = tr(title_key)
		var body: String = tr(body_key).format({"name": Profile.player_name})
		hud.show_story(title, body, STORY_DURATION)
	)
