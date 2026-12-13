extends SceneTree
## Headless check of the en / ru / kk localization. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_localization.gd
## - localization/strings.csv: header keys,en,ru,kk, no empty cell, no duplicate key;
## - every key used by scripts, scenes and level titles is in the CSV, and every CSV key is used;
## - every language is loaded and translates every key;
## - no Cyrillic string literal is left in scripts/ or scenes/ (comments and the debug overlay aside);
## - texts built in scripts follow a language switch (NOTIFICATION_TRANSLATION_CHANGED);
## - the sword hint matches the platform.

const CSV_PATH: String = "res://localization/strings.csv"
const HEADER: PackedStringArray = ["keys", "en", "ru", "kk"]
const SCAN_DIRS: Array[String] = ["res://scripts", "res://scenes"]
const LEVEL_DIR: String = "res://resources/levels"
const CATALOG_PATH: String = "res://resources/level_catalog.tres"
## Developer-only text, never seen by players.
const CYRILLIC_ALLOWED: Array[String] = ["res://scripts/debug/fps_overlay.gd"]
const TEST_SAVE: String = "user://test_localization.json"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const HUD_SCENE: String = "res://scenes/ui/hud.tscn"
## Loaded at run time: compiling level.gd needs the autoloads, which a -s script does not have yet.
const LEVEL_SCRIPT: String = "res://scripts/level.gd"

