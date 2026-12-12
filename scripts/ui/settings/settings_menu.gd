class_name SettingsMenu
extends Control
## The Settings screen, shared by the main menu and the pause menu: a sidebar of tabs (one
## ButtonGroup) and one page per tab, Back and Privacy options below. open() shows it on the first
## tab with the focus there; Back or ui_cancel closes it and emits closed. It works while the tree
## is paused, and while it is open it swallows the pause action, so Esc / P / Start cannot reach a
## pause menu behind it. The opener decides AdService's screen (SETTINGS in the menu, PAUSE in a
## level). Scene texts are translation keys; only text built here goes through tr().

signal closed

## The state is in the words: the switch icon alone is too small to read on a phone.
const EFFECTS_ON_KEY: StringName = &"SETTINGS_EFFECTS_ON"
const EFFECTS_OFF_KEY: StringName = &"SETTINGS_EFFECTS_OFF"
const RESET_QUESTION_KEY: StringName = &"SETTINGS_RESET_QUESTION"
const PAUSE_ACTION: StringName = &"pause"
## Panel size on a roomy screen; a smaller safe area shrinks it (the page scrolls).
const DESIGN_SIZE: Vector2 = Vector2(1720.0, 900.0)
## Smallest gap between the panel and the safe area's edge.
const EDGE_GAP: float = 24.0

enum Tab { SOUND, GAME, LANGUAGE }
## Who opened the screen: Reset progress is offered only from the main menu, never in a level.
enum Context { MAIN_MENU, PAUSE }

@onready var _content: Control = %Content
@onready var _panel: PanelContainer = %Panel
@onready var _scroll: ScrollContainer = %PageScroll
@onready var _tab_box: VBoxContainer = %Tabs
@onready var _music_slider: HSlider = get_node("%Music volume")
@onready var _sfx_slider: HSlider = %SfxVolume
@onready var _effects_toggle: CheckButton = %EffectsToggle
@onready var _reset_button: Button = %ButtonReset
@onready var _language_row: HBoxContainer = %LanguageRow
@onready var _back_button: Button = %ButtonBack
@onready var _privacy_button: Button = %PrivacyButton
@onready var _confirm: ConfirmPanel = $ConfirmPanel
@onready var _pages: Array[Control] = [
	%Pages.get_node("SoundPage"), %Pages.get_node("GamePage"), %Pages.get_node("LanguagePage"),
]

var _tabs: Array[Button] = []
var _language_buttons: Dictionary[String, Button] = {}
var _current: int = Tab.SOUND
var _context: int = Context.MAIN_MENU

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_tabs()
	_build_language_buttons()
	_music_slider.value_changed.connect(SaveGame.set_music_volume)
	_sfx_slider.value_changed.connect(SaveGame.set_sfx_volume)
	_effects_toggle.toggled.connect(SaveGame.set_effects_enabled)
	# also F4 in a debug build: the switch follows every change
	SaveGame.effects_enabled_changed.connect(_show_effects_state)
	SaveGame.language_changed.connect(_show_language)
	_reset_button.pressed.connect(_on_reset_pressed)
	_confirm.confirmed.connect(_on_reset_confirmed)
	_confirm.cancelled.connect(_reset_button.grab_focus)
	_back_button.pressed.connect(close)
	# the UMP privacy options entry exists only where the consent rules require it
	_privacy_button.pressed.connect(AdService.show_privacy_options)
	AdService.privacy_options_changed.connect(_show_privacy_button)
	_show_privacy_button(AdService.privacy_options_required())
	_content.resized.connect(_fit_panel)
	_show_settings_values()
	select_tab(Tab.SOUND)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_effects_state(SaveGame.effects_enabled)

## Shows the screen on the first tab, the focus on that tab; `context` decides what is offered.
func open(context: int = Context.MAIN_MENU) -> void:
	_context = context
	_reset_button.visible = context == Context.MAIN_MENU
	_show_settings_values()
	select_tab(Tab.SOUND)
	visible = true
	_fit_panel.call_deferred()
	_tabs[Tab.SOUND].grab_focus()

func close() -> void:
	if not visible:
		return
	if _confirm.visible:
		_confirm.visible = false
	visible = false
	closed.emit()

func current_tab() -> int:
	return _current

func current_context() -> int:
	return _context

## Shows exactly the page of `tab` and points the focus neighbours at it.
func select_tab(tab: int) -> void:
	if tab < 0 or tab >= _pages.size():
		push_error("SettingsMenu: no tab %d" % tab)
		return
	_current = tab
	for i in _pages.size():
		_pages[i].visible = i == tab
		# set_pressed_no_signal does not release the group's other buttons: set each one
		_tabs[i].set_pressed_no_signal(i == tab)
	_scroll.scroll_vertical = 0
	_wire_focus()

