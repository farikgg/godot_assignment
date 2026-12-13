class_name Boss
extends Enemy
## Arena guardian. Stands in the middle and cycles IDLE → TELEGRAPH → ATTACK → REST → IDLE;
## attacks alternate between a fan of fireballs and fire rain around the hero.
## At half HP it enrages: more projectiles, shorter telegraph and rest.
## Every state change goes through _change_state(); every delay is the pausable StateTimer.

signal awakened
signal enraged
## Emitted defeat_delay seconds after death; the level then opens the win screen.
signal defeated

enum State { IDLE, TELEGRAPH, ATTACK, REST, DEAD }
enum Attack { FAN, RAIN }

## Default translation key of the name on the HUD boss bar (the dungeon guardian).
const DISPLAY_NAME: StringName = &"BOSS_NAME"
## ATTACK lasts this long after the last fan volley, so the last balls leave the muzzle first.
const FAN_ATTACK_TAIL: float = 0.3  # s
## Random turn of each rain spot around the ring, so the pattern never repeats exactly.
const RAIN_ANGLE_JITTER: float = 0.3  # rad
const REPOSITION_TIME: float = 0.35
const REPOSITION_ARC_HEIGHT: float = 1.1
const REPOSITION_MIN_HERO_DIST: float = 2.6
const REPOSITION_MIN_STEP_DIST: float = 2.0
const REPOSITION_MIN_RADIUS: float = 2.4
const REPOSITION_ATTEMPTS: int = 12
const REPOSITION_CLEARANCE_RADIUS: float = 0.95
const CHIEFTAIN_SNIPER_COUNT: int = 3
const CHIEFTAIN_SNIPER_SPREAD_DEG: float = 22.0
const VAMPIRE_RING_COUNT: int = 8
const VAMPIRE_ENRAGED_RING_COUNT: int = 12

@export_group("Archetype")
## 0 = Dungeon Guardian (Fan + Rain), 1 = Forest Chieftain (Arrow Bursts + Leap), 2 = Castle Vampire (Ring Nova + Enraged Blink).
@export_enum("Guardian", "Chieftain", "Vampire") var boss_archetype: int = 0
@export var reposition_radius: float = 4.6

@export_group("")
@export var fireball_scene: PackedScene
@export var rain_drop_scene: PackedScene

@export_group("Timing")
@export var defeat_delay: float = 2.0

@export_group("Look")
## Translation key of the name on the HUD boss bar (each chapter's boss has its own).
@export var display_name_key: StringName = DISPLAY_NAME
@export var tint: Color = Color(0.55, 0.12, 0.1, 1.0)
@export var aura_color: Color = Color(1.0, 0.2, 0.08, 1.0)
@export var anim_telegraph: StringName = &"crouch"
## Roar on waking up and on every wind-up.
@export var roar_sound: AudioStream
## One whoosh per fan volley and per rain call.
@export var fireball_sound: AudioStream
## Phase 2 starts (played with the MSG_BOSS_ENRAGED toast).
@export var enraged_sound: AudioStream

@onready var _state_timer: Timer = $StateTimer
@onready var _muzzle: Marker3D = $Visual/Muzzle
@onready var _aura_light: OmniLight3D = $AuraLight
@onready var _aura_ring: MeshInstance3D = $AuraRing
@onready var _telegraph_sfx: AudioStreamPlayer3D = $TelegraphSfx

