extends SceneTree
## Headless check of the touch layout model. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_touch_layout_model.gd
## - the model's base sizes are touch_controls.tscn's; its default layout equals the classic
##   touch_controls.gd _layout() (frozen copy below) at 16:9, 19.5:9 and 4:3 (within 1 px), and the
##   touch controls scene, which now draws the model, puts every control there;
## - clamping, overlap refusal, scale, opacity, mirror preset, resets, the fallback for a layout
##   that overlaps on another aspect, and to_dict / from_dict with damaged fields.

const TOUCH_SCENE: String = "res://scenes/ui/touch_controls.tscn"
## Safe-area sizes in UI units (base 1920 × 1080, stretch expand).
const SIZES: Dictionary[String, Vector2] = {
	"16:9": Vector2(1920.0, 1080.0),
	"19.5:9": Vector2(2340.0, 1080.0),
	"4:3": Vector2(1920.0, 1440.0),
}
const TOLERANCE_PX: float = 1.0
const NODE_NAMES: Dictionary[StringName, String] = {
	TouchLayoutModel.STICK: "Stick",
	TouchLayoutModel.ATTACK: "AttackButton",
	TouchLayoutModel.JUMP: "JumpButton",
	TouchLayoutModel.PAUSE: "PauseButton",
	TouchLayoutModel.CAMERA_LEFT: "CameraLeftButton",
	TouchLayoutModel.CAMERA_RIGHT: "CameraRightButton",
}

