class_name Projectile
extends Area3D
## Base of enemy shots: flies along `direction`, hurts the hero through their Health,
## breaks on walls and props, ignores enemies. A spent shot (hit, `lifetime` over on a pause-aware
## Timer, or gone off the screen after being on it) goes back to the level's NodePool, or is freed
## where there is none.

## Speed and damage are set by whoever fires it (BossData, ShooterData) before add_child,
## or from the shot's own HazardData (fire rain).
var speed: float = 0.0  # m/s
var damage: int = 0  # HP
## Despawn time of a shot that hit nothing (technical, not balance: it only has to outlast the arena).
@export var lifetime: float = 4.0
## Optional burst spawned where the shot ends.
@export var impact_fx: PackedScene
## Released once it has been on screen and then is this share of the screen width beyond its edge
## (straight shots only; fire rain starts above the picture and turns it off).
@export var release_off_screen: bool = true
const OFF_SCREEN_MARGIN: float = 0.25

var direction: Vector3 = Vector3.FORWARD
var _spent: bool = false
var _seen_on_screen: bool = false
var _timer: Timer

func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)
	_timer = Timer.new()
	_timer.name = "LifetimeTimer"
	_timer.one_shot = true
	_timer.wait_time = lifetime
	_timer.autostart = true
	_timer.timeout.connect(_release)
	add_child(_timer)

# --- pooling (NodePool) --------------------------------------------------------------------------

## Inert while parked: nothing it did before can reach the game (no flight, no hits, no timer).
func pool_park() -> void:
	_spent = true
	_timer.stop()
	visible = false
	# deferred: a shot is often released from its own body_entered (a physics callback); a reuse in
	# the same frame defers its changes too, so they land after these
	set_deferred(&"process_mode", Node.PROCESS_MODE_DISABLED)
	set_deferred(&"monitoring", false)
	global_position = NodePool.PARK_POSITION

## As just instantiated; the shooter sets speed, damage and launch() afterwards.
func pool_reuse() -> void:
	_spent = false
	_seen_on_screen = false
	speed = 0.0
	damage = 0
	direction = Vector3.FORWARD
	visible = true
	set_deferred(&"process_mode", Node.PROCESS_MODE_INHERIT)
	set_deferred(&"monitoring", true)
	_timer.start(lifetime)
	for child in get_children():
		if child is GPUParticles3D:
			(child as GPUParticles3D).restart()

func is_spent() -> bool:
	return _spent

func _release() -> void:
	NodePool.give_back(self)

## Places the shot and sends it along `dir` (call after adding it to the tree).
func launch(from: Vector3, dir: Vector3) -> void:
	global_position = from
	direction = dir.normalized()

func _physics_process(delta: float) -> void:
	if not _spent:
		global_position += direction * speed * delta
		if release_off_screen:
			_check_screen()

func _check_screen() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(global_position):
		return
	var view: Rect2 = get_viewport().get_visible_rect()
	var point: Vector2 = camera.unproject_position(global_position)
	if view.has_point(point):
		_seen_on_screen = true
	elif _seen_on_screen and not view.grow(view.size.x * OFF_SCREEN_MARGIN).has_point(point):
		_spent = true
		_release()

func _on_body_entered(body: Node3D) -> void:
	if _spent or body.is_in_group("enemy"):
		return
	if body.is_in_group("player"):
		_hurt(body)
	_expire()

## Damages a body through its Health child; false if it has none.
func _hurt(body: Node) -> bool:
	var health: Health = body.get_node_or_null("Health") as Health
	if health == null:
		push_error("Projectile: %s has no Health child" % body.name)
		return false
	health.take_damage(damage)
	return true

func _expire() -> void:
	if _spent:
		return
	_spent = true
	if impact_fx != null:
		var fx: Node3D = impact_fx.instantiate() as Node3D
		var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
		parent.add_child(fx)
		fx.global_position = global_position
	_release()
