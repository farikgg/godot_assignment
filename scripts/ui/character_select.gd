extends PanelContainer
## "Choose your hero" panel: arrows, name, a turning 3D preview and a select button.

signal closed

## The select button's state and hero names; the title and Back are keys in the scene.
const SELECT_KEY: StringName = &"HEROES_SELECT"
const SELECTED_KEY: StringName = &"HEROES_SELECTED"
const LOCKED_KEY: StringName = &"HEROES_LOCKED"
const HERO_NAME_KEYS: Dictionary[StringName, StringName] = {
	&"male_a": &"HERO_MALE_A",
	&"male_b": &"HERO_MALE_B",
	&"male_c": &"HERO_MALE_C",
	&"male_d": &"HERO_MALE_D",
	&"male_e": &"HERO_MALE_E",
	&"male_f": &"HERO_MALE_F",
	&"female_a": &"HERO_FEMALE_A",
	&"female_b": &"HERO_FEMALE_B",
	&"female_c": &"HERO_FEMALE_C",
	&"female_d": &"HERO_FEMALE_D",
	&"female_e": &"HERO_FEMALE_E",
	&"female_f": &"HERO_FEMALE_F",
}

## Turntable speed in the preview, degrees per second.
@export var spin_speed: float = 30.0

@onready var _name_label: Label = %HeroNameLabel
@onready var _prev_button: Button = %PrevButton
@onready var _next_button: Button = %NextButton
@onready var _select_button: Button = %SelectButton
@onready var _back_button: Button = %BackButton
@onready var _turntable: Node3D = %Turntable

var _index: int = 0
var _preview: Node3D

func _ready() -> void:
	_prev_button.pressed.connect(_step.bind(-1))
	_next_button.pressed.connect(_step.bind(1))
	_select_button.pressed.connect(_on_select_pressed)
	_back_button.pressed.connect(close)
	visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_hero_name()
		_refresh_select_button()

func _process(delta: float) -> void:
	if visible:
		_turntable.rotate_y(deg_to_rad(spin_speed) * delta)

func open() -> void:
	_index = maxi(Roster.roster.index_of(Profile.character_id), 0)
	_show_current()
	visible = true
	_select_button.grab_focus()

func close() -> void:
	visible = false
	closed.emit()

func current() -> CharacterData:
	var all: Array[CharacterData] = Roster.all()
	return all[_index] if _index < all.size() else null

func _step(direction: int) -> void:
	var count: int = Roster.all().size()
	if count == 0:
		return
	_index = posmod(_index + direction, count)
	_show_current()

func _show_current() -> void:
	var data: CharacterData = current()
	if data == null:
		push_error("CharacterSelect: roster is empty")
		return
	_refresh_hero_name()
	_refresh_select_button()
	if _preview != null:
		_preview.queue_free()
		_preview = null
	if data.model == null:
		push_error("CharacterSelect: %s has no model" % data.id)
		return
	_preview = data.model.instantiate() as Node3D
	_turntable.add_child(_preview)
	for node in _preview.find_children("*", "AnimationPlayer", true, false):
		var anim: AnimationPlayer = node as AnimationPlayer
		if data.anim_idle != &"" and anim.has_animation(data.anim_idle):
			anim.get_animation(data.anim_idle).loop_mode = Animation.LOOP_LINEAR
			anim.play(data.anim_idle)
		break

func _refresh_hero_name() -> void:
	var data: CharacterData = current()
	if data == null:
		return
	if HERO_NAME_KEYS.has(data.id):
		_name_label.text = tr(HERO_NAME_KEYS[data.id])
	else:
		_name_label.text = data.display_name

func _refresh_select_button() -> void:
	var data: CharacterData = current()
	var chosen: bool = data != null and data.id == Profile.character_id
	var locked: bool = data != null and not SaveGame.is_hero_unlocked(data.id)
	if locked:
		_select_button.text = tr(LOCKED_KEY)
	else:
		_select_button.text = tr(SELECTED_KEY if chosen else SELECT_KEY)
	_select_button.disabled = chosen or locked

func _on_select_pressed() -> void:
	var data: CharacterData = current()
	if data == null:
		return
	Profile.set_character(data.id)
	_refresh_select_button()