# children run first, so a ConfirmPanel inside answers its own ui_cancel before this sees it
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action(PAUSE_ACTION):
		get_viewport().set_input_as_handled()

func _build_tabs() -> void:
	var group := ButtonGroup.new()
	for child in _tab_box.get_children():
		var tab: Button = child as Button
		tab.button_group = group
		tab.pressed.connect(select_tab.bind(_tabs.size()))
		_tabs.append(tab)
	if _tabs.size() != _pages.size():
		push_error("SettingsMenu: %d tabs for %d pages" % [_tabs.size(), _pages.size()])

# the row's buttons follow Localization.LANGUAGES; one group, so exactly one is pressed
func _build_language_buttons() -> void:
	var group := ButtonGroup.new()
	var buttons: Array[Node] = _language_row.get_children()
	for i in mini(buttons.size(), Localization.LANGUAGES.size()):
		var code: String = Localization.LANGUAGES[i]
		var button: Button = buttons[i] as Button
		button.text = Localization.NAME_KEYS[code]
		button.button_group = group
		button.pressed.connect(SaveGame.set_language.bind(code))
		_language_buttons[code] = button
	if buttons.size() != Localization.LANGUAGES.size():
		push_error("SettingsMenu: %d language buttons for %d languages" % [buttons.size(), Localization.LANGUAGES.size()])

# sidebar <-> page <-> footer for keyboard / gamepad; the language page is one row, the others a column
func _wire_focus() -> void:
	var tab: Button = _tabs[_current]
	var items: Array[Control] = _page_items(_current)
	var row: bool = _current == Tab.LANGUAGE
	var first: Control = items[0]
	var last: Control = items[0] if row else items[-1]
	for each in _tabs:
		each.focus_neighbor_right = each.get_path_to(first)
	_tabs[-1].focus_neighbor_bottom = _tabs[-1].get_path_to(_back_button)
	for i in items.size():
		var item: Control = items[i]
		item.focus_neighbor_left = item.get_path_to(tab) if (not row or i == 0) else NodePath()
		item.focus_neighbor_top = item.get_path_to(tab) if (row or i == 0) else NodePath()
		item.focus_neighbor_bottom = item.get_path_to(_back_button) if (row or i == items.size() - 1) else NodePath()
	for button: Button in [_back_button, _privacy_button]:
		button.focus_neighbor_top = button.get_path_to(last)
	_back_button.focus_neighbor_left = _back_button.get_path_to(tab)

func _page_items(tab: int) -> Array[Control]:
	match tab:
		Tab.SOUND:
			return [_music_slider, _sfx_slider]
		Tab.GAME:
			var game: Array[Control] = [_effects_toggle]
			if _reset_button.visible:
				game.append(_reset_button)
			return game
		_:
			var items: Array[Control] = []
			for child in _language_row.get_children():
				items.append(child as Control)
			return items

# centred in the safe area at DESIGN_SIZE, smaller when the safe area is (never below its minimum)
func _fit_panel() -> void:
	var room: Vector2 = _content.size - Vector2.ONE * EDGE_GAP * 2.0
	var size: Vector2 = DESIGN_SIZE.min(room).max(_panel.get_combined_minimum_size())
	_panel.size = size
	_panel.position = ((_content.size - size) * 0.5).floor()

func _show_privacy_button(required: bool) -> void:
	_privacy_button.visible = required

func _show_settings_values() -> void:
	_music_slider.set_value_no_signal(SaveGame.music_volume)
	_sfx_slider.set_value_no_signal(SaveGame.sfx_volume)
	_show_effects_state(SaveGame.effects_enabled)
	_show_language(SaveGame.language)

func _show_effects_state(enabled: bool) -> void:
	_effects_toggle.set_pressed_no_signal(enabled)
	_effects_toggle.text = tr(EFFECTS_ON_KEY if enabled else EFFECTS_OFF_KEY)

# set_pressed_no_signal does not release the group's other buttons: set each one
func _show_language(code: String) -> void:
	for button_code: String in _language_buttons:
		_language_buttons[button_code].set_pressed_no_signal(button_code == code)

func _on_reset_pressed() -> void:
	_confirm.ask(RESET_QUESTION_KEY)

func _on_reset_confirmed() -> void:
	SaveGame.reset()
	_show_settings_values()
	_reset_button.grab_focus()
