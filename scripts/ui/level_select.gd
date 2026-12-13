extends PanelContainer
## "Choose a level" panel: one button per LevelData of one chapter, locked ones disabled,
## with the best coins and time from SaveGame. Opened by "Descend" (MENU_START) in the main menu.
## Level titles in LevelData and chapter names in the catalog are translation keys. With more than
## one chapter the heading is the chapter's name and two arrows beside the level list switch
## chapters (beside it, not above it: the panel keeps its height and still fits above the ad
## banner); with one chapter the heading is LEVELS_TITLE and the arrows are hidden.

signal closed

const LOCKED_KEY: StringName = &"LEVELS_LOCKED"
const NOT_PLAYED_KEY: StringName = &"LEVELS_NOT_PLAYED"
const BEST_KEY: StringName = &"LEVELS_BEST"
const PAR_KEY: StringName = &"LEVELS_PAR"
## The par time after the record: "<record> (<par>)".
const WITH_PAR_FORMAT: String = "%s (%s)"
const NO_TIME_TEXT: String = "—"
const TIME_FORMAT: String = "%d:%02d"
const SECONDS_PER_MINUTE: int = 60
const LEVEL_BUTTON_SIZE: Vector2 = Vector2(760, 150)
## When the panel is short on height (the ad banner takes the bottom of the menu) the level buttons
## shrink, but never below the 120 px touch-target floor of the menus.
const LEVEL_BUTTON_MIN_HEIGHT: float = 120.0
## Smaller than the 40 px of a button title, still above the 36 px readability floor.
const STATS_FONT_SIZE: int = 36
const LEVELS_TITLE_KEY: String = "LEVELS_TITLE"

@onready var _list: VBoxContainer = %LevelList
@onready var _back_button: Button = %BackButton
@onready var _title_label: Label = %TitleLabel
@onready var _prev_chapter_button: Button = %PrevChapterButton
@onready var _next_chapter_button: Button = %NextChapterButton

## Chapter shown (LevelData.chapter).
var chapter: int = 1
var _default_bg: Texture2D
var _bg_saved: bool = false

func _ready() -> void:
	_back_button.pressed.connect(close)
	_prev_chapter_button.pressed.connect(_step_chapter.bind(-1))
	_next_chapter_button.pressed.connect(_step_chapter.bind(1))
	visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		_rebuild()

func open() -> void:
	chapter = _last_open_chapter()
	var bg: TextureRect = _find_menu_bg()
	if bg != null and not _bg_saved:
		_default_bg = bg.texture
		_bg_saved = true
	visible = true
	_rebuild()
	_fit_height.call_deferred()

func _enter_tree() -> void:
	var parent: Control = get_parent_control()
	if parent != null and not parent.resized.is_connected(_fit_height):
		parent.resized.connect(_fit_height)
	if not minimum_size_changed.is_connected(_fit_height):
		minimum_size_changed.connect(_fit_height, CONNECT_DEFERRED)

# shrinks the level buttons (down to LEVEL_BUTTON_MIN_HEIGHT) until the panel fits its parent
func _fit_height() -> void:
	var parent: Control = get_parent_control()
	var buttons: Array[Node] = _list.get_children()
	if parent == null or buttons.is_empty():
		return
	# the minimum size reflects the buttons' current height; work out the full-size panel from it
	var current: float = (buttons[0] as Control).custom_minimum_size.y
	var full_panel: float = get_combined_minimum_size().y + (LEVEL_BUTTON_SIZE.y - current) * buttons.size()
	var excess: float = full_panel - parent.size.y
	var height: float = LEVEL_BUTTON_SIZE.y
	if excess > 0.0:
		height = maxf(LEVEL_BUTTON_SIZE.y - ceilf(excess / buttons.size()), LEVEL_BUTTON_MIN_HEIGHT)
	if not is_equal_approx(height, current):
		for button: Node in buttons:
			(button as Control).custom_minimum_size.y = height
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

func close() -> void:
	visible = false
	_restore_menu_bg()
	closed.emit()

func _exit_tree() -> void:
	_restore_menu_bg()

func _find_menu_bg() -> TextureRect:
	var scene: Node = get_tree().current_scene if is_inside_tree() else null
	return scene.get_node_or_null("Background") as TextureRect if scene != null else null