## `data` as BossData (set in _apply_data).
var stats: BossData
var state: State = State.IDLE
var _awake: bool = false
var _enraged: bool = false
var _hero_dead: bool = false
var _next_attack: Attack = Attack.FAN
var _hero_start: Vector3 = Vector3.ZERO
var _spawn_center: Vector3 = Vector3.ZERO
var _cycles_done: int = 0
var _ring_material: StandardMaterial3D
var _aura_tween: Tween
var _move_tween: Tween
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	super._ready()
	if not is_configured():
		return
	add_to_group("boss")
	_spawn_center = global_position
	_rng.randomize()
	if fireball_scene == null or rain_drop_scene == null:
		push_error("Boss: fireball_scene or rain_drop_scene is not set")
	_tint_model()
	_ring_material = (_aura_ring.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	_aura_ring.material_override = _ring_material
	_telegraph_sfx.stream = roar_sound
	Sfx.setup_3d(_telegraph_sfx)
	_state_timer.one_shot = true
	_state_timer.timeout.connect(_on_state_timeout)
	var hero: Node3D = get_hero()
	if hero != null:
		_hero_start = hero.global_position
		var hero_health: Health = hero.get_node_or_null("Health") as Health
		if hero_health != null:
			hero_health.died.connect(_on_hero_died)
	_set_aura(0.5)
	get_tree().create_timer(stats.wake_delay, false).timeout.connect(awaken)

func is_awake() -> bool:
	return _awake

func _shows_hp_bar() -> bool:
	return false

func is_enraged() -> bool:
	return _enraged

## Projectiles per fan volley in the current phase.
func current_fan_count() -> int:
	return stats.enraged_fan_count if _enraged else stats.fan_count

func current_rain_count() -> int:
	return stats.enraged_rain_count if _enraged else stats.rain_count

## Starts the fight (once).
func awaken() -> void:
	if _awake or _dead or not is_inside_tree():
		return
	_awake = true
	_telegraph_sfx.play()
	awakened.emit()
	_change_state(State.IDLE)

func hit_by_weapon(damage: int = 1) -> void:
	super.hit_by_weapon(damage)
	awaken()

func _think(delta: float) -> void:
	desired_velocity = Vector3.ZERO
	var hero: Node3D = get_live_hero()
	if hero == null:
		return
	if not _awake and hero.global_position.distance_to(_hero_start) > stats.wake_distance:
		awaken()
	if state == State.IDLE or state == State.TELEGRAPH:
		face_towards(hero.global_position, delta)

func _change_state(next: State) -> void:
	state = next
	_state_timer.stop()
	match next:
		State.IDLE:
			play_anim(anim_idle)
			_set_aura(1.0)
			if boss_archetype == 1 and _awake and _cycles_done > 0 and not _hero_dead:
				_reposition_in_arena(false)
			# with the hero dead the boss stays idle: no timer, no more attacks
			if not _hero_dead:
				_state_timer.start(stats.idle_time)
		State.TELEGRAPH:
			restart_anim(anim_telegraph)
			_set_aura(4.0)
			if boss_archetype == 2 and _enraged and not _hero_dead:
				_reposition_in_arena(true)
			_telegraph_sfx.play()
			_state_timer.start(stats.telegraph_time * _time_scale())
		State.ATTACK:
			restart_anim(anim_attack)
			_set_aura(2.0)
			_state_timer.start(_start_attack())
		State.REST:
			play_anim(anim_idle)
			# dim glow: the window to strike back
			_set_aura(0.2)
			_state_timer.start(stats.rest_time * _time_scale())
		State.DEAD:
			if _move_tween != null and _move_tween.is_valid():
				_move_tween.kill()
			visual.position.y = 0.0
			visual.scale = Vector3.ONE
			_set_aura(0.0)
			_state_timer.start(defeat_delay)

func _on_state_timeout() -> void:
	match state:
		State.IDLE:
			if not _hero_dead:
				_change_state(State.TELEGRAPH)
		State.TELEGRAPH:
			_change_state(State.ATTACK)
		State.ATTACK:
			_change_state(State.REST)
		State.REST:
			_cycles_done += 1
			_change_state(State.IDLE)
		State.DEAD:
			defeated.emit()

func _time_scale() -> float:
	return stats.enraged_time_scale if _enraged else 1.0

# fires the next pattern and returns how long the ATTACK state lasts
func _start_attack() -> float:
	var attack: Attack = _next_attack
	_next_attack = Attack.RAIN if attack == Attack.FAN else Attack.FAN
	if attack == Attack.FAN:
		match boss_archetype:
			1:
				var volleys: int = stats.fan_volleys + (1 if _enraged else 0)
				_fire_chieftain_bursts(volleys)
				return stats.volley_gap * 0.72 * volleys + FAN_ATTACK_TAIL
			2:
				_fire_ring_nova_volleys()
				return stats.volley_gap * 2.0 + FAN_ATTACK_TAIL
			_:
				_fire_volleys()
				return stats.volley_gap * stats.fan_volleys + FAN_ATTACK_TAIL
	_call_rain()
	return stats.rain_attack_time

func _fire_volleys() -> void:
	for volley in stats.fan_volleys:
		if state != State.ATTACK or _hero_dead:
			return
		fire_fan()
		if volley < stats.fan_volleys - 1:
			await get_tree().create_timer(stats.volley_gap, false).timeout
			if not is_inside_tree():
				return

func _fire_chieftain_bursts(volleys: int) -> void:
	var gap: float = stats.volley_gap * 0.72
	for volley in volleys:
		if state != State.ATTACK or _hero_dead:
			return
		if volley % 2 == 0:
			var spread: float = stats.enraged_fan_spread_degrees if _enraged else stats.fan_spread_degrees
			_fire_fan_params(current_fan_count(), spread, stats.fireball_speed * 1.15)
		else:
			_fire_fan_params(CHIEFTAIN_SNIPER_COUNT, CHIEFTAIN_SNIPER_SPREAD_DEG, stats.fireball_speed * 1.25)
		if volley < volleys - 1:
			await get_tree().create_timer(gap, false).timeout
			if not is_inside_tree():
				return

func _fire_ring_nova_volleys() -> void:
	var count: int = VAMPIRE_ENRAGED_RING_COUNT if _enraged else VAMPIRE_RING_COUNT
	_fire_ring_nova(0.0)
	await get_tree().create_timer(stats.volley_gap, false).timeout
	if not is_inside_tree() or state != State.ATTACK or _hero_dead:
		return
	_fire_ring_nova(PI / float(count))

func _fire_ring_nova(angle_offset: float) -> void:
	if fireball_scene == null:
		return
	Sfx.play_3d(fireball_sound, self)
	var count: int = VAMPIRE_ENRAGED_RING_COUNT if _enraged else VAMPIRE_RING_COUNT
	for i in count:
		var angle: float = angle_offset + TAU * float(i) / float(count)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		_spawn_projectile(dir, stats.fireball_speed * 0.9)

## One volley: current_fan_count() fireballs spread evenly, aimed at the hero.
func fire_fan() -> void:
	var spread: float = stats.enraged_fan_spread_degrees if _enraged else stats.fan_spread_degrees
	_fire_fan_params(current_fan_count(), spread, stats.fireball_speed)

func _fire_fan_params(count: int, spread: float, proj_speed: float) -> void:
	if fireball_scene == null:
		return
	var hero: Node3D = get_live_hero()
	var aim: Vector3 = (hero.global_position - global_position) if hero != null else get_facing()
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else get_facing()
	Sfx.play_3d(fireball_sound, self)
	for i in count:
		var t: float = float(i) / float(count - 1) if count > 1 else 0.5
		var angle: float = deg_to_rad(lerpf(-spread * 0.5, spread * 0.5, t))
		_spawn_projectile(aim.rotated(Vector3.UP, angle), proj_speed)

func _spawn_projectile(dir: Vector3, proj_speed: float) -> void:
	var node: Node = NodePool.take(self, fireball_scene, _projectile_parent())
	var ball: Projectile = node as Projectile
	if ball == null:
		push_error("Boss: fireball_scene root is not a Projectile")
		node.queue_free()
		return
	ball.speed = proj_speed
	ball.damage = stats.fireball_damage
	ball.launch(_muzzle.global_position, dir)

func _reposition_in_arena(instant_blink: bool) -> void:
	var hero: Node3D = get_live_hero()
	if hero == null or not is_inside_tree():
		return
	var target_pos: Vector3 = _find_reposition_spot(hero)
	if target_pos == global_position:
		return
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	visual.position.y = 0.0
	visual.scale = Vector3.ONE
	if instant_blink:
		Sfx.play_3d(fireball_sound, self)
		_move_tween = create_tween()
		_move_tween.tween_property(visual, "scale", Vector3.ONE * 0.15, 0.10)
		_move_tween.tween_callback(func() -> void:
			global_position = target_pos
			if is_instance_valid(hero):
				face_instantly(hero.global_position)
		)
		_move_tween.tween_property(visual, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		play_anim(anim_run)
		_move_tween = create_tween().set_parallel(true)
		_move_tween.tween_property(self, "global_position", target_pos, REPOSITION_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		var arc := create_tween()
		arc.tween_property(visual, "position:y", REPOSITION_ARC_HEIGHT, REPOSITION_TIME * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		arc.tween_property(visual, "position:y", 0.0, REPOSITION_TIME * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _find_reposition_spot(hero: Node3D) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = REPOSITION_CLEARANCE_RADIUS
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = sphere
	shape_query.collision_mask = world_mask
	shape_query.exclude = [get_rid()]
	for _i in REPOSITION_ATTEMPTS:
		var angle: float = _rng.randf() * TAU
		var radius: float = _rng.randf_range(REPOSITION_MIN_RADIUS, reposition_radius)
		var candidate := Vector3(_spawn_center.x + cos(angle) * radius, _spawn_center.y, _spawn_center.z + sin(angle) * radius)
		if candidate.distance_to(hero.global_position) < REPOSITION_MIN_HERO_DIST:
			continue
		if candidate.distance_to(global_position) < REPOSITION_MIN_STEP_DIST:
			continue
		var ground: Dictionary = _ground_below(candidate, hero)
		if ground.is_empty():
			continue
		var ground_pos: Vector3 = ground["position"]
		if absf(ground_pos.y - _spawn_center.y) >= 0.5:
			continue
		shape_query.transform = Transform3D(Basis(), ground_pos + Vector3.UP * 1.25)
		if space.intersect_shape(shape_query, 1).is_empty():
			return Vector3(ground_pos.x, _spawn_center.y, ground_pos.z)
	return global_position

## current_rain_count() drops: one right under the hero, the rest in a ring around them.
func _call_rain() -> void:
	var hero: Node3D = get_live_hero()
	if hero == null or rain_drop_scene == null:
		return
	Sfx.play_3d(fireball_sound, self)
	var count: int = current_rain_count()
	var base_angle: float = _rng.randf() * TAU
	for i in count:
		var spot: Vector3 = hero.global_position
		if i > 0:
			var angle: float = base_angle + TAU * float(i - 1) / float(count - 1) + _rng.randf_range(-RAIN_ANGLE_JITTER, RAIN_ANGLE_JITTER)
			spot += Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(stats.rain_min_radius, stats.rain_max_radius)
		var ground: Dictionary = _ground_below(spot, hero)
		if ground.is_empty():
			continue  # over a pit: nothing to warn on
		var node: Node = NodePool.take(self, rain_drop_scene, _projectile_parent())
		var drop: FireRainDrop = node as FireRainDrop
		if drop == null:
			push_error("Boss: rain_drop_scene root is not a FireRainDrop")
			node.queue_free()
			return
		drop.drop_at(ground["position"])

func _ground_below(spot: Vector3, hero: Node3D) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 3.0, spot + Vector3.DOWN * 4.0)
	query.exclude = [get_rid(), (hero as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)

func _projectile_parent() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_parent()

func _on_damaged() -> void:
	if not _enraged and health.current <= health.max_hp * stats.enrage_hp_fraction:
		_enraged = true
		Sfx.play_3d(enraged_sound, self)
		enraged.emit()

func _on_died() -> void:
	_change_state(State.DEAD)

func _on_hero_died() -> void:
	_hero_dead = true
	if state != State.DEAD:
		_change_state(State.IDLE)

# dark red copy of every model material (keeps the texture)
func _tint_model() -> void:
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var source: BaseMaterial3D = mesh_instance.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material: BaseMaterial3D = source.duplicate() as BaseMaterial3D
			material.albedo_color = tint
			material.emission_enabled = true
			material.emission = tint * 0.35
			mesh_instance.set_surface_override_material(surface, material)

# level 0 = off, 1 = calm, 4 = telegraph flare
func _set_aura(level: float) -> void:
	if _aura_tween != null and _aura_tween.is_valid():
		_aura_tween.kill()
	var ring_color := Color(aura_color, clampf(0.15 + level * 0.18, 0.0, 0.9))
	_aura_tween = create_tween().set_parallel(true)
	_aura_tween.tween_property(_aura_light, "light_energy", level * 1.5, 0.2)
	_aura_tween.tween_property(_ring_material, "albedo_color", ring_color, 0.2)
	_aura_tween.tween_property(_aura_ring, "scale", Vector3.ONE * (1.0 + level * 0.06), 0.2)

func _check_data() -> bool:
	if data != null and not data is BossData:
		push_error("%s %s: data must be a BossData, got %s; enemy disabled" % [get_script().get_global_name(), name, data.resource_path])
		return false
	return super()

func _apply_data() -> void:
	stats = data as BossData
	super()
