extends SceneTree
## Headless check of the Settings screen. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_settings_menu.gd
## Uses user://test_settings_menu.json; the real save is not touched.
## - the node names other code relies on exist; open() shows the first tab with the focus on it;
## - each tab shows exactly one page; focus neighbours join sidebar, page and footer;
## - sliders, the Effects switch and the language row still write to SaveGame; Reset still asks;
## - ui_cancel and Back close it; it works with the tree paused and swallows the pause action;
## - main menu: Settings opens it (SETTINGS screen, no banner), Back returns to the menu;
## - pause menu: Settings opens it over the paused level (PAUSE screen), Esc / P close only the
##   settings, the game stays paused, the focus returns to the pause menu's Settings button.

const SETTINGS_SCENE: String = "res://scenes/ui/settings/settings_menu.tscn"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const TEST_SAVE: String = "user://test_settings_menu.json"
const SETTLE_FRAMES: int = 6
## SettingsMenu.Tab (the class is not named here: its script needs the autoloads, which a -s script
## does not have while it compiles).
const TAB_SOUND: int = 0
const TAB_GAME: int = 1
const TAB_CONTROLS: int = 2
const TAB_LANGUAGE: int = 3
## A made-up banner height (physical pixels) left over from a screen that shows one.
const BANNER_TEST_PX: int = 150

var _failures: int = 0
var _save: Node

