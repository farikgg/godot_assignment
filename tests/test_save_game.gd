extends SceneTree
## Headless check of SaveGame. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_save_game.gd
## Uses user://test_save.json; the real save is not touched.

const TEST_PATH: String = "user://test_save.json"

var _failures: int = 0
var _save: Node

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_save = root.get_node("SaveGame")
	_save.save_path = TEST_PATH
	_test_missing()
	_test_empty()
	_test_garbage()
	_test_not_object()
	_test_wrong_types()
	_test_round_trip()
	_test_tmp_recovery()
	_test_locked_hero()
	_test_results_and_reset()
	_test_v2_migration()
	_test_language()
	_test_v3_migration()
	_test_controls_round_trip()
	_test_corrupt_controls()
	_test_newer_version()
	_cleanup()
	print("SaveGame tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _write(text: String, path: String = TEST_PATH) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _cleanup() -> void:
	for path in [TEST_PATH, TEST_PATH + _save.TMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _defaults() -> Dictionary:
	_cleanup()
	_save.load_game()
	return _save.to_dict()

func _test_missing() -> void:
	print("missing file")
	_cleanup()
	var error: Error = _save.load_game()
	_check(error == ERR_FILE_NOT_FOUND, "returns ERR_FILE_NOT_FOUND")
	_check(_save.player_name == _save.DEFAULT_NAME, "default name")
	_check(_save.unlocked_levels == [&"level_1"], "only level_1 unlocked")
	_check(_save.selected_hero != &"" and _save.is_hero_unlocked(_save.selected_hero), "an unlocked hero selected")
	_check(_save.music_volume == 1.0 and _save.sfx_volume == 1.0, "full volumes")

func _test_empty() -> void:
	print("empty file")
	var defaults: Dictionary = _defaults()
	_write("")
	_check(_save.load_game() == ERR_FILE_UNRECOGNIZED, "returns ERR_FILE_UNRECOGNIZED")
	_check(_save.to_dict() == defaults, "all defaults")

func _test_garbage() -> void:
	print("garbage text")
	var defaults: Dictionary = _defaults()
	_write("{{ this is not json ]] \u0000ÿ")
	_check(_save.load_game() == ERR_FILE_UNRECOGNIZED, "returns ERR_FILE_UNRECOGNIZED")
	_check(_save.to_dict() == defaults, "all defaults")

func _test_not_object() -> void:
	print("JSON that is not an object")
	var defaults: Dictionary = _defaults()
	_write("[1, 2, 3]")
	_save.load_game()
	_check(_save.to_dict() == defaults, "array: all defaults")
	_write("42")
	_save.load_game()
	_check(_save.to_dict() == defaults, "number: all defaults")

func _test_wrong_types() -> void:
	print("valid JSON, wrong types and values")
	_write(JSON.stringify({
		"version": "1",
		"player_name": 42,
		"selected_hero": ["male_a"],
		"unlocked_heroes": "all",
		"unlocked_levels": [1, "nope", "level_2", "level_2", null],
		"best_score": {"level_1": 3.5, "level_2": -1, "zzz": 4, "level_3_boss": 7.0},
		"best_time_sec": {"level_1": "fast", "level_2": 12.5, "level_3_boss": -3},
		"best_total": 1e300,
		"total_coins": -5,
		"music_volume": 2.0,
		"sfx_volume": null,
		"cheat_mode": true,
	}))
	_check(_save.load_game() == OK, "file read")
	_check(_save.player_name == _save.DEFAULT_NAME, "name: number -> default")
	_check(_save.unlocked_heroes == _save._default_heroes(), "heroes: string -> default")
	_check(_save.is_hero_unlocked(_save.selected_hero), "selected hero valid")
	_check(_save.unlocked_levels.size() == 2 and _save.is_level_unlocked(&"level_1")
		and _save.is_level_unlocked(&"level_2"), "levels: junk dropped, duplicate merged, level_1 kept")
	_check(_save.best_score == {&"level_3_boss": 7}, "best_score: 7.0 -> 7, rest dropped")
	_check(_save.best_score[&"level_3_boss"] is int, "best_score value is int")
	_check(_save.best_time_sec == {&"level_2": 12.5}, "best_time_sec: only the valid time")
	_check(_save.best_total == 0 and _save.total_coins == 0, "out-of-range counters -> 0")
	_check(_save.music_volume == 1.0 and _save.sfx_volume == 1.0, "bad volumes -> 1.0")

func _test_round_trip() -> void:
	print("valid file round trip")
	_cleanup()
	_save.load_game()
	_save.set_player_name("Тест")
	_save.set_music_volume(0.25)
	_save.set_sfx_volume(0.0)
	_save.unlocked_levels.append(&"level_2")
	_save.record_level_result(&"level_1", 6, 42.5)
	_save.record_run_total(17)
	_check(_save.save_game() == OK, "save_game OK")
	_check(not FileAccess.file_exists(TEST_PATH + _save.TMP_SUFFIX), "no .tmp left")
	var before: Dictionary = _save.to_dict()
	# change memory only (no save), so the reload must come from the file
	_save.player_name = "Other"
	_save.total_coins = 0
	_save.best_score.clear()
	_save.load_game()
	_check(_save.to_dict() == before, "reloaded state equals saved state")
	_check(_save.total_coins == 6 and _save.best_score[&"level_1"] == 6, "coins and record")
	_check(is_equal_approx(_save.best_time_sec[&"level_1"], 42.5), "time")
	var bus: int = AudioServer.get_bus_index(&"SFX")
	_check(AudioServer.is_bus_mute(bus), "SFX bus muted at volume 0")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(parsed is Dictionary and (parsed as Dictionary)["unlocked_levels"] is Array, "unlocked_levels stored as a list")

func _test_tmp_recovery() -> void:
	print("only the .tmp survived")
	_cleanup()
	_write(JSON.stringify({"version": 1, "player_name": "Tmp", "total_coins": 3}), TEST_PATH + _save.TMP_SUFFIX)
	_save.load_game()
	_check(_save.player_name == "Tmp" and _save.total_coins == 3, "read from .tmp")

func _test_locked_hero() -> void:
	print("unknown hero")
	_write(JSON.stringify({"version": 1, "selected_hero": "no_such_hero", "unlocked_heroes": ["no_such_hero"]}))
	_save.load_game()
	_check(_save.is_hero_unlocked(_save.selected_hero), "unknown selected hero replaced by an unlocked one")
	_check(not _save.unlocked_heroes.has(&"no_such_hero"), "unknown hero dropped from unlocked_heroes")
	_check(not _save.set_selected_hero(&"no_such_hero"), "set_selected_hero refuses an unknown id")

func _test_results_and_reset() -> void:
	print("results and reset")
	_cleanup()
	_save.load_game()
	_save.set_player_name("Keep")
	_save.set_music_volume(0.5)
	_save.record_level_result(&"level_1", 5, 30.0)
	_save.record_level_result(&"level_1", 3, 20.0)
	_check(_save.best_score[&"level_1"] == 5, "best coins kept")
	_check(is_equal_approx(_save.best_time_sec[&"level_1"], 20.0), "best time is the fastest")
	_check(_save.total_coins == 8, "coins banked from both")
	_save.record_level_result(&"unknown_level", 99, 1.0)
	_check(not _save.best_score.has(&"unknown_level"), "unknown level ignored")
	_save.reset()
	_check(_save.best_score.is_empty() and _save.total_coins == 0 and _save.unlocked_levels == [&"level_1"], "progress cleared")
	_check(_save.player_name == "Keep" and _save.music_volume == 0.5, "name and volume kept")
	_save.load_game()
	_check(_save.best_score.is_empty() and _save.player_name == "Keep", "reset was saved")

# a save written by the previous release (version 2, before the language field)
const V2_SAVE: String = """{
	"version": 2,
	"player_name": "Old",
	"selected_hero": "male_a",
	"unlocked_heroes": ["male_a", "female_a"],
	"unlocked_levels": ["level_1", "level_2"],
	"best_score": {"level_1": 9},
	"best_time_sec": {"level_1": 61.5},
	"best_total": 9,
	"total_coins": 21,
	"music_volume": 0.4,
	"sfx_volume": 0.6,
	"effects_enabled": false
}"""

func _test_v2_migration() -> void:
	print("v2 -> v4 migration")
	_cleanup()
	_write(V2_SAVE)
	_check(_save.load_game() == OK, "v2 file read")
	var system: String = Localization.system_language()
	_check(_save.language == system, "no language in v2: system language '%s'" % system)
	_check(TranslationServer.get_locale() == system, "locale switched to it")
	_check(_save.player_name == "Old" and _save.total_coins == 21 and _save.best_score[&"level_1"] == 9
		and _save.is_level_unlocked(&"level_2"), "progress kept")
	_check(is_equal_approx(_save.music_volume, 0.4) and not _save.effects_enabled, "settings kept")
	var saved: Dictionary = _save.to_dict()
	_check(saved["version"] == 4 and saved["language"] == system, "writes version 4 with the language")
	_check(_save.key_bindings == BindingDefaults.new_model().to_dict()
		and _save.touch_layout == TouchLayoutModel.new().to_dict(), "no controls in v2: defaults")
	_save.save_game()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(parsed is Dictionary and (parsed as Dictionary).get("version") == 4.0
		and (parsed as Dictionary).get("language") == system, "file on disk is version 4")
	_check(Localization.resolve("ru_RU") == "ru" and Localization.resolve("kk_KZ") == "kk"
		and Localization.resolve("en-GB") == "en", "supported system locales kept")
	_check(Localization.resolve("de_DE") == "en" and Localization.resolve("") == "en"
		and Localization.resolve("kz") == "en", "other locales -> en (kz is not a language code)")

func _test_language() -> void:
	print("language setting")
	_cleanup()
	_save.load_game()
	for code: String in Localization.LANGUAGES:
		_check(_save.set_language(code) and _save.language == code and TranslationServer.get_locale() == code,
			"set_language('%s') switches the locale" % code)
	_check(not _save.set_language("de") and _save.language == "kk", "unknown code refused")
	_save.load_game()
	_check(_save.language == "kk", "saved at once and read back")
	_check(tr("MENU_QUIT") == "Шығу", "kk text is used")
	_save.reset()
	_check(_save.language == "kk", "reset keeps the language")
	var data: Dictionary = _save.to_dict()
	data["language"] = "de"
	_write(JSON.stringify(data))
	_save.load_game()
	_check(_save.language == Localization.system_language(), "unknown saved code -> system language")
	data["language"] = 7
	_write(JSON.stringify(data))
	_save.load_game()
	_check(_save.language == Localization.system_language(), "wrong type -> system language")
	_save.set_language("en")

# a save written by the previous release (version 3, before key bindings and the touch layout)
const V3_SAVE: String = """{
	"version": 3,
	"player_name": "Three",
	"selected_hero": "male_a",
	"unlocked_heroes": ["male_a"],
	"unlocked_levels": ["level_1", "level_2", "level_3_boss"],
	"best_score": {"level_2": 4},
	"best_time_sec": {"level_2": 33.0},
	"best_total": 4,
	"total_coins": 12,
	"music_volume": 0.7,
	"sfx_volume": 0.2,
	"effects_enabled": true,
	"language": "ru"
}"""

func _default_bindings() -> Dictionary:
	return BindingDefaults.new_model().to_dict()

func _default_layout() -> Dictionary:
	return TouchLayoutModel.new().to_dict()

func _test_v3_migration() -> void:
	print("v3 -> v4 migration")
	_cleanup()
	_write(V3_SAVE)
	_check(_save.load_game() == OK, "v3 file read")
	_check(_save.key_bindings == _default_bindings(), "no key_bindings in v3: defaults")
	_check(_save.touch_layout == _default_layout(), "no touch_layout in v3: defaults")
	_check(_save.player_name == "Three" and _save.total_coins == 12 and _save.language == "ru"
		and is_equal_approx(_save.sfx_volume, 0.2) and _save.is_level_unlocked(&"level_3_boss"), "everything else kept")
	_save.save_game()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(parsed is Dictionary and (parsed as Dictionary).get("version") == 4.0
		and (parsed as Dictionary).get("key_bindings") is Dictionary
		and (parsed as Dictionary).get("touch_layout") is Dictionary, "file on disk is version 4 with both fields")
	_save.set_language("en")

func _test_controls_round_trip() -> void:
	print("key bindings and touch layout")
	_cleanup()
	_save.load_game()
	var bindings: BindingModel = BindingDefaults.new_model()
	bindings.set_binding(&"jump", 1, BindingCodec.make_key(KEY_K))
	bindings.set_binding(&"attack", 0, BindingCodec.make_mouse(MOUSE_BUTTON_RIGHT))
	var layout := TouchLayoutModel.new()
	layout.move(TouchLayoutModel.STICK, Vector2(500.0, 600.0), Vector2(1920.0, 1080.0))
	layout.set_opacity(0.5)
	var emitted: Array[Dictionary] = []
	var on_bindings: Callable = func(data: Dictionary) -> void: emitted.append(data)
	_save.key_bindings_changed.connect(on_bindings)
	_check(_save.set_key_bindings(bindings.to_dict()), "set_key_bindings accepts a model's dict")
	_check(emitted.size() == 1 and emitted[0] == bindings.to_dict(), "key_bindings_changed emitted once with the data")
	_check(_save.set_key_bindings(bindings.to_dict()) and emitted.size() == 1, "the same bindings again: no signal")
	_save.key_bindings_changed.disconnect(on_bindings)
	_check(_save.set_touch_layout(layout.to_dict()), "set_touch_layout accepts a model's dict")
	_check(_save.has_pending_save(), "both are queued saves")
	_save.save_game()
	_save.key_bindings = {}
	_save.touch_layout = {}
	_save.load_game()
	_check(_save.key_bindings == bindings.to_dict(), "bindings read back")
	_check(_save.touch_layout == layout.to_dict(), "touch layout read back")
	_save.record_level_result(&"level_1", 3, 25.0)
	_save.reset()
	_check(_save.key_bindings == bindings.to_dict() and _save.touch_layout == layout.to_dict(),
		"reset progress keeps bindings and layout")
	_save.load_game()
	_check(_save.key_bindings == bindings.to_dict() and _save.total_coins == 0, "kept after the reset was saved")
	var broken: Dictionary = bindings.to_dict()
	broken["jump"] = [{"type": "key", "code": KEY_ESCAPE}, null]
	_check(not _save.set_key_bindings(broken) and _save.key_bindings == bindings.to_dict(),
		"set_key_bindings refuses Esc and changes nothing")
	var bad_layout: Dictionary = layout.to_dict()
	bad_layout["opacity"] = 0.0
	_check(not _save.set_touch_layout(bad_layout) and _save.touch_layout == layout.to_dict(),
		"set_touch_layout refuses opacity 0 and changes nothing")

func _test_corrupt_controls() -> void:
	print("corrupt key bindings and touch layout")
	_cleanup()
	var data: Dictionary = _defaults()
	data["key_bindings"]["jump"] = [{"type": "key", "code": KEY_K}, {"type": "joystick", "code": 3}]
	data["key_bindings"]["attack"] = 12
	data["key_bindings"]["fly"] = [{"type": "key", "code": KEY_F}, null]
	data["touch_layout"]["opacity"] = 9
	data["touch_layout"]["controls"]["stick"] = {"scale": 1.2, "x": "left", "y": 0.5}
	data["touch_layout"]["controls"].erase("pause")
	_write(JSON.stringify(data))
	_check(_save.load_game() == OK, "file read")
	var defaults: Dictionary = _default_bindings()
	_check(_save.key_bindings["jump"] == [BindingCodec.make_key(KEY_K), null], "jump: good slot kept, joystick entry -> default")
	_check(_save.key_bindings["attack"] == defaults["attack"], "attack: number -> defaults")
	_check(not _save.key_bindings.has("fly") and _save.key_bindings["move_left"] == defaults["move_left"],
		"unknown action dropped, the rest untouched")
	_check(_save.touch_layout["opacity"] == 1.0, "opacity 9 -> 1.0")
	_check(_save.touch_layout["controls"]["stick"] == {"scale": 1.2}, "stick: bad x -> default position, scale kept")
	_check(_save.touch_layout["controls"]["pause"] == {"scale": 1.0}, "missing pause -> default")
	_write(JSON.stringify({"version": 4, "key_bindings": "J", "touch_layout": [1, 2]}))
	_save.load_game()
	_check(_save.key_bindings == defaults and _save.touch_layout == _default_layout(), "wrong types -> defaults")
	_write(JSON.stringify({"version": 4, "player_name": "NoControls"}))
	_save.load_game()
	_check(_save.player_name == "NoControls" and _save.key_bindings == defaults
		and _save.touch_layout == _default_layout(), "v4 without the fields -> defaults (with a warning)")

func _test_newer_version() -> void:
	print("save from a newer version")
	_cleanup()
	var data: Dictionary = _defaults()
	data["version"] = 5
	data["player_name"] = "Future"
	data["key_bindings"]["camera_left"] = [{"type": "key", "code": KEY_Z}, null]
	data["cloud_sync"] = true
	_write(JSON.stringify(data))
	_check(_save.load_game() == OK, "file read")
	_check(_save.player_name == "Future" and _save.key_bindings["camera_left"] == [BindingCodec.make_key(KEY_Z), null],
		"known fields read as version 4")
	_check(not _save.to_dict().has("cloud_sync") and _save.to_dict()["version"] == 4, "unknown field dropped, writes version 4")
