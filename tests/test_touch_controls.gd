extends SceneTree
## Headless check of the in-game touch controls layer (scenes/ui/touch_controls.tscn). Run from the
## project folder:
##   Godot --headless --path . -s res://tests/test_touch_controls.gd
## Uses user://test_touch_controls.json; the real save is not touched.
## - the saved TouchLayoutModel is drawn: positions, scale (node size = hit area, the stick's knob
##   and travel), opacity on the whole layer, at 16:9, 19.5:9 and 4:3, and after a SaveGame reload;
## - SaveGame.touch_layout_changed and a safe-area change re-lay it out; an overlapping layout is
##   drawn as the default one;
## - paused tree: touches and clicks are ignored (and left to the menus), whatever is held when the
##   pause begins is released (actions and stick axes);
## - the visibility rule (TouchSupport) the layer and the Controls page share.

const TOUCH_SCENE: String = "res://scenes/ui/touch_controls.tscn"
const TEST_SAVE: String = "user://test_touch_controls.json"
const SIZES: Dictionary[String, Vector2] = {
	"16:9": Vector2(1920.0, 1080.0),
	"19.5:9": Vector2(2340.0, 1080.0),
	"4:3": Vector2(1920.0, 1440.0),
}
const NODE_NAMES: Dictionary[StringName, String] = {
	TouchLayoutModel.STICK: "Stick",
	TouchLayoutModel.ATTACK: "AttackButton",
	TouchLayoutModel.JUMP: "JumpButton",
	TouchLayoutModel.PAUSE: "PauseButton",
	TouchLayoutModel.CAMERA_LEFT: "CameraLeftButton",
	TouchLayoutModel.CAMERA_RIGHT: "CameraRightButton",
}
const TOLERANCE_PX: float = 1.0

