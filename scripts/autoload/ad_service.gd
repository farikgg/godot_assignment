extends Node
## Autoload AdService: the game's only door to ads. Rules come from AdPolicy, ids and numbers from
## resources/ads/ad_config.tres, the plugin calls from scripts/ads/admob_backend.gd.
##
## Ads exist only on Android with the native AdMob plugin in the build. Everywhere else (desktop,
## editor, headless tests) there is no backend: is_available() is false, no banner, no interstitial,
## the reward button stays hidden; nothing pretends to be an ad.
##
## Screens call set_screen() (banner only on menus); GameFlow calls show_interstitial_then() on the
## way to the next level or the win screen; the reward buttons call show_rewarded(); Player takes the
## bonus with consume_bonus_hearts() when a level starts.

## is_available() changed (consent allows ads and the SDK is initialized).
signal availability_changed(available: bool)
## The reward offer changed: loaded, shown, earned, consumed.
signal reward_state_changed
## Whether Settings must show the privacy options entry (UMP).
signal privacy_options_changed(required: bool)

const CONFIG_PATH: String = "res://resources/ads/ad_config.tres"
const BACKEND_PATH: String = "res://scripts/ads/admob_backend.gd"
## Registered by the plugin's Android library; absent on desktop and in the editor.
const NATIVE_SINGLETON: String = "PoingGodotAdMob"
const MASTER_BUS: StringName = &"Master"

var config: AdConfig
var policy: AdPolicy

var _backend: Object = null
var _available: bool = false
var _privacy_required: bool = false
var _screen: AdPolicy.Screen = AdPolicy.Screen.MAIN_MENU
var _banner_wanted: bool = false
var _banner_height_px: int = 0
var _interstitial_ready: bool = false
var _interstitial_loading: bool = false
var _rewarded_ready: bool = false
var _rewarded_loading: bool = false
## A full-screen ad is open: the game is paused and muted under it.
var _ad_open: bool = false
var _after_interstitial: Callable = Callable()
var _was_paused: bool = false
var _was_muted: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	config = load(CONFIG_PATH) as AdConfig
	if config == null:
		push_error("AdService: %s is missing or not an AdConfig; ads off" % CONFIG_PATH)
		config = AdConfig.new()
		policy = AdPolicy.new()
		return
	for problem in config.validate():
		push_error("AdService: ad config: %s" % problem)
	policy = AdPolicy.new(AdPolicy.effective_interval(config.interstitial_interval_sec,
		config.debug_interstitial_interval_sec, OS.is_debug_build()), config.reward_bonus_hearts)
	if native_ads_present():
		attach_backend(load(BACKEND_PATH).new())

## True only in an Android build that carries the AdMob plugin.
static func native_ads_present() -> bool:
	return OS.get_name() == "Android" and Engine.has_singleton(NATIVE_SINGLETON)

## Connects a backend and starts consent + initialization. The game attaches AdMobBackend only;
## tests attach a stand-in to drive the callbacks.
func attach_backend(backend: Object) -> void:
	_backend = backend
	_backend.connect("consent_finished", _on_consent_finished)
	_backend.connect("initialized", _on_initialized)
	_backend.connect("banner_loaded", _on_banner_loaded)
	_backend.connect("banner_failed", _on_banner_failed)
	_backend.connect("interstitial_loaded", _on_interstitial_loaded)
	_backend.connect("interstitial_failed_to_load", _on_interstitial_failed_to_load)
	_backend.connect("interstitial_closed", _on_interstitial_closed)
	_backend.connect("rewarded_loaded", _on_rewarded_loaded)
	_backend.connect("rewarded_failed_to_load", _on_rewarded_failed_to_load)
	_backend.connect("reward_earned", _on_reward_earned)
	_backend.connect("rewarded_closed", _on_rewarded_closed)
	_backend.call("start", config)

## Monotonic seconds since the engine started (the app start of AdPolicy).
func now_sec() -> float:
	return Time.get_ticks_usec() / 1_000_000.0

func is_available() -> bool:
	return _available

func is_ad_open() -> bool:
	return _ad_open

# --- privacy -------------------------------------------------------------------------------------

func privacy_options_required() -> bool:
	return _privacy_required

func show_privacy_options() -> void:
	if _backend != null and _privacy_required:
		_backend.call("show_privacy_options")

func _on_consent_finished(can_request_ads: bool, privacy_required: bool) -> void:
	_privacy_required = privacy_required
	privacy_options_changed.emit(privacy_required)
	if not can_request_ads:
		_set_available(false)

func _on_initialized() -> void:
	_set_available(true)
	_load_interstitial()
	_load_rewarded()
	_update_banner()

func _set_available(value: bool) -> void:
	if _available == value:
		return
	_available = value
	availability_changed.emit(value)
	reward_state_changed.emit()

# --- banner --------------------------------------------------------------------------------------

