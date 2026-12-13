extends Control

## Scene texts are translation keys: Controls translate them. Settings live in their own scene
## (scenes/ui/settings/settings_menu.tscn), shared with the pause menu.
## Gap kept between the title sign and the button panel when the sign has to shrink (banner shown).
const SIGN_GAP: float = 16.0
## The sign never shrinks below this share of its size.
const SIGN_MIN_SCALE: float = 0.5

@onready var settings_menu: Control = $SettingsMenu
@onready var main_menu: Control = $SafeArea/Content/MainPanel
@onready var content: Control = $SafeArea/Content
@onready var name_field: LineEdit = $SafeArea/Content/MainPanel/Buttons/NameField
@onready var sign_board: Control = $SafeArea/Content/Sign
@onready var character_select: Control = $SafeArea/Content/CharacterSelect
@onready var level_select: Control = $SafeArea/Content/LevelSelect

func _ready() -> void:
	name_field.max_length = SaveGame.MAX_NAME_LENGTH
	name_field.text = Profile.player_name
	character_select.connect("closed", _on_subpanel_closed)
	level_select.connect("closed", _on_subpanel_closed)
	settings_menu.connect("closed", _on_subpanel_closed)
	content.resized.connect(_fit_sign)
	MusicPlayer.play_menu()
	AdService.set_screen(AdPolicy.Screen.MAIN_MENU)
	_fit_sign.call_deferred()

# with the ad banner the menu gets less height: the decorative sign shrinks (from its top centre)
# so it never runs into the button panel below it
func _fit_sign() -> void:
	var panel_top: float = main_menu.position.y
	var room: float = panel_top - SIGN_GAP - sign_board.position.y
	var full: float = sign_board.size.y
	var k: float = clampf(room / full, SIGN_MIN_SCALE, 1.0) if full > 0.0 else 1.0
	sign_board.pivot_offset = Vector2(sign_board.size.x * 0.5, 0.0)
	sign_board.scale = Vector2(k, k)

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

# shared by the hero, level and settings panels
func _on_subpanel_closed() -> void:
	sign_board.visible = true
	main_menu.visible = true
	AdService.set_screen(AdPolicy.Screen.MAIN_MENU)

# the title sign hides too: the wide settings panel would cover it
func _on_button_settings_pressed() -> void:
	main_menu.visible = false
	sign_board.visible = false
	settings_menu.call("open")
	AdService.set_screen(AdPolicy.Screen.SETTINGS)

## Same as the settings screen's own Back (kept for the capture tools and tests).
func _on_button_back_pressed() -> void:
	settings_menu.call("close")

func _on_name_field_text_changed(new_text: String) -> void:
	Profile.set_player_name(new_text)
