extends SceneTree
## Localization layout pass: every menu, the HUD (longest toasts + boss bar), pause and win screen in
## en / ru / kk on the 16:9 and 19.5:9 DevicePreview presets. Checks that every visible control stays
## inside the safe area and that no button's text is wider than the button; saves each screen and
## one contact sheet per preset and language.
## Needs a window (not --headless):
##   Godot --path . --rendering-method mobile -s res://tools/capture_l10n.gd -- --out=<dir> [--sheets=<dir>]
## --out: full-size PNG of every screen; --sheets: an absolute folder for the contact sheets
## (docs/screenshots/l10n in the repo).
## --banner=<share>: ad layout check. On the banner screens (menu, heroes, levels, win) the bottom
## banner is reserved through SafeArea exactly as AdService does, with a height of <share> of the
## screen (0.2 = Google's largest documented anchored banner, 20 % of the screen), a grey box marks
## where it would be (a layout preview of this tool only; the game never draws fake ads), the reward
## and privacy buttons are forced visible, and every control must stay clear of the banner
## (docs/screenshots/ads in the repo).
## Uses user://test_capture_l10n.json; the real save is not touched.

const OUT_ARG: String = "--out="
const SHEETS_ARG: String = "--sheets="
const BANNER_ARG: String = "--banner="
## Screens where AdPolicy allows the banner.
const BANNER_SCREENS: Array[String] = ["menu", "heroes", "levels", "win"]
const BANNER_PREVIEW_COLOR: Color = Color(0.55, 0.55, 0.58, 0.92)
const PRESETS: Array[String] = ["phone_16_9", "notch_19_5_9"]
const TEST_SAVE: String = "user://test_capture_l10n.json"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
## Settings tabs in SettingsMenu.Tab order (file names of their screenshots).
const SETTINGS_TABS: Array[String] = ["sound", "game", "controls", "language"]
const WIN_SCENE: String = "res://scenes/win_screen.tscn"
## Contact sheet: screens in a grid, each scaled to this width.
const SHEET_COLUMNS: int = 3
const SHEET_CELL_WIDTH: int = 640
const SHEET_JPG_QUALITY: float = 0.8
## Frames for a scene / panel to lay out (labels reshape a frame after their text changes).
const SETTLE_FRAMES: int = 10

