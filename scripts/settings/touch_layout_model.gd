class_name TouchLayoutModel
extends RefCounted
## The player's layout of the on-screen controls. Pure: no nodes; every pixel value is in UI units
## inside the safe area whose size the caller passes (the touch controls' SafeArea/Root).
## - A control the player has not moved sits where the classic touch_controls.gd _layout() put it (corner
##   anchors + margins, so it follows the screen's aspect); a moved one keeps its centre as a
##   fraction (0..1) of the safe area.
## - Scale 0.6..1.6 grows a control around its centre; one opacity 0.3..1.0 for all of them.
## - Rects are always clamped inside the safe area.
## Overlap policy: an edit (move or scale) that would make a control overlap another is refused and
## nothing changes, so the editor can flash the control and snap it back. A stored layout that
## overlaps on the current screen (it was made on another aspect) is not changed either: layout()
## then draws the default layout (keeping opacity and the mirror preset) and says so.

enum Status { OK, CLAMPED, REJECTED_OVERLAP, REJECTED_INVALID }

const STICK: StringName = &"stick"
const ATTACK: StringName = &"attack"
const JUMP: StringName = &"jump"
const PAUSE: StringName = &"pause"
const CAMERA_LEFT: StringName = &"camera_left"
const CAMERA_RIGHT: StringName = &"camera_right"
const CONTROLS: Array[StringName] = [STICK, ATTACK, JUMP, PAUSE, CAMERA_LEFT, CAMERA_RIGHT]

## The classic layout's margins (formerly touch_controls.gd's exports; the touch controls now take
## their layout from this model) and touch_controls.tscn's control sizes;
## tests/test_touch_layout_model.gd fails when they drift from the classic layout.
const EDGE_MARGIN: Vector2 = Vector2(140.0, 90.0)
const BUTTON_GAP: float = 30.0
const TOP_MARGIN: float = 40.0
## The classic _layout() put the jump button this much lower than the attack button (the thumb's arc).
const JUMP_DROP: float = 10.0
const BASE_SIZES: Dictionary[StringName, Vector2] = {
	STICK: Vector2(300.0, 300.0),
	ATTACK: Vector2(180.0, 180.0),
	JUMP: Vector2(150.0, 150.0),
	PAUSE: Vector2(120.0, 120.0),
	CAMERA_LEFT: Vector2(130.0, 130.0),
	CAMERA_RIGHT: Vector2(130.0, 130.0),
}

const MIN_SCALE: float = 0.6
const MAX_SCALE: float = 1.6
const DEFAULT_SCALE: float = 1.0
const MIN_OPACITY: float = 0.3
const MAX_OPACITY: float = 1.0
const DEFAULT_OPACITY: float = 1.0
## A clamp that moves the centre by less than this is not reported as CLAMPED.
const CLAMP_EPSILON: float = 0.01

const FIELD_OPACITY: String = "opacity"
const FIELD_MIRRORED: String = "mirrored"
const FIELD_CONTROLS: String = "controls"
const FIELD_X: String = "x"
const FIELD_Y: String = "y"
const FIELD_SCALE: String = "scale"

## What an edit did: the final centre (px) and, for REJECTED_OVERLAP, the controls in the way.
class Change extends RefCounted:
	var status: Status = Status.REJECTED_INVALID
	var center: Vector2 = Vector2.ZERO
	var blocked_by: Array[StringName] = []

	func _init(p_status: Status, p_center: Vector2 = Vector2.ZERO) -> void:
		status = p_status
		center = p_center

	func accepted() -> bool:
		return status == Status.OK or status == Status.CLAMPED

var opacity: float = DEFAULT_OPACITY
## Left-handed preset: the default positions are mirrored left <-> right.
var mirrored: bool = false
## Centres of moved controls as fractions of the safe area; a missing control is on its default.
var _fractions: Dictionary[StringName, Vector2] = {}
var _scales: Dictionary[StringName, float] = {}

func _init() -> void:
	reset_all()

static func is_control(control: StringName) -> bool:
	return CONTROLS.has(control)