var _failures: int = 0
var _save: Node

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_save.save_path = TEST_SAVE
	_cleanup()
	_save.load_game()
	_test_visibility_rule()
	var controls: Node = await _spawn()
	await _test_paused(controls)
	_test_default(controls)
	var layout: TouchLayoutModel = _custom_layout()
	_check(_save.set_touch_layout(layout.to_dict()), "SaveGame takes the custom layout")
	await process_frame
	_test_custom(controls, layout)
	await _test_safe_area_change(controls, layout)
	_test_fallback(controls)
	controls.queue_free()
	await process_frame
	await _test_reload(layout)
	_cleanup()
	print("Touch controls tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _cleanup() -> void:
	for path in [TEST_SAVE, TEST_SAVE + _save.TMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _spawn() -> Node:
	var controls: Node = (load(TOUCH_SCENE) as PackedScene).instantiate()
	root.add_child(controls)
	await process_frame
	await process_frame
	return controls

func _node(controls: Node, id: StringName) -> Control:
	return controls.get_node("SafeArea/Root/" + NODE_NAMES[id]) as Control

func _near_rect(a: Rect2, b: Rect2) -> bool:
	return a.position.distance_to(b.position) <= TOLERANCE_PX and a.size.distance_to(b.size) <= TOLERANCE_PX

## Every node's rect (in the SafeArea's Root) equals `expected`.
func _drawn_as(controls: Node, expected: Dictionary[StringName, Rect2]) -> bool:
	for id: StringName in TouchLayoutModel.CONTROLS:
		var node: Control = _node(controls, id)
		if not _near_rect(Rect2(node.position, node.size), expected[id]):
			printerr("    %s drawn at %s, expected %s" % [id, Rect2(node.position, node.size), expected[id]])
			return false
	return true

# attack moved to the middle, jump 1.4x, stick 0.8x, opacity 50 %
func _custom_layout() -> TouchLayoutModel:
	var layout := TouchLayoutModel.new()
	var hd: Vector2 = SIZES["16:9"]
	layout.move(TouchLayoutModel.ATTACK, Vector2(960.0, 700.0), hd)
	layout.set_scale(TouchLayoutModel.JUMP, 1.4, hd)
	layout.set_scale(TouchLayoutModel.STICK, 0.8, hd)
	layout.set_opacity(0.5)
	return layout

func _touch(index: int, at: Vector2, pressed: bool = true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)

func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	root.push_input(event, true)

func _centre(controls: Node, id: StringName) -> Vector2:
	return _node(controls, id).get_global_rect().get_center()

func _held() -> bool:
	Input.flush_buffered_events()
	return Input.is_action_pressed(&"attack") or Input.is_action_pressed(&"move_right") \
		or Input.is_action_pressed(&"jump")

func _test_paused(controls: Node) -> void:
	print("paused tree")
	controls.call("apply_layout", SIZES["16:9"])
	await process_frame
	var stick: Node = _node(controls, TouchLayoutModel.STICK)
	var attack: Node = _node(controls, TouchLayoutModel.ATTACK)
	_touch(0, _centre(controls, TouchLayoutModel.STICK))
	_drag(0, _centre(controls, TouchLayoutModel.STICK) + Vector2(200.0, 0.0))
	_touch(1, _centre(controls, TouchLayoutModel.ATTACK))
	Input.flush_buffered_events()
	_check(Input.is_action_pressed(&"attack") and Input.is_action_pressed(&"move_right") and stick.call("value").x > 0.9,
		"before: attack held, stick pushed right")
	paused = true
	await process_frame
	await process_frame
	_check(not _held() and stick.call("value") == Vector2.ZERO and not attack.call("is_pressed"),
		"the pause releases the held button and the stick")
	_touch(2, _centre(controls, TouchLayoutModel.JUMP))
	_touch(1, _centre(controls, TouchLayoutModel.ATTACK), false)
	_touch(0, _centre(controls, TouchLayoutModel.STICK), false)
	_touch(3, _centre(controls, TouchLayoutModel.STICK))
	_drag(3, _centre(controls, TouchLayoutModel.STICK) + Vector2(200.0, 0.0))
	_check(not _held() and stick.call("value") == Vector2.ZERO, "touches during the pause press nothing")
	# a menu button under a control must get the click (the emulated-mouse guard steps aside)
	var menu_button := Button.new()
	menu_button.process_mode = Node.PROCESS_MODE_ALWAYS
	menu_button.position = _node(controls, TouchLayoutModel.ATTACK).get_global_rect().position
	menu_button.size = _node(controls, TouchLayoutModel.ATTACK).size
	root.add_child(menu_button)
	var clicks: Array[int] = [0]
	menu_button.pressed.connect(func() -> void: clicks[0] += 1)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = _centre(controls, TouchLayoutModel.ATTACK)
		click.global_position = click.position
		click.pressed = pressed
		root.push_input(click, true)
	_check(clicks[0] == 1, "a click on a menu button over a control reaches the button while paused")
	menu_button.queue_free()
	_touch(2, _centre(controls, TouchLayoutModel.JUMP), false)
	_touch(3, _centre(controls, TouchLayoutModel.STICK), false)
	paused = false
	await process_frame
	_touch(4, _centre(controls, TouchLayoutModel.ATTACK))
	Input.flush_buffered_events()
	_check(Input.is_action_pressed(&"attack"), "resumed: touches work again")
	_touch(4, _centre(controls, TouchLayoutModel.ATTACK), false)
	Input.flush_buffered_events()
	_check(not _held(), "and release normally")

func _test_visibility_rule() -> void:
	print("visibility rule")
	_check(TouchSupport.decide(true, false, false) and TouchSupport.decide(false, true, false)
		and TouchSupport.decide(false, false, true), "shown: allowed on desktop, or touch screen, or phone")
	_check(not TouchSupport.decide(false, false, false), "hidden: desktop without touch, not allowed")
	_check(TouchSupport.controls_visible(false) == (DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")),
		"controls_visible() reads this device")

func _test_default(controls: Node) -> void:
	print("default layout")
	var model := TouchLayoutModel.new()
	for label: String in SIZES:
		controls.call("apply_layout", SIZES[label])
		_check(_drawn_as(controls, model.layout(SIZES[label])), "%s: the classic layout" % label)
	_check(is_equal_approx((controls.get_node("SafeArea/Root") as Control).modulate.a, 1.0), "fully opaque")

func _test_custom(controls: Node, layout: TouchLayoutModel) -> void:
	print("saved layout")
	for label: String in SIZES:
		controls.call("apply_layout", SIZES[label])
		_check(_drawn_as(controls, layout.layout(SIZES[label])) and not layout.uses_fallback(SIZES[label]),
			"%s: drawn as saved" % label)
	controls.call("apply_layout", SIZES["16:9"])
	var jump: Control = _node(controls, TouchLayoutModel.JUMP)
	_check(jump.size.is_equal_approx(TouchLayoutModel.BASE_SIZES[TouchLayoutModel.JUMP] * 1.4), "jump is 1.4x its size")
	var edge: Vector2 = jump.get_global_rect().end - Vector2(3.0, 3.0)
	_check(jump.get_global_rect().has_point(edge) and edge.x > jump.get_global_rect().position.x + 150.0,
		"its hit area grew with it (a point 200 px in is inside)")
	var stick: Control = _node(controls, TouchLayoutModel.STICK)
	var knob: Control = stick.get_node("Knob")
	_check(knob.size.is_equal_approx(Vector2(130.0, 130.0) * 0.8) and is_equal_approx(stick.get("max_radius"), 110.0 * 0.8),
		"stick 0.8x: knob and travel scaled too")
	_check(knob.position.is_equal_approx((stick.size - knob.size) * 0.5), "knob centred in the smaller pad")
	_check(is_equal_approx((controls.get_node("SafeArea/Root") as Control).modulate.a, 0.5), "opacity 50 % on the whole layer")
	var attack: Control = _node(controls, TouchLayoutModel.ATTACK)
	_check((attack.position + attack.size * 0.5).distance_to(Vector2(960.0, 700.0)) < TOLERANCE_PX, "attack moved to the middle")

func _test_safe_area_change(controls: Node, layout: TouchLayoutModel) -> void:
	print("safe area change")
	var safe_area: MarginContainer = controls.get_node("SafeArea")
	var area: Control = controls.get_node("SafeArea/Root")
	safe_area.add_theme_constant_override(&"margin_left", 150)
	safe_area.add_theme_constant_override(&"margin_bottom", 60)
	await process_frame
	await process_frame
	_check(_drawn_as(controls, layout.layout(area.size)), "re-laid out for the new safe area %s" % area.size)
	safe_area.call("update_insets")
	await process_frame
	await process_frame

func _test_fallback(controls: Node) -> void:
	print("overlapping layout")
	var data: Dictionary = TouchLayoutModel.new().to_dict()
	# attack and jump on the same spot: not a damaged save, but unusable on any screen
	data["controls"]["attack"].merge({"x": 0.5, "y": 0.5}, true)
	data["controls"]["jump"].merge({"x": 0.5, "y": 0.5}, true)
	data["opacity"] = 0.7
	_check(_save.set_touch_layout(data), "SaveGame keeps it (overlap depends on the screen)")
	var size: Vector2 = SIZES["16:9"]
	controls.call("apply_layout", size)
	var defaults := TouchLayoutModel.new()
	_check(_drawn_as(controls, defaults.layout(size)), "drawn as the default layout")
	_check(is_equal_approx((controls.get_node("SafeArea/Root") as Control).modulate.a, 0.7), "its opacity is kept")

func _test_reload(layout: TouchLayoutModel) -> void:
	print("after a reload")
	_check(_save.set_touch_layout(layout.to_dict()) and _save.save_game() == OK, "saved to disk")
	_save.touch_layout = TouchLayoutModel.new().to_dict()
	_save.load_game()
	var controls: Node = await _spawn()
	for label: String in SIZES:
		controls.call("apply_layout", SIZES[label])
		_check(_drawn_as(controls, layout.layout(SIZES[label])), "%s: a fresh layer after load_game() draws it" % label)
	controls.queue_free()
	await process_frame
