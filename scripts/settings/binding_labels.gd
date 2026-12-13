class_name BindingLabels
extends RefCounted
## Display text for a stored binding (BindingCodec entry): a key as the current keyboard layout
## prints it, a mouse button or an empty slot as localized text. No InputMap, no scene tree; the
## text is translated through TranslationServer, so it follows the game language.

const NOT_SET_KEY: StringName = &"CONTROLS_NOT_SET"
const OR_KEY: StringName = &"CONTROLS_OR"
## "Key {code}" for a code the engine has no name for.
const UNKNOWN_KEY: StringName = &"CONTROLS_KEY_CODE"
const MOUSE_KEYS: Dictionary[int, StringName] = {
	MOUSE_BUTTON_LEFT: &"CONTROLS_MOUSE_LEFT",
	MOUSE_BUTTON_RIGHT: &"CONTROLS_MOUSE_RIGHT",
	MOUSE_BUTTON_MIDDLE: &"CONTROLS_MOUSE_MIDDLE",
	MOUSE_BUTTON_XBUTTON1: &"CONTROLS_MOUSE_BACK",
	MOUSE_BUTTON_XBUTTON2: &"CONTROLS_MOUSE_FORWARD",
}
## Highest Unicode code point; key codes below KEY_SPECIAL above it name no character.
const MAX_UNICODE: int = 0x10FFFF
const SURROGATES_FROM: int = 0xD800
const SURROGATES_TO: int = 0xDFFF
## Godot 4.7 names the special keys KEY_SPECIAL + 1 .. 143 except these offsets; for any other
## special code the engine would print a replacement character (and an error).
## tests/test_binding_labels.gd checks this against the engine.
const LAST_SPECIAL_OFFSET: int = 143
const UNNAMED_SPECIAL_OFFSETS: Array[int] = [
	63, 64, 65, 68, 70, 71, 79, 80, 81, 82, 83, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 126, 127, 128,
]
const REPLACEMENT_CHAR: int = 0xFFFD
## The headless display server (tests, servers) has no keyboard layout to ask.
const HEADLESS_DISPLAY: String = "headless"

## Text for one entry ({} or an invalid entry = "Not set").
static func text(entry: Variant) -> String:
	var clean: Dictionary = BindingCodec.normalize(entry)
	if clean.is_empty():
		return _tr(NOT_SET_KEY)
	var code: int = clean[BindingCodec.FIELD_CODE]
	if clean[BindingCodec.FIELD_TYPE] == BindingCodec.TYPE_MOUSE:
		return _tr(MOUSE_KEYS[code])
	return key_text(code)

## The key's name in the current keyboard layout (the physical key Q prints Й on a Russian
## layout), or "Key <code>" when the engine has no printable name for it.
static func key_text(physical_code: int) -> String:
	var label: int = physical_code
	if DisplayServer.get_name() != HEADLESS_DISPLAY:
		label = DisplayServer.keyboard_get_label_from_physical(physical_code as Key)
		if label == KEY_NONE:
			label = physical_code
	var name: String = _name_of(label)
	if name.is_empty() and label != physical_code:
		name = _name_of(physical_code)
	if name.is_empty():
		return _tr(UNKNOWN_KEY).format({"code": physical_code})
	return name

## The non-empty entries joined with the localized "or": "J or Left click".
static func join(entries: Array) -> String:
	var parts: PackedStringArray = []
	for entry: Variant in entries:
		if not BindingCodec.normalize(entry).is_empty():
			parts.append(text(entry))
	if parts.is_empty():
		return _tr(NOT_SET_KEY)
	return (" %s " % _tr(OR_KEY)).join(parts)

# printable name or "" (control characters, codes outside Unicode, unnamed special keys)
static func _name_of(code: int) -> String:
	if code <= 0:
		return ""
	if code >= KEY_SPECIAL:
		var offset: int = code - KEY_SPECIAL
		if offset > LAST_SPECIAL_OFFSET or UNNAMED_SPECIAL_OFFSETS.has(offset):
			return ""
	elif code > MAX_UNICODE or (code >= SURROGATES_FROM and code <= SURROGATES_TO):
		return ""
	var name: String = OS.get_keycode_string(code).strip_edges()
	if name.is_empty() or name.contains(String.chr(REPLACEMENT_CHAR)) \
			or (name.length() == 1 and name.unicode_at(0) < 0x20):
		return ""
	return name

static func _tr(key: StringName) -> String:
	return TranslationServer.translate(key)
