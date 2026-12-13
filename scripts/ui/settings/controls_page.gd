class_name ControlsPage
extends VBoxContainer
## The Controls page of SettingsMenu, built as sections: KeySection (keyboard / mouse rebinding,
## hidden on phones) and TouchSection (opens the touch layout editor; shown where the touch
## controls are, TouchSupport.controls_visible()). has_content() tells the menu whether the tab is
## worth showing on this platform: true when any section is shown.
## KeySection: one row per rebindable action (name, primary, secondary, reset), Restore default
## controls (asks first) and a status line. Clicking a slot starts a capture that takes every input
## event until it ends:
## - a key (physical keycode) or the right / middle / back / forward mouse button binds it;
## - the left mouse button binds only on the attack slot being captured (attack's default); a left
##   click anywhere else, or on any other action's slot, cancels;
## - Esc cancels, Backspace / Delete clears the slot, the wheel and gamepad do nothing;
## - releases, echoes and events of the frame the capture started in are ignored, so the click or
##   key that opened it never becomes the binding.
## Every change goes through InputBindings (applies, releases held input, saves via SaveGame).

signal confirm_requested(question: StringName, on_yes: Callable, focus_back: Control)
## Edit touch layout was pressed (SettingsMenu opens its LayoutEditor).
signal layout_editor_requested

const ACTION_NAMES: Dictionary[StringName, StringName] = {
	&"move_forward": &"CONTROLS_ACTION_MOVE_FORWARD",
	&"move_back": &"CONTROLS_ACTION_MOVE_BACK",
	&"move_left": &"CONTROLS_ACTION_MOVE_LEFT",
	&"move_right": &"CONTROLS_ACTION_MOVE_RIGHT",
	&"jump": &"CONTROLS_ACTION_JUMP",
	&"attack": &"CONTROLS_ACTION_ATTACK",
	&"camera_left": &"CONTROLS_ACTION_CAMERA_LEFT",
	&"camera_right": &"CONTROLS_ACTION_CAMERA_RIGHT",
}
## Row order on the page.
const ACTION_ORDER: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"attack", &"camera_left", &"camera_right",
]
## The one action whose capture accepts the left mouse button (it is its default).
const LEFT_CLICK_ACTION: StringName = &"attack"
const CLEAR_KEYS: Array[int] = [KEY_BACKSPACE, KEY_DELETE]
const RESET_KEY: StringName = &"CONTROLS_RESET_ACTION"
const PRESS_KEY_KEY: StringName = &"CONTROLS_PRESS_KEY"
const CAPTURE_HINT_KEY: StringName = &"CONTROLS_CAPTURE_HINT"
const RESTORE_QUESTION_KEY: StringName = &"CONTROLS_RESTORE_QUESTION"
const MSG_BOUND: StringName = &"CONTROLS_MSG_BOUND"
const MSG_SWAPPED: StringName = &"CONTROLS_MSG_SWAPPED"
const MSG_RESERVED: StringName = &"CONTROLS_MSG_RESERVED"
const MSG_INVALID: StringName = &"CONTROLS_MSG_INVALID"
const MSG_LAST_BINDING: StringName = &"CONTROLS_MSG_LAST_BINDING"
const MSG_CLEARED: StringName = &"CONTROLS_MSG_CLEARED"
const MSG_RESET_ACTION: StringName = &"CONTROLS_MSG_RESET_ACTION"
const MSG_TAKEN_BACK: StringName = &"CONTROLS_MSG_TAKEN_BACK"
const MSG_RESTORED: StringName = &"CONTROLS_MSG_RESTORED"
const MSG_SAVE_FAILED: StringName = &"CONTROLS_MSG_SAVE_FAILED"
const NAME_MIN_WIDTH: float = 160.0
const SLOT_MIN_WIDTH: float = 340.0
const RESET_MIN_WIDTH: float = 220.0
const ROW_HEIGHT: float = 120.0
const SLOT_COUNT: int = 2

@onready var _key_section: VBoxContainer = %KeySection
@onready var _rows: GridContainer = %BindingRows
@onready var _restore_button: Button = %RestoreButton
@onready var _status: Label = %StatusLabel
@onready var _touch_section: VBoxContainer = %TouchSection
@onready var _edit_layout_button: Button = %EditLayoutButton

var _bindings: Node
var _actions: Array[StringName] = []
var _slot_buttons: Dictionary[StringName, Array] = {}
var _reset_buttons: Dictionary[StringName, Button] = {}
var _capturing: bool = false
var _capture_action: StringName = &""
var _capture_slot: int = -1
var _capture_frame: int = -1
## The status line as data, re-rendered on a language change: message key + {placeholder: value};
## values that are action ids or entries are turned into text when shown.
var _status_key: StringName = &""
var _status_args: Dictionary = {}

