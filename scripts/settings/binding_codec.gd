class_name BindingCodec
extends RefCounted
## Turns a keyboard key or mouse button into a small JSON-safe entry and back:
##   {"type": "key", "code": <physical keycode>} or {"type": "mouse", "code": <MouseButton>}.
## Pure: no InputMap, no scene tree. Anything else (gamepad, touch, wheel, modifier bits, extra
## fields, wrong types) is rejected. Modifiers are not stored: a binding matches with any modifier.

const TYPE_KEY: String = "key"
const TYPE_MOUSE: String = "mouse"
const FIELD_TYPE: String = "type"
const FIELD_CODE: String = "code"
## Highest physical keycode without modifier bits (Godot's KeyModifierMask starts above it).
const MAX_KEY_CODE: int = KEY_CODE_MASK
## Buttons a player can hold. The wheel (4..7) sends a press and a release at once, so it cannot
## drive a held action.
const MOUSE_BUTTONS: Array[int] = [
	MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2,
]

## The entry for `event`, or {} when it is not a bindable key or mouse button.
static func encode(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var code: int = (event as InputEventKey).physical_keycode
		return make_key(code) if is_valid_key_code(code) else {}
	if event is InputEventMouseButton:
		var button: int = (event as InputEventMouseButton).button_index
		return make_mouse(button) if MOUSE_BUTTONS.has(button) else {}
	return {}

## A fresh InputEvent for a valid entry, or null.
static func decode(entry: Variant) -> InputEvent:
	var clean: Dictionary = normalize(entry)
	if clean.is_empty():
		return null
	var code: int = clean[FIELD_CODE]
	if clean[FIELD_TYPE] == TYPE_KEY:
		var key := InputEventKey.new()
		key.physical_keycode = code as Key
		return key
	var mouse := InputEventMouseButton.new()
	mouse.button_index = code as MouseButton
	return mouse

## The entry with an int code when `entry` is valid (JSON gives 74.0 for 74), else {}.
static func normalize(entry: Variant) -> Dictionary:
	if not entry is Dictionary:
		return {}
	var data: Dictionary = entry
	if data.size() != 2 or not data.has(FIELD_TYPE) or not data.has(FIELD_CODE):
		return {}
	var type: Variant = data[FIELD_TYPE]
	var code: Variant = _as_int(data[FIELD_CODE])
	if not type is String or code == null:
		return {}
	if type == TYPE_KEY and is_valid_key_code(code as int):
		return make_key(code as int)
	if type == TYPE_MOUSE and MOUSE_BUTTONS.has(code as int):
		return make_mouse(code as int)
	return {}

static func is_valid(entry: Variant) -> bool:
	return not normalize(entry).is_empty()

static func is_valid_key_code(code: int) -> bool:
	return code > 0 and code <= MAX_KEY_CODE

static func make_key(code: int) -> Dictionary:
	return {FIELD_TYPE: TYPE_KEY, FIELD_CODE: code}

static func make_mouse(button: int) -> Dictionary:
	return {FIELD_TYPE: TYPE_MOUSE, FIELD_CODE: button}

## Same key or same button (both entries already valid).
static func same(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and a.get(FIELD_TYPE) == b.get(FIELD_TYPE) and a.get(FIELD_CODE) == b.get(FIELD_CODE)

# whole numbers only; JSON floats are accepted when they hold an exact int
static func _as_int(value: Variant) -> Variant:
	if value is int:
		return value
	if value is float:
		var f: float = value
		if is_finite(f) and f == floorf(f) and absf(f) <= float(MAX_KEY_CODE):
			return int(f)
	return null
