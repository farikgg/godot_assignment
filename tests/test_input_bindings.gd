extends SceneTree
## Headless check of the InputBindings autoload. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_input_bindings.gd
## Uses user://test_input_bindings.json; the real save is not touched.
## - registered right after SaveGame; starts on the project defaults;
## - a change rewrites only key / mouse events in InputMap: gamepad events and the touch stick's
##   JOY_AXIS events (fake device 8) keep working; pause and ui_* are never touched;
## - every change is saved, released and signalled; a loaded save is applied; reset_all restores
##   the project defaults.

const TEST_SAVE: String = "user://test_input_bindings.json"
## VirtualStick.VIRTUAL_DEVICE (not referenced directly: the class needs the scene tree's autoloads).
const STICK_DEVICE: int = 8

var _failures: int = 0
var _save: Node
var _bindings: Node
var _signals: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_bindings = root.get_node_or_null("InputBindings")
	_save.save_path = TEST_SAVE
	_cleanup()
	_save.load_game()
	_test_registration()
	if _bindings == null:
		_finish()
		return
	_bindings.bindings_changed.connect(func() -> void: _signals += 1)
	_test_defaults_applied()
	_test_rebind_keeps_gamepad()
	await _test_release_and_save()
	_test_refusals_leave_input_map()
	_test_load_applies()
	_test_reset_all()
	_finish()