func _ready() -> void:
	_bindings = get_node("/root/InputBindings")
	_build_rows()
	_restore_button.pressed.connect(_on_restore_pressed)
	_edit_layout_button.pressed.connect(_on_edit_layout_pressed)
	_bindings.bindings_changed.connect(refresh)
	_bindings.save_refused.connect(_on_save_refused)
	SaveGame.key_bindings_changed.connect(_on_saved_bindings_changed)
	visibility_changed.connect(_on_visibility_changed)
	apply_platform(OS.has_feature("mobile"), TouchSupport.controls_visible())
	refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

## Phones have no keyboard: the key section is hidden there; the touch section shows where the touch
## controls are shown. Tests pass both directly.
func apply_platform(mobile: bool, touch_controls_shown: bool) -> void:
	_key_section.visible = not mobile
	_touch_section.visible = touch_controls_shown
	if mobile:
		cancel_capture()

## False when no section has anything for this platform (the menu then hides the tab).
func has_content() -> bool:
	return _key_section.visible or _touch_section.visible

func edit_layout_button() -> Button:
	return _edit_layout_button

func is_capturing() -> bool:
	return _capturing

func status_text() -> String:
	return _status.text

## Updates every slot caption and the status line from InputBindings.
func refresh() -> void:
	for action in _actions:
		var slots: Array[Dictionary] = _bindings.get_slots(action)
		for i in SLOT_COUNT:
			var button: Button = _slot_buttons[action][i]
			var capturing_here: bool = _capturing and action == _capture_action and i == _capture_slot
			button.text = tr(PRESS_KEY_KEY) if capturing_here else BindingLabels.text(slots[i] if i < slots.size() else {})
		_reset_buttons[action].text = tr(RESET_KEY)
	_render_status()

## Starts capturing a new binding for `slot` of `action` (what clicking the slot does).
func start_capture(action: StringName, slot: int) -> void:
	if not _slot_buttons.has(action) or slot < 0 or slot >= SLOT_COUNT:
		push_error("ControlsPage: no slot %d of '%s'" % [slot, action])
		return
	_capturing = true
	_capture_action = action
	_capture_slot = slot
	_capture_frame = Engine.get_process_frames()
	_set_status(CAPTURE_HINT_KEY, {})
	refresh()

## Ends a capture without changing anything (no-op when none runs).
func cancel_capture() -> void:
	if not _capturing:
		return
	_end_capture()
	_set_status(&"", {})

## First and last focus targets of the page, after pointing the rows at `tab` and `back`. Rows of the
## hidden sections are left out: the key grid, Restore, then Edit touch layout.
func wire_focus(tab: Control, back: Control) -> Array[Control]:
	var grid: Array[Array] = []
	if _key_section.visible:
		for action in _actions:
			var row: Array[Control] = [_slot_buttons[action][0], _slot_buttons[action][1], _reset_buttons[action]]
			grid.append(row)
		grid.append([_restore_button] as Array[Control])
	if _touch_section.visible:
		grid.append([_edit_layout_button] as Array[Control])
	if grid.is_empty():
		push_error("ControlsPage: focus asked for a page without sections")
		return [tab, tab]
	# rows differ in width: up / down go to the same column or the row's last item
	for r in grid.size():
		for c in grid[r].size():
			var item: Control = grid[r][c]
			var above: Control = tab if r == 0 else grid[r - 1][mini(c, grid[r - 1].size() - 1)]
			var below: Control = back if r == grid.size() - 1 else grid[r + 1][mini(c, grid[r + 1].size() - 1)]
			item.focus_neighbor_top = item.get_path_to(above)
			item.focus_neighbor_bottom = item.get_path_to(below)
			item.focus_neighbor_left = item.get_path_to(tab if c == 0 else grid[r][c - 1])
			item.focus_neighbor_right = item.get_path_to(grid[r][c + 1]) if c < grid[r].size() - 1 else NodePath()
	return [grid[0][0], grid[-1][0]]

# the capture is modal: every event is swallowed here, before the GUI, the settings screen's
# ui_cancel and the pause menu's pause action can see it
func _input(event: InputEvent) -> void:
	if not _capturing:
		return
	get_viewport().set_input_as_handled()
	if Engine.get_process_frames() == _capture_frame:
		return
	if event is InputEventKey:
		_on_capture_key(event as InputEventKey)
	elif event is InputEventMouseButton:
		_on_capture_mouse(event as InputEventMouseButton)

func _on_capture_key(key: InputEventKey) -> void:
	if not key.pressed or key.echo:
		return
	var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_ESCAPE:
		cancel_capture()
	elif CLEAR_KEYS.has(code):
		var action: StringName = _capture_action
		var change: BindingModel.Change = _bindings.clear_binding(action, _capture_slot)
		_end_capture()
		if change.status == BindingModel.Status.OK:
			_set_status(MSG_CLEARED, {"action": action})
		else:
			_show_change(change)
	else:
		_assign(key)

func _on_capture_mouse(button: InputEventMouseButton) -> void:
	if not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:
			return
		MOUSE_BUTTON_LEFT:
			var slot_button: Button = _slot_buttons[_capture_action][_capture_slot]
			if _capture_action == LEFT_CLICK_ACTION and slot_button.get_global_rect().has_point(button.position):
				_assign(button)
			else:
				cancel_capture()
		_:
			_assign(button)

