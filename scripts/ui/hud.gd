class_name Hud
extends CanvasLayer
## Heads-up display. level.gd talks to it only through these methods.

signal camera_mode_pressed

## The name caption and boss name are keys in the scene; gold and key are built here with tr().
const GOLD_KEY: StringName = &"HUD_GOLD"
const HAS_KEY_KEY: StringName = &"HUD_KEY_YES"
const NO_KEY_KEY: StringName = &"HUD_KEY_NO"
const CAM_FPS_KEY: StringName = &"HUD_CAM_FPS"
const CAM_BACK_KEY: StringName = &"HUD_CAM_BACK"
const HEART_FULL: Texture2D = preload("res://assets/ui_gen/heart_full.png")
const HEART_EMPTY: Texture2D = preload("res://assets/ui_gen/heart_empty.png")
## Size of one heart icon in the HUD.
const HEART_SIZE: Vector2 = Vector2(48, 48)
## Seconds the boss bar takes to slide down to the new HP.
const BOSS_BAR_DRAIN_TIME: float = 0.4
## Gap between the boss bar and a toast below it.
const BOSS_BAR_GAP: float = 12.0
const NORMAL_TEXT_COLOR: Color = Color(0.909804, 0.913725, 0.960784, 1.0)

@onready var _safe_area: Control = $SafeArea
@onready var _name_label: Label = %NameLabel
@onready var _hearts_box: HBoxContainer = %HeartsBox
@onready var _coin_label: Label = %CoinLabel
@onready var _key_label: Label = %KeyLabel
@onready var _toast: Toast = %Toast
@onready var _boss_bar: PanelContainer = %BossBar
@onready var _boss_name: Label = %BossName
@onready var _boss_hp: ProgressBar = %BossHp
@onready var _camera_button: Button = %CameraButton
@onready var _crosshair: Control = %Crosshair
@onready var _story_banner: PanelContainer = %StoryBanner
@onready var _story_title: Label = %StoryTitle
@onready var _story_body: Label = %StoryBody

var _boss_tween: Tween
var _story_tween: Tween
var _coins: Vector2i = Vector2i.ZERO
var _has_key: bool = false
var _chapter: int = 1
var _last_hp: int = -1
var _low_hp: bool = false

func _ready() -> void:
	_show_coins()
	_show_key()
	if _camera_button != null:
		_camera_button.pressed.connect(func() -> void: camera_mode_pressed.emit())

## Toggles the HUD crosshair and camera switch label for First-Person mode.
func set_first_person(enabled: bool) -> void:
	if _crosshair != null:
		_crosshair.visible = enabled
	if _camera_button != null:
		_camera_button.text = CAM_BACK_KEY if enabled else CAM_FPS_KEY

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_coins()
		_show_key()

func _process(_delta: float) -> void:
	if _low_hp and _hearts_box.get_child_count() > 0:
		var heart: Control = _hearts_box.get_child(0) as Control
		if heart != null:
			var pulse: float = 1.0 + 0.14 * maxf(sin(float(Time.get_ticks_usec()) / 1_000_000.0 * 6.0), 0.0)
			heart.pivot_offset = heart.size * 0.5
			heart.scale = Vector2.ONE * pulse

## Applies chapter-specific stone/wood/castle styling to the HUD frames, toasts and boss bar.
func apply_chapter_theme(chapter: int) -> void:
	_chapter = chapter
	if _safe_area != null:
		_safe_area.theme = ChapterTheme.get_theme(chapter)
	if _boss_name != null:
		_boss_name.add_theme_color_override(&"font_color", ChapterTheme.title_color(chapter))
	if _story_title != null:
		_story_title.add_theme_color_override(&"font_color", ChapterTheme.title_color(chapter))
	if _boss_hp != null:
		var track: StyleBox = _boss_hp.get_theme_stylebox(&"background")
		if track is StyleBoxFlat:
			var t_copy: StyleBoxFlat = (track as StyleBoxFlat).duplicate() as StyleBoxFlat
			t_copy.bg_color = ChapterTheme.boss_track_color(chapter)
			t_copy.border_color = ChapterTheme.boss_border_color(chapter)
			_boss_hp.add_theme_stylebox_override(&"background", t_copy)
		var fill: StyleBox = _boss_hp.get_theme_stylebox(&"fill")
		if fill is StyleBoxFlat:
			var f_copy: StyleBoxFlat = (fill as StyleBoxFlat).duplicate() as StyleBoxFlat
			f_copy.bg_color = ChapterTheme.boss_fill_color(chapter)
			_boss_hp.add_theme_stylebox_override(&"fill", f_copy)
	if _has_key:
		set_key(true)

func set_player_name(player_name: String) -> void:
	_name_label.text = player_name

