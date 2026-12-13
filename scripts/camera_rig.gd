class_name CameraRig
extends Node3D
## Follows the hero, adapts perspective per chapter (Isometric, Top-Down, Third-Person + live
## First-Person toggle), turns in 90° steps, and shakes in real time via trauma noise.

signal mode_changed(mode: Mode)

enum Mode { ISOMETRIC, TOP_DOWN, THIRD_PERSON, FIRST_PERSON }

const STEP_DEGREES: float = 90.0
const ISO_POS := Vector3(0.0, 17.2, 24.6)
const ISO_PITCH_DEG: float = -35.0
const ISO_SIZE: float = 15.0

const TOP_POS := Vector3(0.0, 17.5, 6.8)
const TOP_PITCH_DEG: float = -68.5
const TOP_FOV: float = 44.0
const TOP_FOLLOW_SPEED: float = 7.5
const TOP_DEAD_ZONE: float = 0.7

const TPS_POS := Vector3(0.0, 5.4, 7.6)
const TPS_PITCH_DEG: float = -34.0
const TPS_FOV: float = 58.0
const TPS_FOLLOW_SPEED: float = 8.5
const TPS_DEAD_ZONE: float = 0.35

const FPS_EYE_HEIGHT: float = 1.02
const FPS_FOV: float = 78.0
const FPS_NEAR: float = 0.05
const FPS_MOUSE_SENS: float = 0.0028
const FPS_TOUCH_SENS: float = 0.0055
const FPS_KEY_YAW_SPEED: float = 2.2
const FPS_PITCH_MIN_DEG: float = -65.0
const FPS_PITCH_MAX_DEG: float = 55.0

@export var turn_duration: float = 0.35
@export var follow_speed: float = 5.0
## The pivot stays put while the player is closer than this (metres, ground plane).
@export var dead_zone: float = 1.5

var _tween: Tween
# set the moment a turn command is accepted and cleared only when its tween finishes,
# so any number of presses arriving in one frame or during the turn count as one
var _turning: bool = false
var _target: Node3D
var _mode: Mode = Mode.ISOMETRIC
var _chapter_mode: Mode = Mode.ISOMETRIC
var _base_follow_speed: float = 5.0
var _base_dead_zone: float = 1.5
var _base_near: float = 0.05
var _base_pivot_y: float = 0.0
var _saved_yaw: float = 0.0
var _fps_pitch: float = 0.0

## Clamp for the real-time step after a hitch, so trauma never drops in one jump.
const MAX_SHAKE_STEP_SEC: float = 0.1
const USEC_PER_SEC: float = 1000000.0
## Noise rows for the two axes: far apart, so the axes do not move together.
const NOISE_ROW_H: float = 0.0
const NOISE_ROW_V: float = 100.0

@onready var _camera: Camera3D = $Camera3D
var _juice: JuiceData
var _trauma: float = 0.0
var _shake_time: float = 0.0
var _last_usec: int = 0
var _noise: FastNoiseLite

func _ready() -> void:
	_juice = JuiceData.get_data()
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_base_follow_speed = follow_speed
	_base_dead_zone = dead_zone
	_base_near = _camera.near if _camera != null else 0.05
	_base_pivot_y = global_position.y
	SaveGame.effects_enabled_changed.connect(_on_effects_enabled_changed)
	rotation.y = wrapf(rotation.y, -PI, PI)
	_saved_yaw = rotation.y
	_target = get_tree().get_first_node_in_group("player") as Node3D
	if _target == null:
		push_error("CameraRig: no Node3D in group \"player\"")
		return
	# start on the player instead of flying in from the map centre
	global_position = _ground_point()

## Configures the chapter's default camera mode (1 = Isometric, 2 = Top-Down, 3 = Third-Person).
func set_chapter_mode(chapter: int, is_boss_level: bool = false) -> void:
	match chapter:
		2:
			_chapter_mode = Mode.TOP_DOWN
			rotation.y = 0.0
		3:
			_chapter_mode = Mode.THIRD_PERSON
			rotation.y = 0.0 if is_boss_level else -PI * 0.5
		_:
			_chapter_mode = Mode.ISOMETRIC
	_saved_yaw = wrapf(rotation.y, -PI, PI)
	_apply_mode(_chapter_mode)

