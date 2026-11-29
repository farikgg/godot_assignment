class_name ModelFlash
extends Node
## Wind-up telegraph and hit flash of one enemy model, drawn by the shared overlay material
## (resources/materials/enemy_overlay.tres with shaders/enemy_overlay.gdshader). Every mesh keeps
## its own state in instance uniforms, so no material or mesh is created per telegraph or per hit.
## The overlay is attached only while something shows (or during a prewarm), so an idle enemy
## costs no extra draw. The shader caps the flash while a telegraph runs: the warning stays red.

const MATERIAL_PATH: String = "res://resources/materials/enemy_overlay.tres"
const TELEGRAPH_COLOR: StringName = &"telegraph_color"
const TELEGRAPH_AMOUNT: StringName = &"telegraph_amount"
const FLASH_AMOUNT: StringName = &"flash_amount"
const FLASH_COLOR: StringName = &"flash_color"
const FLASH_LIMIT: StringName = &"flash_limit_in_telegraph"

var _meshes: Array[GeometryInstance3D] = []
var _material: ShaderMaterial
var _data: JuiceData
var _telegraph: float = 0.0
var _flash: float = 0.0
var _prewarming: bool = false
var _attached: bool = false
var _telegraph_tween: Tween
var _flash_tween: Tween

## Collects the meshes under `root` (call once, after the model is in the tree).
func setup(root: Node3D) -> void:
	_data = JuiceData.get_data()
	_material = load(MATERIAL_PATH) as ShaderMaterial
	if _material == null:
		push_error("ModelFlash: %s is missing or not a ShaderMaterial, no telegraph or flash" % MATERIAL_PATH)
	else:
		# shared by every enemy: the same values each time, nothing per instance
		_material.set_shader_parameter(FLASH_COLOR, _data.hit_flash_color)
		_material.set_shader_parameter(FLASH_LIMIT, _data.hit_flash_limit_in_telegraph)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node as GeometryInstance3D)
	if _meshes.is_empty():
		push_warning("ModelFlash: no meshes under %s, the flash will not show" % root.name)

## Wind-up: fades the telegraph tint from 0 to `peak_alpha` over `time` seconds.
func play(color: Color, peak_alpha: float, time: float) -> void:
	stop()
	_set_all(TELEGRAPH_COLOR, color)
	# the tween belongs to this node, so it pauses with the game and dies with the enemy
	_telegraph_tween = create_tween()
	_telegraph_tween.tween_method(_set_telegraph, 0.0, clampf(peak_alpha, 0.0, 1.0), maxf(time, 0.0))

## Ends the telegraph (the hit flash, if any, keeps playing).
func stop() -> void:
	if _telegraph_tween != null and _telegraph_tween.is_valid():
		_telegraph_tween.kill()
	_set_telegraph(0.0)

## Hit flash: jumps to JuiceData.hit_flash_peak and fades out over hit_flash_sec.
func flash_hit() -> void:
	if _material == null or _data.hit_flash_sec <= 0.0:
		return
	clear_flash()
	# shown in the hit's own frame: a tween only applies its first value on its next step
	_set_flash(_data.hit_flash_peak)
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash, _data.hit_flash_peak, 0.0, _data.hit_flash_sec)

## Removes the hit flash at once (Effects switched OFF).
func clear_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_set_flash(0.0)

## Attaches the overlay with nothing showing (alpha 0), so its pipeline is compiled while drawn.
func set_prewarming(value: bool) -> void:
	_prewarming = value
	_update_overlay()

func telegraph_amount() -> float:
	return _telegraph

func flash_amount() -> float:
	return _flash

func is_overlay_attached() -> bool:
	return _attached

func _set_telegraph(value: float) -> void:
	_telegraph = value
	_set_all(TELEGRAPH_AMOUNT, value)
	_update_overlay()

func _set_flash(value: float) -> void:
	_flash = value
	_set_all(FLASH_AMOUNT, value)
	_update_overlay()

func _set_all(parameter: StringName, value: Variant) -> void:
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.set_instance_shader_parameter(parameter, value)

# attach / detach only on a change, not on every tween step
func _update_overlay() -> void:
	var showing: bool = _material != null and (_telegraph > 0.0 or _flash > 0.0 or _prewarming)
	if showing == _attached:
		return
	_attached = showing
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = _material if showing else null
