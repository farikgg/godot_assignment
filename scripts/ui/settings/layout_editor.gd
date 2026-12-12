class_name LayoutEditor
extends Control
## Full-screen editor of the touch layout, opened from the Controls page (main menu or pause menu;
## it works while the tree is paused). It shows the safe-area frame and preview copies of the six
## touch controls, built from touch_controls.tscn's own nodes and textures but without their
## scripts: a preview never sends input and the live touch controls are never touched.
## - Drag a preview to move it (one pointer; any other finger is ignored), a press selects it.
##   Moves go through TouchLayoutModel: clamped inside the safe area, refused when they would
##   overlap. A refused move keeps the control at its last accepted spot, outlines it red and
##   shows "Buttons can't overlap" until the pointer moves somewhere free.
## - Size slider (selected control, 0.6x..1.6x), opacity slider (all, 30..100 %), Left-handed
##   preset, Reset selected, Reset all.
## - Everything happens on a working copy: Done saves it with one SaveGame.set_touch_layout call,
##   Cancel / ui_cancel drop it (asking first when something changed, through confirm_requested,
##   which SettingsMenu answers with its ConfirmPanel).
## Previews and outlines draw above the toolbar and take the pointer first, so a control dragged
## over the toolbar can always be dragged away again. A screen change (rotation, window size,
## DevicePreview) re-lays the previews out from the model's fractions.

signal closed(saved: bool)
## Same contract as ControlsPage.confirm_requested: SettingsMenu.ask() answers it.
signal confirm_requested(question: StringName, on_yes: Callable, focus_back: Control)

const TOUCH_SCENE: String = "res://scenes/ui/touch_controls.tscn"
## Node of each control in touch_controls.tscn.
const NODE_PATHS: Dictionary[StringName, String] = {
	TouchLayoutModel.STICK: "SafeArea/Root/Stick",
	TouchLayoutModel.ATTACK: "SafeArea/Root/AttackButton",
	TouchLayoutModel.JUMP: "SafeArea/Root/JumpButton",
	TouchLayoutModel.PAUSE: "SafeArea/Root/PauseButton",
	TouchLayoutModel.CAMERA_LEFT: "SafeArea/Root/CameraLeftButton",
	TouchLayoutModel.CAMERA_RIGHT: "SafeArea/Root/CameraRightButton",
}
const HINT_KEY: StringName = &"LAYOUT_HINT"
const NO_OVERLAP_KEY: StringName = &"LAYOUT_NO_OVERLAP"
const OVERLAPS_HERE_KEY: StringName = &"LAYOUT_OVERLAPS_HERE"
const DISCARD_QUESTION_KEY: StringName = &"LAYOUT_DISCARD_QUESTION"
const SAVE_FAILED_KEY: StringName = &"LAYOUT_SAVE_FAILED"
const NO_POINTER: int = -2
const MOUSE_POINTER: int = -1
const OUTLINE_WIDTH: float = 6.0
const OUTLINE_GROW: float = 6.0
const SELECTED_COLOR: Color = Color(1.0, 0.772549, 0.270588)
const REFUSED_COLOR: Color = Color(0.95, 0.2, 0.2)
## The toolbar fades while a control is dragged, so what is under it stays visible.
const DRAG_TOOLBAR_ALPHA: float = 0.35
const TOOLBAR_WIDTH: float = 720.0

@onready var _area: Control = %Area
@onready var _previews_root: Control = %Previews
@onready var _outlines: Control = %Outlines
@onready var _toolbar: PanelContainer = %Toolbar
@onready var _hint: Label = %Hint
@onready var _size_slider: HSlider = %SizeSlider
@onready var _size_value: Label = %SizeValue
@onready var _opacity_slider: HSlider = %OpacitySlider
@onready var _opacity_value: Label = %OpacityValue
@onready var _left_handed_button: Button = %LeftHandedButton
@onready var _reset_selected_button: Button = %ResetSelectedButton
@onready var _reset_all_button: Button = %ResetAllButton
@onready var _cancel_button: Button = %CancelButton
@onready var _done_button: Button = %DoneButton

