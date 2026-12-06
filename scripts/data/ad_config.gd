class_name AdConfig
extends Resource
## Every AdMob id and ad number of the game (resources/ads/ad_config.tres); nothing else holds them.
## The ids are Google's official sample ids for Android (developers.google.com/admob/android/test-ads,
## the same ones the poingstudios plugin samples use); they only ever serve test ads. Swap them for
## real ids only together with the release that should earn money.
##
## The app id must also be what the plugin writes into AndroidManifest.xml: project setting
## admob/general/android/app_id, or the plugin's default when the setting is absent
## (tests/test_ads.gd checks both).

## The publisher part of Google's sample ids; validate() warns about any other id.
const SAMPLE_PUBLISHER: String = "ca-app-pub-3940256099942544"

@export var android_app_id: String
@export var android_banner_unit: String
@export var android_interstitial_unit: String
@export var android_rewarded_unit: String

## Minimum time between interstitials, counted from app start (AdPolicy never goes below 180 s).
@export var interstitial_interval_sec: float = 180.0
## Debug builds only: a shorter interval for trying the flow on a phone; < 0 = off.
## AdPolicy.effective_interval() ignores it in a release build.
@export var debug_interstitial_interval_sec: float = -1.0
## Extra max hearts the rewarded ad gives for the next level.
@export var reward_bonus_hearts: int = 1

## Problems as text; empty when the config is usable.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for pair in [["android_app_id", android_app_id, "~"], ["android_banner_unit", android_banner_unit, "/"],
			["android_interstitial_unit", android_interstitial_unit, "/"],
			["android_rewarded_unit", android_rewarded_unit, "/"]]:
		var id: String = pair[1]
		if not id.begins_with("ca-app-pub-") or not id.contains(pair[2]):
			problems.append("%s '%s' is not an AdMob id" % [pair[0], id])
	if interstitial_interval_sec < AdPolicy.MIN_INTERVAL_SEC:
		problems.append("interstitial_interval_sec %.0f is below %.0f" % [interstitial_interval_sec, AdPolicy.MIN_INTERVAL_SEC])
	if reward_bonus_hearts < 1:
		problems.append("reward_bonus_hearts must be at least 1")
	return problems

func uses_sample_ids() -> bool:
	for id in [android_app_id, android_banner_unit, android_interstitial_unit, android_rewarded_unit]:
		if not (id as String).begins_with(SAMPLE_PUBLISHER):
			return false
	return true
