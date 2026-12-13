class_name BindingModel
extends RefCounted
## Keyboard / mouse bindings of the rebindable actions: action -> [primary, secondary], each slot a
## BindingCodec entry or {} (empty). Pure: no InputMap; the caller passes the defaults.
## Rules, checked after every operation:
## - a key or button is bound to at most one slot of one action;
## - reserved keys (RESERVED_KEYS plus the caller's extra ones) are never bound;
## - every action keeps at least one binding.
## Assigning a key that another slot already holds SWAPS: that slot takes the key being replaced
## (or becomes empty when the target slot was empty). A swap that would leave the other action
## with nothing is refused.

enum Status { OK, SWAPPED, REJECTED_RESERVED, REJECTED_INVALID, REJECTED_LAST_BINDING }

const SLOT_COUNT: int = 2
## Esc opens the pause menu and backs out of screens; F3 / F4 / F8 / F9 are the debug keys.
const RESERVED_KEYS: Array[int] = [KEY_ESCAPE, KEY_F3, KEY_F4, KEY_F8, KEY_F9]
const FIXED_ACTIONS: Array[StringName] = [&"pause"]
const FIXED_PREFIXES: Array[String] = ["ui_", "debug_"]

## What one operation did. `other_action` / `other_slot` name the slot that gave up the key in a
## swap (or the slot that blocked a refused one); `previous` is what the target slot held before.
class Change extends RefCounted:
	var status: Status = Status.REJECTED_INVALID
	var action: StringName = &""
	var slot: int = -1
	var other_action: StringName = &""
	var other_slot: int = -1
	var previous: Dictionary = {}

	func _init(p_status: Status, p_action: StringName, p_slot: int) -> void:
		status = p_status
		action = p_action
		slot = p_slot

	func accepted() -> bool:
		return status == Status.OK or status == Status.SWAPPED

var _defaults: Dictionary[StringName, Array] = {}
var _slots: Dictionary[StringName, Array] = {}
var _order: Array[StringName] = []
var _reserved: Array[Dictionary] = []

## `defaults`: action -> Array of up to SLOT_COUNT BindingCodec entries (or InputEvents, or null for
## an empty slot). Fixed actions, invalid entries, duplicates and actions left without a binding are
## dropped with an error: defaults come from project.godot, so that is a programming mistake.
## `extra_reserved`: entries no action may take (keys of the fixed actions, e.g. pause's P).
func _init(defaults: Dictionary, extra_reserved: Array = []) -> void:
	for code in RESERVED_KEYS:
		_reserved.append(BindingCodec.make_key(code))
	for value: Variant in extra_reserved:
		var entry: Dictionary = _to_entry(value)
		if entry.is_empty():
			push_error("BindingModel: reserved entry %s is not a key or mouse button" % str(value))
		elif not _is_reserved(entry):
			_reserved.append(entry)
	var used: Array[Dictionary] = []
	for key: Variant in defaults.keys():
		var action := StringName(str(key))
		if not is_rebindable_name(action):
			push_error("BindingModel: '%s' cannot be rebound, left out" % action)
			continue
		var raw: Variant = defaults[key]
		if not raw is Array:
			push_error("BindingModel: defaults of '%s' are not a list, left out" % action)
			continue
		var slots: Array[Dictionary] = _empty_slots()
		var filled: int = 0
		for value: Variant in raw as Array:
			if value == null:
				continue
			var entry: Dictionary = _to_entry(value)
			if entry.is_empty() or _is_reserved(entry) or _contains(used, entry):
				push_error("BindingModel: default %s of '%s' is invalid, reserved or taken, dropped" % [str(value), action])
			elif filled >= SLOT_COUNT:
				push_error("BindingModel: '%s' has more than %d defaults, %s dropped" % [action, SLOT_COUNT, str(value)])
			else:
				slots[filled] = entry
				used.append(entry)
				filled += 1
		if filled == 0:
			push_error("BindingModel: '%s' has no usable default, left out" % action)
			continue
		_order.append(action)
		_defaults[action] = slots
	reset_all()

