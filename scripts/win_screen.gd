extends Control
## Shown after the last level: title, gold gathered over the run, back to the main menu.

const HERO_LINE_KEY: StringName = &"WIN_HERO_LINE"
const GOLD_KEY: StringName = &"WIN_GOLD"
const RECORD_KEY: StringName = &"WIN_RECORD"

@onready var _gold: Label = %GoldLabel
@onready var _title: Label = %TitleLabel
@onready var _menu_button: Button = %MenuButton
@onready var _safe_area: Control = $SafeArea
@onready var _background: TextureRect = $Background

func _ready() -> void:
	MusicPlayer.play_menu()
	AdService.set_screen(AdPolicy.Screen.WIN_SCREEN)
	var ch: int = GameFlow.last_chapter
	if _safe_area != null:
		_safe_area.theme = ChapterTheme.get_theme(ch)
	if _title != null:
		_title.add_theme_color_override(&"font_color", ChapterTheme.title_color(ch))
	if _background != null:
		var ch_bg: Texture2D = ChapterTheme.bg_texture(ch)
		if ch_bg != null:
			_background.texture = ch_bg
		_background.self_modulate = Color.WHITE
	_show_gold()
	_menu_button.pressed.connect(_on_menu_pressed)
	_menu_button.grab_focus()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_gold()

func _show_gold() -> void:
	var hero_line: String = tr(HERO_LINE_KEY).format({"name": Profile.player_name})
	_gold.text = "%s\n%s\n%s" % [hero_line, tr(GOLD_KEY) % GameFlow.total_coins, tr(RECORD_KEY) % SaveGame.best_total]

func _on_menu_pressed() -> void:
	GameFlow.go_to_menu()
