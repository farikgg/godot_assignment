extends CharacterBody3D

const COYOTE_TIME_SEC: float = 0.10
const JUMP_BUFFER_SEC: float = 0.10
const FOOTSTEP_INTERVAL_SEC: float = 0.30
const MIN_LAND_SFX_SPEED: float = 2.5

## Speed, jump, health, knockback and sword numbers (resources/player.tres).
@export var data: PlayerData
## How fast Visual turns towards the movement direction (higher = snappier).
@export var turn_speed: float = 12.0
## Horizontal speed above which the run animation plays.
@export var run_threshold: float = 0.5
@export var hurt_sound: AudioStream
@export var jump_sound: AudioStream
@export var death_sound: AudioStream
@export var footstep_sound: AudioStream
@export var land_sound: AudioStream

@onready var visual: Node3D = $Visual
@onready var health: Health = $Health
@onready var hurtbox: Area3D = $Hurtbox
@onready var hurt_sfx: AudioStreamPlayer = $HurtSfx
@onready var jump_sfx: AudioStreamPlayer = $JumpSfx
@onready var footstep_sfx: AudioStreamPlayer = get_node_or_null("FootstepSfx") as AudioStreamPlayer
@onready var land_sfx: AudioStreamPlayer = get_node_or_null("LandSfx") as AudioStreamPlayer
@onready var input_handler: PlayerInputHandler = $InputHandler

var _data: CharacterData
var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _hand_socket: Node3D
var _weapon: Node3D
var _is_dead: bool = false
var _last_hp: int = 0
var _knockback_left: float = 0.0
# attack / hit / die run to the end before idle or run may take over
var _action_playing: bool = false
var _coyote_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _step_left: float = 0.0
var _move_yaw: float = 0.0
var _has_move_yaw: bool = false
var _last_input_dir: Vector2 = Vector2.ZERO
var _first_person: bool = false
var _fps_camera: Camera3D = null

func _ready() -> void:
	assert(health != null, "Player needs a Health child")
	assert(visual != null, "Player needs a Visual child")
	assert(input_handler != null, "Player needs a PlayerInputHandler child")
	if not _check_data():
		# a frozen hero with an error is easier to diagnose than one with zero speed
		set_physics_process(false)
		return
	# a rewarded-ad bonus (one-shot) raises max hearts for this level start only
	health.setup(data.max_hp + AdService.consume_bonus_hearts(), data.invincible_time)
	_build_model()
	hurt_sfx.stream = hurt_sound
	hurt_sfx.volume_db = Sfx.volume_db_for(hurt_sound)
	jump_sfx.stream = jump_sound
	jump_sfx.volume_db = Sfx.volume_db_for(jump_sound)
	if footstep_sfx != null:
		footstep_sfx.stream = footstep_sound
		footstep_sfx.volume_db = Sfx.volume_db_for(footstep_sound)
	if land_sfx != null:
		land_sfx.stream = land_sound
		land_sfx.volume_db = Sfx.volume_db_for(land_sound)
	health.died.connect(_on_died)
	health.changed.connect(_on_health_changed)
	_last_hp = health.current
	hurtbox.body_entered.connect(_on_hurtbox_body_entered)
	input_handler.jump_pressed.connect(_on_jump_pressed)
	input_handler.attack_pressed.connect(_on_attack_pressed)

func _check_data() -> bool:
	if data == null:
		push_error("Player: no PlayerData set")
		return false
	var problems: PackedStringArray = data.validate()
	if not problems.is_empty():
		push_error("Player: %s: %s" % [data.resource_path, ", ".join(problems)])
		return false
	return true

