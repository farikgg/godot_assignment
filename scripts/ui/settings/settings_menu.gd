class_name SettingsMenu
extends Control
## The Settings screen, shared by the main menu and the pause menu: a sidebar of tabs (one
## ButtonGroup) and one page per tab, Back and Privacy options below. open() shows it on the first
## tab with the focus there; Back or ui_cancel closes it and emits closed. It works while the tree
## is paused, and while it is open it swallows the pause action, so Esc / P / Start cannot reach a
## pause menu behind it. The opener decides AdService's screen (SETTINGS in the menu, PAUSE in a
## level). Scene texts are translation keys; only text built here goes through tr().
## A tab whose page has nothing for this platform (Controls on a phone) is hidden; select_tab and
## open() then skip it. The one ConfirmPanel serves every question (Reset progress, Restore default
## controls, discarding layout edits): ask() remembers what Yes does and where the focus goes back.
## The Controls page's Edit touch layout opens the LayoutEditor over the whole screen; the panel is
## hidden meanwhile (nothing behind the editor can take the focus), and comes back on its close.

signal closed

## The state is in the words: the switch icon alone is too small to read on a phone.
const EFFECTS_ON_KEY: StringName = &"SETTINGS_EFFECTS_ON"
const EFFECTS_OFF_KEY: StringName = &"SETTINGS_EFFECTS_OFF"
const RESET_QUESTION_KEY: StringName = &"SETTINGS_RESET_QUESTION"
const PAUSE_ACTION: StringName = &"pause"
## Panel size on a roomy screen; a smaller safe area shrinks it (the page scrolls).
const DESIGN_SIZE: Vector2 = Vector2(1840.0, 940.0)
## Smallest gap between the panel and the safe area's edge.
const EDGE_GAP: float = 24.0

enum Tab { SOUND, GAME, CONTROLS, LANGUAGE }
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
@onready var _layout_editor: LayoutEditor = %LayoutEditor
@onready var _safe_area: Control = $SafeArea
@onready var _controls_page: ControlsPage = %ControlsPage
@onready var _pages: Array[Control] = [
	%Pages.get_node("SoundPage"), %Pages.get_node("GamePage"), _controls_page, %Pages.get_node("LanguagePage"),
]

var _tabs: Array[Button] = []
var _language_buttons: Dictionary[String, Button] = {}
var _current: int = Tab.SOUND
var _context: int = Context.MAIN_MENU
var _confirm_yes: Callable = Callable()
var _confirm_focus: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_tabs()
	_build_language_buttons()
	_hide_effects_switch_icon()
	_music_slider.value_changed.connect(SaveGame.set_music_volume)
	_sfx_slider.value_changed.connect(SaveGame.set_sfx_volume)
	_effects_toggle.toggled.connect(SaveGame.set_effects_enabled)
	# also F4 in a debug build: the switch follows every change
	SaveGame.effects_enabled_changed.connect(_show_effects_state)
	SaveGame.language_changed.connect(_show_language)
	_reset_button.pressed.connect(_on_reset_pressed)
	_confirm.confirmed.connect(_on_confirm_answered.bind(true))
	_confirm.cancelled.connect(_on_confirm_answered.bind(false))
	_controls_page.confirm_requested.connect(ask)
	_controls_page.layout_editor_requested.connect(open_layout_editor)
	_layout_editor.confirm_requested.connect(ask)
	_layout_editor.closed.connect(_on_layout_editor_closed)
	_back_button.pressed.connect(close)
	# the UMP privacy options entry exists only where the consent rules require it
	_privacy_button.pressed.connect(AdService.show_privacy_options)
	AdService.privacy_options_changed.connect(_show_privacy_button)
	_show_privacy_button(AdService.privacy_options_required())
	_content.resized.connect(_fit_panel)
	_show_settings_values()
	refresh_tabs()
	select_tab(Tab.SOUND)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_effects_state(SaveGame.effects_enabled)

## Shows the screen on the first tab, the focus on that tab; `context` decides what is offered.
func open(context: int = Context.MAIN_MENU) -> void:
	_context = context
	_reset_button.visible = context == Context.MAIN_MENU
	_show_settings_values()
	refresh_tabs()
	var first: int = _first_tab()
	select_tab(first)
	visible = true
	_fit_panel.call_deferred()
	_tabs[first].grab_focus()

func close() -> void:
	if not visible:
		return
	if _confirm.visible:
		_confirm.visible = false
	_layout_editor.close()
	visible = false
	closed.emit()

func current_tab() -> int:
	return _current

func current_context() -> int:
	return _context

