extends SceneTree
## Headless check of BindingLabels. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_binding_labels.gd
## - keys: the current layout's name (or the engine name of special keys), a fallback for codes the
##   engine cannot name; mouse buttons and an empty slot as localized text in en / ru / kk;
## - join() with the localized "or", skipping empty and invalid entries.

var _failures: int = 0
var _save: Node

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	var language: String = _save.language
	TranslationServer.set_locale("en")
	_test_keys()
	_test_unknown_codes()
	_test_mouse_and_empty()
	_test_join()
	TranslationServer.set_locale(language)
	print("Binding labels tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _expected_letter(code: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(code)
	var label: Key = DisplayServer.keyboard_get_label_from_physical(code)
	return OS.get_keycode_string(label if label != KEY_NONE else code)

func _test_keys() -> void:
	print("keys")
	var j: String = BindingLabels.text(BindingCodec.make_key(KEY_J))
	_check(j == _expected_letter(KEY_J) and not j.is_empty(), "J as the layout prints it ('%s')" % j)
	_check(BindingLabels.text(BindingCodec.make_key(KEY_SPACE)) == "Space", "Space")
	_check(BindingLabels.text(BindingCodec.make_key(KEY_LEFT)) == "Left", "Left arrow")
	_check(BindingLabels.text(BindingCodec.make_key(KEY_F5)) == "F5", "F5")
	_check(BindingLabels.text(BindingCodec.make_key(KEY_SHIFT)) == "Shift", "Shift")
	_check(BindingLabels.text(BindingCodec.make_key(KEY_KP_5)) == OS.get_keycode_string(KEY_KP_5), "keypad 5")
	var json: Variant = JSON.parse_string(JSON.stringify(BindingCodec.make_key(KEY_W)))
	_check(BindingLabels.text(json) == _expected_letter(KEY_W), "an entry read back from JSON (float code)")

func _test_unknown_codes() -> void:
	print("codes without a name")
	_check(BindingLabels.text(BindingCodec.make_key(0x200000)) == "Key 2097152", "above Unicode, below the special keys")
	_check(BindingLabels.key_text(KEY_SPECIAL | 0x3FF0) == "Key %d" % (KEY_SPECIAL | 0x3FF0), "unassigned special key")
	_check(BindingLabels.key_text(KEY_SPECIAL | 64) == "Key %d" % (KEY_SPECIAL | 64), "a gap among the named special keys")
	var named: bool = true
	for offset in range(1, BindingLabels.LAST_SPECIAL_OFFSET + 1):
		if BindingLabels.UNNAMED_SPECIAL_OFFSETS.has(offset):
			continue
		var code: int = KEY_SPECIAL | offset
		named = named and BindingLabels.key_text(code) == OS.get_keycode_string(code) \
			and OS.find_keycode_from_string(OS.get_keycode_string(code)) == code
	_check(named, "every special key outside the gaps has the engine's name (table matches this engine)")
	_check(BindingLabels.key_text(0x07) == "Key 7", "a control character")
	_check(BindingLabels.key_text(0xD800) == "Key 55296", "a surrogate code point")
	_check(BindingLabels.key_text(KEY_SPECIAL | 0x100) == "Key %d" % (KEY_SPECIAL | 0x100), "past the named special keys")
	TranslationServer.set_locale("ru")
	_check(BindingLabels.key_text(0x07) == "Клавиша 7", "fallback is localized (ru)")
	TranslationServer.set_locale("en")

func _test_mouse_and_empty() -> void:
	print("mouse buttons and empty slots")
	var expected: Dictionary[String, Array] = {
		"en": ["Left click", "Right click", "Middle click", "Mouse back", "Mouse forward", "Not set"],
		"ru": ["ЛКМ", "ПКМ", "СКМ", "Мышь назад", "Мышь вперёд", "Не задано"],
		"kk": ["Тышқан сол", "Тышқан оң", "Тышқан орта", "Тышқан артқа", "Тышқан алға", "Берілмеген"],
	}
	var buttons: Array[int] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1,
		MOUSE_BUTTON_XBUTTON2]
	for code: String in expected:
		TranslationServer.set_locale(code)
		var texts: Array = []
		for button in buttons:
			texts.append(BindingLabels.text(BindingCodec.make_mouse(button)))
		texts.append(BindingLabels.text({}))
		_check(texts == expected[code], "%s: %s" % [code, ", ".join(PackedStringArray(texts))])
	TranslationServer.set_locale("en")
	for bad: Variant in [null, 5, {"type": "key", "code": 0}, {"type": "mouse", "code": MOUSE_BUTTON_WHEEL_UP}]:
		_check(BindingLabels.text(bad) == "Not set", "invalid %s -> Not set" % str(bad))

func _test_join() -> void:
	print("join")
	var j: String = _expected_letter(KEY_J)
	_check(BindingLabels.join([BindingCodec.make_key(KEY_J), BindingCodec.make_mouse(MOUSE_BUTTON_LEFT)])
		== "%s or Left click" % j, "two slots: 'J or Left click'")
	_check(BindingLabels.join([BindingCodec.make_key(KEY_J), {}]) == j, "an empty slot is skipped")
	_check(BindingLabels.join([{}, null]) == "Not set", "nothing bound: Not set")
	TranslationServer.set_locale("kk")
	_check(BindingLabels.join([BindingCodec.make_key(KEY_SPACE), BindingCodec.make_mouse(MOUSE_BUTTON_RIGHT)])
		== "Space немесе Тышқан оң", "kk: 'Space немесе Тышқан оң'")
	TranslationServer.set_locale("en")
