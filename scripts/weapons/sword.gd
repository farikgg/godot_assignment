extends Node3D
## Sword in the hero's right hand: cooldown, attack animation, Slash hitbox.
## The player calls try_attack() on its input handler's attack_pressed signal.

## Blade of weapon-sword.glb from the guard to the tip, model units.
const BLADE_LENGTH: float = 0.348
## Middle of the grip below the guard, model units.
const GRIP_Y: float = -0.05

## Damage, cooldown and reach come from the holder's PlayerData.
@export var swing_sound: AudioStream
@export var slash_scene: PackedScene
## Visible trail of the swing (the Slash hitbox itself is invisible).
@export var arc_scene: PackedScene
## Trail height above the hero's feet, metres.
@export var arc_height: float = 0.6
## Blade length in metres (guard to tip); default ≈ 0.9 of the heroes' 0.39 m arm.
@export var blade_length: float = 0.35
## Where the fist is along the arm, as a fraction of arm_length from the shoulder.
@export var grip_along_arm: float = 0.92
## Blade angle above the forward direction while the arm hangs in idle.
@export var blade_pitch_degrees: float = 37.0
## The Kenney idle pose lowers arm-right by 45° around the bone's Z (same on all 12 rigs).
@export var idle_arm_roll_degrees: float = 45.0
@export var swing_arc_degrees: float = 75.0
@export var swing_time: float = 0.12

@onready var _player: CharacterBody3D = get_parent() as CharacterBody3D
@onready var _pivot: Node3D = $Pivot
@onready var _model: Node3D = $Pivot/Model
@onready var _swing_sfx: AudioStreamPlayer = $SwingSfx

const MSEC_PER_SEC: float = 1000.0
## Arm length used when the hero's CharacterData is missing (Kenney rig).
const FALLBACK_ARM_LENGTH: float = 0.28
## Hitbox height above the hero's feet.
const SLASH_HEIGHT: float = 0.5
## The return swing takes this many times the forward swing.
const RETURN_SWING_SCALE: float = 1.5
const FPS_POS := Vector3(0.32, -0.22, -0.58)
const FPS_ROT_DEG := Vector3(-24.0, -22.0, 16.0)
const FPS_MODEL_SCALE: float = 0.85

var _last_attack_ms: int = -1_000_000
var _stats: PlayerData
var _tween: Tween
var _fps_mode: bool = false
var _fps_camera: Camera3D = null
var _bob_time: float = 0.0
var _swinging_fps: bool = false
var _combo_step: int = 0

func _ready() -> void:
	assert(_player != null, "Sword must be a child of the player CharacterBody3D")
	if slash_scene == null:
		push_error("Sword: slash_scene is not set")
	_stats = _player.get("data") as PlayerData
	if _stats == null:
		push_error("Sword: the holder has no PlayerData, the sword will not attack")
	_swing_sfx.stream = swing_sound
	_swing_sfx.volume_db = Sfx.volume_db_for(swing_sound)
	# the player builds its model in its own _ready, which runs after ours
	_attach_to_hand.call_deferred()

func _attach_to_hand() -> void:
	if _player != null and _player.has_method("is_first_person") and _player.call("is_first_person"):
		set_first_person(true, _player.call("get_fps_camera") as Camera3D)
		return
	var socket: Node3D = _player.call("get_hand_socket")
	var data: CharacterData = _player.call("get_character_data")
	var arm: float = data.arm_length if data != null else FALLBACK_ARM_LENGTH
	_pivot.reparent(socket, false)
	_pivot.transform = Transform3D(Basis(), Vector3(-arm * grip_along_arm, 0.0, 0.0))
	# the socket carries the hero's model scale, so convert metres to socket units
	var socket_scale: float = socket.global_basis.get_scale().x
	var scale_factor: float = blade_length / (BLADE_LENGTH * socket_scale)
	var hold: Basis = _hold_basis()
	_model.transform = Transform3D(hold.scaled(Vector3.ONE * scale_factor),
		hold * Vector3(0.0, -GRIP_Y * scale_factor, 0.0))

## Reparents the sword to the FPS camera as an animated viewmodel or back to the hand socket.
func set_first_person(enabled: bool, cam: Camera3D = null) -> void:
	_fps_mode = enabled
	_fps_camera = cam if enabled else null
	_swinging_fps = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not is_instance_valid(_pivot):
		return
	if enabled and cam != null:
		_pivot.reparent(cam, false)
		var rot := Basis.from_euler(Vector3(deg_to_rad(FPS_ROT_DEG.x), deg_to_rad(FPS_ROT_DEG.y), deg_to_rad(FPS_ROT_DEG.z)))
		_pivot.transform = Transform3D(rot, FPS_POS)
		_model.transform = Transform3D(Basis().scaled(Vector3.ONE * FPS_MODEL_SCALE), Vector3.ZERO)
	elif is_instance_valid(_player):
		_attach_to_hand()