func _restore_menu_bg() -> void:
	if _bg_saved:
		var bg: TextureRect = _find_menu_bg()
		if bg != null:
			bg.texture = _default_bg

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

# the chapter of the last open level in catalog order: where the player stopped
func _last_open_chapter() -> int:
	var found: int = 1
	for level in GameFlow.levels():
		if level != null and SaveGame.is_level_unlocked(level.id):
			found = level.chapter
	return found

func _step_chapter(step: int) -> void:
	var next: int = clampi(chapter + step, 1, GameFlow.catalog.chapter_count())
	if next == chapter:
		return
	chapter = next
	_rebuild()
	# keep the focus on the arrow, so a gamepad can step through the chapters
	var arrow: Button = _prev_chapter_button if step < 0 else _next_chapter_button
	if not arrow.disabled:
		arrow.grab_focus()
	_fit_height.call_deferred()

func _update_chapter_row() -> void:
	var count: int = GameFlow.catalog.chapter_count()
	var title: String = GameFlow.catalog.chapter_title(chapter)
	# a key: the label translates it itself
	_title_label.text = title if count > 1 and not title.is_empty() else LEVELS_TITLE_KEY
	theme = ChapterTheme.get_theme(chapter)
	_title_label.add_theme_color_override(&"font_color", ChapterTheme.title_color(chapter))
	if visible:
		var bg: TextureRect = _find_menu_bg()
		if bg != null:
			var ch_bg: Texture2D = ChapterTheme.bg_texture(chapter)
			if ch_bg != null:
				bg.texture = ch_bg
	_prev_chapter_button.visible = count > 1
	_next_chapter_button.visible = count > 1
	_prev_chapter_button.disabled = chapter <= 1
	_next_chapter_button.disabled = chapter >= count

# rebuilt on every open so a reset or a new record shows at once
func _rebuild() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_update_chapter_row()
	var focus: Button = null
	var levels: Array[LevelData] = GameFlow.levels()
	for i in GameFlow.catalog.indices_in_chapter(chapter):
		var level: LevelData = levels[i]
		var button: Button = _make_button(level)
		button.pressed.connect(_on_level_pressed.bind(i))
		_list.add_child(button)
		# continue where the player stopped: focus the last open level in catalog order
		if not button.disabled:
			focus = button
	if focus != null:
		focus.grab_focus()
	else:
		_back_button.grab_focus()
	_fit_height.call_deferred()

func _make_button(level: LevelData) -> Button:
	var unlocked: bool = SaveGame.is_level_unlocked(level.id)
	var button := Button.new()
	button.custom_minimum_size = LEVEL_BUTTON_SIZE
	button.disabled = not unlocked
	button.tooltip_text = tr(level.title)
	# two lines (title, record) as labels: a Button's own text is a single line
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.add_child(_make_line(tr(level.title), button.get_theme_font_size(&"font_size")))
	lines.add_child(_make_line(_stats_text(level, unlocked), STATS_FONT_SIZE))
	if not unlocked:
		lines.modulate.a = button.get_theme_color(&"font_disabled_color").a
	button.add_child(lines)
	return button

func _make_line(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _stats_text(level: LevelData, unlocked: bool) -> String:
	if not unlocked:
		return tr(LOCKED_KEY)
	var text: String
	if not SaveGame.best_score.has(level.id):
		text = tr(NOT_PLAYED_KEY)
	else:
		var time: float = SaveGame.best_time_sec.get(level.id, 0.0)
		var time_text: String = _format_time(time) if time > 0.0 else NO_TIME_TEXT
		text = tr(BEST_KEY) % [SaveGame.best_score[level.id], time_text]
	if level.par_time_sec > 0.0:
		text = WITH_PAR_FORMAT % [text, tr(PAR_KEY) % _format_time(level.par_time_sec)]
	return text

func _format_time(seconds: float) -> String:
	var total: int = ceili(seconds)
	return TIME_FORMAT % [total / SECONDS_PER_MINUTE, total % SECONDS_PER_MINUTE]

func _on_level_pressed(index: int) -> void:
	GameFlow.start_level(index)