func _finish() -> void:
	if _bindings != null:
		_bindings.reset_all()
	_save.save_game()
	_cleanup()
	print("InputBindings tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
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

func _key_event(code: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return event

# key / mouse entries of `action` in InputMap, in order
func _input_entries(action: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: InputEvent in InputMap.action_get_events(action):
		var entry: Dictionary = BindingCodec.encode(event)
		if not entry.is_empty():
			result.append(entry)
	return result

# every non key / mouse event of `action`, as text, to compare before / after
func _other_events(action: StringName) -> Array[String]:
	var result: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if not (event is InputEventKey or event is InputEventMouseButton):
			result.append(event.as_text())
	return result

func _all_events(action: StringName) -> Array[String]:
	var result: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(action):
		result.append(event.as_text())
	return result

func _stick(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var motion := InputEventJoypadMotion.new()
	motion.device = STICK_DEVICE
	motion.axis = axis
	motion.axis_value = value
	return motion

func _non_empty(slots: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in slots:
		if not entry.is_empty():
			result.append(entry)
	return result

func _test_registration() -> void:
	print("registration")
	_check(_bindings != null, "InputBindings autoload exists")
	var names: Array[String] = []
	for child in root.get_children():
		names.append(child.name)
	_check(names.find("InputBindings") == names.find("SaveGame") + 1, "registered right after SaveGame")

func _test_defaults_applied() -> void:
	print("defaults")
	var actions: Array[StringName] = _bindings.actions()
	_check(actions.size() == 8 and not actions.has(&"pause") and not actions.has(&"debug_fps_overlay")
		and not actions.has(&"ui_accept"), "8 rebindable actions, pause / debug / ui left out")
	_check(_bindings.get_slots(&"attack") == [BindingCodec.make_key(KEY_J), BindingCodec.make_mouse(MOUSE_BUTTON_LEFT)],
		"attack: J + left mouse (X dropped)")
	_check(_bindings.is_default(), "starts on the defaults")
	var same: bool = true
	for action in actions:
		same = same and _input_entries(action) == _non_empty(_bindings.get_slots(action))
	_check(same, "InputMap key / mouse events equal the model")
	_check(_bindings.is_reserved(_key_event(KEY_P)) and _bindings.is_reserved(_key_event(KEY_ESCAPE)),
		"pause's P and Esc are reserved")

func _test_rebind_keeps_gamepad() -> void:
	print("rebinding keeps gamepad and stick events")
	var pads: Dictionary[StringName, Array] = {}
	for action: StringName in _bindings.actions():
		pads[action] = _other_events(action)
	var pause_before: Array[String] = _all_events(&"pause")
	var accept_before: Array[String] = _all_events(&"ui_accept")
	var change: BindingModel.Change = _bindings.set_binding(&"jump", 0, _key_event(KEY_K))
	_check(change.status == BindingModel.Status.OK, "jump -> K")
	_check(InputMap.event_is_action(_key_event(KEY_K), &"jump") and not InputMap.event_is_action(_key_event(KEY_SPACE), &"jump"),
		"K jumps, Space no longer does")
	change = _bindings.set_binding(&"move_left", 0, _key_event(KEY_D))
	_check(change.status == BindingModel.Status.SWAPPED and change.other_action == &"move_right", "move_left takes D: swapped")
	_check(InputMap.event_is_action(_key_event(KEY_D), &"move_left") and InputMap.event_is_action(_key_event(KEY_A), &"move_right")
		and not InputMap.event_is_action(_key_event(KEY_D), &"move_right"), "InputMap follows the swap")
	_bindings.set_binding(&"move_forward", 1, BindingCodec.make_mouse(MOUSE_BUTTON_RIGHT))
	_bindings.clear_binding(&"move_back", 1)
	var kept: bool = true
	for action: StringName in _bindings.actions():
		kept = kept and _other_events(action) == pads[action]
	_check(kept, "every gamepad event of every action unchanged")
	var pad_jump := InputEventJoypadButton.new()
	pad_jump.button_index = JOY_BUTTON_A
	_check(InputMap.event_is_action(pad_jump, &"jump"), "gamepad A still jumps")
	_check(InputMap.event_is_action(_stick(JOY_AXIS_LEFT_X, -1.0), &"move_left")
		and InputMap.event_is_action(_stick(JOY_AXIS_LEFT_X, 1.0), &"move_right")
		and InputMap.event_is_action(_stick(JOY_AXIS_LEFT_Y, -1.0), &"move_forward")
		and InputMap.event_is_action(_stick(JOY_AXIS_LEFT_Y, 1.0), &"move_back"), "touch stick axes (device 8) still move")
	_check(_all_events(&"pause") == pause_before and _all_events(&"ui_accept") == accept_before, "pause and ui_accept untouched")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	_check(InputMap.event_is_action(right, &"move_forward"), "a mouse button binding works")

func _test_release_and_save() -> void:
	print("change: release, save, signal")
	var handler := PlayerInputHandler.new()
	root.add_child(handler)
	await process_frame
	handler._unhandled_input(_key_event(KEY_W))
	_check(handler.move == Vector2(0.0, -1.0), "handler moves forward while W is held")
	var signals_before: int = _signals
	_bindings.set_binding(&"camera_left", 1, _key_event(KEY_Z))
	_check(handler.move == Vector2.ZERO, "a change releases the held move")
	_check(_signals == signals_before + 1, "bindings_changed emitted once")
	_check(_save.key_bindings["camera_left"] == [BindingCodec.make_key(KEY_Q), BindingCodec.make_key(KEY_Z)]
		and _save.has_pending_save(), "SaveGame has the new bindings, save queued")
	_save.save_game()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	_check(parsed is Dictionary and (parsed as Dictionary)["key_bindings"]["camera_left"][1]["code"] == float(KEY_Z),
		"written to the file")
	_bindings.set_binding(&"camera_left", 1, _key_event(KEY_Z))
	_check(_signals == signals_before + 1, "the same key again: no change, no signal")
	handler.queue_free()
	await process_frame

func _test_refusals_leave_input_map() -> void:
	print("refusals change nothing")
	var before: Dictionary = {}
	for action: StringName in _bindings.actions():
		before[action] = _all_events(action)
	var signals_before: int = _signals
	_check(_bindings.set_binding(&"jump", 1, _key_event(KEY_ESCAPE)).status == BindingModel.Status.REJECTED_RESERVED, "Esc refused")
	_check(_bindings.set_binding(&"jump", 1, _key_event(KEY_F3)).status == BindingModel.Status.REJECTED_RESERVED, "F3 refused")
	_check(_bindings.set_binding(&"pause", 0, _key_event(KEY_K)).status == BindingModel.Status.REJECTED_INVALID, "pause not rebindable")
	_check(_bindings.set_binding(&"jump", 0, InputEventJoypadButton.new()).status == BindingModel.Status.REJECTED_INVALID,
		"gamepad event refused")
	_check(_bindings.clear_binding(&"jump", 0).status == BindingModel.Status.REJECTED_LAST_BINDING, "jump's last key kept")
	var same: bool = true
	for action: StringName in _bindings.actions():
		same = same and _all_events(action) == before[action]
	_check(same and _signals == signals_before, "InputMap unchanged, no signal")

func _test_load_applies() -> void:
	print("a loaded save is applied")
	var data: Dictionary = _save.to_dict()
	data["key_bindings"]["attack"] = [{"type": "key", "code": KEY_L}, {"type": "mouse", "code": MOUSE_BUTTON_MIDDLE}]
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	_save.load_game()
	_check(_bindings.get_slots(&"attack") == [BindingCodec.make_key(KEY_L), BindingCodec.make_mouse(MOUSE_BUTTON_MIDDLE)],
		"the model follows the file")
	_check(InputMap.event_is_action(_key_event(KEY_L), &"attack") and not InputMap.event_is_action(_key_event(KEY_J), &"attack"),
		"InputMap follows the file")
	var pad_attack := InputEventJoypadButton.new()
	pad_attack.button_index = JOY_BUTTON_X
	_check(InputMap.event_is_action(pad_attack, &"attack"), "gamepad X still attacks")

func _test_reset_all() -> void:
	print("reset_all")
	_bindings.reset_all()
	_check(_bindings.is_default() and _save.key_bindings == BindingDefaults.new_model().to_dict(), "model and save on the defaults")
	var defaults: Dictionary[StringName, Array] = BindingDefaults.default_events()
	var same: bool = true
	for action: StringName in defaults:
		var expected: Array[Dictionary] = []
		for event: InputEvent in defaults[action]:
			expected.append(BindingCodec.encode(event))
		same = same and _input_entries(action) == expected
	_check(same, "InputMap key / mouse events are the project defaults again")
	_check(InputMap.event_is_action(_key_event(KEY_SPACE), &"jump") and InputMap.event_is_action(_key_event(KEY_A), &"move_left")
		and not InputMap.event_is_action(_key_event(KEY_X), &"attack"), "Space jumps, A moves left, X does not attack")
	_check(InputMap.event_is_action(_stick(JOY_AXIS_LEFT_X, -1.0), &"move_left"), "stick still moves after the reset")