func _assign(event: InputEvent) -> void:
	var change: BindingModel.Change = _bindings.set_binding(_capture_action, _capture_slot, event)
	_end_capture()
	_show_change(change)

func _end_capture() -> void:
	var button: Button = _slot_buttons[_capture_action][_capture_slot]
	_capturing = false
	_capture_action = &""
	_capture_slot = -1
	refresh()
	if button.is_visible_in_tree():
		button.grab_focus()

func _show_change(change: BindingModel.Change) -> void:
	match change.status:
		BindingModel.Status.OK:
			_set_status(MSG_BOUND, {"action": change.action, "key": _bindings.get_slots(change.action)[change.slot]})
		BindingModel.Status.SWAPPED:
			if change.other_action == change.action:
				_set_status(MSG_BOUND, {"action": change.action, "key": _bindings.get_slots(change.action)[change.slot]})
			else:
				_set_status(MSG_SWAPPED, {"action": change.action, "other": change.other_action})
		BindingModel.Status.REJECTED_RESERVED:
			_set_status(MSG_RESERVED, {})
		BindingModel.Status.REJECTED_LAST_BINDING:
			_set_status(MSG_LAST_BINDING, {})
		_:
			_set_status(MSG_INVALID, {})

func _on_reset_pressed(action: StringName) -> void:
	cancel_capture()
	var before: Dictionary = {}
	for other in _actions:
		before[other] = _bindings.get_slots(other)
	_bindings.reset_action(action)
	var losers: Array[StringName] = []
	for other in _actions:
		if other != action and _bindings.get_slots(other) != before[other]:
			losers.append(other)
	if losers.is_empty():
		_set_status(MSG_RESET_ACTION, {"action": action})
	else:
		_set_status(MSG_TAKEN_BACK, {"action": action, "others": losers})
	_reset_buttons[action].grab_focus()

func _on_edit_layout_pressed() -> void:
	cancel_capture()
	layout_editor_requested.emit()

func _on_restore_pressed() -> void:
	cancel_capture()
	confirm_requested.emit(RESTORE_QUESTION_KEY, _restore_defaults, _restore_button)

func _restore_defaults() -> void:
	_bindings.reset_all()
	_set_status(MSG_RESTORED, {})

func _on_save_refused() -> void:
	push_warning("ControlsPage: the new bindings are in force but were not saved")
	_set_status(MSG_SAVE_FAILED, {})

# SaveGame loaded or changed the bindings (InputBindings has followed it by now)
func _on_saved_bindings_changed(_data: Dictionary) -> void:
	refresh()

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		cancel_capture()

func _set_status(key: StringName, args: Dictionary) -> void:
	_status_key = key
	_status_args = args
	_render_status()

func _render_status() -> void:
	if _status_key == &"":
		_status.text = ""
		return
	var values: Dictionary = {}
	for field: String in _status_args:
		var value: Variant = _status_args[field]
		match field:
			"action", "other":
				values[field] = tr(ACTION_NAMES.get(value, value))
			"others":
				var names: PackedStringArray = []
				for action: StringName in value:
					names.append(tr(ACTION_NAMES.get(action, action)))
				values[field] = ", ".join(names)
			"key":
				values[field] = BindingLabels.text(value)
	_status.text = tr(_status_key).format(values)

func _build_rows() -> void:
	var available: Array[StringName] = _bindings.actions()
	for action in ACTION_ORDER:
		if not available.has(action):
			push_warning("ControlsPage: '%s' is not rebindable, no row" % action)
			continue
		_actions.append(action)
		var label := Label.new()
		label.name = "Name_%s" % action
		label.text = ACTION_NAMES[action]
		label.custom_minimum_size = Vector2(NAME_MIN_WIDTH, 0.0)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows.add_child(label)
		var buttons: Array[Button] = []
		for i in SLOT_COUNT:
			var slot := Button.new()
			slot.name = "Slot%d_%s" % [i, action]
			slot.custom_minimum_size = Vector2(SLOT_MIN_WIDTH, ROW_HEIGHT)
			slot.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			# a long caption ("Нажмите клавишу…", long key names) wraps instead of widening the grid
			slot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			slot.pressed.connect(start_capture.bind(action, i))
			_rows.add_child(slot)
			buttons.append(slot)
		_slot_buttons[action] = buttons
		var reset := Button.new()
		reset.name = "Reset_%s" % action
		reset.custom_minimum_size = Vector2(RESET_MIN_WIDTH, ROW_HEIGHT)
		reset.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		reset.pressed.connect(_on_reset_pressed.bind(action))
		_rows.add_child(reset)
		_reset_buttons[action] = reset
	for missing: StringName in available:
		if not ACTION_NAMES.has(missing):
			push_warning("ControlsPage: rebindable action '%s' has no row" % missing)