## Switches between the chapter camera and First-Person View.
func toggle_first_person() -> void:
	if _mode == Mode.FIRST_PERSON:
		rotation.y = _saved_yaw
		_apply_mode(_chapter_mode)
	else:
		_saved_yaw = wrapf(rotation.y, -PI, PI)
		_fps_pitch = deg_to_rad(-4.0)
		_apply_mode(Mode.FIRST_PERSON)

func get_mode() -> Mode:
	return _mode

func is_first_person() -> bool:
	return _mode == Mode.FIRST_PERSON

func _apply_mode(next_mode: Mode) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_turning = false
	clear_shake()
	_mode = next_mode
	if _camera != null:
		match _mode:
			Mode.ISOMETRIC:
				_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
				_camera.size = ISO_SIZE
				_camera.near = _base_near
				_camera.position = ISO_POS
				_camera.rotation_degrees = Vector3(ISO_PITCH_DEG, 0.0, 0.0)
				follow_speed = _base_follow_speed
				dead_zone = _base_dead_zone
			Mode.TOP_DOWN:
				_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
				_camera.fov = TOP_FOV
				_camera.near = _base_near
				_camera.position = TOP_POS
				_camera.rotation_degrees = Vector3(TOP_PITCH_DEG, 0.0, 0.0)
				follow_speed = TOP_FOLLOW_SPEED
				dead_zone = TOP_DEAD_ZONE
			Mode.THIRD_PERSON:
				_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
				_camera.fov = TPS_FOV
				_camera.near = _base_near
				_camera.position = TPS_POS
				_camera.rotation_degrees = Vector3(TPS_PITCH_DEG, 0.0, 0.0)
				follow_speed = TPS_FOLLOW_SPEED
				dead_zone = TPS_DEAD_ZONE
			Mode.FIRST_PERSON:
				_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
				_camera.fov = FPS_FOV
				_camera.near = FPS_NEAR
				_camera.position = Vector3(0.0, FPS_EYE_HEIGHT, 0.0)
				_camera.rotation = Vector3(_fps_pitch, 0.0, 0.0)
	if _target != null and is_instance_valid(_target):
		global_position = _target.global_position if _mode == Mode.FIRST_PERSON else _ground_point()
		if _target.has_method("set_camera_mode"):
			_target.call("set_camera_mode", _mode == Mode.FIRST_PERSON, _camera)
	_sync_mouse_mode()
	mode_changed.emit(_mode)

func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	if _mode == Mode.FIRST_PERSON:
		if Input.is_action_pressed("camera_left"):
			rotation.y = wrapf(rotation.y + FPS_KEY_YAW_SPEED * delta, -PI, PI)
		elif Input.is_action_pressed("camera_right"):
			rotation.y = wrapf(rotation.y - FPS_KEY_YAW_SPEED * delta, -PI, PI)
		global_position = _target.global_position
		return
	var offset: Vector3 = _ground_point() - global_position
	var distance: float = offset.length()
	if distance <= dead_zone:
		return
	var desired: Vector3 = global_position + offset * ((distance - dead_zone) / distance)
	# frame-rate independent exponential smoothing
	global_position = global_position.lerp(desired, 1.0 - exp(-follow_speed * delta))

## Adds shake trauma (clamped to 1); ignored while Effects are OFF or the numbers are unusable.
func add_trauma(amount: float) -> void:
	if amount <= 0.0 or not SaveGame.effects_enabled or not _juice.shake_ok() or _camera == null:
		return
	_trauma = minf(_trauma + amount, 1.0)

## Stops the shake and puts the camera back exactly.
func clear_shake() -> void:
	_trauma = 0.0
	if _camera != null:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0

func get_trauma() -> float:
	return _trauma

