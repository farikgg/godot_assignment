extends Control

## Scene texts are translation keys: Controls translate them. Only text built here goes through tr().
## The state is in the words: the switch icon alone is too small to read on a phone.
const EFFECTS_ON_KEY: StringName = &"SETTINGS_EFFECTS_ON"
const EFFECTS_OFF_KEY: StringName = &"SETTINGS_EFFECTS_OFF"
const RESET_QUESTION_KEY: StringName = &"SETTINGS_RESET_QUESTION"
## Gap kept between the title sign and the button panel when the sign has to shrink (banner shown).
const SIGN_GAP: float = 16.0
## The sign never shrinks below this share of its size.
const SIGN_MIN_SCALE: float = 0.5

@onready var settings_panel: Control = $SafeArea/Content/SettingsPanel
@onready var main_menu: Control = $SafeArea/Content/MainPanel
@onready var volume_slider: HSlider = $"SafeArea/Content/SettingsPanel/Content/Music volume"
@onready var sfx_slider: HSlider = $SafeArea/Content/SettingsPanel/Content/SfxVolume
@onready var effects_toggle: CheckButton = %EffectsToggle
@onready var reset_button: Button = %ButtonReset
@onready var language_row: HBoxContainer = %LanguageRow
@onready var privacy_button: Button = %PrivacyButton
@onready var content: Control = $SafeArea/Content
@onready var name_field: LineEdit = $SafeArea/Content/MainPanel/Buttons/NameField
@onready var sign_board: Control = $SafeArea/Content/Sign
@onready var character_select: Control = $SafeArea/Content/CharacterSelect
@onready var level_select: Control = $SafeArea/Content/LevelSelect
@onready var confirm_panel: ConfirmPanel = $ConfirmPanel

var _language_buttons: Dictionary[String, Button] = {}

func _ready() -> void:
	effects_toggle.toggled.connect(SaveGame.set_effects_enabled)
	# also F4 in a debug build: the box follows every change
	SaveGame.effects_enabled_changed.connect(_show_effects_state)
	name_field.max_length = SaveGame.MAX_NAME_LENGTH
	name_field.text = Profile.player_name
	character_select.connect("closed", _on_subpanel_closed)
	level_select.connect("closed", _on_subpanel_closed)
	confirm_panel.confirmed.connect(_on_reset_confirmed)
	confirm_panel.cancelled.connect(reset_button.grab_focus)
	_build_language_buttons()
	SaveGame.language_changed.connect(_show_language)
	# the UMP privacy options entry exists only where the consent rules require it
	privacy_button.pressed.connect(AdService.show_privacy_options)
	AdService.privacy_options_changed.connect(_show_privacy_button)
	_show_privacy_button(AdService.privacy_options_required())
	content.resized.connect(_fit_sign)
	MusicPlayer.play_menu()
	AdService.set_screen(AdPolicy.Screen.MAIN_MENU)
	_show_settings_values()
	_fit_sign.call_deferred()

func _show_privacy_button(required: bool) -> void:
	privacy_button.visible = required

# with the ad banner the menu gets less height: the decorative sign shrinks (from its top centre)
# so it never runs into the button panel below it
func _fit_sign() -> void:
	var panel_top: float = main_menu.position.y
	var room: float = panel_top - SIGN_GAP - sign_board.position.y
	var full: float = sign_board.size.y
	var k: float = clampf(room / full, SIGN_MIN_SCALE, 1.0) if full > 0.0 else 1.0
	sign_board.pivot_offset = Vector2(sign_board.size.x * 0.5, 0.0)
	sign_board.scale = Vector2(k, k)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_effects_state(SaveGame.effects_enabled)

# the row's buttons follow Localization.LANGUAGES; one group, so exactly one is pressed
func _build_language_buttons() -> void:
	var group := ButtonGroup.new()
	var buttons: Array[Node] = language_row.get_children()
	for i in mini(buttons.size(), Localization.LANGUAGES.size()):
		var code: String = Localization.LANGUAGES[i]
		var button: Button = buttons[i] as Button
		button.text = Localization.NAME_KEYS[code]
		button.button_group = group
		button.pressed.connect(_on_language_pressed.bind(code))
		_language_buttons[code] = button
	if buttons.size() != Localization.LANGUAGES.size():
		push_error("MainMenu: %d language buttons for %d languages" % [buttons.size(), Localization.LANGUAGES.size()])

func _on_language_pressed(code: String) -> void:
	SaveGame.set_language(code)

# set_pressed_no_signal does not release the group's other buttons: set each one
func _show_language(code: String) -> void:
	for button_code: String in _language_buttons:
		_language_buttons[button_code].set_pressed_no_signal(button_code == code)

func _show_settings_values() -> void:
	volume_slider.set_value_no_signal(SaveGame.music_volume)
	sfx_slider.set_value_no_signal(SaveGame.sfx_volume)
	_show_effects_state(SaveGame.effects_enabled)
	_show_language(SaveGame.language)

func _show_effects_state(enabled: bool) -> void:
	effects_toggle.set_pressed_no_signal(enabled)
	effects_toggle.text = tr(EFFECTS_ON_KEY if enabled else EFFECTS_OFF_KEY)

# the level select doubles as "continue": it opens on the last unlocked level
func _on_button_start_pressed() -> void:
	main_menu.visible = false
	sign_board.visible = false
	level_select.call("open")
	AdService.set_screen(AdPolicy.Screen.LEVEL_SELECT)

func _on_button_quit_pressed() -> void:
	GameFlow.quit_game()

func _on_button_heroes_pressed() -> void:
	main_menu.visible = false
	sign_board.visible = false
	character_select.call("open")
	AdService.set_screen(AdPolicy.Screen.CHARACTER_SELECT)

# shared by the hero and level panels
func _on_subpanel_closed() -> void:
	sign_board.visible = true
	main_menu.visible = true
	AdService.set_screen(AdPolicy.Screen.MAIN_MENU)

func _on_button_settings_pressed() -> void:
	main_menu.visible = false
	settings_panel.visible = true
	AdService.set_screen(AdPolicy.Screen.SETTINGS)

func _on_button_back_pressed() -> void:
	settings_panel.visible = false
	main_menu.visible = true
	AdService.set_screen(AdPolicy.Screen.MAIN_MENU)

func _on_volume_slider_value_changed(value: float) -> void:
	SaveGame.set_music_volume(value)

func _on_sfx_slider_value_changed(value: float) -> void:
	SaveGame.set_sfx_volume(value)

func _on_button_reset_pressed() -> void:
	confirm_panel.ask(RESET_QUESTION_KEY)

func _on_reset_confirmed() -> void:
	SaveGame.reset()
	_show_settings_values()
	reset_button.grab_focus()

func _on_name_field_text_changed(new_text: String) -> void:
	Profile.set_player_name(new_text)
