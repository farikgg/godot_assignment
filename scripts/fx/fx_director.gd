class_name FxDirector
extends Node3D
## Per-level effects (Level adds one): listens to GameEvents, plays pooled particle bursts and asks
## HitStop for the stops the design allows (enemy kill, boss hit, hero hurt; never a plain hit).
## Every pool is built once at level start (JuiceData amount × pool), so a burst never instantiates
## a node; a full pool reuses its oldest burst. Prewarm fires every burst, and one of each older
## particle scene, under the hero's spawn for a few frames so the first real one compiles nothing.
## Kills, boss hits and hero hurt also shake the camera (CameraRig trauma); PostFx (a child) owns the
## glow, colour adjustments, tonemap and vignette.
## Sword hits flash the enemy white through its ModelFlash (shared overlay shader); the prewarm also
## attaches that overlay, invisible, to every enemy for a few frames.
## Follows SaveGame.effects_enabled at once: OFF hides every running burst and hit flash and plays
## nothing; the wind-up telegraph is gameplay and stays in both modes.
## Bursts use mix blending with colours <= 1 (no bloom) and no red, which stays for telegraphs.
## The pickup sparkle takes its colour per kind from JuiceData (coin, key, sword, potion).

# loaded when the pools are built: a missing scene turns that burst off with an error instead of
# stopping the script from compiling
const PICKUP_SCENE: String = "res://scenes/fx/pickup_sparkle.tscn"
const DEATH_SCENE: String = "res://scenes/fx/death_puff.tscn"
const LANDING_SCENE: String = "res://scenes/fx/landing_dust.tscn"
const HURT_SCENE: String = "res://scenes/fx/hurt_flecks.tscn"
const WIN_SCENE: String = "res://scenes/fx/win_burst.tscn"
## Particle scenes from before the juice pass (spawned by Slash, projectiles, bombs, rocks).
const LEGACY_SCENES: Array[String] = [
	"res://scenes/fx/hit_sparks.tscn",
	"res://scenes/fx/dust_puff.tscn",
	"res://scenes/fx/explosion_burst.tscn",
]

## Bursts of one kind, fired round-robin (the next one is the oldest).
class Pool:
	var items: Array[GPUParticles3D] = []
	var height: float = 0.0
	var _next: int = 0

	func peek() -> GPUParticles3D:
		return items[_next]

	func take() -> GPUParticles3D:
		var item: GPUParticles3D = items[_next]
		_next = (_next + 1) % items.size()
		return item

var _data: JuiceData
var _pickup: Pool
var _death: Pool
var _landing: Pool
var _hurt: Pool
var _win: Pool
var _pools: Array[Pool] = []
var _prewarmed: bool = false
var _prewarm_frames_left: int = 0
# bursts still showing the prewarm (a real burst fired meanwhile is taken out)
var _prewarm_items: Array[GPUParticles3D] = []
var _prewarm_legacy: Array[Node] = []
var _prewarm_enemies: Array[Enemy] = []
# enemies flashed since the last OFF (dead ones leave group "enemy" but may still be flashing)
var _flashed: Array[Enemy] = []
var _post: PostFx
var _last_fired: GPUParticles3D