var _failures: int = 0
var _hd: Vector2 = SIZES["16:9"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	await _test_matches_touch_controls()
	_test_defaults_fit()
	_test_move()
	_test_scale()
	_test_opacity()
	_test_mirror_and_reset()
	_test_fallback()
	_test_serialization()
	_test_from_dict_garbage()
	print("Touch layout model tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _near(a: Vector2, b: Vector2) -> bool:
	return absf(a.x - b.x) <= TOLERANCE_PX and absf(a.y - b.y) <= TOLERANCE_PX

func _test_matches_touch_controls() -> void:
	print("defaults equal the classic touch_controls.gd _layout()")
	# the scene's control sizes (offsets as saved) are the model's base sizes
	var unplaced: Node = (load(TOUCH_SCENE) as PackedScene).instantiate()
	for id: StringName in TouchLayoutModel.CONTROLS:
		var node: Control = unplaced.get_node("SafeArea/Root/" + NODE_NAMES[id]) as Control
		var size := Vector2(node.offset_right - node.offset_left, node.offset_bottom - node.offset_top)
		_check(size == TouchLayoutModel.BASE_SIZES[id], "%s size in the scene %s" % [id, size])
	unplaced.free()
	var model := TouchLayoutModel.new()
	for label: String in SIZES:
		var ok: bool = true
		for id: StringName in TouchLayoutModel.CONTROLS:
			ok = ok and _near(_classic_center(id, SIZES[label]), model.center_of(id, SIZES[label]))
		_check(ok, "%s: every default centre equals the classic _layout() arithmetic" % label)
	# the real scene draws what the model says (it now takes its layout from the model)
	var controls: Node = (load(TOUCH_SCENE) as PackedScene).instantiate()
	root.add_child(controls)
	await process_frame
	var drawn: TouchLayoutModel = controls.call("model")
	drawn.reset_all()
	for label: String in SIZES:
		controls.call("apply_layout", SIZES[label])
		var ok: bool = true
		for id: StringName in TouchLayoutModel.CONTROLS:
			var node: Control = controls.get_node("SafeArea/Root/" + NODE_NAMES[id]) as Control
			var centre: Vector2 = node.position + node.size * 0.5
			ok = ok and _near(centre, _classic_center(id, SIZES[label])) and node.size == TouchLayoutModel.BASE_SIZES[id]
		_check(ok, "%s: the touch controls scene places every control as before" % label)
	controls.queue_free()
	await process_frame

# frozen copy of the pre-stage-4 touch_controls.gd _layout() (edge_margin (140, 90), button_gap 30,
# top_margin 40, jump 10 px lower): the reference the default layout must keep matching
func _classic_center(id: StringName, area: Vector2) -> Vector2:
	var m := Vector2(140.0, 90.0)
	var gap: float = 30.0
	var size: Vector2 = TouchLayoutModel.BASE_SIZES[id]
	var attack_x: float = -m.x - TouchLayoutModel.BASE_SIZES[TouchLayoutModel.ATTACK].x
	var right_x: float = -m.x - TouchLayoutModel.BASE_SIZES[TouchLayoutModel.CAMERA_RIGHT].x
	var anchor: Vector2
	var offset: Vector2
	match id:
		TouchLayoutModel.STICK:
			anchor = Vector2(0.0, 1.0)
			offset = Vector2(m.x, -m.y - size.y)
		TouchLayoutModel.ATTACK:
			anchor = Vector2(1.0, 1.0)
			offset = Vector2(attack_x, -m.y - size.y)
		TouchLayoutModel.JUMP:
			anchor = Vector2(1.0, 1.0)
			offset = Vector2(attack_x - gap - size.x, -m.y + 10.0 - size.y)
		TouchLayoutModel.PAUSE:
			anchor = Vector2(1.0, 0.0)
			offset = Vector2(-m.x - size.x, 40.0)
		TouchLayoutModel.CAMERA_RIGHT:
			anchor = Vector2(1.0, 0.5)
			offset = Vector2(right_x, -size.y)
		_:
			anchor = Vector2(1.0, 0.5)
			offset = Vector2(right_x - gap - size.x, -size.y)
	return anchor * area + offset + size * 0.5

func _test_defaults_fit() -> void:
	print("defaults fit")
	for mirrored: bool in [false, true]:
		var model := TouchLayoutModel.new()
		model.apply_mirror_preset(mirrored)
		for label: String in SIZES:
			var area := Rect2(Vector2.ZERO, SIZES[label])
			var inside: bool = true
			for id: StringName in TouchLayoutModel.CONTROLS:
				var rect: Rect2 = model.rect_of(id, SIZES[label])
				inside = inside and area.encloses(rect) \
					and _near(model.center_of(id, SIZES[label]), model.default_center(id, SIZES[label]))
			_check(inside, "%s%s: every control inside, unclamped" % [label, " mirrored" if mirrored else ""])
			_check(model.overlaps(SIZES[label]).is_empty() and not model.uses_fallback(SIZES[label]),
				"%s%s: no overlap" % [label, " mirrored" if mirrored else ""])

func _test_move() -> void:
	print("move")
	var model := TouchLayoutModel.new()
	var change: TouchLayoutModel.Change = model.move(TouchLayoutModel.STICK, Vector2(400.0, 700.0), _hd)
	_check(change.status == TouchLayoutModel.Status.OK and change.center == Vector2(400.0, 700.0)
		and model.is_moved(TouchLayoutModel.STICK), "free spot: OK")
	_check(_near(model.center_of(TouchLayoutModel.STICK, SIZES["4:3"]), Vector2(400.0, 700.0 * 1440.0 / 1080.0)),
		"stored as a fraction: same relative place at 4:3")
	change = model.move(TouchLayoutModel.STICK, Vector2(-500.0, 5000.0), _hd)
	_check(change.status == TouchLayoutModel.Status.CLAMPED and change.center == Vector2(150.0, 930.0),
		"off-screen: clamped by half its size")
	var before: Vector2 = model.center_of(TouchLayoutModel.JUMP, _hd)
	change = model.move(TouchLayoutModel.JUMP, model.center_of(TouchLayoutModel.ATTACK, _hd), _hd)
	_check(change.status == TouchLayoutModel.Status.REJECTED_OVERLAP and change.blocked_by == [TouchLayoutModel.ATTACK]
		and model.center_of(TouchLayoutModel.JUMP, _hd) == before and not model.is_moved(TouchLayoutModel.JUMP),
		"onto attack: refused, jump unchanged")
	_check(change.center == before, "the refusal reports where jump stays")
	var attack: Rect2 = model.rect_of(TouchLayoutModel.ATTACK, _hd)
	var jump_size: Vector2 = model.size_of(TouchLayoutModel.JUMP)
	var touching := Vector2(attack.position.x - jump_size.x * 0.5, attack.get_center().y)
	_check(model.move(TouchLayoutModel.JUMP, touching, _hd).accepted(), "touching edges are not an overlap")
	for bad: Array in [[&"nope", Vector2(500, 500), _hd], [TouchLayoutModel.STICK, Vector2(NAN, 500), _hd],
			[TouchLayoutModel.STICK, Vector2(INF, 500), _hd], [TouchLayoutModel.STICK, Vector2(500, 500), Vector2.ZERO],
			[TouchLayoutModel.STICK, Vector2(500, 500), Vector2(NAN, 1080)]]:
		_check(model.move(bad[0], bad[1], bad[2]).status == TouchLayoutModel.Status.REJECTED_INVALID,
			"invalid move %s refused" % [bad])

func _test_scale() -> void:
	print("scale")
	var model := TouchLayoutModel.new()
	var change: TouchLayoutModel.Change = model.set_scale(TouchLayoutModel.STICK, 1.3, _hd)
	_check(change.status == TouchLayoutModel.Status.OK and model.size_of(TouchLayoutModel.STICK) == Vector2(390, 390),
		"stick 1.3: 390 px")
	_check(Rect2(Vector2.ZERO, _hd).encloses(model.rect_of(TouchLayoutModel.STICK, _hd)), "still inside")
	change = model.set_scale(TouchLayoutModel.PAUSE, 5.0, _hd)
	_check(change.status == TouchLayoutModel.Status.CLAMPED and model.get_scale(TouchLayoutModel.PAUSE) == 1.6,
		"5.0 -> 1.6, reported as CLAMPED")
	_check(model.rect_of(TouchLayoutModel.PAUSE, _hd).position.y >= 0.0, "pause grown at the top edge stays inside")
	change = model.set_scale(TouchLayoutModel.PAUSE, 0.1, _hd)
	_check(change.status == TouchLayoutModel.Status.CLAMPED and model.get_scale(TouchLayoutModel.PAUSE) == 0.6, "0.1 -> 0.6")
	change = model.set_scale(TouchLayoutModel.ATTACK, 1.6, _hd)
	_check(change.status == TouchLayoutModel.Status.REJECTED_OVERLAP and change.blocked_by.has(TouchLayoutModel.JUMP)
		and model.get_scale(TouchLayoutModel.ATTACK) == 1.0, "attack 1.6 would cover jump: refused")
	_check(model.set_scale(TouchLayoutModel.ATTACK, NAN, _hd).status == TouchLayoutModel.Status.REJECTED_INVALID
		and model.set_scale(&"nope", 1.0, _hd).status == TouchLayoutModel.Status.REJECTED_INVALID, "NaN / unknown refused")

func _test_opacity() -> void:
	print("opacity")
	var model := TouchLayoutModel.new()
	_check(model.opacity == 1.0, "default 1.0 (as today)")
	_check(model.set_opacity(0.5) and model.opacity == 0.5, "0.5 kept")
	_check(model.set_opacity(0.1) and model.opacity == 0.3, "0.1 -> 0.3")
	_check(model.set_opacity(7.0) and model.opacity == 1.0, "7 -> 1.0")
	_check(not model.set_opacity(NAN) and not model.set_opacity(-INF) and model.opacity == 1.0, "NaN / inf refused")

func _test_mirror_and_reset() -> void:
	print("mirror preset and reset")
	var model := TouchLayoutModel.new()
	model.set_opacity(0.6)
	model.move(TouchLayoutModel.STICK, Vector2(600.0, 600.0), _hd)
	model.apply_mirror_preset(true)
	_check(model.mirrored and not model.is_moved(TouchLayoutModel.STICK) and model.opacity == 0.6,
		"left-handed: positions reset, opacity kept")
	for label: String in SIZES:
		var size: Vector2 = SIZES[label]
		var plain := TouchLayoutModel.new()
		var all_mirrored: bool = true
		for id: StringName in TouchLayoutModel.CONTROLS:
			var a: Vector2 = model.center_of(id, size)
			var b: Vector2 = plain.center_of(id, size)
			all_mirrored = all_mirrored and _near(a, Vector2(size.x - b.x, b.y))
		_check(all_mirrored, "%s: every control mirrored left <-> right" % label)
	_check(model.center_of(TouchLayoutModel.STICK, _hd).x > _hd.x * 0.5, "stick on the right")
	model.set_scale(TouchLayoutModel.STICK, 0.8, _hd)
	model.move(TouchLayoutModel.PAUSE, Vector2(960.0, 100.0), _hd)
	model.reset_control(TouchLayoutModel.STICK)
	_check(model.get_scale(TouchLayoutModel.STICK) == 1.0 and model.is_moved(TouchLayoutModel.PAUSE), "reset one control only")
	model.reset_all()
	_check(model.is_default() and not model.mirrored and model.opacity == 1.0, "reset_all: right-handed defaults")

func _test_fallback() -> void:
	print("stored layout that overlaps on this screen")
	var model := TouchLayoutModel.new()
	var data: Dictionary = model.to_dict()
	# made on a wide screen: pause and camera_right close together near the right edge
	data["controls"]["pause"] = {"scale": 1.0, "x": 0.95, "y": 0.4}
	data["controls"]["camera_right"] = {"scale": 1.0, "x": 0.95, "y": 0.5}
	_check(model.from_dict(data).is_empty(), "read without problems")
	_check(not model.uses_fallback(SIZES["4:3"]), "4:3 (taller): no overlap, stored layout drawn")
	var wide := Vector2(2340.0, 300.0)
	_check(model.uses_fallback(wide), "a very short screen: overlap found")
	var rects: Dictionary[StringName, Rect2] = model.layout(wide)
	var plain := TouchLayoutModel.new()
	_check(rects[TouchLayoutModel.PAUSE] == plain.rect_of(TouchLayoutModel.PAUSE, wide), "fallback draws the defaults")
	_check(model.is_moved(TouchLayoutModel.PAUSE), "the stored layout itself is untouched")
	_check(model.layout(Vector2(-1.0, 10.0)).is_empty(), "invalid size: nothing to draw (error printed above)")

func _test_serialization() -> void:
	print("to_dict / from_dict")
	var model := TouchLayoutModel.new()
	model.move(TouchLayoutModel.STICK, Vector2(480.0, 540.0), _hd)
	model.set_scale(TouchLayoutModel.JUMP, 0.8, _hd)
	model.set_opacity(0.45)
	var data: Dictionary = model.to_dict()
	_check(data["controls"]["stick"] == {"scale": 1.0, "x": 0.25, "y": 0.5} and data["controls"]["jump"] == {"scale": 0.8},
		"moved control has x / y, unmoved has only scale")
	var other := TouchLayoutModel.new()
	var report: Array[String] = other.from_dict(JSON.parse_string(JSON.stringify(data)))
	_check(report.is_empty() and other.to_dict() == data, "JSON round trip, nothing reported")
	var defaults: Dictionary = TouchLayoutModel.new().to_dict()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(defaults))
	_check(other.from_dict(parsed).is_empty() and other.is_default(), "defaults read back as defaults")

func _test_from_dict_garbage() -> void:
	print("from_dict with damaged fields")
	var model := TouchLayoutModel.new()
	for value: Variant in [null, 3, "layout", []]:
		var report: Array[String] = model.from_dict(value)
		_check(model.is_default() and report.size() == 1, "%s -> defaults, reported" % type_string(typeof(value)))
	var data: Dictionary = {
		"opacity": NAN,
		"mirrored": "yes",
		"controls": {
			"stick": {"scale": INF, "x": 0.2, "y": 0.7},
			"attack": {"scale": 1.2, "x": 1.5, "y": 0.5},
			"jump": {"scale": "big", "x": 0.6},
			"pause": [],
			"camera_left": {"scale": 0.7, "x": 0.5, "y": 0.5, "z": 1},
			"laser": {"scale": 1.0},
		},
		"theme": "dark",
	}
	var report: Array[String] = model.from_dict(data)
	var text: String = "\n".join(report)
	_check(model.opacity == 1.0 and text.contains("opacity"), "opacity NaN -> 1.0")
	_check(not model.mirrored and text.contains("mirrored"), "mirrored 'yes' -> off")
	_check(model.get_scale(TouchLayoutModel.STICK) == 1.0 and model.is_moved(TouchLayoutModel.STICK),
		"stick: scale inf -> 1.0, valid position kept")
	_check(model.get_scale(TouchLayoutModel.ATTACK) == 1.2 and not model.is_moved(TouchLayoutModel.ATTACK),
		"attack: x 1.5 out of range -> default position, scale kept")
	_check(model.get_scale(TouchLayoutModel.JUMP) == 1.0 and not model.is_moved(TouchLayoutModel.JUMP),
		"jump: bad scale and only x -> defaults")
	_check(not model.is_moved(TouchLayoutModel.PAUSE), "pause: not an object -> default")
	_check(model.is_moved(TouchLayoutModel.CAMERA_LEFT) and model.get_scale(TouchLayoutModel.CAMERA_LEFT) == 0.7,
		"camera_left: extra field ignored, rest kept")
	_check(not model.is_moved(TouchLayoutModel.CAMERA_RIGHT) and text.contains("camera_right missing"),
		"camera_right missing -> default")
	_check(text.contains("unknown control 'laser'") and text.contains("unknown field 'theme'")
		and text.contains("camera_left: unknown field 'z'") and text.contains("jump.y missing"),
		"report names the unknown and missing fields (%d lines)" % report.size())
	data = TouchLayoutModel.new().to_dict()
	data["controls"]["stick"] = {"scale": -1, "x": -0.1, "y": NAN}
	data["opacity"] = 0.1
	report = model.from_dict(data)
	_check(model.get_scale(TouchLayoutModel.STICK) == 1.0 and not model.is_moved(TouchLayoutModel.STICK)
		and model.opacity == 1.0 and report.size() == 4, "negative / NaN / below-range fields -> defaults (4 lines)")
