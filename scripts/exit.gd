extends Area3D

signal reached

const COLOR_LOCKED: Color = Color(1.0, 0.72, 0.25, 0.36)
const COLOR_OPEN: Color = Color(0.28, 0.96, 0.56, 0.58)

@onready var _beam: MeshInstance3D = get_node_or_null("PortalBeam") as MeshInstance3D
var _beam_mat: ShaderMaterial

func _ready() -> void:
	if _beam != null and _beam.material_override is ShaderMaterial:
		_beam_mat = (_beam.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		_beam.material_override = _beam_mat
	set_unlocked(false)

func set_unlocked(unlocked: bool) -> void:
	if _beam_mat != null:
		_beam_mat.set_shader_parameter(&"beam_color", COLOR_OPEN if unlocked else COLOR_LOCKED)

func _on_body_entered(body: Node3D) -> void:
	if body != null and body.is_in_group("player"):
		reached.emit()