func _process(_delta: float) -> void:
	# real time: a hit stop slows `delta`, the shake must keep moving and decaying
	var now: int = Time.get_ticks_usec()
	var step: float = minf(float(now - _last_usec) / USEC_PER_SEC, MAX_SHAKE_STEP_SEC) if _last_usec != 0 else 0.0
	_last_usec = now
	if _trauma <= 0.0:
		return
	_trauma = maxf(_trauma - _juice.shake_decay_per_sec * step, 0.0)
	if _trauma == 0.0:
		clear_shake()
		return
	_shake_time += step
	var amplitude: float = pow(_trauma, _juice.shake_trauma_power) * _juice.shake_max_offset_m
	var t: float = _shake_time * _juice.shake_frequency_hz
	_camera.h_offset = amplitude * _noise.get_noise_2d(t, NOISE_ROW_H)
	_camera.v_offset = amplitude * _noise.get_noise_2d(t, NOISE_ROW_V)

func _notification(what: int) -> void:
	# the pause stops _process: do not leave the picture shifted under the pause menu
	if what == NOTIFICATION_PAUSED:
		clear_shake()
		_release_mouse()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_mouse()
	elif what == NOTIFICATION_UNPAUSED:
		_sync_mouse_mode()

func _exit_tree() -> void:
	_release_mouse()

func _sync_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var paused_now: bool = is_inside_tree() and get_tree().paused
	if _mode == Mode.FIRST_PERSON and not paused_now and not _is_touch_device():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _release_mouse() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _is_touch_device() -> bool:
	return OS.has_feature("mobile") or (DisplayServer.is_touchscreen_available()
		and not Input.is_emulating_touch_from_mouse())

func _on_effects_enabled_changed(enabled: bool) -> void:
	if not enabled:
		clear_shake()

# player position on the pivot's base height, so jumps don't bob the camera
func _ground_point() -> Vector3:
	return Vector3(_target.global_position.x, _base_pivot_y, _target.global_position.z)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_V:
			get_viewport().set_input_as_handled()
			toggle_first_person()
			return
	if _mode == Mode.FIRST_PERSON:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion := event as InputEventMouseMotion
			rotation.y = wrapf(rotation.y - motion.relative.x * FPS_MOUSE_SENS, -PI, PI)
			_fps_pitch = clampf(_fps_pitch - motion.relative.y * FPS_MOUSE_SENS,
				deg_to_rad(FPS_PITCH_MIN_DEG), deg_to_rad(FPS_PITCH_MAX_DEG))
			if _camera != null:
				_camera.rotation.x = _fps_pitch
			get_viewport().set_input_as_handled()
			return
		if event is InputEventScreenDrag:
			var drag := event as InputEventScreenDrag
			if drag.position.x > get_viewport().get_visible_rect().size.x * 0.35:
				rotation.y = wrapf(rotation.y - drag.relative.x * FPS_TOUCH_SENS, -PI, PI)
				_fps_pitch = clampf(_fps_pitch - drag.relative.y * FPS_TOUCH_SENS,
					deg_to_rad(FPS_PITCH_MIN_DEG), deg_to_rad(FPS_PITCH_MAX_DEG))
				if _camera != null:
					_camera.rotation.x = _fps_pitch
				get_viewport().set_input_as_handled()
				return
		if event is InputEventMouseButton and event.is_pressed() \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if DisplayServer.get_name() != "headless" and not _is_touch_device() \
					and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	# allow_echo = false: holding the key must not repeat the turn
	var direction: float = 0.0
	if event.is_action_pressed("camera_left", false):
		direction = -1.0
	elif event.is_action_pressed("camera_right", false):
		direction = 1.0
	else:
		return
	# swallow the press either way, so nothing else reacts to it
	get_viewport().set_input_as_handled()
	turn(direction)

## Starts a 90° turn (direction −1 / +1); ignored while a turn is in progress or in FPS.
func turn(direction: float) -> bool:
	if _turning or _mode == Mode.FIRST_PERSON or is_zero_approx(direction):
		return false
	_turning = true
	_turn_by(STEP_DEGREES * signf(direction))
	return true

func is_turning() -> bool:
	return _turning

func _turn_by(delta_degrees: float) -> void:
	var start_y: float = rotation.y
	var target_y: float = start_y + deg_to_rad(delta_degrees)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "rotation:y", target_y, turn_duration)
	_tween.finished.connect(_on_turn_finished)

func _on_turn_finished() -> void:
	rotation.y = wrapf(rotation.y, -PI, PI)
	_turning = false
