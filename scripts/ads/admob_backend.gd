extends RefCounted
## The only script that touches the poingstudios AdMob plugin (addons/admob, v5.1.0). AdService
## load()s it only on Android when the native PoingGodotAdMob singleton exists: merely loading a
## plugin class runs its lookup, and in the editor that lookup hands out mock ads, which the game
## must never show. AdService talks to it through these signals and methods only.
##
## Order (Google's UMP guidance): consent info update at every launch -> consent form if required ->
## ads only when the consent status is OBTAINED or NOT_REQUIRED (what canRequestAds() reports; the
## plugin has no can_request_ads()) -> MobileAds.initialize -> loads.

signal consent_finished(can_request_ads: bool, privacy_options_required: bool)
signal initialized
signal banner_loaded(height_px: int)
signal banner_failed
signal interstitial_loaded
signal interstitial_failed_to_load
## shown: false when the ad could not be shown at all.
signal interstitial_closed(shown: bool)
signal rewarded_loaded
signal rewarded_failed_to_load
## Only from the plugin's on_user_earned_reward callback.
signal reward_earned
signal rewarded_closed(shown: bool)
signal privacy_options_closed

var _config: AdConfig
var _banner: AdView
var _interstitial: InterstitialAd
var _rewarded: RewardedAd
var _consent_form_shown: bool = false

func start(config: AdConfig) -> void:
	_config = config
	var params := ConsentRequestParameters.new()
	params.tag_for_under_age_of_consent = false
	UserMessagingPlatform.consent_information.update(params, _on_consent_updated, _on_consent_update_failed)

# --- consent -------------------------------------------------------------------------------------

func _on_consent_updated() -> void:
	var info: ConsentInformation = UserMessagingPlatform.consent_information
	if info.get_is_consent_form_available() and info.get_consent_status() == ConsentInformation.ConsentStatus.REQUIRED:
		UserMessagingPlatform.load_consent_form(_on_consent_form_loaded, _on_consent_form_failed)
	else:
		_finish_consent()

# no fresh info (offline): a status from an earlier launch may still allow ads
func _on_consent_update_failed(error: FormError) -> void:
	push_warning("AdMob: consent info update failed: %s" % (error.message if error else "?"))
	_finish_consent()

func _on_consent_form_loaded(form: ConsentForm) -> void:
	_consent_form_shown = true
	form.show(_on_consent_form_dismissed)

func _on_consent_form_failed(error: FormError) -> void:
	push_warning("AdMob: consent form failed to load: %s" % (error.message if error else "?"))
	_finish_consent()

func _on_consent_form_dismissed(error: FormError) -> void:
	if error != null:
		push_warning("AdMob: consent form: %s" % error.message)
	_finish_consent()

func can_request_ads() -> bool:
	var status: int = UserMessagingPlatform.consent_information.get_consent_status()
	return status == ConsentInformation.ConsentStatus.OBTAINED or status == ConsentInformation.ConsentStatus.NOT_REQUIRED

func privacy_options_required() -> bool:
	return UserMessagingPlatform.consent_information.get_privacy_options_requirement_status() \
		== ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED

func _finish_consent() -> void:
	var allowed: bool = can_request_ads()
	consent_finished.emit(allowed, privacy_options_required())
	if not allowed:
		return
	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = func(_status: InitializationStatus) -> void: initialized.emit()
	MobileAds.initialize(listener)

## The UMP privacy options form (Settings shows the entry only when it is required).
func show_privacy_options() -> void:
	UserMessagingPlatform.show_privacy_options_form(func(_error: FormError) -> void: privacy_options_closed.emit())

# --- banner --------------------------------------------------------------------------------------

## Loads the bottom banner once (anchored adaptive, full width); later calls just show it.
func show_banner() -> void:
	if _banner != null:
		_banner.show()
		return
	var size: AdSize = AdSize.get_current_orientation_anchored_adaptive_banner_ad_size(AdSize.FULL_WIDTH)
	_banner = AdView.new(_config.android_banner_unit, size, AdPosition.BOTTOM)
	var listener := AdListener.new()
	listener.on_ad_loaded = func() -> void: banner_loaded.emit(banner_height_px())
	listener.on_ad_failed_to_load = func(_error: LoadAdError) -> void:
		_banner.destroy()
		_banner = null
		banner_failed.emit()
	_banner.ad_listener = listener
	_banner.load_ad(AdRequest.new())

func hide_banner() -> void:
	if _banner != null:
		_banner.hide()

func banner_height_px() -> int:
	return maxi(_banner.get_height_in_pixels(), 0) if _banner != null else 0

# --- interstitial --------------------------------------------------------------------------------

func load_interstitial() -> void:
	var callback := InterstitialAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: InterstitialAd) -> void:
		_interstitial = ad
		var content := FullScreenContentCallback.new()
		content.on_ad_dismissed_full_screen_content = func() -> void: _close_interstitial(true)
		content.on_ad_failed_to_show_full_screen_content = func(_error: AdError) -> void: _close_interstitial(false)
		ad.full_screen_content_callback = content
		interstitial_loaded.emit()
	callback.on_ad_failed_to_load = func(_error: LoadAdError) -> void: interstitial_failed_to_load.emit()
	InterstitialAdLoader.new().load(_config.android_interstitial_unit, AdRequest.new(), callback)

func show_interstitial() -> void:
	if _interstitial == null:
		interstitial_closed.emit(false)
		return
	_interstitial.show()

func _close_interstitial(shown: bool) -> void:
	if _interstitial != null:
		_interstitial.destroy()
		_interstitial = null
	interstitial_closed.emit(shown)

# --- rewarded ------------------------------------------------------------------------------------

func load_rewarded() -> void:
	var callback := RewardedAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: RewardedAd) -> void:
		_rewarded = ad
		var content := FullScreenContentCallback.new()
		content.on_ad_dismissed_full_screen_content = func() -> void: _close_rewarded(true)
		content.on_ad_failed_to_show_full_screen_content = func(_error: AdError) -> void: _close_rewarded(false)
		ad.full_screen_content_callback = content
		rewarded_loaded.emit()
	callback.on_ad_failed_to_load = func(_error: LoadAdError) -> void: rewarded_failed_to_load.emit()
	RewardedAdLoader.new().load(_config.android_rewarded_unit, AdRequest.new(), callback)

func show_rewarded() -> void:
	if _rewarded == null:
		rewarded_closed.emit(false)
		return
	var listener := OnUserEarnedRewardListener.new()
	listener.on_user_earned_reward = func(_item: RewardedItem) -> void: reward_earned.emit()
	_rewarded.show(listener)

func _close_rewarded(shown: bool) -> void:
	if _rewarded != null:
		_rewarded.destroy()
		_rewarded = null
	rewarded_closed.emit(shown)
