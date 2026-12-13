extends CanvasLayer

@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _restart_button: Button = %RestartButton
@onready var _menu_button: Button = %MenuButton
@onready var _panel: Control = $SafeArea/Content/Panel
@onready var _safe_area: Control = $SafeArea
@onready var _dim: ColorRect = $Dim
@onready var _title: Label = $SafeArea/Content/Panel/Content/Title
## Opened over the paused level; AdService stays on PAUSE (no banner, no interstitial).
@onready var _settings: Control = $SettingsMenu

func _ready() -> void:
	# keeps receiving input while everything else is paused
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var cur: LevelData = GameFlow.current_level()
	apply_chapter_theme(cur.chapter if cur != null else 1)
	_resume_button.pressed.connect(set_paused.bind(false))
	_settings_button.pressed.connect(_open_settings)
	_settings.connect("closed", _on_settings_closed)
	_restart_button.pressed.connect(_on_restart_pressed)
	_menu_button.pressed.connect(_on_menu_pressed)

func _unhandled_input(event: InputEvent) -> void:
	# the open settings answer Esc / P themselves (they get the event first, being our child)
	if _settings.visible:
		return
	if event.is_action_pressed("pause", false):
		set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()

func set_paused(value: bool) -> void:
	if _settings.visible:
		_settings.call("close")
	# a hit stop would otherwise resume slowed after the menu closes
	HitStop.restore()
	get_tree().paused = value
	visible = value
	MusicPlayer.set_pause_softened(value)
	AdService.set_screen(AdPolicy.Screen.PAUSE if value else AdPolicy.Screen.LEVEL)
	if value:
		_resume_button.grab_focus()

func _open_settings() -> void:
	_panel.visible = false
	_settings.call("open", SettingsMenu.Context.PAUSE)

## Applies chapter styling to the Pause card and backdrop without affecting SettingsMenu.
func apply_chapter_theme(chapter: int) -> void:
	if _safe_area != null:
		_safe_area.theme = ChapterTheme.get_theme(chapter)
	if _dim != null:
		_dim.color = ChapterTheme.dim_color(chapter)
	if _title != null:
		_title.add_theme_color_override(&"font_color", ChapterTheme.title_color(chapter))

func _on_settings_closed() -> void:
	_panel.visible = true
	if visible:
		_settings_button.grab_focus()

# the level is leaving (restart, menu, next level, quit, any scene change): the music must not
# stay muffled, so the pause effects are disabled now (not after a fade-out tween)
func _exit_tree() -> void:
	MusicPlayer.clear_pause_softening()

# GameFlow unpauses before every scene change
func _on_restart_pressed() -> void:
	GameFlow.restart_level()

func _on_menu_pressed() -> void:
	GameFlow.go_to_menu()