var _out: String = ""
var _sheets: String = ""
var _problems: int = 0
var _shots: Array[Image] = []
var _banner_share: float = 0.0
var _banner_box: ColorRect
## The banner in UI units while a banner screen is captured; empty otherwise.
var _banner_rect: Rect2 = Rect2()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(OUT_ARG):
			_out = arg.trim_prefix(OUT_ARG)
		elif arg.begins_with(SHEETS_ARG):
			_sheets = arg.trim_prefix(SHEETS_ARG)
		elif arg.begins_with(BANNER_ARG):
			_banner_share = clampf(arg.trim_prefix(BANNER_ARG).to_float(), 0.0, 0.5)
	_make_banner_box()
	if _out.is_empty():
		printerr("capture_l10n: give --out=<dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	if not _sheets.is_empty():
		DirAccess.make_dir_recursive_absolute(_sheets)
	await process_frame
	var save: Node = root.get_node("SaveGame")
	save.save_path = TEST_SAVE
	save.load_game()
	save.record_level_result(&"level_1", 7, 83.2)
	save.record_level_result(&"level_2", 12, 145.0)
	var preview: Node = root.get_node("DevicePreview")
	for preset in PRESETS:
		preview.call("apply_preset", preset)
		for code: String in Localization.LANGUAGES:
			save.call("set_language", code)
			_shots.clear()
			await _capture_all("%s_%s" % [preset, code])
			_save_sheet("%s_%s" % [preset, code])
	print("layout problems: %d" % _problems)
	save.call("set_language", "en")
	root.get_node("MusicPlayer").call("stop_all")
	await create_timer(0.2).timeout
	DirAccess.remove_absolute(TEST_SAVE)
	quit(1 if _problems > 0 else 0)

func _capture_all(tag: String) -> void:
	var flow: Node = root.get_node("GameFlow")
	change_scene_to_file(MENU_SCENE)
	await _settle()
	var menu: Node = current_scene
	await _shot(tag, "menu", [menu.get_node("SafeArea/Content/MainPanel")], true)
	menu.call("_on_button_settings_pressed")
	_force_ad_buttons(menu)
	var settings: Node = menu.get_node("SettingsMenu")
	for tab in SETTINGS_TABS.size():
		settings.call("select_tab", tab)
		await _shot(tag, "settings_" + SETTINGS_TABS[tab], [settings.get_node("SafeArea/Content/Panel")], true)
	settings.call("_on_reset_pressed")
	await _shot(tag, "confirm", [settings.get_node("ConfirmPanel/SafeArea/Content/Panel")], true)
	settings.get_node("ConfirmPanel").call("_answer", false)
	menu.call("_on_button_back_pressed")
	menu.call("_on_button_heroes_pressed")
	await _shot(tag, "heroes", [menu.get_node("SafeArea/Content/CharacterSelect")], true)
	menu.get_node("SafeArea/Content/CharacterSelect").call("close")
	menu.call("_on_button_start_pressed")
	_force_ad_buttons(menu)
	await _shot(tag, "levels", [menu.get_node("SafeArea/Content/LevelSelect")], true)

	flow.call("start_level", 0)
	await _settle()
	var level: Node = current_scene
	var hud: Node = level.get("hud")
	var hud_root: Control = hud.get_node("SafeArea") as Control
	var toast: Node = hud.find_child("Toast", true, false)
	hud.call("set_coins", 12, 20)
	hud.call("set_key", true)
	hud.call("show_boss_bar", &"BOSS_NAME", 30, 40)
	hud.call("show_message", level.get_script().call("sword_keys_text"))
	await _shot(tag, "hud_keys", [hud_root], false, toast)
	hud.call("show_message", tr(&"MSG_SWORD_TOUCH"))
	await _shot(tag, "hud_touch", [hud_root], false, toast)
	var pause: Node = level.find_child("PauseMenu", true, false)
	pause.call("set_paused", true)
	await _shot(tag, "pause", [pause.get_node("SafeArea/Content/Panel")], true)
	pause.call("set_paused", false)

	change_scene_to_file(WIN_SCENE)
	await _settle()
	var win: Control = current_scene as Control
	_force_ad_buttons(win)
	await _shot(tag, "win", [win], true)

func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame

## Saves the screen and checks the controls under `roots`. strict: menu rules (buttons >= 120 px,
## text >= 36 px) on top of the safe-area and text-fit checks.
func _shot(tag: String, screen: String, roots: Array, strict: bool, toast: Node = null) -> void:
	_apply_banner(BANNER_SCREENS.has(screen))
	await _settle()
	var image: Image = root.get_texture().get_image()
	image.save_png("%s/%s_%s.png" % [_out, tag, screen])
	_shots.append(image)
	var safe: Rect2 = _safe_rect()
	if _banner_rect.has_area():
		safe.size.y -= _banner_rect.size.y
	for node: Node in roots:
		for control in _visible_controls(node as Control):
			_check_control(tag, screen, control, safe, strict)
	if toast != null:
		var plate: Rect2 = toast.call("panel_rect")
		if not safe.grow(0.5).encloses(plate):
			_report("%s %s: toast %s leaves the safe area %s" % [tag, screen, plate, safe])

# the control's rect cut by every clipping ancestor (ScrollContainer clips its content)
func _on_screen(control: Control) -> Rect2:
	var rect: Rect2 = control.get_global_rect()
	var parent: Node = control.get_parent()
	while parent is Control:
		if (parent as Control).clip_contents:
			rect = rect.intersection((parent as Control).get_global_rect())
		parent = parent.get_parent()
	return rect

func _visible_controls(start: Control) -> Array[Control]:
	var result: Array[Control] = []
	if start == null or not start.is_visible_in_tree():
		return result
	result.append(start)
	for node in start.find_children("*", "Control", true, false):
		var control: Control = node
		if control.is_visible_in_tree():
			result.append(control)
	return result

func _check_control(tag: String, screen: String, control: Control, safe: Rect2, strict: bool) -> void:
	# only the part on screen counts: a scrolled list shows its rows through the ScrollContainer
	var rect: Rect2 = _on_screen(control)
	# the full-screen background and safe-area frame cover the cut-outs on purpose
	var covers_screen: bool = control is SafeArea or control is TextureRect or control is ColorRect \
		or control == current_scene
	if not covers_screen and rect.size.x > 0.0 and not safe.grow(0.5).encloses(rect):
		_report("%s %s: %s %s leaves the safe area %s" % [tag, screen, control.get_path(), rect, safe])
	if control is Button:
		var button: Button = control
		var text: String = button.atr(button.text)
		if not text.is_empty() and not button.clip_text:
			var font: Font = button.get_theme_font(&"font")
			var size: int = button.get_theme_font_size(&"font_size")
			var style: StyleBox = button.get_theme_stylebox(&"normal")
			var inner: float = button.size.x - (style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT) if style else 0.0)
			if button is CheckButton:
				inner -= button.get_theme_icon(&"checked").get_width()
			elif button.icon != null:
				inner -= button.icon.get_width()
			var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if button.autowrap_mode != TextServer.AUTOWRAP_OFF:
				# wrapping buttons: the wrapped block must fit the button's height
				var inner_h: float = button.size.y - (style.get_margin(SIDE_TOP) + style.get_margin(SIDE_BOTTOM) if style else 0.0)
				var block: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, inner, size)
				if block.y > inner_h + 1.0:
					_report("%s %s: '%s' wraps to %.0f px in a %.0f px tall button %s" % [tag, screen, text, block.y, inner_h, button.name])
			elif width > inner + 1.0:
				_report("%s %s: '%s' is %.0f px in a %.0f px button %s" % [tag, screen, text, width, inner, button.name])
		if strict and button.size.y < 120.0:
			_report("%s %s: button %s is %.0f px tall" % [tag, screen, button.name, button.size.y])
	if strict and (control is Label or control is Button) and control.get_theme_font_size(&"font_size") < 36:
		_report("%s %s: %s text %d px" % [tag, screen, control.name, control.get_theme_font_size(&"font_size")])

