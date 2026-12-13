class_name BindingDefaults
extends RefCounted
## The project's default keyboard / mouse bindings (project.godot), read from InputMap once.
## The first call must come before anything rewrites InputMap: SaveGame (autoload before
## InputBindings) makes it while loading, so later calls get the same untouched copy.
## Gamepad events are not part of the bindings and stay in InputMap as they are.

static var _taken: bool = false
static var _defaults: Dictionary[StringName, Array] = {}
static var _reserved: Array[Dictionary] = []

## A BindingModel on the project defaults, with the fixed actions' keys reserved.
static func new_model() -> BindingModel:
	_snapshot()
	return BindingModel.new(_defaults, _reserved)

## action -> its default InputEventKey / InputEventMouseButton events (fresh copies).
static func default_events() -> Dictionary[StringName, Array]:
	_snapshot()
	var result: Dictionary[StringName, Array] = {}
	for action: StringName in _defaults:
		var events: Array[InputEvent] = []
		for entry: Dictionary in _defaults[action]:
			events.append(BindingCodec.decode(entry))
		result[action] = events
	return result

## The rebindable actions in InputMap order.
static func actions() -> Array[StringName]:
	_snapshot()
	return _defaults.keys()

static func _snapshot() -> void:
	if _taken:
		return
	_taken = true
	for action: StringName in InputMap.get_actions():
		var entries: Array[Dictionary] = []
		for event: InputEvent in InputMap.action_get_events(action):
			var entry: Dictionary = BindingCodec.encode(event)
			if not entry.is_empty():
				entries.append(entry)
		if BindingModel.is_rebindable_name(action):
			if entries.is_empty():
				push_warning("BindingDefaults: '%s' has no key or mouse event, not rebindable" % action)
			else:
				_defaults[action] = entries
		elif not String(action).begins_with("ui_"):
			# pause and debug keys stay theirs; ui_* share keys with gameplay (arrows, Space) by design
			_reserved.append_array(entries)