var _model := TouchLayoutModel.new()
## The layout as opened (to_dict()), to tell whether anything changed.
var _opened: Dictionary = {}
var _previews: Dictionary[StringName, Control] = {}
var _knob_base: Vector2 = Vector2.ZERO
var _selected: StringName = &""
var _pointer: int = NO_POINTER
var _grab_offset: Vector2 = Vector2.ZERO
## Controls outlined red: the dragged / resized one and what blocked it, or the pairs that overlap
## on this screen.
var _refused: Array[StringName] = []
var _hint_key: StringName = HINT_KEY
var _read_mouse: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	# with mouse-to-touch emulation on, a click arrives as a touch too: follow the touches only
	_read_mouse = not ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	_build_previews()
	_outlines.draw.connect(_draw_outlines)
	_area.resized.connect(_relayout)
	_size_slider.value_changed.connect(_on_size_changed)
	_opacity_slider.value_changed.connect(_on_opacity_changed)
	_left_handed_button.toggled.connect(_on_left_handed_toggled)
	_reset_selected_button.pressed.connect(_on_reset_selected)
	_reset_all_button.pressed.connect(_on_reset_all)
	_cancel_button.pressed.connect(request_cancel)
	_done_button.pressed.connect(_on_done)
	_wire_focus()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_hint(_hint_key)

## Shows the editor on the saved layout; nothing is selected, the focus is on Done.
func open() -> void:
	var report: Array[String] = _model.from_dict(SaveGame.touch_layout)
	if not report.is_empty():
		push_warning("LayoutEditor: saved touch layout has problems, defaults used for them: %s" % "; ".join(report))
	_opened = _model.to_dict()
	_pointer = NO_POINTER
	_refused.clear()
	_select(&"")
	_show_hint(HINT_KEY)
	visible = true
	_show_values()
	_relayout()
	_done_button.grab_focus()

func close(saved: bool = false) -> void:
	if not visible:
		return
	_pointer = NO_POINTER
	_toolbar.modulate.a = 1.0
	visible = false
	closed.emit(saved)

## The working copy (tests and screenshots read it; edits go through the editor's own actions).
func working_layout() -> TouchLayoutModel:
	return _model

func has_changes() -> bool:
	return _model.to_dict() != _opened

func selected() -> StringName:
	return _selected

func refused() -> Array[StringName]:
	return _refused.duplicate()

func hint_text() -> String:
	return _hint.text

func preview(control: StringName) -> Control:
	return _previews.get(control)

## Cancel / ui_cancel: asks first when something changed.
func request_cancel() -> void:
	if has_changes():
		confirm_requested.emit(DISCARD_QUESTION_KEY, close.bind(false), _cancel_button)
	else:
		close(false)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		request_cancel()

