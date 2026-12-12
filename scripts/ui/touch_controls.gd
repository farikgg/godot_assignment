extends CanvasLayer
## On-screen stick and buttons above the HUD, inside a SafeArea. Where they sit, how big they are and
## how opaque comes from the player's TouchLayoutModel (SaveGame.touch_layout): an untouched layout
## is the classic one (corner anchors + margins, see TouchLayoutModel). Re-laid out whenever the safe
## area changes size (rotation, DevicePreview, window) or the saved layout changes. A layout that
## overlaps on this screen shape is drawn as the default one (TouchLayoutModel.layout()).
## While the tree is paused the stick and buttons ignore touches, and whatever is held when the
## pause begins is let go (its action / axis released), so nothing stays pressed behind a menu.

## Show on desktop too (needed for the A7 video); on touch devices they are always shown.
@export var show_on_desktop: bool = TouchSupport.SHOW_ON_DESKTOP

@onready var _root: Control = $SafeArea/Root
@onready var _controls: Dictionary[StringName, Control] = {
	TouchLayoutModel.STICK: $SafeArea/Root/Stick,
	TouchLayoutModel.ATTACK: $SafeArea/Root/AttackButton,
	TouchLayoutModel.JUMP: $SafeArea/Root/JumpButton,
	TouchLayoutModel.PAUSE: $SafeArea/Root/PauseButton,
	TouchLayoutModel.CAMERA_LEFT: $SafeArea/Root/CameraLeftButton,
	TouchLayoutModel.CAMERA_RIGHT: $SafeArea/Root/CameraRightButton,
}

var _model := TouchLayoutModel.new()
## Safe size the overlap warning was last logged for (a resize storm logs once).
var _warned_size: Vector2 = Vector2.ZERO
var _was_paused: bool = false

func _ready() -> void:
	# a finger lifted during the pause must still release the stick / button
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = TouchSupport.controls_visible(show_on_desktop)
	_read_saved_layout(SaveGame.touch_layout)
	SaveGame.touch_layout_changed.connect(_on_saved_layout_changed)
	_root.resized.connect(apply_layout)
	_was_paused = get_tree().paused
	apply_layout()

# no signal tells when the tree pauses: watch it (this node keeps processing while paused)
func _process(_delta: float) -> void:
	var paused: bool = get_tree().paused
	if paused and not _was_paused:
		release_all()
	_was_paused = paused

## Lets go of every held stick / button.
func release_all() -> void:
	for control: Control in _controls.values():
		control.call(&"release")

## The layout drawn now (for tests and the editor's comparison).
func model() -> TouchLayoutModel:
	return _model

## Places, sizes and fades the controls for `safe_size` (default: the SafeArea's content size).
func apply_layout(safe_size: Vector2 = Vector2.ZERO) -> void:
	var size: Vector2 = safe_size if safe_size != Vector2.ZERO else _root.size
	if not TouchLayoutModel.is_valid_safe_size(size):
		return  # not laid out yet; resized fires again
	var rects: Dictionary[StringName, Rect2] = _model.layout(size)
	var fallback: bool = _model.uses_fallback(size)
	for id: StringName in _controls:
		var control: Control = _controls[id]
		var rect: Rect2 = rects[id]
		control.set_anchors_preset(Control.PRESET_TOP_LEFT)
		control.position = rect.position
		control.size = rect.size
		if control is VirtualStick:
			(control as VirtualStick).set_layout_scale(rect.size.x / TouchLayoutModel.BASE_SIZES[id].x)
	_root.modulate.a = _model.opacity
	if fallback and size != _warned_size:
		push_warning("TouchControls: the saved layout overlaps on a %s screen, drawing the default layout" % size)
	_warned_size = size if fallback else Vector2.ZERO

func _read_saved_layout(data: Dictionary) -> void:
	var report: Array[String] = _model.from_dict(data)
	if not report.is_empty():
		push_warning("TouchControls: saved touch layout has problems, defaults used for them: %s" % "; ".join(report))

func _on_saved_layout_changed(data: Dictionary) -> void:
	_read_saved_layout(data)
	apply_layout()
