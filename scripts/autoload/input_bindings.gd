extends Node
## Autoload InputBindings (right after SaveGame): owns the player's keyboard / mouse bindings and
## writes them into InputMap. Only InputEventKey / InputEventMouseButton events of the rebindable
## actions are replaced; gamepad events stay as project.godot has them (the touch stick drives
## move_* through JOY_AXIS events from its fake device 8). Every change is applied at once, held
## inputs are released, the bindings are saved (SaveGame.key_bindings) and bindings_changed fires.

signal bindings_changed
## SaveGame refused the new bindings: they are in force but not saved (also logged).
signal save_refused

var _model: BindingModel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# the defaults are InputMap as project.godot filled it; SaveGame took that copy before us
	_model = BindingDefaults.new_model()
	SaveGame.key_bindings_changed.connect(_on_saved_bindings_changed)
	_load(SaveGame.key_bindings)

func actions() -> Array[StringName]:
	return _model.actions()

## Copies of the two slots of `action` (BindingCodec entries, {} = empty).
func get_slots(action: StringName) -> Array[Dictionary]:
	return _model.get_slots(action)

func get_defaults(action: StringName) -> Array[Dictionary]:
	return _model.get_defaults(action)

func is_reserved(binding: Variant) -> bool:
	return _model.is_reserved(binding)

func is_default() -> bool:
	return _model.is_default()

## Binds a key / mouse button (InputEvent or BindingCodec entry) to `slot` of `action`; see
## BindingModel.set_binding for the swap and refusal rules.
func set_binding(action: StringName, slot: int, binding: Variant) -> BindingModel.Change:
	var before: Dictionary = _model.to_dict()
	var change: BindingModel.Change = _model.set_binding(action, slot, binding)
	if _model.to_dict() != before:
		_commit()
	return change

func clear_binding(action: StringName, slot: int) -> BindingModel.Change:
	var before: Dictionary = _model.to_dict()
	var change: BindingModel.Change = _model.clear_binding(action, slot)
	if _model.to_dict() != before:
		_commit()
	return change

## Puts `action` back on its defaults (and any action that loses its last key by that).
func reset_action(action: StringName) -> Array[StringName]:
	var before: Dictionary = _model.to_dict()
	var reset: Array[StringName] = _model.reset_action(action)
	if _model.to_dict() != before:
		_commit()
	return reset

func reset_all() -> void:
	var before: Dictionary = _model.to_dict()
	_model.reset_all()
	if _model.to_dict() != before:
		_commit()

func _load(data: Dictionary) -> void:
	for line in _model.from_dict(data):
		push_warning("InputBindings: saved bindings: %s" % line)
	_apply()
	bindings_changed.emit()

# SaveGame loaded a file (or our own set_key_bindings came back): follow it unless it is ours
func _on_saved_bindings_changed(data: Dictionary) -> void:
	if data != _model.to_dict():
		_load(data)

func _commit() -> void:
	_apply()
	var refused: bool = not SaveGame.set_key_bindings(_model.to_dict())
	if refused:
		push_error("InputBindings: SaveGame refused the bindings %s" % _model.to_dict())
	bindings_changed.emit()
	if refused:
		save_refused.emit()

func _apply() -> void:
	for action in _model.actions():
		if not InputMap.has_action(action):
			push_warning("InputBindings: action '%s' is not in InputMap" % action)
			continue
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey or event is InputEventMouseButton:
				InputMap.action_erase_event(action, event)
		for entry: Dictionary in _model.get_slots(action):
			if not entry.is_empty():
				InputMap.action_add_event(action, BindingCodec.decode(entry))
		# a key held through the change would otherwise never see its release
		Input.action_release(action)
	if is_inside_tree():
		get_tree().call_group(PlayerInputHandler.GROUP, &"release_all")