## The screen in front of the player; the banner follows AdPolicy.banner_allowed().
func set_screen(screen: AdPolicy.Screen) -> void:
	_screen = screen
	_update_banner()
	# a load that failed earlier gets another try whenever the screen changes
	_load_interstitial()
	_load_rewarded()

func current_screen() -> AdPolicy.Screen:
	return _screen

func is_banner_wanted() -> bool:
	return _banner_wanted

func _update_banner() -> void:
	_banner_wanted = _available and not _ad_open and AdPolicy.banner_allowed(_screen)
	if _backend != null and _available:
		if _banner_wanted:
			_backend.call("show_banner")
		else:
			_backend.call("hide_banner")
	_apply_banner_reserve()

func _on_banner_loaded(height_px: int) -> void:
	_banner_height_px = height_px
	if not _banner_wanted and _backend != null:
		_backend.call("hide_banner")
	_apply_banner_reserve()

func _on_banner_failed() -> void:
	_banner_height_px = 0
	_apply_banner_reserve()

# menus lay out above the banner instead of under it
func _apply_banner_reserve() -> void:
	SafeArea.set_banner_reserve(_banner_height_px if _banner_wanted else 0, get_tree())

# --- interstitial --------------------------------------------------------------------------------

## Shows an interstitial before `transition` when AdPolicy allows it and one is loaded; the game is
## paused and muted until it closes, then `continue_with` runs. Returns false (and runs nothing)
## when no ad is shown: the caller continues at once. A failed show also runs `continue_with`.
func show_interstitial_then(transition: AdPolicy.Transition, continue_with: Callable) -> bool:
	if _ad_open or not _available or not _interstitial_ready \
			or not policy.can_show_interstitial(now_sec(), transition):
		_load_interstitial()
		return false
	_interstitial_ready = false
	_after_interstitial = continue_with
	_open_ad()
	_backend.call("show_interstitial")
	return true

func _load_interstitial() -> void:
	if _backend == null or not _available or _interstitial_ready or _interstitial_loading:
		return
	_interstitial_loading = true
	_backend.call("load_interstitial")

func _on_interstitial_loaded() -> void:
	_interstitial_loading = false
	_interstitial_ready = true

func _on_interstitial_failed_to_load() -> void:
	_interstitial_loading = false

func _on_interstitial_closed(shown: bool) -> void:
	if shown:
		policy.record_interstitial(now_sec())
	_close_ad()
	var next: Callable = _after_interstitial
	_after_interstitial = Callable()
	_load_interstitial()
	if next.is_valid():
		next.call_deferred()

# --- rewarded ------------------------------------------------------------------------------------

## The reward button is shown only when this is true: ads work here and an ad is loaded, or the
## bonus is already waiting (the button then says so and is disabled).
func is_reward_offer_visible() -> bool:
	return _available and (_rewarded_ready or policy.has_pending_bonus())

func can_watch_reward() -> bool:
	return _available and _rewarded_ready and not _ad_open and policy.can_offer_reward()

func has_pending_bonus() -> bool:
	return policy.has_pending_bonus()

## Shows the rewarded ad; the bonus is granted only by the earned-reward callback. False when it
## cannot be shown now.
func show_rewarded() -> bool:
	if not can_watch_reward():
		return false
	_rewarded_ready = false
	_open_ad()
	_backend.call("show_rewarded")
	reward_state_changed.emit()
	return true

## Extra max hearts for the level starting now; one-shot (Player calls it before Health.setup()).
func consume_bonus_hearts() -> int:
	var hearts: int = policy.consume_bonus_hearts()
	if hearts > 0:
		reward_state_changed.emit()
	return hearts

func _load_rewarded() -> void:
	if _backend == null or not _available or _rewarded_ready or _rewarded_loading:
		return
	_rewarded_loading = true
	_backend.call("load_rewarded")

func _on_rewarded_loaded() -> void:
	_rewarded_loading = false
	_rewarded_ready = true
	reward_state_changed.emit()

func _on_rewarded_failed_to_load() -> void:
	_rewarded_loading = false
	reward_state_changed.emit()

func _on_reward_earned() -> void:
	policy.grant_reward()
	reward_state_changed.emit()

# closing without the earned callback (skipped, failed) grants nothing
func _on_rewarded_closed(_shown: bool) -> void:
	_close_ad()
	_load_rewarded()
	reward_state_changed.emit()

# --- full-screen ads pause the game ---------------------------------------------------------------

func _open_ad() -> void:
	_ad_open = true
	HitStop.restore()
	_was_paused = get_tree().paused
	get_tree().paused = true
	var bus: int = AudioServer.get_bus_index(MASTER_BUS)
	_was_muted = AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, true)
	_update_banner()

func _close_ad() -> void:
	if not _ad_open:
		return
	_ad_open = false
	get_tree().paused = _was_paused
	AudioServer.set_bus_mute(AudioServer.get_bus_index(MASTER_BUS), _was_muted)
	_update_banner()
