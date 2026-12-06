class_name AdPolicy
extends RefCounted
## When ads may appear: pure rules, no plugin, no scene tree, no clock of its own (the caller passes
## monotonic seconds since app start), so tests/test_ads.gd can check every edge.
## - interstitial: only on the way to the next level or to the win screen, never on a restart after
##   a death or on the way to the menu, and only when interval_sec have passed since app start and
##   since the last interstitial;
## - banner: only on menu screens, never in a level or the pause menu;
## - reward: one bonus at a time, granted only by the earned-reward callback, consumed once.

## Where the game is going when an interstitial could be shown.
enum Transition { NEXT_LEVEL, WIN_SCREEN, RESTART, MENU }
## What the player is looking at (decides the banner).
enum Screen { MAIN_MENU, LEVEL_SELECT, CHARACTER_SELECT, SETTINGS, WIN_SCREEN, LEVEL, PAUSE }

## The release floor for the interstitial interval; only a debug build can go lower.
const MIN_INTERVAL_SEC: float = 180.0
const INTERSTITIAL_TRANSITIONS: Array[Transition] = [Transition.NEXT_LEVEL, Transition.WIN_SCREEN]
const BANNER_SCREENS: Array[Screen] = [Screen.MAIN_MENU, Screen.LEVEL_SELECT, Screen.CHARACTER_SELECT,
	Screen.WIN_SCREEN]

var interval_sec: float = MIN_INTERVAL_SEC
var bonus_hearts: int = 1
## App start counts as the last interstitial: the first one comes interval_sec after launch.
var _last_interstitial_sec: float = 0.0
var _bonus_pending: bool = false

## The interval in force: `config_sec` (never below MIN_INTERVAL_SEC), or in a debug build only the
## debug override when it is >= 0. A release build cannot reach the override.
static func effective_interval(config_sec: float, debug_override_sec: float, is_debug_build: bool) -> float:
	if is_debug_build and debug_override_sec >= 0.0:
		return debug_override_sec
	return maxf(config_sec, MIN_INTERVAL_SEC)

func _init(p_interval_sec: float = MIN_INTERVAL_SEC, p_bonus_hearts: int = 1) -> void:
	interval_sec = p_interval_sec
	bonus_hearts = maxi(p_bonus_hearts, 1)

# --- interstitial ------------------------------------------------------------------------------

func can_show_interstitial(now_sec: float, transition: Transition) -> bool:
	return INTERSTITIAL_TRANSITIONS.has(transition) and seconds_until_interstitial(now_sec) <= 0.0

## Seconds left before the interval allows the next interstitial (0 or less = allowed).
func seconds_until_interstitial(now_sec: float) -> float:
	return _last_interstitial_sec + interval_sec - now_sec

## An interstitial was shown at `now_sec`: the interval starts again.
func record_interstitial(now_sec: float) -> void:
	_last_interstitial_sec = now_sec

# --- banner ------------------------------------------------------------------------------------

static func banner_allowed(screen: Screen) -> bool:
	return BANNER_SCREENS.has(screen)

# --- reward ------------------------------------------------------------------------------------

## The offer is shown only while no bonus is waiting (a second one would be wasted).
func can_offer_reward() -> bool:
	return not _bonus_pending

## Only the earned-reward callback calls this. Granting again before the bonus is used changes nothing.
func grant_reward() -> void:
	_bonus_pending = true

func has_pending_bonus() -> bool:
	return _bonus_pending

## Extra max hearts for the level that starts now: bonus_hearts once, then 0 until the next reward.
func consume_bonus_hearts() -> int:
	if not _bonus_pending:
		return 0
	_bonus_pending = false
	return bonus_hearts