var _failures: int = 0
var _table: Dictionary[String, PackedStringArray] = {}
var _save: Node

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_save.save_path = TEST_SAVE
	_save.load_game()
	_test_csv()
	_test_keys_used()
	_test_translations_loaded()
	_test_no_cyrillic_literals()
	await _test_menu_follows_switch()
	await _test_hud_follows_switch()
	_test_sword_hint()
	_save.set_language("en")
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	root.get_node("MusicPlayer").call("stop_all")
	if current_scene != null:
		current_scene.queue_free()
	await create_timer(0.2).timeout
	print("Localization tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _test_csv() -> void:
	print("strings.csv")
	var file := FileAccess.open(CSV_PATH, FileAccess.READ)
	_check(file != null, "file opens")
	if file == null:
		return
	_check(file.get_csv_line() == HEADER, "header is keys,en,ru,kk")
	var row_number: int = 1
	var problems: int = 0
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		row_number += 1
		if row.size() == 1 and row[0].is_empty():
			continue  # trailing newline
		if row.size() != HEADER.size():
			problems += 1
			printerr("    row %d has %d cells" % [row_number, row.size()])
			continue
		for i in row.size():
			if row[i].strip_edges().is_empty():
				problems += 1
				printerr("    row %d (%s): empty %s" % [row_number, row[0], HEADER[i]])
		if _table.has(row[0]):
			problems += 1
			printerr("    duplicate key %s" % row[0])
		_table[row[0]] = row
	_check(problems == 0, "every row has 4 non-empty cells, keys unique (%d keys)" % _table.size())
	_check(Localization.LANGUAGES == Array(HEADER.slice(1)), "columns match Localization.LANGUAGES")

func _test_keys_used() -> void:
	print("keys in code")
	var used: Dictionary[String, String] = {}
	var key_name := RegEx.create_from_string("^[A-Z][A-Z0-9]*_[A-Z0-9_]+$")
	var script_key := RegEx.create_from_string("&\"([A-Z][A-Z0-9]*_[A-Z0-9_]+)\"")
	var scene_key := RegEx.create_from_string("^(?:text|placeholder_text|caption|tooltip_text|title) = \"([^\"]*)\"")
	# a boss scene names its HUD bar key (Boss.display_name_key)
	var scene_name_key := RegEx.create_from_string("^display_name_key = &\"([A-Z][A-Z0-9]*_[A-Z0-9_]+)\"")
	for path in _files(SCAN_DIRS, ["gd", "tscn"]) + _files([LEVEL_DIR], ["tres"]):
		var text: String = FileAccess.get_file_as_string(path)
		if path.ends_with(".gd"):
			for found in script_key.search_all(text):
				used[found.get_string(1)] = path
		else:
			for line in text.split("\n"):
				var found: RegExMatch = scene_key.search(line)
				if found != null and key_name.search(found.get_string(1)) != null:
					used[found.get_string(1)] = path
				var name_found: RegExMatch = scene_name_key.search(line)
				if name_found != null:
					used[name_found.get_string(1)] = path
	var catalog: LevelCatalog = load(CATALOG_PATH) as LevelCatalog
	for title in catalog.chapter_titles:
		used[title] = CATALOG_PATH
	var missing: Array[String] = []
	for key in used:
		if not _table.has(key):
			missing.append("%s (%s)" % [key, used[key]])
	_check(missing.is_empty(), "every key used is in the CSV %s" % [missing])
	var unused: Array[String] = []
	for key in _table:
		if not used.has(key):
			unused.append(key)
	_check(unused.is_empty(), "every CSV key is used %s" % [unused])
	for level_path in _files([LEVEL_DIR], ["tres"]):
		var level: LevelData = load(level_path) as LevelData
		if level != null:
			_check(_table.has(level.title), "%s title is a key (%s)" % [level.id, level.title])

func _test_translations_loaded() -> void:
	print("translations loaded")
	for i in Localization.LANGUAGES.size():
		var code: String = Localization.LANGUAGES[i]
		_save.set_language(code)
		var wrong: Array[String] = []
		for key in _table:
			if tr(key) != _table[key][i + 1]:
				wrong.append(key)
		_check(TranslationServer.get_locale() == code and wrong.is_empty(),
			"%s: every key translates to its CSV cell %s" % [code, wrong])
	_check(ProjectSettings.get_setting("internationalization/locale/fallback") == Localization.FALLBACK,
		"project fallback locale is %s" % Localization.FALLBACK)

func _test_no_cyrillic_literals() -> void:
	print("no Cyrillic text left in scripts and scenes")
	var cyrillic := RegEx.create_from_string("[\\x{0400}-\\x{04FF}]")
	var found: Array[String] = []
	for path in _files(SCAN_DIRS, ["gd", "tscn"]):
		if CYRILLIC_ALLOWED.has(path):
			continue
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for n in lines.size():
			var code: String = _strip_comment(lines[n]) if path.ends_with(".gd") else lines[n]
			if cyrillic.search(code) != null:
				found.append("%s:%d" % [path, n + 1])
	_check(found.is_empty(), "none found %s" % [found])

# the line without its # comment; a # inside a string literal does not start one
func _strip_comment(line: String) -> String:
	var quote: String = ""
	var i: int = 0
	while i < line.length():
		var c: String = line[i]
		if quote.is_empty():
			if c == "#":
				return line.left(i)
			if c == "\"" or c == "'":
				quote = c
		elif c == "\\":
			i += 1
		elif c == quote:
			quote = ""
		i += 1
	return line

func _test_menu_follows_switch() -> void:
	print("main menu follows a language switch")
	_save.set_language("en")
	change_scene_to_file(MENU_SCENE)
	for i in 5:
		await process_frame
	var menu: Node = current_scene
	var toggle: CheckButton = menu.find_child("EffectsToggle", true, false) as CheckButton
	var row: Node = menu.find_child("LanguageRow", true, false)
	_check(toggle != null and row != null and row.get_child_count() == Localization.LANGUAGES.size(),
		"Settings has the Effects toggle and one button per language")
	if toggle == null or row == null:
		return
	var on_index: int = 1 + Localization.LANGUAGES.find("en")
	_check(toggle.text == _table["SETTINGS_EFFECTS_ON"][on_index], "Effects text in English")
	# press the Қазақша button like a player
	var kk_button: Button = row.get_child(Localization.LANGUAGES.find("kk")) as Button
	kk_button.pressed.emit()
	await process_frame
	_check(_save.language == "kk" and TranslationServer.get_locale() == "kk", "the kk button switches the language")
	_check(toggle.text == _table["SETTINGS_EFFECTS_ON"][1 + Localization.LANGUAGES.find("kk")],
		"Effects text follows at once")
	_check(kk_button.button_pressed and not (row.get_child(0) as Button).button_pressed, "only kk is pressed")
	var start: Button = menu.find_child("ButtonStart", true, false) as Button
	_check(start != null and start.text == "MENU_START" and start.atr(start.text) == _table["MENU_START"][3],
		"scene buttons keep the key and show the kk text")

func _test_hud_follows_switch() -> void:
	print("HUD follows a language switch")
	_save.set_language("ru")
	var hud: Node = (load(HUD_SCENE) as PackedScene).instantiate()
	root.add_child(hud)
	await process_frame
	hud.call("set_coins", 3, 7)
	hud.call("set_key", true)
	var coin_label: Label = hud.find_child("CoinLabel", true, false) as Label
	var key_label: Label = hud.find_child("KeyLabel", true, false) as Label
	_check(coin_label.text == "Золото: 3 / 7" and key_label.text == "Ключ: есть",
		"ru: gold and key")
	_save.set_language("kk")
	await process_frame
	_check(coin_label.text == "Алтын: 3 / 7" and key_label.text == "Кілт: бар", "kk: same values, new language")
	hud.queue_free()
	await process_frame

func _test_sword_hint() -> void:
	print("sword hint per platform")
	var level: GDScript = load(LEVEL_SCRIPT) as GDScript
	var constants: Dictionary = level.get_script_constant_map()
	var touch_key: StringName = constants["SWORD_TOUCH_KEY"]
	var keys_key: StringName = constants["SWORD_KEYS_KEY"]
	var touch: bool = OS.has_feature("mobile") or (DisplayServer.is_touchscreen_available()
		and not Input.is_emulating_touch_from_mouse())
	var chosen: StringName = level.call("sword_hint_key")
	_check(chosen == (touch_key if touch else keys_key), "touch: %s -> %s" % [touch, chosen])
	_check(not touch and chosen == keys_key, "this desktop run gets the keyboard / mouse hint")
	for code: String in Localization.LANGUAGES:
		_save.set_language(code)
		_check(tr(touch_key).contains(tr(&"HUD_ATTACK")), "%s: the touch hint names the Attack button" % code)
		_check(tr(keys_key).contains("{keys}") and tr(keys_key).count("{") == 1, "%s: the keys hint is a {keys} template" % code)
	_test_sword_keys_follow_bindings(level)

# the hint names the attack bindings of the moment, whatever the player rebound them to
func _test_sword_keys_follow_bindings(level: GDScript) -> void:
	print("sword hint follows the attack bindings")
	var bindings: Node = root.get_node("InputBindings")
	bindings.reset_all()
	_save.set_language("en")
	_check(level.call("sword_keys_text") == "Sword found. J or Left click to strike", "defaults: 'J or Left click'")
	_check(level.call("sword_hint_text") == level.call("sword_keys_text"), "desktop: the shown hint is the keys hint")
	bindings.set_binding(&"attack", 0, BindingCodec.make_key(KEY_K))
	bindings.clear_binding(&"attack", 1)
	var text: String = level.call("sword_keys_text")
	_check(text == "Sword found. K to strike", "attack rebound to K only: '%s'" % text)
	_check(not text.contains("J") and not text.contains("Left click"), "the old keys are gone")
	bindings.set_binding(&"attack", 1, BindingCodec.make_mouse(MOUSE_BUTTON_XBUTTON1))
	text = level.call("sword_keys_text")
	_check(text.contains("K") and text.contains("Mouse back") and text.contains(" or "), "two slots: both named, 'or' between")
	_save.set_language("ru")
	text = level.call("sword_keys_text")
	_check(text == "Меч найден. Удар: K или Мышь назад", "ru: '%s'" % text)
	_save.set_language("kk")
	text = level.call("sword_keys_text")
	_check(text == "Қылыш табылды. Соққы: K немесе Тышқан артқа", "kk: '%s'" % text)
	_save.set_language("en")
	bindings.reset_all()

func _files(dirs: Array[String], extensions: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for dir in dirs:
		for file in DirAccess.get_files_at(dir):
			if extensions.has(file.get_extension()):
				result.append(dir.path_join(file))
		for sub in DirAccess.get_directories_at(dir):
			result.append_array(_files([dir.path_join(sub)], extensions))
	return result
