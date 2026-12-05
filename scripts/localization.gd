class_name Localization
extends RefCounted
## Languages of the game (localization/strings.csv: columns keys,en,ru,kk) and the choice of one.
## SaveGame stores the chosen code and calls apply(); every Control then re-translates its keys and
## scripts that build text with tr() refresh on NOTIFICATION_TRANSLATION_CHANGED.

## Order of the buttons in Settings. Kazakh is "kk" (ISO 639-1), not the country code "kz".
const LANGUAGES: Array[String] = ["en", "ru", "kk"]
## Used when the system language is not one of LANGUAGES; also the project's fallback locale.
const FALLBACK: String = "en"
## Button captions: each language is named in itself and these keys hold the same text in every column.
const NAME_KEYS: Dictionary[String, StringName] = {
	"en": &"LANG_EN",
	"ru": &"LANG_RU",
	"kk": &"LANG_KK",
}

static func is_supported(code: String) -> bool:
	return LANGUAGES.has(code)

## The game language for an OS locale such as "ru_RU" or "kk_KZ"; FALLBACK for anything else.
static func resolve(os_locale: String) -> String:
	var language: String = os_locale.to_lower().replace("-", "_").get_slice("_", 0)
	return language if is_supported(language) else FALLBACK

## The language a new player gets: the device's, if the game has it.
static func system_language() -> String:
	return resolve(OS.get_locale())

## Switches every translated text at once (Godot sends NOTIFICATION_TRANSLATION_CHANGED to all nodes).
static func apply(code: String) -> void:
	var language: String = code if is_supported(code) else FALLBACK
	if TranslationServer.get_locale() != language:
		TranslationServer.set_locale(language)

static func current() -> String:
	return resolve(TranslationServer.get_locale())