static func is_valid_safe_size(safe_size: Vector2) -> bool:
	return safe_size.is_finite() and safe_size.x > 0.0 and safe_size.y > 0.0

func get_scale(control: StringName) -> float:
	return _scales.get(control, DEFAULT_SCALE)

func is_moved(control: StringName) -> bool:
	return _fractions.has(control)

func size_of(control: StringName) -> Vector2:
	return BASE_SIZES.get(control, Vector2.ZERO) * get_scale(control)

## Centre that the classic touch_controls.gd _layout() gave `control` at scale 1 (mirrored if the preset is on).
func default_center(control: StringName, safe_size: Vector2) -> Vector2:
	var center: Vector2 = _unmirrored_default_center(control, safe_size)
	return Vector2(safe_size.x - center.x, center.y) if mirrored else center

## Final centre: the moved fraction or the default, clamped inside the safe area at its scale.
func center_of(control: StringName, safe_size: Vector2) -> Vector2:
	var wanted: Vector2 = _fractions[control] * safe_size if _fractions.has(control) \
		else default_center(control, safe_size)
	return clamp_center(control, wanted, get_scale(control), safe_size)

func rect_of(control: StringName, safe_size: Vector2) -> Rect2:
	return _rect(control, center_of(control, safe_size), get_scale(control))

## `center` moved just enough to keep the scaled control inside the safe area (centred on an axis
## where it is larger than the area).
func clamp_center(control: StringName, center: Vector2, scale: float, safe_size: Vector2) -> Vector2:
	var half: Vector2 = BASE_SIZES.get(control, Vector2.ZERO) * scale * 0.5
	var result: Vector2 = center
	for axis in 2:
		if half[axis] * 2.0 >= safe_size[axis]:
			result[axis] = safe_size[axis] * 0.5
		else:
			result[axis] = clampf(center[axis], half[axis], safe_size[axis] - half[axis])
	return result

## Pairs [a, b] of controls whose rects overlap (touching edges do not count).
func overlaps(safe_size: Vector2) -> Array[Array]:
	var pairs: Array[Array] = []
	if not is_valid_safe_size(safe_size):
		return pairs
	for i in CONTROLS.size():
		for j in range(i + 1, CONTROLS.size()):
			if rect_of(CONTROLS[i], safe_size).intersects(rect_of(CONTROLS[j], safe_size)):
				pairs.append([CONTROLS[i], CONTROLS[j]])
	return pairs

## The rects to draw: the stored layout, or the defaults when it overlaps on this screen
## (uses_fallback() tells which). Empty for an invalid size.
func layout(safe_size: Vector2) -> Dictionary[StringName, Rect2]:
	var rects: Dictionary[StringName, Rect2] = {}
	if not is_valid_safe_size(safe_size):
		push_error("TouchLayoutModel: safe area size %s is not usable" % safe_size)
		return rects
	var fallback: bool = uses_fallback(safe_size)
	for control in CONTROLS:
		if fallback:
			var center: Vector2 = clamp_center(control, default_center(control, safe_size), DEFAULT_SCALE, safe_size)
			rects[control] = _rect(control, center, DEFAULT_SCALE)
		else:
			rects[control] = rect_of(control, safe_size)
	return rects

func uses_fallback(safe_size: Vector2) -> bool:
	return not overlaps(safe_size).is_empty()

## Moves `control`'s centre to `center` (px); clamped inside, refused when it would overlap.
func move(control: StringName, center: Vector2, safe_size: Vector2) -> Change:
	if not is_control(control) or not center.is_finite() or not is_valid_safe_size(safe_size):
		return Change.new(Status.REJECTED_INVALID)
	var scale: float = get_scale(control)
	var clamped: Vector2 = clamp_center(control, center, scale, safe_size)
	var blocked: Array[StringName] = _blockers(control, clamped, scale, safe_size)
	if not blocked.is_empty():
		var refused := Change.new(Status.REJECTED_OVERLAP, center_of(control, safe_size))
		refused.blocked_by = blocked
		return refused
	_fractions[control] = clamped / safe_size
	var moved: bool = clamped.distance_to(center) > CLAMP_EPSILON
	return Change.new(Status.CLAMPED if moved else Status.OK, clamped)

