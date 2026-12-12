extends SceneTree
## Headless check of the touch layout editor (scenes/ui/settings/layout_editor.tscn). Run from the
## project folder:
##   Godot --headless --path . -s res://tests/test_touch_editor.gd
## Uses user://test_touch_editor.json; the real save is not touched. Touches are simulated with
## InputEventScreenTouch / InputEventScreenDrag pushed into the viewport.
## - previews: real textures and sizes, no scripts, no input sent while dragging;
## - drag moves (saved only on Done), a second finger is ignored, an overlapping move is refused:
##   red outline + hint, the control stays at its last accepted spot, also after the release;
## - size (with refusal), opacity, Left-handed preset, Reset selected (refused onto a taken spot),
##   Reset all; Cancel discards, asking first when something changed (also ui_cancel);
## - a refused save is shown; a screen change keeps every control inside the safe area;
## - it works while the tree is paused; Done has the focus, the toolbar is joined for keyboard.

const EDITOR_SCENE: String = "res://scenes/ui/settings/layout_editor.tscn"
const TOUCH_SCENE: String = "res://scenes/ui/touch_controls.tscn"
const TEST_SAVE: String = "user://test_touch_editor.json"
const TOLERANCE_PX: float = 1.0

var _failures: int = 0
var _save: Node
var _editor: Control
## [question, on_yes, focus_back] of the last confirm_requested.
var _asked: Array = []
var _closes: Array[bool] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_save.save_path = TEST_SAVE
	_cleanup()
	_save.load_game()
	_save.set_language("en")
	_editor = (load(EDITOR_SCENE) as PackedScene).instantiate() as Control
	root.add_child(_editor)
	_editor.confirm_requested.connect(func(question: StringName, on_yes: Callable, focus: Control) -> void:
		_asked = [question, on_yes, focus])
	_editor.closed.connect(func(saved: bool) -> void: _closes.append(saved))
	await _settle()
	await _test_open()
	_test_previews()
	await _test_drag_and_done()
	await _test_second_pointer()
	await _test_overlap()
	await _test_size_and_opacity()
	await _test_presets_and_resets()
	await _test_cancel()
	await _test_save_refused()
	await _test_screen_change()
	await _test_paused()
	_editor.queue_free()
	await process_frame
	_cleanup()
	print("Touch editor tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _settle() -> void:
	for i in 4:
		await process_frame

func _cleanup() -> void:
	for path in [TEST_SAVE, TEST_SAVE + _save.TMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _area() -> Control:
	return _editor.find_child("Area", true, false)

func _layout() -> TouchLayoutModel:
	return _editor.working_layout()

## Viewport point of a control's centre in the editor.
func _point(id: StringName) -> Vector2:
	return _area().get_global_rect().position + _layout().center_of(id, _area().size)

func _centre(id: StringName) -> Vector2:
	return _layout().center_of(id, _area().size)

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

## Drags `id` by `delta` in `steps` moves with pointer `index`; the pointer stays down.
func _drag_by(id: StringName, delta: Vector2, index: int = 0, steps: int = 4) -> void:
	var start: Vector2 = _point(id)
	_touch(index, start)
	for i in steps:
		_drag(index, start + delta * float(i + 1) / float(steps))

func _no_action_pressed() -> bool:
	Input.flush_buffered_events()
	for action: StringName in InputMap.get_actions():
		if Input.is_action_pressed(action):
			printerr("    %s is pressed" % action)
			return false
	return Input.get_joy_axis(VirtualStick.VIRTUAL_DEVICE, JOY_AXIS_LEFT_X) == 0.0

# like a click on the toggle: flips it and emits toggled
func _toggle_left_handed() -> void:
	var button: Button = _editor.find_child("LeftHandedButton", true, false)
	button.button_pressed = not button.button_pressed

func _reopen() -> void:
	if _editor.visible:
		_editor.close()
	_editor.open()
	await _settle()

func _test_open() -> void:
	print("open")
	await _reopen()
	_check(_editor.visible and _editor.selected() == &"" and not _editor.has_changes(), "opens on the saved layout, nothing selected")
	_check(root.gui_get_focus_owner() == _editor.find_child("DoneButton", true, false), "the focus is on Done")
	var done: Control = _editor.find_child("DoneButton", true, false)
	var cancel: Control = _editor.find_child("CancelButton", true, false)
	_check(done.get_node(done.focus_neighbor_top) == _editor.find_child("ResetAllButton", true, false)
		and cancel.get_node(cancel.focus_neighbor_bottom) == done, "toolbar joined for keyboard / gamepad")
	_check(_editor.hint_text() == tr(&"LAYOUT_HINT"), "hint explains dragging")
	_check(not (_editor.find_child("SizeSlider", true, false) as HSlider).editable
		and (_editor.find_child("ResetSelectedButton", true, false) as Button).disabled, "nothing selected: size and reset selected off")

func _test_previews() -> void:
	print("previews")
	var source: Node = (load(TOUCH_SCENE) as PackedScene).instantiate()
	var looks: bool = true
	var no_scripts: bool = true
	var sizes: bool = true
	for id: StringName in TouchLayoutModel.CONTROLS:
		var copy: Control = _editor.preview(id)
		no_scripts = no_scripts and copy.get_script() == null
		for child in copy.find_children("*", "", true, false):
			no_scripts = no_scripts and child.get_script() == null
		sizes = sizes and copy.size.is_equal_approx(TouchLayoutModel.BASE_SIZES[id])
		var original: Node = source.get_node(_editor.NODE_PATHS[id])
		if id == TouchLayoutModel.STICK:
			looks = looks and (copy.get_node("Pad") as TextureRect).texture == (original.get_node("Pad") as TextureRect).texture \
				and (copy.get_node("Knob") as TextureRect).texture == (original.get_node("Knob") as TextureRect).texture
		else:
			looks = looks and (copy.get_node("Background") as TextureRect).texture == original.get("background") \
				and (copy.get_node("Caption") as Label).text == original.get("caption")
	source.free()
	_check(looks, "the real textures and captions")
	_check(sizes, "the real sizes (scale 1)")
	_check(no_scripts, "no scripts on the previews: they cannot send input")
	var rects: bool = true
	for id: StringName in TouchLayoutModel.CONTROLS:
		var copy: Control = _editor.preview(id)
		rects = rects and Rect2(copy.position, copy.size).is_equal_approx(_layout().rect_of(id, _area().size))
	_check(rects, "every preview where the model puts it")

func _test_drag_and_done() -> void:
	print("drag and Done")
	var start: Vector2 = _centre(&"attack")
	_drag_by(&"attack", Vector2(-500.0, -300.0))
	_check(_editor.selected() == &"attack", "the press selected it")
	_check(_no_action_pressed(), "dragging presses no action (attack included) and moves no stick axis")
	_touch(0, _point(&"attack"), false)
	var moved: Vector2 = _centre(&"attack")
	_check(moved.distance_to(start + Vector2(-500.0, -300.0)) < TOLERANCE_PX, "attack followed the finger")
	_check(_editor.has_changes() and not _save.touch_layout.get("controls", {}).get("attack", {}).has("x"),
		"working copy only: nothing saved yet")
	_editor.find_child("DoneButton", true, false).pressed.emit()
	var saved := TouchLayoutModel.new()
	saved.from_dict(_save.touch_layout)
	_check(not _editor.visible and _closes.back() == true, "Done closes (saved)")
	_check(saved.center_of(&"attack", _area().size).distance_to(moved) < TOLERANCE_PX, "Done saved the new position")
	await _reopen()
	_check(_centre(&"attack").distance_to(moved) < TOLERANCE_PX and not _editor.has_changes(), "reopening shows it")

func _test_second_pointer() -> void:
	print("second finger")
	await _reopen()
	var jump_before: Vector2 = _centre(&"jump")
	var stick_start: Vector2 = _centre(&"stick")
	_touch(0, _point(&"stick"))
	_touch(1, _point(&"jump"))
	_drag(1, _point(&"jump") + Vector2(-200.0, -200.0))
	_check(_editor.selected() == &"stick" and _centre(&"jump") == jump_before, "a second finger selects and moves nothing")
	_drag(0, _point(&"stick") + Vector2(150.0, -100.0))
	_check(_centre(&"stick").distance_to(stick_start + Vector2(150.0, -100.0)) < TOLERANCE_PX, "the first finger still drags")
	_touch(1, _point(&"jump"), false)
	_touch(0, _point(&"stick"), false)
	_drag(1, _point(&"jump") + Vector2(-300.0, 0.0))
	_check(_centre(&"jump") == jump_before, "after both lifts, a stray drag moves nothing")

func _test_overlap() -> void:
	print("overlap refusal")
	await _reopen()
	_editor.find_child("ResetAllButton", true, false).pressed.emit()
	await process_frame
	# camera_left towards camera_right: the gap is 30 px, so 25 px is fine and 60 px is not
	var start: Vector2 = _point(&"camera_left")
	_touch(0, start)
	_drag(0, start + Vector2(25.0, 0.0))
	var valid: Vector2 = _centre(&"camera_left")
	_check(_editor.refused().is_empty(), "25 px closer: accepted")
	_drag(0, start + Vector2(60.0, 0.0))
	_check(_editor.refused().has(&"camera_left") and _editor.refused().has(&"camera_right"), "60 px: refused, both outlined red")
	_check(_editor.hint_text() == "Buttons can't overlap", "hint: 'Buttons can't overlap'")
	_check(_centre(&"camera_left").distance_to(valid) < TOLERANCE_PX, "the control stays at its last valid spot")
	_touch(0, start + Vector2(60.0, 0.0), false)
	_check(_centre(&"camera_left").distance_to(valid) < TOLERANCE_PX and _editor.refused().is_empty(),
		"released: no jump, red outline gone")
	_check(_layout().overlaps(_area().size).is_empty(), "the working layout never overlaps")

func _test_size_and_opacity() -> void:
	print("size and opacity")
	await _reopen()
	_editor.find_child("ResetAllButton", true, false).pressed.emit()
	var size_slider: HSlider = _editor.find_child("SizeSlider", true, false)
	var opacity_slider: HSlider = _editor.find_child("OpacitySlider", true, false)
	_touch(0, _point(&"jump"))
	_touch(0, _point(&"jump"), false)
	_check(_editor.selected() == &"jump" and size_slider.editable, "a tap selects jump, the size slider is on")
	size_slider.value = 1.4
	_check(_editor.preview(&"jump").size.is_equal_approx(TouchLayoutModel.BASE_SIZES[&"jump"] * 1.4)
		and _editor.find_child("SizeValue", true, false).text == "1.40×", "size 1.4x applies to the preview")
	_touch(0, _point(&"camera_left"))
	_touch(0, _point(&"camera_left"), false)
	size_slider.value = 1.6
	_check(is_equal_approx(_layout().get_scale(&"camera_left"), 1.0) and is_equal_approx(size_slider.value, 1.0)
		and _editor.hint_text() == "Buttons can't overlap" and _editor.refused().has(&"camera_right"),
		"1.6x camera left would cover camera right: refused, slider back at 1.0")
	opacity_slider.value = 0.5
	_check(is_equal_approx((_editor.find_child("Previews", true, false) as Control).modulate.a, 0.5)
		and _editor.find_child("OpacityValue", true, false).text == "50%", "opacity 50 % on the previews")
	opacity_slider.value = 0.1
	_check(is_equal_approx(_layout().opacity, 0.3), "opacity stops at 30 %")
	opacity_slider.value = 0.5
	_editor.find_child("DoneButton", true, false).pressed.emit()
	var saved := TouchLayoutModel.new()
	saved.from_dict(_save.touch_layout)
	_check(is_equal_approx(saved.get_scale(&"jump"), 1.4) and is_equal_approx(saved.opacity, 0.5), "Done saves size and opacity")

func _test_presets_and_resets() -> void:
	print("presets and resets")
	await _reopen()
	_toggle_left_handed()
	var mirrored: bool = _layout().mirrored
	var stick: Vector2 = _centre(&"stick")
	_check(mirrored and stick.x > _area().size.x * 0.5 and _centre(&"attack").x < _area().size.x * 0.5,
		"Left-handed: stick right, attack left")
	_check(is_equal_approx(_layout().opacity, 0.5) and is_equal_approx(_layout().get_scale(&"jump"), 1.0),
		"the preset keeps the opacity, resets sizes")
	var preview_centre: Vector2 = _editor.preview(&"stick").position + _editor.preview(&"stick").size * 0.5
	_check(preview_centre.distance_to(stick) < TOLERANCE_PX, "previews follow the preset")
	_toggle_left_handed()
	_check(not _layout().mirrored, "pressed again: right-handed")
	# reset selected: back to its default spot, refused when that spot is taken
	var attack_default: Vector2 = _centre(&"attack")
	_drag_by(&"attack", Vector2(-600.0, -350.0))
	_touch(0, _point(&"attack"), false)
	_drag_by(&"jump", attack_default - _centre(&"jump"))
	_touch(0, _point(&"jump"), false)
	_touch(0, _point(&"attack"))
	_touch(0, _point(&"attack"), false)
	var away: Vector2 = _centre(&"attack")
	_editor.find_child("ResetSelectedButton", true, false).pressed.emit()
	_check(_centre(&"attack") == away and _editor.hint_text() == "Buttons can't overlap" and _editor.refused().has(&"jump"),
		"Reset selected onto a taken spot: refused")
	_touch(0, _point(&"jump"))
	_touch(0, _point(&"jump"), false)
	_editor.find_child("ResetSelectedButton", true, false).pressed.emit()
	_check(not _layout().is_moved(&"jump"), "Reset selected puts jump back")
	_touch(0, _point(&"attack"))
	_touch(0, _point(&"attack"), false)
	_editor.find_child("ResetSelectedButton", true, false).pressed.emit()
	_check(not _layout().is_moved(&"attack"), "now attack can go back too")
	_drag_by(&"stick", Vector2(300.0, -200.0))
	_touch(0, _point(&"stick"), false)
	_editor.find_child("ResetAllButton", true, false).pressed.emit()
	_check(_layout().is_default(), "Reset all: the default layout (opacity included)")
	_check(is_equal_approx((_editor.find_child("OpacitySlider", true, false) as HSlider).value, 1.0)
		and not (_editor.find_child("LeftHandedButton", true, false) as Button).button_pressed, "sliders and toggle follow")

func _test_cancel() -> void:
	print("cancel")
	await _reopen()
	var saved_before: Dictionary = _save.touch_layout.duplicate(true)
	_asked = []
	_editor.find_child("CancelButton", true, false).pressed.emit()
	_check(not _editor.visible and _asked.is_empty() and _closes.back() == false, "no changes: Cancel closes at once")
	await _reopen()
	_drag_by(&"pause", Vector2(-400.0, 100.0))
	_touch(0, _point(&"pause"), false)
	_editor.find_child("CancelButton", true, false).pressed.emit()
	_check(_editor.visible and _asked.size() == 3 and _asked[0] == &"LAYOUT_DISCARD_QUESTION", "changes: Cancel asks first")
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	_asked = []
	root.push_input(event)
	_check(_editor.visible and _asked.size() == 3, "ui_cancel asks the same question")
	(_asked[1] as Callable).call()
	_check(not _editor.visible and _closes.back() == false and _save.touch_layout == saved_before, "Yes discards: save unchanged")
	await _reopen()
	_check(not _editor.has_changes() and not _layout().is_moved(&"pause"), "reopened on the saved layout")

func _test_save_refused() -> void:
	print("refused save")
	await _reopen()
	var good: Dictionary = _save.touch_layout.duplicate(true)
	# a save that cannot be stored: the editor shows it and stays open (SaveGame logs it too)
	_layout().opacity = NAN
	_editor.find_child("DoneButton", true, false).pressed.emit()
	_check(_editor.visible and _editor.hint_text() == tr(&"LAYOUT_SAVE_FAILED"), "refused: message shown, editor stays open")
	_check(_save.touch_layout == good, "nothing stored")
	_layout().opacity = 1.0
	_editor.close()

func _test_screen_change() -> void:
	print("screen change")
	await _reopen()
	# move camera right up along the right edge, then make the safe area narrower and shorter
	_drag_by(&"camera_right", Vector2(0.0, -300.0))
	_touch(0, _point(&"camera_right"), false)
	var safe_area: MarginContainer = _editor.get_node("SafeArea")
	safe_area.add_theme_constant_override(&"margin_right", 300)
	safe_area.add_theme_constant_override(&"margin_top", 120)
	await _settle()
	var inside: bool = true
	var area := Rect2(Vector2.ZERO, _area().size)
	for id: StringName in TouchLayoutModel.CONTROLS:
		var copy: Control = _editor.preview(id)
		inside = inside and area.grow(0.5).encloses(Rect2(copy.position, copy.size))
	_check(inside, "narrower safe area %s: every control re-clamped inside" % _area().size)
	safe_area.call("update_insets")
	await _settle()
	_editor.close()

func _test_paused() -> void:
	print("paused tree")
	paused = true
	await _reopen()
	var start: Vector2 = _centre(&"jump")
	_drag_by(&"jump", Vector2(-200.0, -150.0))
	_touch(0, _point(&"jump"), false)
	_check(_centre(&"jump").distance_to(start + Vector2(-200.0, -150.0)) < TOLERANCE_PX, "dragging works while paused")
	_check(_no_action_pressed(), "still no input sent")
	_editor.find_child("DoneButton", true, false).pressed.emit()
	_check(not _editor.visible, "Done works while paused")
	paused = false