# before the GUI: a press on a preview starts a drag (previews sit above the toolbar)
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		_on_pointer_button(touch.index, touch.position, touch.pressed and not touch.canceled)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		_on_pointer_motion(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if _read_mouse:
			_on_pointer_button(MOUSE_POINTER, button.position, button.pressed)
		elif _pointer != NO_POINTER or _preview_at(button.position) != &"":
			# the emulated touch of this click does the work; keep the click from the toolbar
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if _read_mouse:
			_on_pointer_motion(MOUSE_POINTER, (event as InputEventMouseMotion).position)
		elif _pointer != NO_POINTER:
			get_viewport().set_input_as_handled()

func _on_pointer_button(index: int, at: Vector2, pressed: bool) -> void:
	if pressed:
		if _pointer != NO_POINTER:
			# a second finger while dragging: ignored, and kept from the toolbar
			get_viewport().set_input_as_handled()
			return
		var hit: StringName = _preview_at(at)
		if hit == &"":
			if not _toolbar.get_global_rect().has_point(at):
				_select(&"")
			return
		get_viewport().set_input_as_handled()
		_pointer = index
		_select(hit)
		_grab_offset = _model.center_of(hit, _area.size) - _to_area(at)
		_toolbar.modulate.a = DRAG_TOOLBAR_ALPHA
	elif index == _pointer:
		get_viewport().set_input_as_handled()
		_pointer = NO_POINTER
		_toolbar.modulate.a = 1.0
		_refused.clear()
		_relayout()

func _on_pointer_motion(index: int, at: Vector2) -> void:
	if index != _pointer or _pointer == NO_POINTER:
		return
	get_viewport().set_input_as_handled()
	var change: TouchLayoutModel.Change = _model.move(_selected, _to_area(at) + _grab_offset, _area.size)
	if change.accepted():
		_refused.clear()
		_show_hint(HINT_KEY)
	else:
		_refuse(_selected, change.blocked_by)
	_relayout()

func _on_size_changed(value: float) -> void:
	if _selected == &"":
		return
	var change: TouchLayoutModel.Change = _model.set_scale(_selected, value, _area.size)
	if change.accepted():
		_refused.clear()
		_show_hint(HINT_KEY)
	else:
		_refuse(_selected, change.blocked_by)
	_show_values()
	_relayout()

func _on_opacity_changed(value: float) -> void:
	if not _model.set_opacity(value):
		push_error("LayoutEditor: opacity %s refused" % value)
	_show_values()
	_relayout()

func _on_left_handed_toggled(left_handed: bool) -> void:
	_model.apply_mirror_preset(left_handed)
	_refused.clear()
	_show_hint(HINT_KEY)
	_show_values()
	_relayout()

# refused when the control's default spot is taken: a reset must not create an overlap
func _on_reset_selected() -> void:
	if _selected == &"":
		return
	var before: Dictionary = _model.to_dict()
	_model.reset_control(_selected)
	var blockers: Array[StringName] = _blockers_of(_selected)
	if not blockers.is_empty():
		var report: Array[String] = _model.from_dict(before)
		if not report.is_empty():
			push_error("LayoutEditor: could not restore the layout after a refused reset: %s" % "; ".join(report))
		_refuse(_selected, blockers)
	else:
		_refused.clear()
		_show_hint(HINT_KEY)
	_show_values()
	_relayout()

func _on_reset_all() -> void:
	_model.reset_all()
	_refused.clear()
	_show_hint(HINT_KEY)
	_show_values()
	_relayout()

func _on_done() -> void:
	if SaveGame.set_touch_layout(_model.to_dict()):
		close(true)
		return
	push_error("LayoutEditor: SaveGame refused the touch layout %s" % _model.to_dict())
	_show_hint(SAVE_FAILED_KEY)

func _refuse(control: StringName, blockers: Array[StringName]) -> void:
	_refused = [control]
	_refused.append_array(blockers)
	_show_hint(NO_OVERLAP_KEY)

func _blockers_of(control: StringName) -> Array[StringName]:
	var found: Array[StringName] = []
	for pair: Array in _model.overlaps(_area.size):
		if pair[0] == control:
			found.append(pair[1])
		elif pair[1] == control:
			found.append(pair[0])
	return found

func _select(control: StringName) -> void:
	_selected = control
	_size_slider.editable = control != &""
	_reset_selected_button.disabled = control == &""
	_show_values()
	_outlines.queue_redraw()

func _show_values() -> void:
	var scale_value: float = _model.get_scale(_selected) if _selected != &"" else TouchLayoutModel.DEFAULT_SCALE
	_size_slider.set_value_no_signal(scale_value)
	_size_value.text = "%.2f×" % scale_value if _selected != &"" else "–"
	_opacity_slider.set_value_no_signal(_model.opacity)
	_opacity_value.text = "%d%%" % roundi(_model.opacity * 100.0)
	_left_handed_button.set_pressed_no_signal(_model.mirrored)

func _show_hint(key: StringName) -> void:
	_hint_key = key
	_hint.text = tr(key)

# every preview where the model puts it; the pairs overlapping on this screen are outlined red
func _relayout() -> void:
	var size: Vector2 = _area.size
	if not TouchLayoutModel.is_valid_safe_size(size):
		return
	for id: StringName in _previews:
		var rect: Rect2 = _model.rect_of(id, size)
		var node: Control = _previews[id]
		node.position = rect.position
		node.size = rect.size
		if id == TouchLayoutModel.STICK:
			var knob: Control = node.get_node("Knob")
			knob.size = _knob_base * (rect.size.x / TouchLayoutModel.BASE_SIZES[id].x)
			knob.position = (rect.size - knob.size) * 0.5
	_previews_root.modulate.a = _model.opacity
	if _pointer == NO_POINTER:
		var overlapping: Array[StringName] = []
		for pair: Array in _model.overlaps(size):
			for id: StringName in pair:
				if not overlapping.has(id):
					overlapping.append(id)
		if not overlapping.is_empty():
			_refused = overlapping
			_show_hint(OVERLAPS_HERE_KEY)
		elif _hint_key == OVERLAPS_HERE_KEY:
			_show_hint(HINT_KEY)
	_place_toolbar()
	_outlines.queue_redraw()

func _place_toolbar() -> void:
	var minimum: Vector2 = _toolbar.get_combined_minimum_size()
	var size := Vector2(maxf(TOOLBAR_WIDTH, minimum.x), minimum.y)
	_toolbar.size = size
	_toolbar.position = ((_area.size - size) * 0.5).floor()

func _draw_outlines() -> void:
	for id: StringName in _previews:
		var color: Color
		if _refused.has(id):
			color = REFUSED_COLOR
		elif id == _selected:
			color = SELECTED_COLOR
		else:
			continue
		var node: Control = _previews[id]
		_outlines.draw_rect(Rect2(node.position, node.size).grow(OUTLINE_GROW), color, false, OUTLINE_WIDTH)

# topmost preview under a viewport point, or &""
func _preview_at(at: Vector2) -> StringName:
	var ids: Array[StringName] = TouchLayoutModel.CONTROLS.duplicate()
	ids.reverse()
	for id in ids:
		if _previews.has(id) and _previews[id].get_global_rect().has_point(at):
			return id
	return &""

func _to_area(at: Vector2) -> Vector2:
	return at - _area.get_global_rect().position

# copies of the real controls' nodes without their scripts (no _input, no Input events); the
# button looks the scripts set at run time (textures, captions) are copied from their exports
func _build_previews() -> void:
	var source: Node = (load(TOUCH_SCENE) as PackedScene).instantiate()
	for id: StringName in TouchLayoutModel.CONTROLS:
		var original: Control = source.get_node_or_null(NODE_PATHS[id]) as Control
		if original == null:
			push_error("LayoutEditor: %s has no %s" % [TOUCH_SCENE, NODE_PATHS[id]])
			continue
		var copy: Control = original.duplicate(0) as Control
		copy.name = String(id).to_pascal_case()
		copy.set_anchors_preset(Control.PRESET_TOP_LEFT)
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		copy.scale = Vector2.ONE
		if id == TouchLayoutModel.STICK:
			_knob_base = (copy.get_node("Knob") as Control).size
			copy.get_node("Highlight").visible = false
		else:
			(copy.get_node("Background") as TextureRect).texture = original.get("background")
			var icon: Texture2D = original.get("icon")
			(copy.get_node("Icon") as TextureRect).texture = icon
			copy.get_node("Icon").visible = icon != null
			var caption: String = original.get("caption")
			(copy.get_node("Caption") as Label).text = caption
			copy.get_node("Caption").visible = not caption.is_empty()
			copy.get_node("Highlight").visible = false
		_previews_root.add_child(copy)
		_previews[id] = copy
	source.free()

func _wire_focus() -> void:
	var rows: Array[Array] = [
		[_size_slider], [_opacity_slider], [_left_handed_button, _reset_selected_button],
		[_reset_all_button, _cancel_button], [_done_button],
	]
	for r in rows.size():
		for c in rows[r].size():
			var item: Control = rows[r][c]
			var up: Array = rows[r - 1] if r > 0 else rows[-1]
			var down: Array = rows[r + 1] if r < rows.size() - 1 else rows[0]
			item.focus_neighbor_top = item.get_path_to(up[mini(c, up.size() - 1)])
			item.focus_neighbor_bottom = item.get_path_to(down[mini(c, down.size() - 1)])
			var row: Array = rows[r]
			item.focus_neighbor_left = item.get_path_to(row[(c - 1 + row.size()) % row.size()])
			item.focus_neighbor_right = item.get_path_to(row[(c + 1) % row.size()])
