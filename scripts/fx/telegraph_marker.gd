class_name TelegraphMarker
extends Node3D
## Warning circle on the floor: grows to full size over grow(time), then emits `finished`.
## Used by the cave-in spawner (dark shadow) and the boss's fire rain (red circle with «!»).
## The owner hands it back (NodePool.give_back), so the circle can stay until the thing it warns
## about lands. Pooled: configure() after taking it, pool_park() / pool_reuse() reset it.

signal finished

@export var radius: float = 0.7
@export var color: Color = Color(0.05, 0.05, 0.09, 0.55)
## Shows the «!» sign above the circle.
@export var show_mark: bool = false
## Circle size at the start of grow(), as a share of radius.
@export var start_scale: float = 0.15

@onready var _circle: MeshInstance3D = $Circle
@onready var _mark: Label3D = $Mark

var _tween: Tween
# radius and colour the current mesh was built with
var _mesh_radius: float = -1.0
var _mesh_color: Color

func _ready() -> void:
	_build_mesh()
	_circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.visible = show_mark

## Sets the look after the marker is in the tree; the mesh is rebuilt only when it changes.
func configure(p_radius: float, p_color: Color, p_show_mark: bool) -> void:
	radius = p_radius
	color = p_color
	show_mark = p_show_mark
	_mark.visible = show_mark
	_build_mesh()

## Grows the circle over `time` seconds; the tween pauses with the game.
func grow(time: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_circle, "scale", Vector3.ONE, maxf(time, 0.01)) \
		.from(Vector3(start_scale, 1.0, start_scale))
	_tween.finished.connect(finished.emit)

func pool_park() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	for connection in finished.get_connections():
		finished.disconnect(connection["callable"])
	visible = false
	global_position = NodePool.PARK_POSITION

func pool_reuse() -> void:
	visible = true
	_circle.scale = Vector3(start_scale, 1.0, start_scale)

func is_growing() -> bool:
	return _tween != null and _tween.is_running()

func _build_mesh() -> void:
	if is_equal_approx(_mesh_radius, radius) and _mesh_color == color:
		return
	_mesh_radius = radius
	_mesh_color = color
	_circle.mesh = _make_mesh()

func _make_mesh() -> CylinderMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.02
	mesh.radial_segments = 32
	mesh.material = material
	return mesh
