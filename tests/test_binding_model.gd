extends SceneTree
## Headless check of the key binding model. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_binding_model.gd
## - BindingCodec: key / mouse round trip, gamepad / touch / wheel refused, garbage entries
##   (wrong types, JSON floats, huge ints, extra fields) refused;
## - BindingModel: fixed actions and reserved keys, swap between actions and inside one action,
##   last-binding protection, reset of one action (with the cascade) and of all, to_dict / from_dict
##   with per-entry fallback and a report of what was dropped.

var _failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_test_codec_round_trip()
	_test_codec_garbage()
	_test_construction()
	_test_reserved()
	_test_swap()
	_test_last_binding()
	_test_reset()
	_test_serialization()
	_test_from_dict_garbage()
	print("Binding model tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _key(code: int) -> Dictionary:
	return BindingCodec.make_key(code)

func _mouse(button: int) -> Dictionary:
	return BindingCodec.make_mouse(button)

# the project's rebindable defaults (attack without X since stage 1)
func _defaults() -> Dictionary:
	return {
		&"move_left": [_key(KEY_A), _key(KEY_LEFT)],
		&"move_right": [_key(KEY_D), _key(KEY_RIGHT)],
		&"move_forward": [_key(KEY_W), _key(KEY_UP)],
		&"move_back": [_key(KEY_S), _key(KEY_DOWN)],
		&"jump": [_key(KEY_SPACE), null],
		&"camera_left": [_key(KEY_Q), null],
		&"camera_right": [_key(KEY_E), null],
		&"attack": [_key(KEY_J), _mouse(MOUSE_BUTTON_LEFT)],
	}

func _model() -> BindingModel:
	return BindingModel.new(_defaults(), [_key(KEY_P)])

func _test_codec_round_trip() -> void:
	print("codec round trip")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.keycode = KEY_O  # a different layout: the physical key is what counts
	var entry: Dictionary = BindingCodec.encode(key)
	_check(entry == {"type": "key", "code": KEY_J}, "key -> physical keycode entry")
	var back: InputEvent = BindingCodec.decode(entry)
	_check(back is InputEventKey and (back as InputEventKey).physical_keycode == KEY_J, "entry -> key event")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	entry = BindingCodec.encode(mouse)
	_check(entry == {"type": "mouse", "code": MOUSE_BUTTON_RIGHT}, "mouse button -> entry")
	back = BindingCodec.decode(entry)
	_check(back is InputEventMouseButton and (back as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT,
		"entry -> mouse event")
	for code: int in [KEY_A, KEY_SPACE, KEY_LEFT, KEY_F12, KEY_KP_5]:
		var decoded: InputEvent = BindingCodec.decode(_key(code))
		_check(BindingCodec.encode(decoded) == _key(code), "round trip key %s" % OS.get_keycode_string(code))
	var parsed: Variant = JSON.parse_string(JSON.stringify(_key(KEY_J)))
	_check(BindingCodec.normalize(parsed) == _key(KEY_J) and BindingCodec.normalize(parsed)["code"] is int,
		"JSON float 74.0 read back as int 74")
	var shifted := InputEventKey.new()
	shifted.physical_keycode = KEY_J
	shifted.shift_pressed = true
	_check(BindingCodec.encode(shifted) == _key(KEY_J), "modifiers are not stored")

func _test_codec_garbage() -> void:
	print("codec refuses garbage")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	var axis := InputEventJoypadMotion.new()
	var touch := InputEventScreenTouch.new()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	var no_physical := InputEventKey.new()
	no_physical.keycode = KEY_J
	for event: InputEvent in [pad, axis, touch, wheel, no_physical, InputEventAction.new()]:
		_check(BindingCodec.encode(event).is_empty(), "%s not encoded" % event.get_class())
	var bad: Array = [
		null, 42, "key", [], [KEY_J], {},
		{"type": "key"}, {"code": KEY_J},
		{"type": "key", "code": KEY_J, "extra": 1},
		{"type": "pad", "code": 1},
		{"type": 1, "code": KEY_J},
		{"type": "key", "code": "74"},
		{"type": "key", "code": 74.5},
		{"type": "key", "code": NAN},
		{"type": "key", "code": INF},
		{"type": "key", "code": 1e300},
		{"type": "key", "code": 0},
		{"type": "key", "code": -74},
		{"type": "key", "code": KEY_J | KEY_MASK_SHIFT},
		{"type": "key", "code": 9_007_199_254_740_993},
		{"type": "mouse", "code": MOUSE_BUTTON_WHEEL_DOWN},
		{"type": "mouse", "code": 42},
		{"type": "mouse", "code": true},
	]
	for value: Variant in bad:
		_check(BindingCodec.normalize(value).is_empty() and BindingCodec.decode(value) == null,
			"refused: %s" % str(value))

func _test_construction() -> void:
	print("construction")
	var model := _model()
	_check(model.actions().size() == 8, "8 rebindable actions")
	_check(model.get_slots(&"attack") == [_key(KEY_J), _mouse(MOUSE_BUTTON_LEFT)], "attack: J + left mouse")
	_check(model.get_slots(&"jump") == [_key(KEY_SPACE), {}], "jump: Space + empty")
	_check(model.is_default(), "starts on the defaults")
	_check(not BindingModel.is_rebindable_name(&"pause") and not BindingModel.is_rebindable_name(&"ui_accept")
		and not BindingModel.is_rebindable_name(&"debug_fps_overlay") and BindingModel.is_rebindable_name(&"jump"),
		"pause, ui_* and debug_* are fixed")
	var defaults: Dictionary = _defaults()
	defaults[&"pause"] = [_key(KEY_P), null]
	defaults[&"ui_accept"] = [_key(KEY_ENTER), null]
	defaults[&"debug_fps_overlay"] = [_key(KEY_F3), null]
	model = BindingModel.new(defaults)
	_check(not model.has_action(&"pause") and not model.has_action(&"ui_accept")
		and not model.has_action(&"debug_fps_overlay") and model.actions().size() == 8,
		"fixed actions in the defaults are left out (error printed above)")
	var copy: Array[Dictionary] = model.get_slots(&"jump")
	copy[0]["code"] = KEY_K
	_check(model.get_slots(&"jump")[0] == _key(KEY_SPACE), "get_slots returns copies")
	_check(model.get_slots(&"no_such").is_empty(), "unknown action: no slots")

func _test_reserved() -> void:
	print("reserved keys")
	var model := _model()
	for code: int in [KEY_ESCAPE, KEY_F3, KEY_F4, KEY_F8, KEY_F9, KEY_P]:
		var change: BindingModel.Change = model.set_binding(&"jump", 1, _key(code))
		_check(change.status == BindingModel.Status.REJECTED_RESERVED and not change.accepted(),
			"%s refused as reserved" % OS.get_keycode_string(code))
	_check(model.is_default(), "nothing changed")
	_check(model.set_binding(&"jump", 1, _key(KEY_F5)).status == BindingModel.Status.OK, "F5 is free")
	var bad: Array = [[&"no_such", 0], [&"jump", 2], [&"jump", -1], [&"pause", 0], [&"ui_accept", 0]]
	for pair: Array in bad:
		_check(model.set_binding(pair[0], pair[1], _key(KEY_K)).status == BindingModel.Status.REJECTED_INVALID,
			"set %s slot %d -> REJECTED_INVALID" % pair)
	var pad := InputEventJoypadButton.new()
	_check(model.set_binding(&"jump", 0, pad).status == BindingModel.Status.REJECTED_INVALID, "gamepad event refused")
	_check(model.set_binding(&"jump", 0, {"type": "key", "code": 1e300}).status == BindingModel.Status.REJECTED_INVALID,
		"garbage entry refused")

func _test_swap() -> void:
	print("swap")
	var model := _model()
	var change: BindingModel.Change = model.set_binding(&"jump", 0, _key(KEY_J))
	_check(change.status == BindingModel.Status.SWAPPED and change.other_action == &"attack"
		and change.other_slot == 0 and change.previous == _key(KEY_SPACE), "J on jump: swapped with attack slot 0")
	_check(model.get_slots(&"jump")[0] == _key(KEY_J) and model.get_slots(&"attack")[0] == _key(KEY_SPACE),
		"attack takes Space")
	change = model.set_binding(&"jump", 1, _key(KEY_W))
	_check(change.status == BindingModel.Status.SWAPPED and model.get_slots(&"move_forward") == [{}, _key(KEY_UP)],
		"into an empty slot: the other slot is emptied (move_forward keeps Up)")
	change = model.set_binding(&"attack", 1, _key(KEY_SPACE))
	_check(change.status == BindingModel.Status.SWAPPED and change.other_action == &"attack"
		and model.get_slots(&"attack") == [_mouse(MOUSE_BUTTON_LEFT), _key(KEY_SPACE)], "swap inside one action")
	change = model.set_binding(&"attack", 1, InputEventMouseButton.new())
	_check(change.status == BindingModel.Status.REJECTED_INVALID, "mouse event without a button refused")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	change = model.set_binding(&"camera_left", 1, right)
	_check(change.status == BindingModel.Status.OK and model.get_slots(&"camera_left")[1] == _mouse(MOUSE_BUTTON_RIGHT),
		"a free mouse button from an InputEvent")
	change = model.set_binding(&"camera_left", 1, _mouse(MOUSE_BUTTON_RIGHT))
	_check(change.status == BindingModel.Status.OK and change.other_action == &"", "same key again: OK, no swap")
	var seen: Dictionary = {}
	var unique: bool = true
	for action in model.actions():
		for entry: Dictionary in model.get_slots(action):
			if not entry.is_empty():
				unique = unique and not seen.has(str(entry))
				seen[str(entry)] = true
	_check(unique, "no key bound twice after the swaps")

func _test_last_binding() -> void:
	print("last-binding protection")
	var model := _model()
	_check(model.clear_binding(&"move_left", 1).status == BindingModel.Status.OK, "clear move_left secondary")
	var change: BindingModel.Change = model.clear_binding(&"move_left", 0)
	_check(change.status == BindingModel.Status.REJECTED_LAST_BINDING and model.get_slots(&"move_left")[0] == _key(KEY_A),
		"clearing the last binding refused")
	_check(model.clear_binding(&"move_left", 1).status == BindingModel.Status.OK, "clearing an empty slot is a no-op")
	change = model.set_binding(&"jump", 1, _key(KEY_A))
	_check(change.status == BindingModel.Status.REJECTED_LAST_BINDING and change.other_action == &"move_left"
		and model.get_slots(&"move_left")[0] == _key(KEY_A) and model.get_slots(&"jump")[1].is_empty(),
		"taking move_left's only key into an empty slot refused")
	change = model.set_binding(&"jump", 0, _key(KEY_A))
	_check(change.status == BindingModel.Status.SWAPPED and model.get_slots(&"move_left")[0] == _key(KEY_SPACE),
		"into a filled slot the same key swaps fine")
	_check(model.clear_binding(&"jump", 5).status == BindingModel.Status.REJECTED_INVALID, "bad slot refused")
	for action in model.actions():
		var count: int = 0
		for entry: Dictionary in model.get_slots(action):
			count += 0 if entry.is_empty() else 1
		_check(count >= 1, "%s keeps a binding" % action)

func _test_reset() -> void:
	print("reset")
	var model := _model()
	model.set_binding(&"jump", 0, _key(KEY_K))
	model.set_binding(&"attack", 0, _key(KEY_SPACE))
	_check(model.get_slots(&"attack")[0] == _key(KEY_SPACE), "Space moved to attack (free key K left on jump)")
	var reset: Array[StringName] = model.reset_action(&"jump")
	_check(reset == [&"jump"] and model.get_slots(&"jump") == [_key(KEY_SPACE), {}], "jump back on Space")
	_check(model.get_slots(&"attack") == [{}, _mouse(MOUSE_BUTTON_LEFT)], "attack gave Space up, keeps left mouse")
	model = _model()
	model.set_binding(&"camera_left", 0, _key(KEY_K))
	model.set_binding(&"jump", 0, _key(KEY_Q))  # Q is free now, Space is left unbound
	_check(model.get_slots(&"camera_left")[0] == _key(KEY_K) and model.get_slots(&"jump")[0] == _key(KEY_Q),
		"Q is on jump")
	model.set_binding(&"camera_left", 0, _key(KEY_SPACE))
	_check(model.get_slots(&"camera_left") == [_key(KEY_SPACE), {}], "camera_left holds only Space (jump's default)")
	reset = model.reset_action(&"jump")
	_check(reset == [&"jump", &"camera_left"], "the cascade resets camera_left too")
	_check(model.get_slots(&"jump") == [_key(KEY_SPACE), {}] and model.get_slots(&"camera_left") == [_key(KEY_Q), {}],
		"both on their defaults")
	_check(model.reset_action(&"no_such").is_empty(), "unknown action: nothing reset")
	model.set_binding(&"move_left", 0, _key(KEY_Z))
	model.set_binding(&"attack", 1, _key(KEY_X))
	model.reset_all()
	_check(model.is_default(), "reset_all restores every default")

func _test_serialization() -> void:
	print("to_dict / from_dict")
	var model := _model()
	model.set_binding(&"jump", 1, _key(KEY_K))
	model.set_binding(&"attack", 0, _mouse(MOUSE_BUTTON_RIGHT))
	var data: Dictionary = model.to_dict()
	_check(data["jump"] == [_key(KEY_SPACE), _key(KEY_K)] and data["camera_left"] == [_key(KEY_Q), null],
		"slots as entries, empty as null")
	var parsed: Variant = JSON.parse_string(JSON.stringify(data))
	var other := _model()
	var report: Array[String] = other.from_dict(parsed)
	_check(report.is_empty() and other.to_dict() == data, "JSON round trip, nothing reported")
	other.from_dict(_model().to_dict())
	_check(other.is_default(), "from_dict replaces everything")

func _test_from_dict_garbage() -> void:
	print("from_dict with damaged data")
	var model := _model()
	for value: Variant in [null, 42, "bindings", [1, 2]]:
		var report: Array[String] = model.from_dict(value)
		_check(model.is_default() and report.size() == 1, "%s -> defaults, reported" % type_string(typeof(value)))
	var data: Dictionary = _model().to_dict()
	data["jump"] = [{"type": "key", "code": KEY_K}, {"type": "key", "code": 1e300}]
	data["attack"] = "J"
	data["camera_left"] = [{"type": "key", "code": KEY_ESCAPE}, null]
	data["camera_right"] = [_key(KEY_E), _key(KEY_K)]
	data["move_left"] = [_key(KEY_A)]
	data.erase("move_back")
	data["teleport"] = [_key(KEY_T), null]
	data[7] = []
	var report: Array[String] = model.from_dict(JSON.parse_string(JSON.stringify(data)))
	_check(model.get_slots(&"jump") == [_key(KEY_K), {}], "jump: valid slot kept, huge code -> default (empty)")
	_check(model.get_slots(&"attack") == [_key(KEY_J), _mouse(MOUSE_BUTTON_LEFT)], "attack: not a list -> defaults")
	_check(model.get_slots(&"camera_left") == [_key(KEY_Q), {}], "camera_left: reserved Esc -> default Q")
	_check(model.get_slots(&"camera_right") == [_key(KEY_E), {}], "camera_right: K repeats jump's key, emptied")
	_check(model.get_slots(&"move_left") == [_key(KEY_A), _key(KEY_LEFT)], "move_left: one slot -> defaults")
	_check(model.get_slots(&"move_back") == [_key(KEY_S), _key(KEY_DOWN)], "move_back missing -> defaults")
	_check(not model.has_action(&"teleport"), "unknown action ignored")
	var text: String = "\n".join(report)
	_check(text.contains("1e+300") or text.contains("jump' slot 1"), "report names the bad jump slot")
	_check(text.contains("'attack' is not a list") and text.contains("'move_back' missing")
		and text.contains("unknown action 'teleport'") and text.contains("unknown action '7'"),
		"report names every other problem (%d lines)" % report.size())
	var clash: Dictionary = _model().to_dict()
	clash["camera_right"] = [_key(KEY_Q), null]  # camera_left keeps Q, camera_right ends up empty
	report = model.from_dict(clash)
	_check(model.is_default() and "\n".join(report).contains("all defaults"),
		"a damaged set that leaves an action empty -> all defaults")
