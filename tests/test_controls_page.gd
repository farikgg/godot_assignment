extends SceneTree
## Headless check of the Controls page of the Settings screen. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_controls_page.gd
## Uses user://test_controls_page.json; the real save is not touched. Input is simulated with
## InputEventKey / InputEventMouseButton / InputEventJoypadButton pushed into the viewport.
## - rows, captions and focus; a capture starts on a slot click and ignores the click that started it;
## - Esc cancels (the screen stays open), Backspace / Delete clear, keys and mouse buttons bind;
## - swap, reserved key, last binding: the model's answer shows in the status line;
## - the left mouse button binds only on attack's own slot, otherwise it cancels; back / forward bind;
## - per-row reset (and what it took back), Restore default controls through the confirm;
## - the page follows changes made elsewhere, a refused save shows a message;
## - phones: no key section; pause context: Reset progress hidden;
## - while capturing nothing reaches the screens behind (P, Esc, gamepad Start), and a key held
##   during a rebind does not stay pressed.

const SETTINGS_SCENE: String = "res://scenes/ui/settings/settings_menu.tscn"
const TEST_SAVE: String = "user://test_controls_page.json"
const SETTLE_FRAMES: int = 6
## SettingsMenu.Tab.CONTROLS / Context.PAUSE (the class needs autoloads to compile, see test_settings_menu).
const TAB_CONTROLS: int = 2
const CONTEXT_PAUSE: int = 1
const ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"attack", &"camera_left", &"camera_right",
]

var _failures: int = 0
var _save: Node
var _bindings: Node
var _settings: Control
var _page: Node
var _spy: EventSpy

