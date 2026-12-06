extends SceneTree
## Headless check of the store kit in docs/store. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_store.gd
## Google Play limits: title <= 30, short description <= 80, full description <= 4000 characters
## (counted as Unicode characters); icon 512 × 512; feature graphic 1024 × 500; 2-8 phone
## screenshots per language, each side 320-3840 px and the long side at most twice the short one.

const STORE: String = "res://docs/store"
const LOCALES: Dictionary = {"en-US": "en", "ru-RU": "ru", "kk": "kk"}
const LIMITS: Dictionary = {"title.txt": 30, "short_description.txt": 80, "full_description.txt": 4000}
const GAME_TITLE: String = "Dungeon Delver"
const MIN_SHOTS: int = 4
const MAX_SHOTS: int = 8
const MIN_SIDE: int = 320
const MAX_SIDE: int = 3840

var _failures: int = 0

func _initialize() -> void:
	_test_texts()
	_test_images()
	print("Store kit tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

func _read(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_as_text() if file != null else ""

func _test_texts() -> void:
	print("listing texts")
	for locale: String in LOCALES:
		for file: String in LIMITS:
			var path: String = "%s/listing/%s/%s" % [STORE, locale, file]
			var text: String = _read(path)
			var limit: int = LIMITS[file]
			_check(not text.strip_edges().is_empty() and text.length() <= limit,
				"%s/%s: %d of %d characters" % [locale, file, text.length(), limit])
			if file != "full_description.txt":
				_check(text == text.strip_edges() and not text.contains("\n"), "%s/%s: one line, no outer spaces" % [locale, file])
		_check(_read("%s/listing/%s/title.txt" % [STORE, locale]).begins_with(GAME_TITLE),
			"%s: the title keeps \"%s\" untranslated" % [locale, GAME_TITLE])
	_check(not _read(STORE + "/listing/kk/REVIEW.md").is_empty(), "kk: phrases to check are listed for a native speaker")

func _image(path: String) -> Image:
	var image := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	return image

func _test_images() -> void:
	print("graphics and screenshots")
	var icon: Image = _image(STORE + "/icon_512.png")
	_check(icon != null and icon.get_size() == Vector2i(512, 512), "icon 512 × 512 PNG")
	_check(icon != null and not icon.detect_alpha(), "icon is opaque")
	var graphic: Image = _image(STORE + "/feature_graphic.png")
	_check(graphic != null and graphic.get_size() == Vector2i(1024, 500), "feature graphic 1024 × 500 PNG")
	var files: PackedStringArray = DirAccess.get_files_at(STORE + "/screenshots")
	for locale: String in LOCALES:
		var code: String = LOCALES[locale]
		var shots: Array[String] = []
		for file in files:
			if file.begins_with(code + "_") and file.get_extension() in ["jpg", "png"]:
				shots.append(file)
		_check(shots.size() >= MIN_SHOTS and shots.size() <= MAX_SHOTS, "%s: %d screenshots" % [code, shots.size()])
		for file in shots:
			var shot: Image = _image(STORE + "/screenshots/" + file)
			var size: Vector2i = shot.get_size() if shot != null else Vector2i.ZERO
			var short_side: int = mini(size.x, size.y)
			var long_side: int = maxi(size.x, size.y)
			_check(short_side >= MIN_SIDE and long_side <= MAX_SIDE and long_side <= short_side * 2,
				"%s %d × %d within Play's screenshot limits" % [file, size.x, size.y])