## One heart per HP of max_hp (PlayerData.max_hp through the hero's Health), full up to `current`.
func set_hearts(current: int, max_hp: int) -> void:
	if _hearts_box.get_child_count() != max_hp:
		_build_hearts(max_hp)
	for i in _hearts_box.get_child_count():
		var icon: TextureRect = _hearts_box.get_child(i) as TextureRect
		icon.texture = HEART_FULL if i < current else HEART_EMPTY
		icon.scale = Vector2.ONE
	_low_hp = current == 1
	if _last_hp != -1 and current != _last_hp:
		var idx: int = clampi(current if current < _last_hp else current - 1, 0, _hearts_box.get_child_count() - 1)
		if idx >= 0 and idx < _hearts_box.get_child_count():
			var icon: TextureRect = _hearts_box.get_child(idx) as TextureRect
			icon.pivot_offset = icon.size * 0.5
			var tw: Tween = create_tween()
			tw.tween_property(icon, "scale", Vector2.ONE * 1.26, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(icon, "scale", Vector2.ONE, 0.16)
	_last_hp = current

func _build_hearts(count: int) -> void:
	for child in _hearts_box.get_children():
		_hearts_box.remove_child(child)
		child.queue_free()
	for i in maxi(count, 0):
		var icon := TextureRect.new()
		icon.name = "Heart%d" % (i + 1)
		icon.custom_minimum_size = HEART_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = HEART_FULL
		_hearts_box.add_child(icon)

func set_coins(collected: int, total: int) -> void:
	_coins = Vector2i(collected, total)
	_show_coins()

func set_gold_ready(ready: bool) -> void:
	_coin_label.add_theme_color_override(&"font_color", ChapterTheme.ready_color(_chapter) if ready else NORMAL_TEXT_COLOR)

func set_key(has_key: bool) -> void:
	_has_key = has_key
	_show_key()
	_key_label.add_theme_color_override(&"font_color", ChapterTheme.ready_color(_chapter) if has_key else NORMAL_TEXT_COLOR)

func _show_coins() -> void:
	_coin_label.text = tr(GOLD_KEY) % [_coins.x, _coins.y]

func _show_key() -> void:
	_key_label.text = tr(HAS_KEY_KEY if _has_key else NO_KEY_KEY)

## Shown as a toast at the top centre. duration <= 0 keeps it until the next message (win, game over).
func show_message(text: String, duration: float = 0.0) -> void:
	_toast.show_toast(text, duration)

func clear_message() -> void:
	_toast.hide_toast()

## Shows an atmospheric story subtitle banner at the bottom-center (never overwritten by gameplay toasts).
func show_story(title: String, body: String, duration: float = 6.8) -> void:
	if _story_banner == null or _story_title == null or _story_body == null:
		return
	if _story_tween != null and _story_tween.is_valid():
		_story_tween.kill()
	_story_title.text = title
	_story_body.text = body
	_story_banner.modulate.a = 0.0
	_story_banner.visible = true
	_story_tween = create_tween()
	_story_tween.tween_property(_story_banner, "modulate:a", 1.0, 0.35)
	_story_tween.tween_interval(duration)
	_story_tween.tween_property(_story_banner, "modulate:a", 0.0, 0.45)
	_story_tween.tween_callback(func() -> void: _story_banner.visible = false)

func hide_story() -> void:
	if _story_tween != null and _story_tween.is_valid():
		_story_tween.kill()
	if _story_banner != null:
		_story_banner.visible = false

## Boss health bar at the top centre; toasts move below it while it is shown.
## `title` is a translation key (Boss.display_name_key): the label translates it.
func show_boss_bar(title: String, current: int, max_hp: int) -> void:
	_boss_name.text = title
	_boss_hp.max_value = max_hp
	_boss_hp.value = current
	_boss_bar.scale = Vector2.ONE
	_boss_bar.visible = true
	_toast.top_margin = _boss_bar.position.y + _boss_bar.get_combined_minimum_size().y + BOSS_BAR_GAP

## Brief scale pop and bright bar shift when a boss enters its enraged phase.
func pulse_boss_enraged() -> void:
	if _boss_bar == null or not _boss_bar.visible:
		return
	_boss_bar.pivot_offset = _boss_bar.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(_boss_bar, "scale", Vector2.ONE * 1.07, 0.14) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_boss_bar, "scale", Vector2.ONE, 0.22)
	if _boss_hp != null:
		var fill: StyleBox = _boss_hp.get_theme_stylebox(&"fill")
		if fill is StyleBoxFlat:
			var enraged_fill: StyleBoxFlat = (fill as StyleBoxFlat).duplicate() as StyleBoxFlat
			enraged_fill.bg_color = enraged_fill.bg_color.lightened(0.22)
			_boss_hp.add_theme_stylebox_override(&"fill", enraged_fill)

## Drains the bar smoothly to `current`.
func set_boss_hp(current: int, max_hp: int) -> void:
	_boss_hp.max_value = max_hp
	if _boss_tween != null and _boss_tween.is_valid():
		_boss_tween.kill()
	_boss_tween = create_tween()
	_boss_tween.tween_property(_boss_hp, "value", float(current), BOSS_BAR_DRAIN_TIME) 		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func hide_boss_bar() -> void:
	_boss_bar.visible = false
	_toast.top_margin = Toast.TOP_MARGIN

func is_boss_bar_visible() -> bool:
	return _boss_bar.visible

## Value the bar shows right now (mid-drain included), for tests.
func boss_bar_value() -> float:
	return _boss_hp.value