func _process(delta: float) -> void:
	if not _fps_mode or _swinging_fps or not is_instance_valid(_pivot) or not is_instance_valid(_player):
		return
	var horiz_speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	var walking: bool = horiz_speed > 0.4 and _player.is_on_floor()
	var target_pos: Vector3 = FPS_POS
	var target_rot: Vector3 = FPS_ROT_DEG
	if walking:
		_bob_time += delta * clampf(horiz_speed * 2.1, 7.0, 12.5)
		target_pos += Vector3(cos(_bob_time * 0.5) * 0.022, absf(sin(_bob_time * 0.5)) * 0.024 - 0.012, 0.0)
		target_rot += Vector3(sin(_bob_time) * 1.8, 0.0, cos(_bob_time * 0.5) * 2.4)
	else:
		_bob_time += delta * 2.2
		target_pos += Vector3(0.0, sin(_bob_time) * 0.008, 0.0)
		target_rot += Vector3(cos(_bob_time) * 0.9, 0.0, 0.0)
	var blend: float = 1.0 - exp(-12.0 * delta)
	_pivot.position = _pivot.position.lerp(target_pos, blend)
	_pivot.rotation_degrees = _pivot.rotation_degrees.lerp(target_rot, blend)

func _exit_tree() -> void:
	if is_queued_for_deletion() and is_instance_valid(_pivot) and _fps_camera != null \
			and _pivot.get_parent() == _fps_camera:
		_pivot.queue_free()

# Blade (+Y of the sword model) pointing forward and up in model space while the arm is
# in its idle pose, guard across the body; expressed in the arm bone's local space.
func _hold_basis() -> Basis:
	var pitch: float = deg_to_rad(blade_pitch_degrees)
	var blade_model := Vector3(0.0, sin(pitch), cos(pitch))
	var arm_idle := Basis(Vector3.BACK, deg_to_rad(idle_arm_roll_degrees))
	var to_bone: Basis = arm_idle.inverse()
	var y_axis: Vector3 = (to_bone * blade_model).normalized()
	var x_axis: Vector3 = (to_bone * Vector3.RIGHT).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)

func try_attack() -> bool:
	if _stats == null:
		return false
	var health: Health = _player.get_node_or_null("Health") as Health
	if health != null and health.is_dead():
		return false
	var now: int = Time.get_ticks_msec()
	if now - _last_attack_ms < int(_stats.sword_cooldown * MSEC_PER_SEC):
		return false
	_last_attack_ms = now
	if _fps_mode:
		_play_fps_swing_tween()
	elif not _player.call("play_attack"):
		_play_swing_tween()
	_spawn_slash()
	_swing_sfx.play()
	return true

func _play_fps_swing_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_swinging_fps = true
	var backhand: bool = _combo_step == 1
	_combo_step = 1 - _combo_step
	var wind_pos: Vector3 = FPS_POS + (Vector3(-0.28, -0.06, -0.04) if backhand else Vector3(0.08, 0.06, 0.04))
	var wind_rot: Vector3 = Vector3(-42.0, 50.0, 62.0) if backhand else Vector3(-10.0, -34.0, -8.0)
	var end_pos: Vector3 = FPS_POS + (Vector3(0.12, 0.05, -0.22) if backhand else Vector3(-0.34, -0.10, -0.20))
	var end_rot: Vector3 = Vector3(-64.0, -48.0, -46.0) if backhand else Vector3(-68.0, 56.0, 74.0)
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_pivot, "position", wind_pos, 0.035).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pivot, "rotation_degrees", wind_rot, 0.035).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.chain().set_parallel(true)
	_tween.tween_property(_pivot, "position", end_pos, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pivot, "rotation_degrees", end_rot, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tween.chain().set_parallel(true)
	_tween.tween_property(_pivot, "position", FPS_POS, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pivot, "rotation_degrees", FPS_ROT_DEG, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.chain().tween_callback(func() -> void: _swinging_fps = false)

# fallback when the hero has no attack clip
func _play_swing_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_pivot.rotation_degrees.y = swing_arc_degrees
	_tween = create_tween()
	_tween.tween_property(_pivot, "rotation_degrees:y", -swing_arc_degrees, swing_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pivot, "rotation_degrees:y", 0.0, swing_time * RETURN_SWING_SCALE)

func _spawn_slash() -> void:
	if slash_scene == null:
		return
	var slash: Slash = slash_scene.instantiate() as Slash
	if slash == null:
		push_error("Sword: slash_scene root is not a Slash")
		return
	slash.damage = _stats.sword_damage
	var facing: Vector3 = _player.call("get_facing")
	var parent: Node = get_tree().current_scene if get_tree().current_scene != null else _player.get_parent()
	parent.add_child(slash)
	slash.global_transform = Transform3D(Basis.looking_at(facing, Vector3.UP),
		_player.global_position + Vector3.UP * SLASH_HEIGHT + facing * _stats.sword_reach)
	if arc_scene != null:
		var arc: Node3D = arc_scene.instantiate() as Node3D
		parent.add_child(arc)
		# the arc opens along its -Z, centred on the hero
		arc.global_transform = Transform3D(Basis.looking_at(facing, Vector3.UP),
			_player.global_position + Vector3.UP * arc_height)
