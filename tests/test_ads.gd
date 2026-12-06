extends SceneTree
## Headless check of the ads layer. Run from the project folder:
##   Godot --headless --path . -s res://tests/test_ads.gd
## - AdPolicy: 180 s boundary from app start and from the last interstitial, the debug override
##   unreachable in release, no interstitial on restart / menu, banner screens, one-shot reward;
## - AdConfig: Google's sample ids only, the app id the plugin writes into the manifest;
## - AdService on this desktop: no plugin, nothing available, no reward offer;
## - AdService with a stand-in backend (this file only, never in the game): consent gate, banner per
##   screen and its layout reserve, interstitial pauses / mutes and continues on close or failure,
##   reward only from the earned callback.

## Google's Android sample ids (developers.google.com/admob/android/test-ads and the Next-Gen
## quick start), the same strings as in the plugin's samples.
const GOOGLE_SAMPLE_APP_ID: String = "ca-app-pub-3940256099942544~3347511713"
const GOOGLE_SAMPLE_BANNER: String = "ca-app-pub-3940256099942544/9214589741"
const GOOGLE_SAMPLE_INTERSTITIAL: String = "ca-app-pub-3940256099942544/1033173712"
const GOOGLE_SAMPLE_REWARDED: String = "ca-app-pub-3940256099942544/5224354917"
const CONFIG_PATH: String = "res://resources/ads/ad_config.tres"
const SERVICE_SCRIPT: String = "res://scripts/autoload/ad_service.gd"
const PLUGIN_SETTINGS: String = "res://addons/admob/internal/services/project_settings_service.gd"
const APP_ID_SETTING: String = "admob/general/android/app_id"

var _failures: int = 0