# the safe area in the root's coordinates, as DevicePreview gives it to every SafeArea
func _safe_rect() -> Rect2:
	var view: Rect2 = root.get_visible_rect()
	var preview: Node = root.get_node("DevicePreview")
	var in_window: Rect2 = preview.call("safe_rect_in_window")
	var k: Vector2 = view.size / Vector2(root.size)
	return Rect2(view.position + in_window.position * k, in_window.size * k)

# --- banner layout preview ------------------------------------------------------------------------

func _make_banner_box() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child.call_deferred(layer)
	_banner_box = ColorRect.new()
	_banner_box.color = BANNER_PREVIEW_COLOR
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.visible = false
	var caption := Label.new()
	caption.text = "AdMob banner (layout preview)"
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_box.add_child(caption)
	layer.add_child(_banner_box)

# reserves the banner like AdService (SafeArea.set_banner_reserve, window pixels) and marks it
func _apply_banner(on: bool) -> void:
	var px: int = roundi(root.size.y * _banner_share) if on and _banner_share > 0.0 else 0
	SafeArea.set_banner_reserve(px, self)
	var view: Rect2 = root.get_visible_rect()
	var height: float = px * view.size.y / float(root.size.y)
	_banner_rect = Rect2(view.position.x, view.end.y - height, view.size.x, height) if px > 0 else Rect2()
	_banner_box.visible = px > 0
	_banner_box.position = _banner_rect.position
	_banner_box.size = _banner_rect.size

# on a phone they appear with ads; here they are shown so their size is checked too
func _force_ad_buttons(screen: Node) -> void:
	if _banner_share <= 0.0:
		return
	for button_name in ["RewardButton", "PrivacyButton"]:
		for node in screen.find_children(button_name, "Button", true, false):
			(node as Button).visible = true
			(node as Button).disabled = false
			if node.name == "RewardButton":
				(node as Button).text = tr(&"ADS_REWARD_BUTTON")

func _save_sheet(tag: String) -> void:
	if _sheets.is_empty() or _shots.is_empty():
		return
	var first: Image = _shots[0]
	var cell := Vector2i(SHEET_CELL_WIDTH, roundi(SHEET_CELL_WIDTH * float(first.get_height()) / first.get_width()))
	var rows: int = ceili(_shots.size() / float(SHEET_COLUMNS))
	var sheet := Image.create(cell.x * SHEET_COLUMNS, cell.y * rows, false, Image.FORMAT_RGB8)
	for i in _shots.size():
		var shot: Image = _shots[i].duplicate()
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), Vector2i(i % SHEET_COLUMNS, i / SHEET_COLUMNS) * cell)
	sheet.save_jpg("%s/%s.jpg" % [_sheets, tag], SHEET_JPG_QUALITY)

func _report(text: String) -> void:
	_problems += 1
	printerr("  LAYOUT ", text)