func _build_model() -> void:
	_data = Roster.get_by_id(Profile.character_id)
	if _data == null or _data.model == null:
		push_error("Player: no character model for id '%s'" % Profile.character_id)
		return
	_model = _data.model.instantiate() as Node3D
	visual.add_child(_model)
	_model.visible = not _first_person
	visual.scale = Vector3.ONE * _data.model_scale
	for node in _model.find_children("*", "AnimationPlayer", true, false):
		_anim = node as AnimationPlayer
		break
	for node in _model.find_children("*", "Skeleton3D", true, false):
		_skeleton = node as Skeleton3D
		break
	if _anim == null:
		push_warning("Player: model of '%s' has no AnimationPlayer" % _data.id)
	else:
		_anim.animation_finished.connect(_on_animation_finished)
		# glTF clips import without a loop flag
		for loop_name in [_data.anim_idle, _data.anim_run, _data.anim_fall]:
			if _has_anim(loop_name):
				_anim.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
	_play_locomotion()

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	_knockback_left = maxf(_knockback_left - delta, 0.0)
	if is_on_floor():
		_coyote_left = COYOTE_TIME_SEC
	else:
		_coyote_left = maxf(_coyote_left - delta, 0.0)
	_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)

	var direction := Vector3.ZERO
	if _can_act():
		var input_dir: Vector2 = input_handler.move
		direction = Vector3(input_dir.x, 0.0, input_dir.y)
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			var rig: CameraRig = camera.get_parent() as CameraRig
			var turning: bool = rig != null and rig.is_turning()
			if not _has_move_yaw or not turning or input_dir.distance_to(_last_input_dir) > 0.35:
				_move_yaw = _camera_yaw(camera)
				_has_move_yaw = true
			_last_input_dir = input_dir
			direction = direction.rotated(Vector3.UP, _move_yaw)

	horizontal = horizontal.move_toward(direction * data.move_speed, data.acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if _jump_buffer_left > 0.0 and _coyote_left > 0.0 and _can_act():
		velocity.y = data.jump_velocity
		_coyote_left = 0.0
		_jump_buffer_left = 0.0
		jump_sfx.play()

	var was_on_floor: bool = is_on_floor()
	var fall_speed: float = maxf(-velocity.y, 0.0)
	move_and_slide()
	if not was_on_floor and is_on_floor():
		GameEventBus.get_bus().hero_landed.emit(global_position, fall_speed)
		if fall_speed >= MIN_LAND_SFX_SPEED and land_sfx != null and land_sfx.stream != null:
			land_sfx.play()

	if _first_person and _fps_camera != null:
		var cam_fwd: Vector3 = -_fps_camera.global_basis.z
		cam_fwd.y = 0.0
		if cam_fwd.length_squared() > 0.0001:
			visual.rotation.y = atan2(cam_fwd.x, cam_fwd.z)
	elif direction.length_squared() > 0.01:
		# the model looks along +Z
		var target_yaw: float = atan2(direction.x, direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
	_tick_footsteps(delta)
	if not _action_playing and not _is_dead:
		_play_locomotion()

func _tick_footsteps(step_delta: float) -> void:
	var flat_speed: float = Vector2(velocity.x, velocity.z).length()
	if _is_dead or not is_on_floor() or flat_speed <= run_threshold or _knockback_left > 0.0:
		_step_left = 0.05
		return
	_step_left -= step_delta
	if _step_left <= 0.0:
		_step_left = FOOTSTEP_INTERVAL_SEC
		if footstep_sfx != null and footstep_sfx.stream != null:
			footstep_sfx.play()

func _can_act() -> bool:
	return not _is_dead and _knockback_left <= 0.0

func _on_jump_pressed() -> void:
	if _can_act():
		_jump_buffer_left = JUMP_BUFFER_SEC

func _on_attack_pressed() -> void:
	if has_weapon() and _weapon.has_method("try_attack"):
		_weapon.call("try_attack")

## Unit vector the character faces on the ground plane.
func get_facing() -> Vector3:
	var forward: Vector3 = visual.global_basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.0001 else Vector3.BACK

func _camera_yaw(camera: Camera3D) -> float:
	if camera.get_parent() is CameraRig:
		return (camera.get_parent() as Node3D).global_rotation.y
	var fwd: Vector3 = -camera.global_basis.z
	fwd.y = 0.0
	return atan2(-fwd.x, -fwd.z) if fwd.length_squared() > 0.0001 else camera.global_rotation.y

## Switches hero body & sword visibility/attachment for First-Person mode.
func set_camera_mode(is_fps: bool, cam: Camera3D = null) -> void:
	_first_person = is_fps
	_fps_camera = cam if is_fps else null
	if _model != null:
		_model.visible = not is_fps
	if has_weapon() and _weapon.has_method("set_first_person"):
		_weapon.call("set_first_person", is_fps, cam)

func is_first_person() -> bool:
	return _first_person

func get_fps_camera() -> Camera3D:
	return _fps_camera

func get_character_data() -> CharacterData:
	return _data

func get_skeleton() -> Skeleton3D:
	return _skeleton

## Node that follows the right hand: a BoneAttachment3D on hand_bone, or a Marker3D at the right
## side when the rig has no such bone. Its local space is in model units, arm along -X.
func get_hand_socket() -> Node3D:
	if _hand_socket != null:
		return _hand_socket
	var bone: StringName = _data.hand_bone if _data != null else &""
	if _skeleton != null and bone != &"" and _skeleton.find_bone(bone) != -1:
		var attachment := BoneAttachment3D.new()
		attachment.name = "HandSocket"
		attachment.bone_name = bone
		_skeleton.add_child(attachment)
		_hand_socket = attachment
	else:
		push_warning("Player: bone '%s' not found, sword goes to the right side" % bone)
		var marker := Marker3D.new()
		marker.name = "HandSocket"
		marker.position = Vector3(-0.3, 0.2, 0.05)
		visual.add_child(marker)
		_hand_socket = marker
	return _hand_socket

## Instantiates a weapon scene as a child; the weapon attaches itself to get_hand_socket().
## Replaces the current weapon, if any. Without a weapon the attack action does nothing.
func equip_weapon(scene: PackedScene) -> void:
	if scene == null:
		push_error("Player: equip_weapon got no scene")
		return
	if _weapon != null and is_instance_valid(_weapon):
		_weapon.queue_free()
	_weapon = scene.instantiate() as Node3D
	if _weapon == null:
		push_error("Player: %s is not a Node3D weapon" % scene.resource_path)
		return
	add_child(_weapon)

func has_weapon() -> bool:
	return _weapon != null and is_instance_valid(_weapon)

## Plays the hero's attack clip; false if the hero has none (the sword then animates itself).
func play_attack() -> bool:
	if _is_dead or _data == null:
		return false
	return _play_action(_data.anim_attack)

func _play_locomotion() -> void:
	if _anim == null or _data == null:
		return
	var clip: StringName
	if not is_on_floor():
		# rising or falling; a missing clip falls back to the ground pose below
		clip = _data.anim_jump if velocity.y > 0.0 else _data.anim_fall
	if not _has_anim(clip):
		var speed: float = Vector2(velocity.x, velocity.z).length()
		clip = _data.anim_run if speed > run_threshold else _data.anim_idle
	if _has_anim(clip) and _anim.current_animation != clip:
		_anim.play(clip, 0.15)

func _play_action(clip: StringName) -> bool:
	if not _has_anim(clip):
		return false
	_action_playing = true
	_anim.play(clip, 0.05)
	_anim.seek(0.0, true)
	return true

func _has_anim(clip: StringName) -> bool:
	return _anim != null and clip != &"" and _anim.has_animation(clip)

func _on_animation_finished(clip: StringName) -> void:
	if _data != null and clip == _data.anim_die:
		return
	_action_playing = false

func _on_hurtbox_body_entered(body: Node3D) -> void:
	if _is_dead or not body.is_in_group("enemy"):
		return
	# AI enemies say how much their touch hurts (0 = harmless); saws and traps use our own value
	var damage: int = (body as Enemy).contact_damage if body is Enemy else data.trap_contact_damage
	if damage <= 0:
		return
	# push away horizontally from the enemy; straight back if we're right on top of it
	var away: Vector3 = global_position - body.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = -get_facing()
	away = away.normalized()
	velocity = Vector3(away.x * data.knockback_speed, data.knockback_lift, away.z * data.knockback_speed)
	_knockback_left = data.knockback_time
	health.take_damage(damage)

func _on_health_changed(current: int, _max_hp: int) -> void:
	if current < _last_hp:
		GameEventBus.get_bus().hero_hurt.emit(global_position, _last_hp - current)
		hurt_sfx.play()
		if current > 0 and _data != null:
			_play_action(_data.anim_hit)
	_last_hp = current

func _on_died() -> void:
	_is_dead = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameEventBus.get_bus().hero_died.emit(global_position)
	Sfx.play(death_sound, self)
	if _data != null and not _play_action(_data.anim_die):
		_action_playing = true
