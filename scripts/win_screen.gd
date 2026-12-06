extends Control
## Shown after the last level: title, gold gathered over the run, back to the main menu.

const GOLD_KEY: StringName = &"WIN_GOLD"
const RECORD_KEY: StringName = &"WIN_RECORD"

@onready var _gold: Label = %GoldLabel
@onready var _menu_button: Button = %MenuButton

func _ready() -> void:
	MusicPlayer.play_menu()
	AdService.set_screen(AdPolicy.Screen.WIN_SCREEN)
	_show_gold()
	_menu_button.pressed.connect(_on_menu_pressed)
	_menu_button.grab_focus()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_gold()

func _show_gold() -> void:
	_gold.text = "%s\n%s" % [tr(GOLD_KEY) % GameFlow.total_coins, tr(RECORD_KEY) % SaveGame.best_total]

func _on_menu_pressed() -> void:
	GameFlow.go_to_menu()