## Shows the tabs whose page has content on this platform; a hidden current tab falls back to the
## first shown one.
func refresh_tabs() -> void:
	_tabs[Tab.CONTROLS].visible = _controls_page.has_content()
	if not _tabs[_current].visible:
		select_tab(_first_tab())
	else:
		_wire_focus()

## Opens the touch layout editor over the screen (Edit touch layout on the Controls page).
func open_layout_editor() -> void:
	_safe_area.visible = false
	_layout_editor.open()

func is_tab_shown(tab: int) -> bool:
	return tab >= 0 and tab < _tabs.size() and _tabs[tab].visible

## Asks `question` with the shared ConfirmPanel; Yes runs `on_yes`, either answer puts the focus on
## `focus_back`.
func ask(question: StringName, on_yes: Callable, focus_back: Control) -> void:
	_confirm_yes = on_yes
	_confirm_focus = focus_back
	_confirm.ask(question)

## Shows exactly the page of `tab` and points the focus neighbours at it.
func select_tab(tab: int) -> void:
	if tab < 0 or tab >= _pages.size():
		push_error("SettingsMenu: no tab %d" % tab)
		return
	if not _tabs[tab].visible:
		push_warning("SettingsMenu: tab %d is hidden on this platform, showing the first tab" % tab)
		tab = _first_tab()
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
	var shown: Array[Button] = _tabs.filter(func(each: Button) -> bool: return each.visible)
	for i in shown.size():
		# hidden tabs are skipped explicitly; the last shown one leads down to Back
		shown[i].focus_neighbor_top = shown[i].get_path_to(shown[i - 1]) if i > 0 else NodePath()
		shown[i].focus_neighbor_bottom = shown[i].get_path_to(shown[i + 1] if i < shown.size() - 1 else _back_button)
	if _current == Tab.CONTROLS:
		var ends: Array[Control] = _controls_page.wire_focus(tab, _back_button)
		_point_frame_at(ends[0], ends[1])
		return
	var items: Array[Control] = _page_items(_current)
	var row: bool = _current == Tab.LANGUAGE
	var first: Control = items[0]
	var last: Control = items[0] if row else items[-1]
	_point_frame_at(first, last)
	for i in items.size():
		var item: Control = items[i]
		item.focus_neighbor_left = item.get_path_to(tab) if (not row or i == 0) else NodePath()
		item.focus_neighbor_top = item.get_path_to(tab) if (row or i == 0) else NodePath()
		item.focus_neighbor_bottom = item.get_path_to(_back_button) if (row or i == items.size() - 1) else NodePath()

# the sidebar enters the page at `first`, the footer comes back up to `last`
func _point_frame_at(first: Control, last: Control) -> void:
	for each in _tabs:
		each.focus_neighbor_right = each.get_path_to(first)
	for button: Button in [_back_button, _privacy_button]:
		button.focus_neighbor_top = button.get_path_to(last)
	_back_button.focus_neighbor_left = _back_button.get_path_to(_tabs[_current])

func _first_tab() -> int:
	for i in _tabs.size():
		if _tabs[i].visible:
			return i
	push_error("SettingsMenu: every tab is hidden")
	return Tab.SOUND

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

# The state is already stated in the button text; hiding the tiny CheckButton pill keeps it clean.
func _hide_effects_switch_icon() -> void:
	var blank := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for icon_name: StringName in [&"checked", &"unchecked", &"checked_disabled", &"unchecked_disabled"]:
		_effects_toggle.add_theme_icon_override(icon_name, blank)
	_effects_toggle.alignment = HORIZONTAL_ALIGNMENT_CENTER

# set_pressed_no_signal does not release the group's other buttons: set each one
func _show_language(code: String) -> void:
	for button_code: String in _language_buttons:
		_language_buttons[button_code].set_pressed_no_signal(button_code == code)

func _on_reset_pressed() -> void:
	ask(RESET_QUESTION_KEY, _reset_progress, _reset_button)

func _reset_progress() -> void:
	SaveGame.reset()
	_show_settings_values()

func _on_layout_editor_closed(_saved: bool) -> void:
	_safe_area.visible = true
	var button: Button = _controls_page.edit_layout_button()
	if visible and button.is_visible_in_tree():
		button.grab_focus()

func _on_confirm_answered(yes: bool) -> void:
	var on_yes: Callable = _confirm_yes
	var focus: Control = _confirm_focus
	_confirm_yes = Callable()
	_confirm_focus = null
	if yes:
		if on_yes.is_valid():
			on_yes.call()
		else:
			push_error("SettingsMenu: confirmed a question nobody asked")
	if focus != null and focus.is_visible_in_tree():
		focus.grab_focus()
