class_name CameraRig
extends Node3D
## Follows the hero, turns in 90° steps, and shakes: a trauma value (0..1) added by FxDirector
## decays in real time; the Camera3D's h_offset / v_offset (never its rotation, which the hero's
## input and the listener read) follow noise scaled by trauma^power. Cleared at once on pause and
## when Effects go OFF; Enemy.is_on_screen() measures from the unshaken view.

const STEP_DEGREES: float = 90.0

@export var turn_duration: float = 0.35
@export var follow_speed: float = 5.0
## The pivot stays put while the player is closer than this (metres, ground plane).
@export var dead_zone: float = 1.5

# accumulated during a turn (wrapping mid-tween would spin the long way round),
# folded back into 0–360 once the turn is over
var _target_yaw: float = 0.0
var _tween: Tween
# set the moment a turn command is accepted and cleared only when its tween finishes,
# so any number of presses arriving in one frame or during the turn count as one
var _turning: bool = false
var _target: Node3D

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
	SaveGame.effects_enabled_changed.connect(_on_effects_enabled_changed)
	_target_yaw = rotation_degrees.y
	_target = get_tree().get_first_node_in_group("player") as Node3D
	if _target == null:
		push_error("CameraRig: no Node3D in group \"player\"")
		return
	# start on the player instead of flying in from the map centre
	global_position = _ground_point()

func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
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

func _on_effects_enabled_changed(enabled: bool) -> void:
	if not enabled:
		clear_shake()

# player position on the pivot's own height, so jumps don't bob the camera
func _ground_point() -> Vector3:
	return Vector3(_target.global_position.x, global_position.y, _target.global_position.z)

func _unhandled_input(event: InputEvent) -> void:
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

## Starts a 90° turn (direction −1 / +1); ignored while a turn is in progress. True if it started.
func turn(direction: float) -> bool:
	if _turning or is_zero_approx(direction):
		return false
	_turning = true
	_turn_by(STEP_DEGREES * signf(direction))
	return true

func is_turning() -> bool:
	return _turning

func _turn_by(delta_degrees: float) -> void:
	_target_yaw += delta_degrees
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "rotation_degrees:y", _target_yaw, turn_duration)
	_tween.finished.connect(_on_turn_finished)

func _on_turn_finished() -> void:
	_target_yaw = fposmod(_target_yaw, 360.0)
	rotation_degrees.y = _target_yaw
	_turning = false