## False for the pause action and the ui_* / debug_* families.
static func is_rebindable_name(action: StringName) -> bool:
	if FIXED_ACTIONS.has(action):
		return false
	for prefix in FIXED_PREFIXES:
		if String(action).begins_with(prefix):
			return false
	return true

func actions() -> Array[StringName]:
	return _order.duplicate()

func has_action(action: StringName) -> bool:
	return _slots.has(action)

## Copies of the two slots ({} = empty); empty list for an unknown action.
func get_slots(action: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _slots.has(action):
		for entry: Dictionary in _slots[action]:
			result.append(entry.duplicate())
	return result

func get_defaults(action: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _defaults.has(action):
		for entry: Dictionary in _defaults[action]:
			result.append(entry.duplicate())
	return result

func is_reserved(entry: Variant) -> bool:
	var clean: Dictionary = _to_entry(entry)
	return not clean.is_empty() and _is_reserved(clean)

## [action, slot] holding `entry`, or [] when none does.
func find(entry: Variant) -> Array:
	var clean: Dictionary = _to_entry(entry)
	if clean.is_empty():
		return []
	for action in _order:
		var slots: Array = _slots[action]
		for i in SLOT_COUNT:
			if BindingCodec.same(slots[i], clean):
				return [action, i]
	return []

## Binds `entry` (BindingCodec entry or InputEvent) to `slot` of `action`, swapping when needed.
func set_binding(action: StringName, slot: int, entry: Variant) -> Change:
	if not _slots.has(action) or slot < 0 or slot >= SLOT_COUNT:
		return Change.new(Status.REJECTED_INVALID, action, slot)
	var clean: Dictionary = _to_entry(entry)
	if clean.is_empty():
		return Change.new(Status.REJECTED_INVALID, action, slot)
	if _is_reserved(clean):
		return Change.new(Status.REJECTED_RESERVED, action, slot)
	var target: Array = _slots[action]
	var previous: Dictionary = target[slot]
	var change := Change.new(Status.OK, action, slot)
	change.previous = previous.duplicate()
	if BindingCodec.same(previous, clean):
		return change
	var holder: Array = find(clean)
	if not holder.is_empty():
		var other_action: StringName = holder[0]
		var other_slot: int = holder[1]
		change.other_action = other_action
		change.other_slot = other_slot
		var other: Array = _slots[other_action]
		# the other action gives up `clean` and takes what the target slot held
		if previous.is_empty() and _count(other) == 1 and other_action != action:
			change.status = Status.REJECTED_LAST_BINDING
			return change
		other[other_slot] = previous.duplicate()
		change.status = Status.SWAPPED
	target[slot] = clean
	return change

## Empties `slot` of `action`; refused when it is the action's last binding.
func clear_binding(action: StringName, slot: int) -> Change:
	if not _slots.has(action) or slot < 0 or slot >= SLOT_COUNT:
		return Change.new(Status.REJECTED_INVALID, action, slot)
	var slots: Array = _slots[action]
	var change := Change.new(Status.OK, action, slot)
	change.previous = (slots[slot] as Dictionary).duplicate()
	if change.previous.is_empty():
		return change
	if _count(slots) == 1:
		change.status = Status.REJECTED_LAST_BINDING
		return change
	slots[slot] = {}
	return change

## Puts `action` back on its defaults. A default key that another action holds now is taken from
## it; an action left with nothing by that goes back to its own defaults too (defaults never
## overlap, so this ends). Returns every action that was reset, `action` first; [] if unknown.
func reset_action(action: StringName) -> Array[StringName]:
	var reset: Array[StringName] = []
	if not _defaults.has(action):
		return reset
	var queue: Array[StringName] = [action]
	while not queue.is_empty():
		var current: StringName = queue.pop_front()
		if reset.has(current):
			continue
		reset.append(current)
		_slots[current] = _copy(_defaults[current])
		for entry: Dictionary in _defaults[current]:
			if entry.is_empty():
				continue
			for other in _order:
				if other == current:
					continue
				var slots: Array = _slots[other]
				for i in SLOT_COUNT:
					if BindingCodec.same(slots[i], entry):
						slots[i] = {}
				if _count(slots) == 0 and not queue.has(other):
					queue.append(other)
	return reset

func reset_all() -> void:
	_slots.clear()
	for action in _order:
		_slots[action] = _copy(_defaults[action])

func is_default() -> bool:
	return to_dict() == _defaults_dict()

## JSON-ready: {"<action>": [entry or null, entry or null], ...}.
func to_dict() -> Dictionary:
	var result: Dictionary = {}
	for action in _order:
		result[String(action)] = _slots_to_json(_slots[action])
	return result

## Replaces the bindings with `data` (a to_dict() result, possibly damaged). Each bad slot falls
## back to its default, an unknown action is ignored, a key bound twice keeps its first slot; if
## the result still breaks a rule, everything goes back to the defaults. Returns one line per
## problem (empty = read as is).
func from_dict(data: Variant) -> Array[String]:
	var report: Array[String] = []
	reset_all()
	if not data is Dictionary:
		report.append("bindings are %s, not an object: defaults" % type_string(typeof(data)))
		return report
	var source: Dictionary = data
	for key: Variant in source.keys():
		if not (key is String and _slots.has(StringName(key as String))):
			report.append("unknown action '%s' ignored" % str(key))
	var used: Array[Dictionary] = []
	for action in _order:
		var name := String(action)
		if not source.has(name):
			report.append("'%s' missing: defaults" % name)
			_claim(action, used, report)
			continue
		var raw: Variant = source[name]
		if not (raw is Array and (raw as Array).size() == SLOT_COUNT):
			report.append("'%s' is not a list of %d slots: defaults" % [name, SLOT_COUNT])
			_claim(action, used, report)
			continue
		var slots: Array[Dictionary] = _empty_slots()
		for i in SLOT_COUNT:
			var value: Variant = (raw as Array)[i]
			if value == null:
				continue
			var entry: Dictionary = BindingCodec.normalize(value)
			if entry.is_empty() or _is_reserved(entry):
				report.append("'%s' slot %d = %s is invalid or reserved: default" % [name, i, str(value)])
				entry = (_defaults[action][i] as Dictionary).duplicate()
			slots[i] = entry
		_slots[action] = slots
		_claim(action, used, report)
	if not _is_consistent():
		report.append("bindings still break a rule: all defaults")
		reset_all()
	return report

# drops slots of `action` whose key an earlier action already holds, then records the rest
func _claim(action: StringName, used: Array[Dictionary], report: Array[String]) -> void:
	var slots: Array = _slots[action]
	for i in SLOT_COUNT:
		var entry: Dictionary = slots[i]
		if entry.is_empty():
			continue
		if _contains(used, entry):
			report.append("'%s' slot %d repeats a key bound earlier: emptied" % [action, i])
			slots[i] = {}
		else:
			used.append(entry)

func _is_consistent() -> bool:
	var used: Array[Dictionary] = []
	for action in _order:
		var slots: Array = _slots[action]
		if _count(slots) == 0:
			return false
		for entry: Dictionary in slots:
			if entry.is_empty():
				continue
			if _is_reserved(entry) or _contains(used, entry):
				return false
			used.append(entry)
	return true

func _defaults_dict() -> Dictionary:
	var result: Dictionary = {}
	for action in _order:
		result[String(action)] = _slots_to_json(_defaults[action])
	return result

func _slots_to_json(slots: Array) -> Array:
	var result: Array = []
	for entry: Dictionary in slots:
		result.append(null if entry.is_empty() else entry.duplicate())
	return result

func _to_entry(value: Variant) -> Dictionary:
	if value is InputEvent:
		return BindingCodec.encode(value as InputEvent)
	return BindingCodec.normalize(value)

func _is_reserved(entry: Dictionary) -> bool:
	return _contains(_reserved, entry)

func _contains(list: Array[Dictionary], entry: Dictionary) -> bool:
	for other in list:
		if BindingCodec.same(other, entry):
			return true
	return false

func _count(slots: Array) -> int:
	var n: int = 0
	for entry: Dictionary in slots:
		if not entry.is_empty():
			n += 1
	return n

func _empty_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for i in SLOT_COUNT:
		slots.append({})
	return slots

func _copy(slots: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in slots:
		result.append(entry.duplicate())
	return result
