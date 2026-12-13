class_name PostFx
extends Node
## Post-processing of one level (FxDirector adds it): glow, colour adjustments, tonemap and the
## vignette from JuiceData while Effects are ON; OFF puts back exactly the look the level had before
## the juice pass. The level's Environment is a sub-resource shared by every instance of
## lighting.tscn, so this works on a copy and swaps the original back for OFF: nothing leaks into
## the next scene. The vignette is a CanvasLayer under the HUD (layer 0 < HUD 1 < touch 5) that
## never takes input.

const VIGNETTE_SCENE: String = "res://scenes/fx/vignette.tscn"
const VIGNETTE_STRENGTH: StringName = &"strength"
const VIGNETTE_INNER: StringName = &"inner_radius"
const VIGNETTE_FLASH_COLOR: StringName = &"flash_color"
const VIGNETTE_FLASH_STRENGTH: StringName = &"flash_strength"

## Where the WorldEnvironment is searched (the level); set by FxDirector before adding this node.
var search_root: Node

var _data: JuiceData
var _world: WorldEnvironment
var _original: Environment
var _juiced: Environment
var _vignette: CanvasLayer
var _vignette_rect: ColorRect
var _flash_tween: Tween

func _ready() -> void:
	_data = JuiceData.get_data()
	_world = _find_world_environment()
	if _world == null or _world.environment == null:
		push_warning("PostFx: no WorldEnvironment with an Environment under %s, no glow changes" % search_root)
	else:
		_original = _world.environment
		_juiced = _original.duplicate() as Environment
		_apply_juice(_juiced)
	_build_vignette()
	SaveGame.effects_enabled_changed.connect(_apply)
	_apply(SaveGame.effects_enabled)

func _exit_tree() -> void:
	# the WorldEnvironment leaves with the level anyway; this keeps a reused one clean
	if _world != null and is_instance_valid(_world) and _original != null:
		_world.environment = _original

## True while the juiced look is on screen.
func is_applied() -> bool:
	return _world != null and _juiced != null and _world.environment == _juiced

func get_vignette() -> CanvasLayer:
	return _vignette

func _apply(enabled: bool) -> void:
	var on: bool = enabled and _data.post_ok()
	if _world != null and _original != null:
		_world.environment = _juiced if on else _original
	if _vignette != null:
		_vignette.visible = on and _data.vignette_strength > 0.0
	if not on:
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		var mat: ShaderMaterial = _vignette_rect.material as ShaderMaterial if _vignette_rect != null else null
		if mat != null:
			mat.set_shader_parameter(VIGNETTE_FLASH_STRENGTH, 0.0)

## Brief coloured edge flash around the vignette (hero hurt, key/sword pickup); skipped when Effects OFF.
func pulse_vignette(color: Color, peak: float, duration: float) -> void:
	if not SaveGame.effects_enabled or _vignette == null or _vignette_rect == null:
		return
	var mat: ShaderMaterial = _vignette_rect.material as ShaderMaterial
	if mat == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	mat.set_shader_parameter(VIGNETTE_FLASH_COLOR, Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter(VIGNETTE_FLASH_STRENGTH, peak)
	_flash_tween = create_tween()
	_flash_tween.tween_method(
		func(v: float) -> void: mat.set_shader_parameter(VIGNETTE_FLASH_STRENGTH, v),
		peak, 0.0, duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _apply_juice(environment: Environment) -> void:
	if not _data.post_ok():
		return
	environment.glow_enabled = true
	environment.glow_intensity = _data.glow_intensity
	environment.glow_strength = _data.glow_strength
	environment.glow_bloom = _data.glow_bloom
	environment.glow_hdr_threshold = _data.glow_hdr_threshold
	environment.adjustment_enabled = true
	environment.adjustment_brightness = _data.adjustment_brightness
	environment.adjustment_contrast = _data.adjustment_contrast
	environment.adjustment_saturation = _data.adjustment_saturation
	environment.tonemap_mode = _data.tonemap_mode as Environment.ToneMapper
	environment.tonemap_exposure = _data.tonemap_exposure

func _build_vignette() -> void:
	var scene: PackedScene = load(VIGNETTE_SCENE) as PackedScene
	_vignette = scene.instantiate() as CanvasLayer if scene != null else null
	if _vignette == null:
		push_error("PostFx: %s is missing or not a CanvasLayer, no vignette" % VIGNETTE_SCENE)
		return
	_vignette_rect = _vignette.get_node_or_null("Shade") as ColorRect
	var material: ShaderMaterial = _vignette_rect.material as ShaderMaterial if _vignette_rect != null else null
	if material == null:
		push_error("PostFx: the vignette has no Shade with a ShaderMaterial")
		_vignette.free()
		_vignette = null
		return
	# never in the way of a touch, whatever the scene file says
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = material.duplicate() as ShaderMaterial
	_vignette_rect.material = material
	material.set_shader_parameter(VIGNETTE_STRENGTH, _data.vignette_strength)
	material.set_shader_parameter(VIGNETTE_INNER, _data.vignette_inner_radius)
	material.set_shader_parameter(VIGNETTE_FLASH_STRENGTH, 0.0)
	_vignette.visible = false
	add_child(_vignette)

func _find_world_environment() -> WorldEnvironment:
	if search_root == null:
		return null
	var found: Array[Node] = search_root.find_children("*", "WorldEnvironment", true, false)
	return found[0] as WorldEnvironment if not found.is_empty() else null