## Stands for whatever is behind the settings: counts every event that gets past them.
class EventSpy extends Node:
	var events: int = 0
	var pauses: int = 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _unhandled_input(event: InputEvent) -> void:
		events += 1
		if event.is_action_pressed(&"pause", false):
			pauses += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_bindings = root.get_node("InputBindings")
	_save.save_path = TEST_SAVE
	_cleanup()
	_save.load_game()
	_bindings.reset_all()
	_save.set_language("en")
	_spy = EventSpy.new()
	root.add_child(_spy)
	_settings = (load(SETTINGS_SCENE) as PackedScene).instantiate() as Control
	root.add_child(_settings)
	_page = _settings.find_child("ControlsPage", true, false)
	await _settle()
	_settings.open()
	_settings.select_tab(TAB_CONTROLS)
	await _settle()
	_test_rows()
	await _test_capture_start_and_cancel()
	await _test_bind_free_key()
	await _test_swap()
	await _test_reserved()
	await _test_clear_and_last_binding()
	await _test_left_click_rules()
	await _test_other_mouse_buttons()
	await _test_gamepad_and_wheel()
	await _test_reset_action()
	await _test_restore_defaults()
	await _test_external_changes()
	_test_save_refused()
	await _test_held_key()
	await _test_language()
	_test_mobile()
	await _test_layout_editor()
	await _test_closing_cancels()
	_settings.queue_free()
	_spy.queue_free()
	await _settle()
	await _test_pause_menu()
	_bindings.reset_all()
	_save.set_language("en")
	_cleanup()
	print("Controls page tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame

func _cleanup() -> void:
	for path in [TEST_SAVE, TEST_SAVE + _save.TMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _slot(action: StringName, i: int) -> Button:
	return _settings.find_child("Slot%d_%s" % [i, action], true, false) as Button

func _reset_button(action: StringName) -> Button:
	return _settings.find_child("Reset_%s" % action, true, false) as Button

func _focus() -> Control:
	return root.gui_get_focus_owner()

func _key_event(code: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	return event

func _key(code: Key) -> void:
	root.push_input(_key_event(code))
	root.push_input(_key_event(code, false))

func _mouse_event(button: MouseButton, at: Vector2, pressed: bool = true) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = pressed
	return event

# the headless window is 64x64 and scaled: positions are given in the 1920x1080 canvas directly
func _push_mouse(event: InputEventMouseButton) -> void:
	root.push_input(event, true)

func _click(button: MouseButton, at: Vector2) -> void:
	_push_mouse(_mouse_event(button, at))
	_push_mouse(_mouse_event(button, at, false))

func _centre(control: Control) -> Vector2:
	return control.get_global_rect().get_center()

## Clicks the slot like a player (press + release, the Button fires on release), then lets a frame
## pass so the capture accepts input.
func _begin(action: StringName, i: int) -> void:
	await _into_view(_slot(action, i))
	_click(MOUSE_BUTTON_LEFT, _centre(_slot(action, i)))
	await process_frame

# a clipped control takes no clicks: scroll it in first, as a player would
func _into_view(control: Control) -> void:
	var scroll: ScrollContainer = control.get_parent().find_parent("PageScroll") as ScrollContainer
	control.grab_focus()
	scroll.ensure_control_visible(control)
	await process_frame
	await process_frame

func _entry(action: StringName, i: int) -> Dictionary:
	return _bindings.get_slots(action)[i]

func _key_entry(code: Key) -> Dictionary:
	return BindingCodec.make_key(code)

func _status() -> String:
	return _page.status_text()

func _name(action: StringName) -> String:
	return tr(_page.ACTION_NAMES[action])

func _test_rows() -> void:
	print("rows")
	var all: bool = true
	for action in ACTIONS:
		all = all and _slot(action, 0) != null and _slot(action, 1) != null and _reset_button(action) != null \
			and _settings.find_child("Name_%s" % action, true, false) != null
	_check(all, "one row per action: name, two slots, reset")
	_check(_slot(&"jump", 0).text == "Space" and _slot(&"jump", 1).text == "Not set"
		and _slot(&"attack", 1).text == "Left click", "captions from the bindings (Space / Not set / Left click)")
	_check(_settings.find_child("Name_camera_left", true, false).text == "CONTROLS_ACTION_CAMERA_LEFT"
		and tr(&"CONTROLS_ACTION_CAMERA_LEFT") == "Turn camera left", "names are translation keys")
	var first: Button = _slot(&"move_forward", 0)
	var second: Button = _slot(&"move_back", 0)
	_check(first.get_node(first.focus_neighbor_bottom) == second and second.get_node(second.focus_neighbor_top) == first
		and first.get_node(first.focus_neighbor_right) == _slot(&"move_forward", 1), "rows are joined for keyboard / gamepad focus")
	var rect: Rect2 = _settings.find_child("PageScroll", true, false).get_global_rect()
	var restore: Control = _settings.find_child("RestoreButton", true, false)
	_check(restore.get_global_rect().position.y > rect.position.y, "Restore default controls sits below the list")

func _test_capture_start_and_cancel() -> void:
	print("capture start and Esc")
	var slot: Button = _slot(&"jump", 1)
	await _into_view(slot)
	_click(MOUSE_BUTTON_LEFT, _centre(slot))
	_check(_page.is_capturing() and slot.text == "Press a key…", "clicking a slot starts the capture: 'Press a key…'")
	root.push_input(_key_event(KEY_K))
	_check(_page.is_capturing() and _entry(&"jump", 1).is_empty(), "input of the frame that started it is ignored")
	await process_frame
	_push_mouse(_mouse_event(MOUSE_BUTTON_LEFT, _centre(slot), false))
	_check(_page.is_capturing(), "the release of the starting click does not end it")
	var spy_before: int = _spy.events
	root.push_input(_key_event(KEY_ESCAPE))
	_check(not _page.is_capturing() and _entry(&"jump", 1).is_empty() and slot.text == "Not set", "Esc cancels, nothing bound")
	_check(_settings.visible and _spy.events == spy_before, "Esc did not close the settings or reach anything behind")
	_check(_focus() == slot, "the focus is back on the slot")
	root.push_input(_key_event(KEY_ESCAPE, false))
	_check(_settings.visible, "the Esc release closes nothing either")
	# Enter on the focused slot starts it too (the Button fires on the release); a held key's echo
	# binds nothing
	root.push_input(_key_event(KEY_ENTER))
	root.push_input(_key_event(KEY_ENTER, false))
	_check(_page.is_capturing() and _entry(&"jump", 1).is_empty(), "Enter on the slot starts the capture, binds nothing")
	await process_frame
	var echo := _key_event(KEY_K)
	echo.echo = true
	root.push_input(echo)
	_check(_page.is_capturing() and _entry(&"jump", 1).is_empty(), "a key echo (held key) is not taken")
	root.push_input(_key_event(KEY_ESCAPE))
	_check(not _page.is_capturing(), "Esc ends the keyboard-started capture")

func _test_bind_free_key() -> void:
	print("bind a free key")
	await _begin(&"jump", 1)
	_key(KEY_K)
	_check(not _page.is_capturing() and _entry(&"jump", 1) == _key_entry(KEY_K) and _slot(&"jump", 1).text == "K",
		"K is bound to Jump's second slot")
	_check(_status() == "Jump: K", "status: 'Jump: K'")
	_check(_focus() == _slot(&"jump", 1), "focus back on the slot")
	_check(InputMap.action_has_event(&"jump", _key_event(KEY_K)), "InputMap follows")
	var data: Dictionary = _save.key_bindings
	_check(data.has("jump") and BindingCodec.same(data["jump"][1], _key_entry(KEY_K)), "saved through SaveGame")

func _test_swap() -> void:
	print("swap")
	await _begin(&"jump", 0)
	_key(KEY_W)
	_check(_entry(&"jump", 0) == _key_entry(KEY_W) and _entry(&"move_forward", 0) == _key_entry(KEY_SPACE),
		"W taken from Move forward, which gets Space")
	_check(_status() == "Keys swapped: Jump and Move forward", "status: 'Keys swapped: Jump and Move forward'")
	_check(_slot(&"move_forward", 0).text == "Space", "the other row is refreshed")
	_bindings.reset_all()

func _test_reserved() -> void:
	print("reserved keys")
	for code: Key in [KEY_F3, KEY_P]:
		await _begin(&"jump", 1)
		_key(code)
		_check(not _page.is_capturing() and _entry(&"jump", 1).is_empty() and _status() == "That key is reserved",
			"%s refused: 'That key is reserved'" % OS.get_keycode_string(code))

func _test_clear_and_last_binding() -> void:
	print("clear a slot, last binding")
	await _begin(&"move_left", 1)
	_key(KEY_BACKSPACE)
	_check(_entry(&"move_left", 1).is_empty() and _slot(&"move_left", 1).text == "Not set"
		and _status() == "Move left: key removed", "Backspace clears the slot")
	await _begin(&"camera_left", 0)
	_key(KEY_DELETE)
	_check(_entry(&"camera_left", 0) == _key_entry(KEY_Q) and _status() == "Every action needs at least one key",
		"Delete on the only key: refused, 'Every action needs at least one key'")
	await _begin(&"move_left", 0)
	_key(KEY_DELETE)
	_check(_entry(&"move_left", 0) == _key_entry(KEY_A), "the other slot now the last one: refused too")
	# taking the last key of another action through a swap into an empty slot is refused as well
	await _begin(&"jump", 1)
	_key(KEY_Q)
	_check(_entry(&"camera_left", 0) == _key_entry(KEY_Q) and _entry(&"jump", 1).is_empty()
		and _status() == "Every action needs at least one key", "stealing Camera left's only key: refused")
	_bindings.reset_all()

func _test_left_click_rules() -> void:
	print("left mouse button")
	await _begin(&"camera_right", 1)
	_click(MOUSE_BUTTON_LEFT, _centre(_slot(&"camera_right", 1)))
	_check(not _page.is_capturing() and _entry(&"camera_right", 1).is_empty() and _entry(&"attack", 1).get("code") == MOUSE_BUTTON_LEFT,
		"left click on another action's slot cancels, binds nothing")
	await _begin(&"attack", 0)
	_click(MOUSE_BUTTON_LEFT, _centre(_slot(&"jump", 0)))
	_check(not _page.is_capturing() and _bindings.get_slots(&"attack") == [_key_entry(KEY_J), BindingCodec.make_mouse(MOUSE_BUTTON_LEFT)]
		and _entry(&"jump", 0) == _key_entry(KEY_SPACE),
		"left click outside attack's slot cancels (and does not press what is under it)")
	_bindings.clear_binding(&"attack", 1)
	await _begin(&"attack", 1)
	_check(_page.is_capturing(), "the left click that started attack's capture is not taken")
	_click(MOUSE_BUTTON_LEFT, _centre(_slot(&"attack", 1)))
	_check(not _page.is_capturing() and _entry(&"attack", 1) == BindingCodec.make_mouse(MOUSE_BUTTON_LEFT)
		and _status() == "Attack: Left click", "a second left click on attack's slot binds it")
	_bindings.reset_all()

func _test_other_mouse_buttons() -> void:
	print("other mouse buttons")
	var cases: Dictionary[MouseButton, String] = {
		MOUSE_BUTTON_XBUTTON1: "Mouse back", MOUSE_BUTTON_RIGHT: "Right click", MOUSE_BUTTON_MIDDLE: "Middle click",
		MOUSE_BUTTON_XBUTTON2: "Mouse forward",
	}
	for button: MouseButton in cases:
		await _begin(&"jump", 1)
		_click(button, Vector2(5, 5))
		_check(_entry(&"jump", 1) == BindingCodec.make_mouse(button) and _slot(&"jump", 1).text == cases[button],
			"%s binds anywhere on screen" % cases[button])
	_bindings.reset_all()

func _test_gamepad_and_wheel() -> void:
	print("gamepad and wheel during the capture")
	await _begin(&"jump", 1)
	var before: int = _spy.events
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	root.push_input(start)
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	root.push_input(a)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 1.0
	root.push_input(stick)
	_click(MOUSE_BUTTON_WHEEL_UP, _centre(_slot(&"jump", 1)))
	_check(_page.is_capturing() and _entry(&"jump", 1).is_empty(), "gamepad and wheel neither bind nor end it")
	_check(_spy.events == before and _spy.pauses == 0, "none of it reaches anything behind (Start included)")
	root.push_input(_key_event(KEY_P))
	_check(_spy.pauses == 0 and _status() == "That key is reserved", "P is taken by the capture, not the pause")
	_check(_settings.visible, "settings still open")

func _test_reset_action() -> void:
	print("per-row reset")
	_bindings.set_binding(&"jump", 1, _key_entry(KEY_K))
	_reset_button(&"jump").pressed.emit()
	_check(_bindings.get_slots(&"jump") == [_key_entry(KEY_SPACE), {}] and _status() == "Jump: default keys restored",
		"Reset puts Jump back")
	_check(_focus() == _reset_button(&"jump"), "focus stays on the row's reset")
	_bindings.set_binding(&"jump", 0, _key_entry(KEY_G))
	_bindings.set_binding(&"camera_left", 1, _key_entry(KEY_SPACE))
	_check(_bindings.get_slots(&"camera_left") == [_key_entry(KEY_Q), _key_entry(KEY_SPACE)], "set-up: Camera left holds Space")
	_reset_button(&"jump").pressed.emit()
	_check(_entry(&"jump", 0) == _key_entry(KEY_SPACE) and _bindings.get_slots(&"camera_left") == [_key_entry(KEY_Q), {}],
		"Space is taken back from Camera left")
	_check(_status() == "Jump: default keys restored, taken back from Turn camera left", "status names who lost it")
	_bindings.reset_all()

func _test_restore_defaults() -> void:
	print("restore default controls")
	_bindings.set_binding(&"jump", 1, _key_entry(KEY_K))
	_bindings.set_binding(&"attack", 0, _key_entry(KEY_L))
	var restore: Button = _settings.find_child("RestoreButton", true, false)
	var confirm: ConfirmPanel = _settings.find_child("ConfirmPanel", true, false)
	restore.pressed.emit()
	_check(confirm.visible and _entry(&"jump", 1) == _key_entry(KEY_K), "asks first, nothing changed yet")
	root.push_input(_key_event(KEY_ESCAPE))
	_check(not confirm.visible and _settings.visible and _entry(&"attack", 0) == _key_entry(KEY_L) and _focus() == restore,
		"Esc answers No: kept, focus back on Restore")
	restore.pressed.emit()
	confirm.find_child("YesButton", true, false).pressed.emit()
	_check(_bindings.is_default() and _slot(&"attack", 0).text == "J" and _status() == "Default controls restored", "Yes restores every action")
	_check(_focus() == restore, "focus back on Restore")

func _test_external_changes() -> void:
	print("changes made elsewhere")
	_bindings.set_binding(&"camera_right", 1, _key_entry(KEY_R))
	_check(_slot(&"camera_right", 1).text == "R", "an InputBindings change refreshes the row")
	var data: Dictionary = _save.key_bindings.duplicate(true)
	data["camera_right"] = [_key_entry(KEY_T), null]
	_check(_save.set_key_bindings(data), "SaveGame takes a new set")
	_check(_slot(&"camera_right", 0).text == "T" and _slot(&"camera_right", 1).text == "Not set",
		"a SaveGame change (load, another screen) refreshes the rows")
	_bindings.reset_all()

func _test_save_refused() -> void:
	print("refused save")
	_bindings.save_refused.emit()
	_check(_status() == "Controls changed, but could not be saved", "a refused save is shown, not swallowed")

func _test_held_key() -> void:
	print("held key during a rebind")
	var held := _key_event(KEY_W)
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	_check(Input.is_action_pressed(&"move_forward"), "W held: Move forward is pressed")
	await _begin(&"move_forward", 0)
	_key(KEY_K)
	_check(_entry(&"move_forward", 0) == _key_entry(KEY_K) and not Input.is_action_pressed(&"move_forward"),
		"rebinding releases the action: nothing stuck while W is still down")
	Input.parse_input_event(_key_event(KEY_W, false))
	Input.flush_buffered_events()
	_check(not Input.is_action_pressed(&"move_forward"), "W released: still not pressed")
	_bindings.reset_all()

func _test_language() -> void:
	print("language")
	_save.set_language("ru")
	await process_frame
	_check(_slot(&"jump", 1).text == "Не задано" and _slot(&"attack", 1).text == "ЛКМ" and _reset_button(&"jump").text == "Сброс",
		"captions follow the language (ru)")
	_save.set_language("kk")
	await process_frame
	_check(_slot(&"jump", 1).text == "Берілмеген" and _reset_button(&"jump").text == "Әдепкі"
		and _status() == "«Алға»: K", "kk captions and the status line follow the language")
	_save.set_language("en")
	await process_frame

func _test_mobile() -> void:
	print("phones")
	var section: Control = _page.find_child("KeySection", true, false)
	var touch: Control = _page.find_child("TouchSection", true, false)
	_page.apply_platform(true, true)
	_check(not section.visible and touch.visible and _page.has_content(), "mobile: only the touch section")
	_page.apply_platform(true, false)
	_check(not section.visible and not touch.visible and not _page.has_content(), "mobile without touch controls: no content")
	_page.apply_platform(false, true)
	_check(section.visible and touch.visible and _page.has_content(), "desktop with touch controls: both sections")

func _test_layout_editor() -> void:
	print("Edit touch layout")
	_settings.select_tab(TAB_CONTROLS)
	var edit: Button = _page.edit_layout_button()
	var editor: Control = _settings.find_child("LayoutEditor", true, false)
	var panel: Control = _settings.get_node("SafeArea")
	await _begin(&"jump", 1)
	edit.pressed.emit()
	_check(editor.visible and not panel.visible and not _page.is_capturing(),
		"opens the editor over the screen (panel hidden, capture ended)")
	root.push_input(_key_event(KEY_ESCAPE))
	_check(not editor.visible and _settings.visible and panel.visible and _focus() == edit,
		"Esc (no changes) closes the editor only; focus back on Edit touch layout")
	edit.pressed.emit()
	await process_frame
	await process_frame
	var layout: TouchLayoutModel = editor.working_layout()
	layout.move(&"pause", Vector2(400.0, 200.0), editor.find_child("Area", true, false).size)
	root.push_input(_key_event(KEY_ESCAPE))
	var confirm: Control = _settings.find_child("ConfirmPanel", true, false)
	_check(editor.visible and confirm.visible, "with changes: Esc asks through the settings confirm")
	root.push_input(_key_event(KEY_ESCAPE))
	_check(editor.visible and not confirm.visible, "Esc on the question answers No: still editing")
	_settings.close()
	_check(not editor.visible and not _settings.visible, "closing the settings closes the editor")
	_settings.open()
	_settings.select_tab(TAB_CONTROLS)
	_check(_settings.get_node("SafeArea").visible, "reopened with its panel")

func _test_closing_cancels() -> void:
	print("closing during a capture")
	await _begin(&"jump", 1)
	_settings.close()
	_check(not _page.is_capturing(), "closing the screen ends the capture")
	_settings.open()
	_settings.select_tab(TAB_CONTROLS)
	await _begin(&"jump", 1)
	_settings.select_tab(0)
	_check(not _page.is_capturing(), "switching tabs ends it too")
	_settings.close()

func _test_pause_menu() -> void:
	print("pause menu")
	root.get_node("GameFlow").start_level(0)
	await _settle()
	await _settle()
	var pause: Node = current_scene.find_child("PauseMenu", true, false)
	if pause == null:
		_check(false, "the level has a PauseMenu")
		return
	pause.set_paused(true)
	await process_frame
	pause.find_child("SettingsButton", true, false).pressed.emit()
	await process_frame
	var settings: Control = pause.get_node("SettingsMenu")
	var page: Node = settings.find_child("ControlsPage", true, false)
	_check(settings.visible and settings.current_context() == CONTEXT_PAUSE
		and not settings.find_child("ButtonReset", true, false).visible, "pause context: Reset progress hidden")
	settings.select_tab(TAB_CONTROLS)
	await _settle()
	var slot: Button = settings.find_child("Slot1_jump", true, false)
	await _into_view(slot)
	_click(MOUSE_BUTTON_LEFT, slot.get_global_rect().get_center())
	await process_frame
	_check(page.is_capturing(), "capture in the paused level")
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	root.push_input(start)
	_check(page.is_capturing() and paused and pause.visible and settings.visible,
		"gamepad Start during the capture: ignored, still paused, settings open")
	root.push_input(_key_event(KEY_P))
	_check(paused and pause.visible and settings.visible and not page.is_capturing(),
		"P during the capture: refused as reserved, still paused, settings open")
	await process_frame
	await _begin_on(page, slot)
	root.push_input(_key_event(KEY_ESCAPE))
	_check(not page.is_capturing() and settings.visible and pause.visible and paused,
		"Esc ends the capture only: settings open, game paused")
	await process_frame
	var editor: Control = settings.find_child("LayoutEditor", true, false)
	page.edit_layout_button().pressed.emit()
	_check(editor.visible and paused and pause.visible, "Edit touch layout opens over the paused level")
	editor.find_child("DoneButton", true, false).pressed.emit()
	_check(not editor.visible and settings.visible and paused, "Done: back to the settings, still paused")
	root.push_input(_key_event(KEY_ESCAPE))
	_check(not settings.visible and pause.visible and paused, "the next Esc closes the settings, the pause menu stays")
	pause.set_paused(false)
	await process_frame
	root.get_node("GameFlow").go_to_menu()
	await _settle()

func _begin_on(page: Node, slot: Button) -> void:
	if not page.is_capturing():
		_click(MOUSE_BUTTON_LEFT, slot.get_global_rect().get_center())
		await process_frame