func _ready() -> void:
	_data = JuiceData.get_data()
	_pickup = _build_pool(PICKUP_SCENE, _data.pickup_amount, _data.pickup_pool, _data.pickup_height)
	# one process material per sparkle, made here once: the colour changes per pickup kind
	for item in _pickup.items:
		if item.process_material != null:
			item.process_material = item.process_material.duplicate()
	_death = _build_pool(DEATH_SCENE, _data.death_amount, _data.death_pool, _data.death_height)
	_landing = _build_pool(LANDING_SCENE, _data.landing_amount, _data.landing_pool, 0.0)
	_hurt = _build_pool(HURT_SCENE, _data.hurt_amount, _data.hurt_pool, _data.hurt_height)
	_win = _build_pool(WIN_SCENE, _data.win_amount, _data.win_pool, _data.win_height)
	var events: GameEventBus = GameEventBus.get_bus()
	events.enemy_hit.connect(_on_enemy_hit)
	events.enemy_died.connect(_on_enemy_died)
	events.hero_hurt.connect(_on_hero_hurt)
	events.hero_landed.connect(_on_hero_landed)
	events.pickup_collected.connect(_on_pickup_collected)
	events.level_won.connect(_on_level_won)
	SaveGame.effects_enabled_changed.connect(_on_effects_enabled_changed)
	_post = PostFx.new()
	_post.name = "PostFx"
	_post.search_root = get_parent()
	add_child(_post)
	# deferred: the level places the hero (and spawns its content) in its own _ready
	_on_effects_enabled_changed.call_deferred(SaveGame.effects_enabled)

func is_enabled() -> bool:
	return SaveGame.effects_enabled

func is_prewarmed() -> bool:
	return _prewarmed and _prewarm_frames_left == 0

## Every pooled burst (tests, the overlay's particle count).
func all_bursts() -> Array[GPUParticles3D]:
	var result: Array[GPUParticles3D] = []
	for pool in _pools:
		result.append_array(pool.items)
	return result

## The burst fired most recently (tests).
func last_fired() -> GPUParticles3D:
	return _last_fired

## Bursts that are showing right now.
func visible_bursts() -> int:
	var count: int = 0
	for item in all_bursts():
		if item.visible:
			count += 1
	return count

func _process(_delta: float) -> void:
	if _prewarm_frames_left <= 0:
		return
	_prewarm_frames_left -= 1
	if _prewarm_frames_left == 0:
		_end_prewarm()

# --- events ----------------------------------------------------------------------------------

func _on_enemy_hit(_position: Vector3, enemy: Enemy, killed: bool) -> void:
	if not is_enabled() or not is_instance_valid(enemy):
		return
	enemy.play_hit_flash()
	if not _flashed.has(enemy):
		_flashed.append(enemy)
	# the kill itself is handled by enemy_died; an ordinary sword hit never stops time
	if not killed and enemy is Boss:
		HitStop.request(_data.hit_stop_boss_hit_sec)
		_shake(_data.shake_trauma_boss_hit)

func _on_enemy_died(position: Vector3, _enemy: Enemy) -> void:
	if not is_enabled():
		return
	_fire(_death, position)
	HitStop.request(_data.hit_stop_enemy_kill_sec)
	_shake(_data.shake_trauma_enemy_kill)

func _on_hero_hurt(position: Vector3, _amount: int) -> void:
	if not is_enabled():
		return
	_fire(_hurt, position)
	HitStop.request(_data.hit_stop_hero_hurt_sec)
	_shake(_data.shake_trauma_hero_hurt)
	if _post != null:
		_post.pulse_vignette(Color(0.92, 0.10, 0.10), 0.52, 0.36)

func _on_hero_landed(position: Vector3, impact_speed: float) -> void:
	if is_enabled() and impact_speed >= _data.landing_min_impact_speed:
		_fire(_landing, position)

func _on_pickup_collected(position: Vector3, kind: StringName) -> void:
	if not is_enabled() or _pickup.items.is_empty():
		return
	# the item that fires next gets the colour; its own material copy, so live sparkles keep theirs
	var material: ParticleProcessMaterial = _pickup.peek().process_material as ParticleProcessMaterial
	if material != null:
		material.color = _data.pickup_color(kind)
	_fire(_pickup, position)
	if _post != null and (kind == &"key" or kind == &"sword"):
		_post.pulse_vignette(Color(0.98, 0.80, 0.25), 0.30, 0.34)

func _on_level_won(position: Vector3) -> void:
	if is_enabled():
		_fire(_win, position)