## Stands for a pause menu behind the settings: counts the pause presses that reach it.
class PauseSpy extends Node:
	var presses: int = 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed(&"pause", false):
			presses += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_save.save_path = TEST_SAVE
	_cleanup()
	_save.load_game()
	var spy := PauseSpy.new()
	root.add_child(spy)
	var settings: Control = (load(SETTINGS_SCENE) as PackedScene).instantiate() as Control
	root.add_child(settings)
	await _settle()
	_test_nodes(settings)
	_test_open_and_tabs(settings)
	_test_focus_neighbours(settings)
	_test_values(settings)
	await _test_reset_flow(settings)
	_test_close(settings)
	_test_paused(settings, spy)
	settings.queue_free()
	spy.queue_free()
	await _settle()
	await _test_main_menu()
	await _test_pause_menu()
	_save.set_language("en")
	_cleanup()
	print("Settings menu tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame

func _cleanup() -> void:
	for path in [TEST_SAVE, TEST_SAVE + _save.TMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event

func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	# ui_cancel matches the keycode, the project's actions the physical keycode
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event

func _visible_pages(settings: Node) -> Array[String]:
	var names: Array[String] = []
	for page in settings.find_child("Pages", true, false).get_children():
		if (page as Control).visible:
			names.append(page.name)
	return names

func _tab(settings: Node, tab_name: String) -> Button:
	return settings.find_child(tab_name, true, false) as Button

func _neighbour(from: Control, side: Side) -> Node:
	var path: NodePath = from.get_focus_neighbor(side)
	return from.get_node_or_null(path) if not path.is_empty() else null

func _test_nodes(settings: Node) -> void:
	print("node names")
	for node_name: String in ["EffectsToggle", "LanguageRow", "PrivacyButton", "ButtonReset", "Music volume", "SfxVolume",
			"ButtonBack", "ConfirmPanel"]:
		_check(settings.find_child(node_name, true, false) != null, "%s exists" % node_name)
	_check(settings.find_child("LanguageRow", true, false).get_child_count() == Localization.LANGUAGES.size(),
		"LanguageRow has one button per language")
	_check(settings.find_child("EffectsToggle", true, false) is CheckButton
		and settings.find_child("Music volume", true, false) is HSlider, "types kept")
	_check(settings.process_mode == Node.PROCESS_MODE_ALWAYS and not (settings as Control).visible,
		"process_mode ALWAYS, hidden until opened")
	_check(settings.find_child("PageScroll", true, false) is ScrollContainer, "pages scroll")
	_check(settings.find_child("TabSound", true, false).get("theme_type_variation") == &"SettingsTab"
		and (settings as Control).theme != null and (settings as Control).theme.resource_path.ends_with("settings_theme.tres"),
		"settings theme on the root, tabs use the SettingsTab variation")

func _test_open_and_tabs(settings) -> void:
	print("open and tabs")
	settings.open()
	_check(settings.visible and settings.current_tab() == TAB_SOUND, "opens on Sound")
	_check(_visible_pages(settings) == ["SoundPage"], "only the Sound page shows")
	_check(settings.get_viewport().gui_get_focus_owner() == _tab(settings, "TabSound"), "focus on the first tab")
	var tabs: Array[String] = ["TabSound", "TabGame", "TabControls", "TabLanguage"]
	var pages: Array[String] = ["SoundPage", "GamePage", "ControlsPage", "LanguagePage"]
	for i in tabs.size():
		_tab(settings, tabs[i]).pressed.emit()
		var pressed: Array[String] = []
		for tab_name in tabs:
			if _tab(settings, tab_name).button_pressed:
				pressed.append(tab_name)
		_check(_visible_pages(settings) == [pages[i]] and pressed == [tabs[i]],
			"%s: exactly %s shows, only its tab is selected" % [tabs[i], pages[i]])
	_check(_tab(settings, "TabSound").button_group == _tab(settings, "TabGame").button_group
		and _tab(settings, "TabSound").button_group != null, "tabs share one ButtonGroup")
	settings.close()
	settings.open()
	_check(settings.current_tab() == TAB_SOUND and _visible_pages(settings) == ["SoundPage"],
		"reopening starts on Sound again")
	_test_hidden_controls_tab(settings)

# the tab shows when any section does; a phone without touch controls has none: the tab disappears
# and nothing points at it
func _test_hidden_controls_tab(settings) -> void:
	print("Controls tab per platform")
	var page: Node = settings.find_child("ControlsPage", true, false)
	var game: Button = _tab(settings, "TabGame")
	var controls: Button = _tab(settings, "TabControls")
	var language: Button = _tab(settings, "TabLanguage")
	var keys: Control = settings.find_child("KeySection", true, false)
	var touch: Control = settings.find_child("TouchSection", true, false)
	_check(settings.is_tab_shown(TAB_CONTROLS) and page.has_content(), "desktop: the Controls tab shows")
	var rules: Array[Array] = [
		# mobile, touch controls shown -> key section, touch section, tab
		[false, true, true, true, true],
		[false, false, true, false, true],
		[true, true, false, true, true],
		[true, false, false, false, false],
	]
	for rule: Array in rules:
		page.apply_platform(rule[0], rule[1])
		settings.refresh_tabs()
		_check(keys.visible == rule[2] and touch.visible == rule[3] and settings.is_tab_shown(TAB_CONTROLS) == rule[4],
			"mobile %s, touch controls %s: keys %s, touch %s, tab %s" % rule)
	page.apply_platform(true, true)
	settings.refresh_tabs()
	settings.select_tab(TAB_CONTROLS)
	var edit: Control = settings.find_child("EditLayoutButton", true, false)
	_check(_neighbour(_tab(settings, "TabSound"), SIDE_RIGHT) == edit and _neighbour(edit, SIDE_LEFT) == controls
		and _neighbour(edit, SIDE_BOTTOM) == settings.find_child("ButtonBack", true, false),
		"mobile with touch: the page is just Edit touch layout, joined to tab and Back")
	settings.close()
	page.apply_platform(true, false)
	settings.open()
	_check(not controls.visible and not settings.is_tab_shown(TAB_CONTROLS) and not page.has_content(),
		"mobile without touch controls: the tab is hidden")
	_check(settings.current_tab() == TAB_SOUND and settings.get_viewport().gui_get_focus_owner() == _tab(settings, "TabSound"),
		"mobile: opens on the first tab with the focus there")
	_check(_neighbour(game, SIDE_BOTTOM) == language and _neighbour(language, SIDE_TOP) == game,
		"mobile: focus moves from Game straight to Language")
	settings.select_tab(TAB_CONTROLS)
	_check(settings.current_tab() == TAB_SOUND and _visible_pages(settings) == ["SoundPage"],
		"mobile: selecting the hidden tab falls back to the first tab")
	page.apply_platform(false, true)
	settings.refresh_tabs()
	_check(controls.visible and _neighbour(game, SIDE_BOTTOM) == controls, "desktop again: the tab is back in the chain")
	settings.close()
	settings.open()

func _test_focus_neighbours(settings) -> void:
	print("focus neighbours")
	var music: Control = settings.find_child("Music volume", true, false)
	var sfx: Control = settings.find_child("SfxVolume", true, false)
	var back: Control = settings.find_child("ButtonBack", true, false)
	var sound: Button = _tab(settings, "TabSound")
	var language: Button = _tab(settings, "TabLanguage")
	settings.select_tab(TAB_SOUND)
	_check(_neighbour(sound, SIDE_RIGHT) == music and _neighbour(language, SIDE_RIGHT) == music, "tabs -> first slider")
	_check(_neighbour(music, SIDE_TOP) == sound and _neighbour(music, SIDE_LEFT) == sound, "first slider -> its tab")
	_check(_neighbour(sfx, SIDE_BOTTOM) == back and _neighbour(back, SIDE_TOP) == sfx, "last slider <-> Back")
	_check(_neighbour(language, SIDE_BOTTOM) == back and _neighbour(back, SIDE_LEFT) == sound, "last tab -> Back, Back -> tab")
	settings.select_tab(TAB_CONTROLS)
	var first_slot: Control = settings.find_child("Slot0_move_forward", true, false)
	var restore: Control = settings.find_child("RestoreButton", true, false)
	var controls: Button = _tab(settings, "TabControls")
	_check(_neighbour(sound, SIDE_RIGHT) == first_slot and _neighbour(first_slot, SIDE_LEFT) == controls,
		"Controls page: tabs <-> first slot")
	var edit: Control = settings.find_child("EditLayoutButton", true, false)
	_check(_neighbour(restore, SIDE_BOTTOM) == edit and _neighbour(edit, SIDE_TOP) == restore
		and _neighbour(edit, SIDE_BOTTOM) == back and _neighbour(back, SIDE_TOP) == edit,
		"Controls page (desktop with touch controls): Restore <-> Edit touch layout <-> Back")
	settings.select_tab(TAB_LANGUAGE)
	var row: Node = settings.find_child("LanguageRow", true, false)
	var en: Control = row.get_child(0)
	var kk: Control = row.get_child(2)
	_check(_neighbour(sound, SIDE_RIGHT) == en and _neighbour(en, SIDE_LEFT) == language, "language row joined to its tab")
	_check(_neighbour(kk, SIDE_TOP) == language and _neighbour(kk, SIDE_BOTTOM) == back and _neighbour(back, SIDE_TOP) == en,
		"row buttons: up to the tab, down to Back")
	settings.select_tab(TAB_SOUND)

func _test_values(settings) -> void:
	print("values still reach SaveGame")
	var music: HSlider = settings.find_child("Music volume", true, false)
	var sfx: HSlider = settings.find_child("SfxVolume", true, false)
	music.value = 0.3
	sfx.value = 0.0
	_check(is_equal_approx(_save.music_volume, 0.3) and _save.sfx_volume == 0.0, "sliders write the volumes")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")), "SFX 0 mutes the bus")
	music.value = 1.0
	sfx.value = 1.0
	var toggle: CheckButton = settings.find_child("EffectsToggle", true, false)
	toggle.button_pressed = false
	_check(not _save.effects_enabled and toggle.text == tr(&"SETTINGS_EFFECTS_OFF"), "Effects switch OFF")
	_save.set_effects_enabled(true)
	_check(toggle.button_pressed and toggle.text == tr(&"SETTINGS_EFFECTS_ON"), "a change elsewhere (F4) updates it")
	var row: Node = settings.find_child("LanguageRow", true, false)
	var ru: Button = row.get_child(Localization.LANGUAGES.find("ru"))
	ru.pressed.emit()
	_check(_save.language == "ru" and ru.button_pressed and not (row.get_child(0) as Button).button_pressed,
		"the ru button switches the language, only it is pressed")
	_check(toggle.text == "Эффекты: вкл", "built text follows the language")
	(row.get_child(Localization.LANGUAGES.find("en")) as Button).pressed.emit()
	_check(_save.language == "en", "back to en")
	music.value = 0.55
	settings.close()
	_save.music_volume = 1.0
	settings.open()
	_check(is_equal_approx(music.value, 1.0), "open() shows the saved values")

func _test_reset_flow(settings) -> void:
	print("reset asks first")
	_save.record_level_result(&"level_1", 4, 30.0)
	settings.select_tab(TAB_GAME)
	var reset: Button = settings.find_child("ButtonReset", true, false)
	var confirm: ConfirmPanel = settings.find_child("ConfirmPanel", true, false)
	reset.pressed.emit()
	_check(confirm.visible and _save.total_coins == 4, "Reset shows the question, nothing cleared yet")
	settings.get_viewport().push_input(_action(&"ui_cancel"))
	_check(not confirm.visible and settings.visible and _save.total_coins == 4,
		"ui_cancel answers the question only; settings stay open")
	_check(settings.get_viewport().gui_get_focus_owner() == reset, "focus back on Reset")
	reset.pressed.emit()
	confirm.find_child("YesButton", true, false).pressed.emit()
	await process_frame
	_check(not confirm.visible and _save.total_coins == 0 and _save.unlocked_levels == [&"level_1"], "Yes resets progress")
	_check(_save.music_volume == 1.0 and _save.language == "en", "settings kept by the reset")

func _test_close(settings) -> void:
	print("closing")
	var closes: Array[int] = [0]
	var on_closed: Callable = func() -> void: closes[0] += 1
	settings.closed.connect(on_closed)
	settings.get_viewport().push_input(_action(&"ui_cancel"))
	_check(not settings.visible and closes[0] == 1, "ui_cancel closes and emits closed")
	settings.open()
	settings.find_child("ButtonBack", true, false).pressed.emit()
	_check(not settings.visible and closes[0] == 2, "Back closes the same way")
	settings.close()
	_check(closes[0] == 2, "closing a closed screen emits nothing")
	settings.closed.disconnect(on_closed)

func _test_paused(settings, spy: PauseSpy) -> void:
	print("tree paused")
	paused = true
	settings.open()
	var before: int = spy.presses
	settings.get_viewport().push_input(_key(KEY_P))
	_check(settings.visible and spy.presses == before and paused, "P is swallowed while open")
	_tab(settings, "TabGame").pressed.emit()
	_check(_visible_pages(settings) == ["GamePage"], "tabs work while paused")
	var music: HSlider = settings.find_child("Music volume", true, false)
	settings.select_tab(TAB_SOUND)
	music.value = 0.4
	_check(is_equal_approx(_save.music_volume, 0.4), "sliders work while paused")
	settings.get_viewport().push_input(_key(KEY_ESCAPE))
	_check(not settings.visible and spy.presses == before and paused, "Esc closes the settings only, game stays paused")
	settings.get_viewport().push_input(_key(KEY_P))
	_check(spy.presses == before + 1, "closed: P reaches the screen behind again")
	paused = false
	_save.set_music_volume(1.0)

## The layout editor must edit the area the touch controls get in a level: no banner while it is
## open, nothing reserved for one, its area the full safe area (in a level: the touch controls'
## own area, compared directly).
func _check_editor_area(settings: Control, service: Node, screen: AdPolicy.Screen, touch_root: Control) -> void:
	settings.call("select_tab", TAB_CONTROLS)
	settings.find_child("EditLayoutButton", true, false).pressed.emit()
	await _settle()
	var editor: Control = settings.find_child("LayoutEditor", true, false)
	var area: Control = editor.find_child("Area", true, false)
	var safe: SafeArea = editor.get_node("SafeArea") as SafeArea
	var full: Vector2 = root.get_visible_rect().size - Vector2(safe.insets.x + safe.insets.z, safe.insets.y + safe.insets.w)
	_check(editor.visible and service.call("current_screen") == screen and not service.call("is_banner_wanted")
		and SafeArea.banner_reserve_px == 0, "editor open (%s): no banner, nothing reserved for one" % AdPolicy.Screen.keys()[screen])
	_check(area.size.is_equal_approx(full), "editor area %s is the whole safe area" % area.size)
	if touch_root != null:
		_check(area.size.is_equal_approx(touch_root.size), "editor area equals the in-game touch controls area %s" % touch_root.size)
	editor.call("close", false)
	await process_frame
	_check(root.gui_get_focus_owner() == settings.find_child("EditLayoutButton", true, false), "closed: focus on Edit touch layout")
	settings.call("select_tab", TAB_SOUND)
	settings.find_child("TabSound", true, false).grab_focus()

func _test_main_menu() -> void:
	print("main menu")
	var service: Node = root.get_node("AdService")
	change_scene_to_file(MENU_SCENE)
	await _settle()
	var menu: Node = current_scene
	var settings: Control = menu.get_node_or_null("SettingsMenu") as Control
	_check(settings != null and menu.find_child("SettingsPanel", true, false) == null,
		"the menu hosts SettingsMenu, the old inline panel is gone")
	if settings == null:
		return
	_check(menu.get_node_or_null("ConfirmPanel") == null and settings.get_node_or_null("ConfirmPanel") != null,
		"the reset question lives in the settings scene")
	var main_panel: Control = menu.get_node("SafeArea/Content/MainPanel")
	# as if the main menu's banner were up: its height is reserved at the bottom of every SafeArea
	SafeArea.set_banner_reserve(BANNER_TEST_PX, self)
	(menu.find_child("ButtonSetting", true, false) as Button).pressed.emit()
	_check(settings.visible and not main_panel.visible, "Settings opens the screen, the main panel hides")
	_check(service.call("current_screen") == AdPolicy.Screen.SETTINGS and not service.call("is_banner_wanted"),
		"SETTINGS screen: no banner")
	_check(SafeArea.banner_reserve_px == 0, "SETTINGS: the banner's reserved height is released")
	await _check_editor_area(settings, service, AdPolicy.Screen.SETTINGS, null)
	_check(_visible_pages(settings) == ["SoundPage"], "opens on the Sound page")
	_check(settings.call("current_context") == 0 and settings.find_child("ButtonReset", true, false).visible,
		"main menu context: Reset progress offered")
	settings.find_child("ButtonBack", true, false).pressed.emit()
	_check(not settings.visible and main_panel.visible and service.call("current_screen") == AdPolicy.Screen.MAIN_MENU,
		"Back returns to the main menu (MAIN_MENU)")
	menu.call("_on_button_settings_pressed")
	root.push_input(_action(&"ui_cancel"))
	_check(not settings.visible and main_panel.visible, "ui_cancel returns to the main menu too")

func _test_pause_menu() -> void:
	print("pause menu")
	var service: Node = root.get_node("AdService")
	var hit_stop: Node = root.get_node("HitStop")
	root.get_node("GameFlow").call("start_level", 0)
	await _settle()
	var pause: Node = current_scene.find_child("PauseMenu", true, false)
	var settings: Control = pause.get_node_or_null("SettingsMenu") as Control if pause != null else null
	_check(settings != null, "the pause menu hosts SettingsMenu")
	if settings == null:
		return
	var buttons: Node = pause.get_node("SafeArea/Content/Panel/Content")
	var order: Array[String] = []
	for child in buttons.get_children():
		if child is Button:
			order.append(child.name)
	_check(order == ["ResumeButton", "SettingsButton", "RestartButton", "MenuButton"], "Settings between Resume and Restart")
	var settings_button: Button = pause.get_node("%SettingsButton")
	_check(settings_button.text == "MENU_SETTINGS", "the button reuses MENU_SETTINGS")
	var panel: Control = pause.get_node("SafeArea/Content/Panel")
	_check(hit_stop.call("request", 0.1), "a hit stop is running in the level")
	SafeArea.set_banner_reserve(BANNER_TEST_PX, self)
	pause.call("set_paused", true)
	settings_button.pressed.emit()
	_check(paused and settings.visible and not panel.visible, "Settings opens over the paused level, pause panel hidden")
	var touch_root: Control = current_scene.find_child("TouchControls", true, false).get_node("SafeArea/Root")
	await _check_editor_area(settings, service, AdPolicy.Screen.PAUSE, touch_root)
	_check(service.call("current_screen") == AdPolicy.Screen.PAUSE and not service.call("is_banner_wanted"),
		"AdService stays on PAUSE: no banner")
	_check(not hit_stop.call("is_active") and Engine.time_scale == 1.0, "no hit stop under the pause")
	_check(root.gui_get_focus_owner() == settings.find_child("TabSound", true, false), "focus on the first tab")
	var reset: Control = settings.find_child("ButtonReset", true, false)
	_check(settings.call("current_context") == 1 and not reset.visible, "pause context: Reset progress hidden")
	settings.call("select_tab", TAB_GAME)
	var toggle: Control = settings.find_child("EffectsToggle", true, false)
	var back: Control = settings.find_child("ButtonBack", true, false)
	_check(toggle.get_node_or_null(toggle.get_focus_neighbor(SIDE_BOTTOM)) == back
		and back.get_node_or_null(back.get_focus_neighbor(SIDE_TOP)) == toggle, "Game page focus skips the hidden Reset")
	settings.call("select_tab", TAB_SOUND)
	root.push_input(_key(KEY_P))
	await process_frame
	_check(paused and pause.visible and settings.visible, "P neither closes the pause menu nor unpauses")
	var gamepad_start := InputEventJoypadButton.new()
	gamepad_start.button_index = JOY_BUTTON_START
	gamepad_start.pressed = true
	root.push_input(gamepad_start)
	await process_frame
	_check(paused and pause.visible and settings.visible, "gamepad Start is swallowed too")
	var music: HSlider = settings.find_child("Music volume", true, false)
	music.value = 0.6
	_check(is_equal_approx(_save.music_volume, 0.6), "slider works in the paused level")
	root.push_input(_key(KEY_ESCAPE))
	await process_frame
	_check(paused and pause.visible and panel.visible and not settings.visible, "Esc closes only the settings")
	_check(root.gui_get_focus_owner() == settings_button, "focus back on the pause menu's Settings button")
	settings_button.pressed.emit()
	settings.find_child("ButtonBack", true, false).pressed.emit()
	_check(paused and panel.visible and root.gui_get_focus_owner() == settings_button, "Back does the same")
	settings_button.pressed.emit()
	pause.call("set_paused", false)
	_check(not paused and not settings.visible and not pause.visible and panel.visible,
		"resuming from outside closes the settings too")
	_check(service.call("current_screen") == AdPolicy.Screen.LEVEL, "back to LEVEL")
	pause.call("set_paused", true)
	root.push_input(_key(KEY_ESCAPE))
	await process_frame
	_check(not paused, "without settings open, Esc still resumes")
	_save.set_music_volume(1.0)
	root.get_node("GameFlow").call("go_to_menu")
	await _settle()