## Scales `control` around its centre (kept inside); a value outside 0.6..1.6 is clamped to it.
func set_scale(control: StringName, scale: float, safe_size: Vector2) -> Change:
	if not is_control(control) or not is_finite(scale) or not is_valid_safe_size(safe_size):
		return Change.new(Status.REJECTED_INVALID)
	var safe_scale: float = clampf(scale, MIN_SCALE, MAX_SCALE)
	var wanted: Vector2 = _fractions[control] * safe_size if _fractions.has(control) \
		else default_center(control, safe_size)
	var center: Vector2 = clamp_center(control, wanted, safe_scale, safe_size)
	var blocked: Array[StringName] = _blockers(control, center, safe_scale, safe_size)
	if not blocked.is_empty():
		var refused := Change.new(Status.REJECTED_OVERLAP, center_of(control, safe_size))
		refused.blocked_by = blocked
		return refused
	_scales[control] = safe_scale
	return Change.new(Status.OK if safe_scale == scale else Status.CLAMPED, center)

## False (and nothing changes) for NaN / inf; other values are clamped to 0.3..1.0.
func set_opacity(value: float) -> bool:
	if not is_finite(value):
		return false
	opacity = clampf(value, MIN_OPACITY, MAX_OPACITY)
	return true

func reset_control(control: StringName) -> void:
	if is_control(control):
		_fractions.erase(control)
		_scales[control] = DEFAULT_SCALE

## Default positions, scales and opacity, right-handed.
func reset_all() -> void:
	_fractions.clear()
	_scales.clear()
	for control in CONTROLS:
		_scales[control] = DEFAULT_SCALE
	opacity = DEFAULT_OPACITY
	mirrored = false

## Left-handed (or back to right-handed) preset: positions and scales back to the defaults,
## mirrored when `left_handed`; opacity is kept.
func apply_mirror_preset(left_handed: bool) -> void:
	var kept_opacity: float = opacity
	reset_all()
	opacity = kept_opacity
	mirrored = left_handed

func is_default() -> bool:
	return to_dict() == TouchLayoutModel.new().to_dict()

## JSON-ready: {"opacity": f, "mirrored": b, "controls": {"<id>": {"scale": f[, "x": f, "y": f]}}};
## x / y appear only for a moved control.
func to_dict() -> Dictionary:
	var controls: Dictionary = {}
	for control in CONTROLS:
		var entry: Dictionary = {FIELD_SCALE: get_scale(control)}
		if _fractions.has(control):
			entry[FIELD_X] = _fractions[control].x
			entry[FIELD_Y] = _fractions[control].y
		controls[String(control)] = entry
	return {FIELD_OPACITY: opacity, FIELD_MIRRORED: mirrored, FIELD_CONTROLS: controls}