## Records what AdService asks of the plugin; the test fires the plugin's callbacks by hand.
class StandInBackend extends RefCounted:
	signal consent_finished(can_request_ads: bool, privacy_options_required: bool)
	signal initialized
	signal banner_loaded(height_px: int)
	signal banner_failed
	signal interstitial_loaded
	signal interstitial_failed_to_load
	signal interstitial_closed(shown: bool)
	signal rewarded_loaded
	signal rewarded_failed_to_load
	signal reward_earned
	signal rewarded_closed(shown: bool)
	signal privacy_options_closed
	var calls: Array[String] = []
	func start(_config: AdConfig) -> void: calls.append("start")
	func show_banner() -> void: calls.append("show_banner")
	func hide_banner() -> void: calls.append("hide_banner")
	func load_interstitial() -> void: calls.append("load_interstitial")
	func show_interstitial() -> void: calls.append("show_interstitial")
	func load_rewarded() -> void: calls.append("load_rewarded")
	func show_rewarded() -> void: calls.append("show_rewarded")
	func show_privacy_options() -> void: calls.append("show_privacy_options")
	func count(call_name: String) -> int: return calls.count(call_name)
	func last() -> String: return calls.back() if not calls.is_empty() else ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_test_interval_rules()
	_test_transitions()
	_test_banner_rules()
	_test_reward_flag()
	_test_config()
	_test_desktop_service()
	_test_consent_gate()
	_test_banner_service()
	await _test_interstitial_service()
	_test_reward_service()
	SafeArea.set_banner_reserve(0, self)
	print("Ads tests: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)

# --- AdPolicy ------------------------------------------------------------------------------------

func _test_interval_rules() -> void:
	print("interstitial interval (180 s, monotonic seconds since app start)")
	_check(AdPolicy.effective_interval(180.0, -1.0, false) == 180.0, "release: config 180 s")
	_check(AdPolicy.effective_interval(180.0, 5.0, false) == 180.0, "release: debug override ignored")
	_check(AdPolicy.effective_interval(60.0, -1.0, false) == 180.0, "release: never below 180 s")
	_check(AdPolicy.effective_interval(240.0, -1.0, false) == 240.0, "release: longer config kept")
	_check(AdPolicy.effective_interval(180.0, 5.0, true) == 5.0, "debug build: override used")
	_check(AdPolicy.effective_interval(180.0, -1.0, true) == 180.0, "debug build without override: 180 s")
	var policy := AdPolicy.new(180.0)
	_check(not policy.can_show_interstitial(0.0, AdPolicy.Transition.NEXT_LEVEL), "not at app start")
	_check(not policy.can_show_interstitial(179.999, AdPolicy.Transition.NEXT_LEVEL), "not at 179.999 s")
	_check(policy.can_show_interstitial(180.0, AdPolicy.Transition.NEXT_LEVEL), "allowed at exactly 180 s")
	_check(policy.can_show_interstitial(180.0, AdPolicy.Transition.WIN_SCREEN), "also before the win screen")
	policy.record_interstitial(200.0)
	_check(not policy.can_show_interstitial(379.999, AdPolicy.Transition.NEXT_LEVEL), "not 179.999 s after the last one")
	_check(policy.can_show_interstitial(380.0, AdPolicy.Transition.NEXT_LEVEL), "180 s after the last one")
	_check(is_equal_approx(policy.seconds_until_interstitial(300.0), 80.0), "seconds_until_interstitial")

func _test_transitions() -> void:
	print("never after death / restart or on the way to the menu")
	var policy := AdPolicy.new(180.0)
	_check(not policy.can_show_interstitial(10_000.0, AdPolicy.Transition.RESTART), "restart after a death: never")
	_check(not policy.can_show_interstitial(10_000.0, AdPolicy.Transition.MENU), "to the menu: never")
	# a death costs no interval: the level transition right after is judged on time alone
	_check(policy.can_show_interstitial(10_000.0, AdPolicy.Transition.NEXT_LEVEL), "restart does not use up the slot")
	policy.record_interstitial(10_000.0)
	_check(not policy.can_show_interstitial(10_100.0, AdPolicy.Transition.RESTART)
		and not policy.can_show_interstitial(10_100.0, AdPolicy.Transition.NEXT_LEVEL), "nothing inside the interval")

func _test_banner_rules() -> void:
	print("banner only in menus")
	for screen: AdPolicy.Screen in [AdPolicy.Screen.MAIN_MENU, AdPolicy.Screen.LEVEL_SELECT,
			AdPolicy.Screen.CHARACTER_SELECT, AdPolicy.Screen.WIN_SCREEN]:
		_check(AdPolicy.banner_allowed(screen), "banner on %s" % AdPolicy.Screen.keys()[screen])
	for screen: AdPolicy.Screen in [AdPolicy.Screen.LEVEL, AdPolicy.Screen.PAUSE, AdPolicy.Screen.SETTINGS]:
		_check(not AdPolicy.banner_allowed(screen), "no banner on %s" % AdPolicy.Screen.keys()[screen])

func _test_reward_flag() -> void:
	print("one-shot reward flag")
	var policy := AdPolicy.new(180.0, 1)
	_check(policy.consume_bonus_hearts() == 0 and policy.can_offer_reward(), "nothing before a reward")
	policy.grant_reward()
	_check(policy.has_pending_bonus() and not policy.can_offer_reward(), "granted: waiting, no second offer")
	policy.grant_reward()
	_check(policy.consume_bonus_hearts() == 1, "the next level gets +1 heart")
	_check(policy.consume_bonus_hearts() == 0 and not policy.has_pending_bonus(), "only once (a restart gets nothing)")
	_check(policy.can_offer_reward(), "offered again after use")

# --- AdConfig ------------------------------------------------------------------------------------

func _test_config() -> void:
	print("ad config: Google's sample ids only")
	var config: AdConfig = load(CONFIG_PATH) as AdConfig
	_check(config != null and config.validate().is_empty(), "loads and validates %s" % [config.validate() if config else "null"])
	if config == null:
		return
	_check(config.android_app_id == GOOGLE_SAMPLE_APP_ID, "sample app id")
	_check(config.android_banner_unit == GOOGLE_SAMPLE_BANNER, "sample adaptive banner unit")
	_check(config.android_interstitial_unit == GOOGLE_SAMPLE_INTERSTITIAL, "sample interstitial unit")
	_check(config.android_rewarded_unit == GOOGLE_SAMPLE_REWARDED, "sample rewarded unit")
	_check(config.uses_sample_ids(), "no real (non-sample) id")
	_check(config.interstitial_interval_sec >= AdPolicy.MIN_INTERVAL_SEC and config.debug_interstitial_interval_sec < 0.0,
		"committed config: 180 s, no debug override")
	# the plugin writes the project setting (or its own default) into AndroidManifest.xml
	var plugin_default: String = (load(PLUGIN_SETTINGS) as GDScript).get_script_constant_map()["ANDROID_DEFAULT_APP_ID"]
	var manifest_id: String = ProjectSettings.get_setting(APP_ID_SETTING, plugin_default)
	_check(manifest_id == config.android_app_id, "manifest app id %s matches the config" % manifest_id)
	_check(ProjectSettings.get_setting("admob/general/ios/enabled", true) == false, "iOS export off")

# --- AdService -----------------------------------------------------------------------------------

func _test_desktop_service() -> void:
	print("AdService on desktop: no plugin, no ads")
	var service: Node = root.get_node("AdService")
	_check(not service.call("native_ads_present"), "no native AdMob singleton here")
	_check(not service.call("is_available") and not service.call("is_reward_offer_visible"), "unavailable, reward hidden")
	var continued: Array[bool] = [false]
	_check(not service.call("show_interstitial_then", AdPolicy.Transition.NEXT_LEVEL, func() -> void: continued[0] = true),
		"no interstitial: the caller continues at once")
	_check(not continued[0], "the callback is not run by AdService")
	_check(not service.call("show_rewarded") and service.call("consume_bonus_hearts") == 0, "no reward")
	service.call("set_screen", AdPolicy.Screen.MAIN_MENU)
	_check(SafeArea.banner_reserve_px == 0 and not service.call("is_banner_wanted"), "no banner, no layout reserve")
	_check(service.policy.interval_sec >= AdPolicy.MIN_INTERVAL_SEC, "interval %.0f s" % service.policy.interval_sec)

func _new_service(backend: StandInBackend) -> Node:
	var service: Node = (load(SERVICE_SCRIPT) as GDScript).new()
	service.name = "AdServiceUnderTest"
	root.add_child(service)
	service.call("attach_backend", backend)
	return service

func _test_consent_gate() -> void:
	print("consent gate")
	var backend := StandInBackend.new()
	var service: Node = _new_service(backend)
	_check(backend.calls == ["start"], "start() is the first call (consent before anything)")
	backend.consent_finished.emit(false, true)
	_check(not service.call("is_available") and service.call("privacy_options_required"), "no consent: no ads, privacy entry shown")
	service.call("set_screen", AdPolicy.Screen.MAIN_MENU)
	_check(backend.count("show_banner") == 0 and backend.count("load_interstitial") == 0, "nothing requested without consent")
	service.call("show_privacy_options")
	_check(backend.last() == "show_privacy_options", "privacy options form opens")
	service.free()

func _test_banner_service() -> void:
	print("banner per screen and its layout reserve")
	var backend := StandInBackend.new()
	var service: Node = _new_service(backend)
	service.call("set_screen", AdPolicy.Screen.LEVEL)
	backend.consent_finished.emit(true, false)
	backend.initialized.emit()
	_check(service.call("is_available") and backend.count("load_interstitial") == 1 and backend.count("load_rewarded") == 1,
		"after init: available, interstitial and rewarded preloaded")
	_check(backend.count("show_banner") == 0, "no banner while a level runs")
	service.call("set_screen", AdPolicy.Screen.MAIN_MENU)
	_check(backend.last() == "show_banner" or backend.calls.has("show_banner"), "menu shows the banner")
	backend.banner_loaded.emit(150)
	_check(SafeArea.banner_reserve_px == 150, "menus reserve the banner's 150 px")
	for screen: AdPolicy.Screen in [AdPolicy.Screen.LEVEL_SELECT, AdPolicy.Screen.CHARACTER_SELECT, AdPolicy.Screen.WIN_SCREEN]:
		service.call("set_screen", screen)
		_check(service.call("is_banner_wanted") and SafeArea.banner_reserve_px == 150, "banner on %s" % AdPolicy.Screen.keys()[screen])
	for screen: AdPolicy.Screen in [AdPolicy.Screen.LEVEL, AdPolicy.Screen.PAUSE, AdPolicy.Screen.SETTINGS]:
		service.call("set_screen", screen)
		_check(backend.last() == "hide_banner" and SafeArea.banner_reserve_px == 0,
			"hidden on %s, no reserve" % AdPolicy.Screen.keys()[screen])
	service.free()
	SafeArea.set_banner_reserve(0, self)

func _test_interstitial_service() -> void:
	print("interstitial: pause, mute, continue")
	var backend := StandInBackend.new()
	var service: Node = _new_service(backend)
	backend.consent_finished.emit(true, false)
	backend.initialized.emit()
	var policy: AdPolicy = service.policy
	var continued: Array[int] = [0]
	var go_on := func() -> void: continued[0] += 1
	# not loaded yet: the game must not wait
	policy.record_interstitial(service.call("now_sec") - 1000.0)
	_check(not service.call("show_interstitial_then", AdPolicy.Transition.NEXT_LEVEL, go_on), "not loaded: no ad, continue at once")
	backend.interstitial_loaded.emit()
	# loaded but inside the interval
	policy.record_interstitial(service.call("now_sec"))
	_check(not service.call("show_interstitial_then", AdPolicy.Transition.NEXT_LEVEL, go_on), "inside 180 s: no ad")
	policy.record_interstitial(service.call("now_sec") - 181.0)
	_check(not service.call("show_interstitial_then", AdPolicy.Transition.RESTART, go_on), "restart after a death: no ad even when due")
	var master: int = AudioServer.get_bus_index(&"Master")
	_check(service.call("show_interstitial_then", AdPolicy.Transition.NEXT_LEVEL, go_on), "due and loaded: shown")
	_check(backend.last() == "show_interstitial" and paused and AudioServer.is_bus_mute(master), "game paused and muted while open")
	_check(continued[0] == 0, "the next scene waits for the ad")
	_check(not service.call("show_interstitial_then", AdPolicy.Transition.WIN_SCREEN, go_on), "no second ad while one is open")
	backend.interstitial_closed.emit(true)
	await process_frame
	_check(continued[0] == 1 and not paused and not AudioServer.is_bus_mute(master), "closed: unpaused, sound back, game continues")
	_check(policy.seconds_until_interstitial(service.call("now_sec")) > 179.0, "the 180 s start again")
	_check(backend.calls.count("load_interstitial") == 2, "the next one is loaded")
	# a show that fails still lets the game go on, and does not use up the interval
	backend.interstitial_loaded.emit()
	policy.record_interstitial(service.call("now_sec") - 181.0)
	_check(service.call("show_interstitial_then", AdPolicy.Transition.WIN_SCREEN, go_on), "shown before the win screen")
	backend.interstitial_closed.emit(false)
	await process_frame
	_check(continued[0] == 2 and not paused, "failed to show: the game continues anyway")
	_check(policy.can_show_interstitial(service.call("now_sec"), AdPolicy.Transition.NEXT_LEVEL), "a failed show does not count")
	service.free()

func _test_reward_service() -> void:
	print("reward only from the earned callback")
	var backend := StandInBackend.new()
	var service: Node = _new_service(backend)
	_check(not service.call("is_reward_offer_visible"), "before consent: no offer")
	backend.consent_finished.emit(true, false)
	backend.initialized.emit()
	_check(not service.call("is_reward_offer_visible"), "not loaded: no offer")
	backend.rewarded_loaded.emit()
	_check(service.call("is_reward_offer_visible") and service.call("can_watch_reward"), "loaded: button shown")
	_check(service.call("show_rewarded") and backend.last() == "show_rewarded" and paused, "shown, game paused")
	backend.rewarded_closed.emit(true)
	_check(not paused and not service.call("has_pending_bonus") and service.call("consume_bonus_hearts") == 0,
		"closed without the earned callback: nothing")
	backend.rewarded_loaded.emit()
	service.call("show_rewarded")
	backend.rewarded_closed.emit(false)
	_check(service.call("consume_bonus_hearts") == 0, "failed to show: nothing")
	backend.rewarded_loaded.emit()
	service.call("show_rewarded")
	backend.reward_earned.emit()
	backend.rewarded_closed.emit(true)
	_check(service.call("has_pending_bonus") and service.call("is_reward_offer_visible") and not service.call("can_watch_reward"),
		"earned: bonus waits, the button says so and is off")
	backend.rewarded_loaded.emit()
	_check(not service.call("show_rewarded"), "no second reward while one waits")
	_check(service.call("consume_bonus_hearts") == 1 and service.call("consume_bonus_hearts") == 0, "consumed once at level start")
	service.free()