func _on_effects_enabled_changed(enabled: bool) -> void:
	if not is_inside_tree():
		return
	if enabled:
		if not _prewarmed:
			_start_prewarm()
		return
	# OFF: nothing of ours stays on screen; the prewarm, if running, ends now as well
	for item in all_bursts():
		item.emitting = false
		item.visible = false
	_prewarm_items.clear()
	_free_legacy()
	_end_enemy_prewarm()
	for enemy in _flashed:
		if is_instance_valid(enemy):
			enemy.clear_hit_flash()
	_flashed.clear()

## The level's PostFx (tests).
func get_post_fx() -> PostFx:
	return _post

func _shake(trauma: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var rig: CameraRig = camera.get_parent() as CameraRig if camera != null else null
	if rig != null:
		rig.add_trauma(trauma)

# --- pools -----------------------------------------------------------------------------------

func _build_pool(path: String, amount: int, size: int, height: float) -> Pool:
	var pool := Pool.new()
	pool.height = height
	_pools.append(pool)
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		push_error("FxDirector: %s is missing or not a scene, that burst is off" % path)
		return pool
	for i in maxi(size, 0):
		var item: GPUParticles3D = scene.instantiate() as GPUParticles3D
		if item == null:
			push_error("FxDirector: %s is not a GPUParticles3D" % scene.resource_path)
			break
		# amount before entering the tree: the particle buffer is allocated once, here
		item.amount = maxi(amount, 1)
		item.one_shot = true
		item.emitting = false
		item.visible = false
		# world-space particles, placed per burst
		item.top_level = true
		item.finished.connect(_on_burst_finished.bind(item))
		add_child(item)
		pool.items.append(item)
	return pool

func _fire(pool: Pool, position: Vector3) -> void:
	if pool.items.is_empty():
		return
	var item: GPUParticles3D = pool.take()
	_last_fired = item
	_prewarm_items.erase(item)
	item.global_position = position + Vector3.UP * pool.height
	item.visible = true
	item.restart()

func _on_burst_finished(item: GPUParticles3D) -> void:
	item.visible = false

# --- prewarm ---------------------------------------------------------------------------------

func _start_prewarm() -> void:
	_prewarmed = true
	var hero: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	var anchor: Vector3 = (hero.global_position if hero != null else global_position) \
		+ Vector3.DOWN * _data.prewarm_depth
	for item in all_bursts():
		item.global_position = anchor
		item.visible = true
		item.restart()
		_prewarm_items.append(item)
	for path in LEGACY_SCENES:
		var scene: PackedScene = load(path) as PackedScene
		var legacy: Node3D = scene.instantiate() as Node3D if scene != null else null
		if legacy == null:
			push_error("FxDirector: %s is missing or not a Node3D scene" % path)
			continue
		# no flash: a light under the floor could still reach a wall
		for light in legacy.find_children("*", "Light3D", true, false):
			(light as Light3D).visible = false
		add_child(legacy)
		legacy.global_position = anchor
		_prewarm_legacy.append(legacy)
	# the overlay at alpha 0 on the real (skinned) enemy meshes: invisible, but drawn
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy: Enemy = node as Enemy
		if enemy != null:
			enemy.get_model_flash().set_prewarming(true)
			_prewarm_enemies.append(enemy)
	_prewarm_frames_left = _data.prewarm_frames

func _end_prewarm() -> void:
	for item in _prewarm_items:
		item.emitting = false
		item.visible = false
	_prewarm_items.clear()
	_free_legacy()
	_end_enemy_prewarm()

func _end_enemy_prewarm() -> void:
	for enemy in _prewarm_enemies:
		if is_instance_valid(enemy):
			enemy.get_model_flash().set_prewarming(false)
	_prewarm_enemies.clear()

func _free_legacy() -> void:
	for legacy in _prewarm_legacy:
		# they also free themselves when their burst ends
		if is_instance_valid(legacy):
			legacy.queue_free()
	_prewarm_legacy.clear()