## Replaces the layout with `data` (a to_dict() result, possibly damaged). Every field is checked
## on its own and falls back to its default: NaN, inf, out of range, wrong type, missing. A control
## with only one of x / y stays on its default position. Returns one line per problem.
func from_dict(data: Variant) -> Array[String]:
	var report: Array[String] = []
	reset_all()
	if not data is Dictionary:
		report.append("touch layout is %s, not an object: defaults" % type_string(typeof(data)))
		return report
	var source: Dictionary = data
	for key: Variant in source.keys():
		if not [FIELD_OPACITY, FIELD_MIRRORED, FIELD_CONTROLS].has(key):
			report.append("unknown field '%s' ignored" % str(key))
	var read_opacity: Variant = _number(source, FIELD_OPACITY, MIN_OPACITY, MAX_OPACITY, report, "opacity")
	if read_opacity != null:
		opacity = read_opacity
	if not source.has(FIELD_MIRRORED):
		report.append("mirrored missing: off")
	elif not source[FIELD_MIRRORED] is bool:
		report.append("mirrored = %s is not true / false: off" % str(source[FIELD_MIRRORED]))
	else:
		mirrored = source[FIELD_MIRRORED]
	var controls: Variant = source.get(FIELD_CONTROLS)
	if not controls is Dictionary:
		report.append("controls missing or not an object: defaults")
		return report
	for key: Variant in (controls as Dictionary).keys():
		if not (key is String and is_control(StringName(key as String))):
			report.append("unknown control '%s' ignored" % str(key))
	for control in CONTROLS:
		var name := String(control)
		var entry: Variant = (controls as Dictionary).get(name)
		if not entry is Dictionary:
			report.append("%s missing or not an object: default" % name)
			continue
		var fields: Dictionary = entry
		for key: Variant in fields.keys():
			if not [FIELD_X, FIELD_Y, FIELD_SCALE].has(key):
				report.append("%s: unknown field '%s' ignored" % [name, str(key)])
		var scale: Variant = _number(fields, FIELD_SCALE, MIN_SCALE, MAX_SCALE, report, name + ".scale")
		if scale != null:
			_scales[control] = scale
		if not fields.has(FIELD_X) and not fields.has(FIELD_Y):
			continue
		var x: Variant = _number(fields, FIELD_X, 0.0, 1.0, report, name + ".x")
		var y: Variant = _number(fields, FIELD_Y, 0.0, 1.0, report, name + ".y")
		if x != null and y != null:
			_fractions[control] = Vector2(x as float, y as float)
	return report

# a finite number in [min_value, max_value], else null with a report line
func _number(data: Dictionary, key: String, min_value: float, max_value: float, report: Array[String],
		label: String) -> Variant:
	if not data.has(key):
		report.append("%s missing: default" % label)
		return null
	var value: Variant = data[key]
	if not (value is float or value is int):
		report.append("%s = %s is not a number: default" % [label, str(value)])
		return null
	var number: float = float(value)
	if not is_finite(number) or number < min_value or number > max_value:
		report.append("%s = %s is outside %s..%s: default" % [label, str(value), min_value, max_value])
		return null
	return number

func _blockers(control: StringName, center: Vector2, scale: float, safe_size: Vector2) -> Array[StringName]:
	var blocked: Array[StringName] = []
	var rect: Rect2 = _rect(control, center, scale)
	for other in CONTROLS:
		if other != control and rect.intersects(rect_of(other, safe_size)):
			blocked.append(other)
	return blocked

func _rect(control: StringName, center: Vector2, scale: float) -> Rect2:
	var size: Vector2 = BASE_SIZES.get(control, Vector2.ZERO) * scale
	return Rect2(center - size * 0.5, size)

# the same arithmetic as the classic touch_controls.gd _layout(): a top-left offset from a corner / edge anchor
func _unmirrored_default_center(control: StringName, safe_size: Vector2) -> Vector2:
	var m: Vector2 = EDGE_MARGIN
	var size: Vector2 = BASE_SIZES.get(control, Vector2.ZERO)
	var anchor: Vector2
	var offset: Vector2
	var attack_x: float = -m.x - BASE_SIZES[ATTACK].x
	var right_x: float = -m.x - BASE_SIZES[CAMERA_RIGHT].x
	match control:
		STICK:
			anchor = Vector2(0.0, 1.0)
			offset = Vector2(m.x, -m.y - size.y)
		ATTACK:
			anchor = Vector2(1.0, 1.0)
			offset = Vector2(attack_x, -m.y - size.y)
		JUMP:
			anchor = Vector2(1.0, 1.0)
			offset = Vector2(attack_x - BUTTON_GAP - size.x, -m.y + JUMP_DROP - size.y)
		PAUSE:
			anchor = Vector2(1.0, 0.0)
			offset = Vector2(-m.x - size.x, TOP_MARGIN)
		CAMERA_RIGHT:
			anchor = Vector2(1.0, 0.5)
			offset = Vector2(right_x, -size.y)
		CAMERA_LEFT:
			anchor = Vector2(1.0, 0.5)
			offset = Vector2(right_x - BUTTON_GAP - size.x, -size.y)
		_:
			push_error("TouchLayoutModel: unknown control '%s'" % control)
			return Vector2.ZERO
	return anchor * safe_size + offset + size * 0.5
