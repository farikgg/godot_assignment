extends MeshInstance3D
## Projects a soft dark disc onto the world floor below a floating pickup so its height
## and platform placement are immediately clear under an orthographic camera.

const WORLD_MASK: int = 1

@export var max_distance: float = 12.0
@export var near_scale: float = 1.0
@export var far_scale: float = 0.45
@export var surface_offset: float = 0.025

var _placed: bool = false

func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

func _physics_process(_delta: float) -> void:
	if _placed:
		return
	var parent_3d: Node3D = get_parent() as Node3D
	if parent_3d == null or not parent_3d.is_inside_tree():
		return
	var from: Vector3 = parent_3d.global_position + Vector3.UP * 0.25
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * max_distance, WORLD_MASK)
	query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	_placed = true
	set_physics_process(false)
	if hit.is_empty():
		visible = false
		return
	var point: Vector3 = hit["position"] as Vector3
	global_position = point + Vector3.UP * surface_offset
	var height: float = clampf((from.y - point.y) / max_distance, 0.0, 1.0)
	scale = Vector3.ONE * lerpf(near_scale, far_scale, height)
	visible = true
