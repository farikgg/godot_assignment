class_name JuiceData
extends Resource
## Game-feel tuning in one place (resources/juice.tres): hit stop, particle bursts and their
## budgets, the debug FPS overlay and, in later stages, shake and post-processing. Defaults are 0
## so the numbers live only in the .tres; validate() lists what is unusable.

const PATH: String = "res://resources/juice.tres"

## A sparkle whose red exceeds both green and blue by this much reads as a telegraph.
const RED_MARGIN: float = 0.4

@export_group("Hit stop")
## Engine.time_scale while a hit stop runs (0 < scale < 1; near 0 = almost frozen).
@export var hit_stop_time_scale: float = 0.0
## Real-time seconds of the stop when the sword kills an enemy.
@export var hit_stop_enemy_kill_sec: float = 0.0
## Real-time seconds of the stop when the sword hits the boss without killing it.
@export var hit_stop_boss_hit_sec: float = 0.0
## Real-time seconds of the stop when the hero loses HP.
@export var hit_stop_hero_hurt_sec: float = 0.0
## Longest single stop a request may ask for; longer requests are clamped.
@export var hit_stop_max_sec: float = 0.0

@export_group("Particles")
## Most juice particles alive at once over all pools (sum of amount × pool for every burst).
@export var particle_total_budget: int = 0
## Pickup sparkle: particles per burst, bursts alive at once, height (m) above the pickup.
@export var pickup_amount: int = 0
@export var pickup_pool: int = 0
@export var pickup_height: float = 0.0
## Sparkle colour per pickup kind (GameEventBus.PICKUP_*); colours <= 1 and never red (telegraphs).
@export var pickup_color_coin: Color = Color(0, 0, 0, 0)
@export var pickup_color_key: Color = Color(0, 0, 0, 0)
@export var pickup_color_sword: Color = Color(0, 0, 0, 0)
@export var pickup_color_potion: Color = Color(0, 0, 0, 0)
## Enemy death puff: particles, pool, height above the enemy's origin.
@export var death_amount: int = 0
@export var death_pool: int = 0
@export var death_height: float = 0.0
## Hero landing dust: particles, pool; landings slower than the minimum (m/s) raise no dust.
@export var landing_amount: int = 0
@export var landing_pool: int = 0
@export var landing_min_impact_speed: float = 0.0
## Hero hurt flecks: particles, pool, height above the hero's origin.
@export var hurt_amount: int = 0
@export var hurt_pool: int = 0
@export var hurt_height: float = 0.0
## Win burst: particles, pool, height above the hero's origin.
@export var win_amount: int = 0
@export var win_pool: int = 0
@export var win_height: float = 0.0
## Prewarm: bursts fire this far (m) under the hero's spawn, hidden by the floor, so their
## pipelines are compiled before the first real one; they stay drawn for prewarm_frames frames.
@export var prewarm_depth: float = 0.0
@export var prewarm_frames: int = 0

@export_group("Hit flash")
## Flash strength right after a sword hit (overlay alpha, 0..1); it fades to 0 over hit_flash_sec.
@export var hit_flash_peak: float = 0.0
@export var hit_flash_sec: float = 0.0
@export var hit_flash_color: Color = Color(0, 0, 0, 0)
## Most flash allowed while a wind-up telegraph runs, so the red warning stays the main colour.
@export var hit_flash_limit_in_telegraph: float = 0.0

@export_group("Camera shake")
## Trauma (0..1) added per event; the offset grows with trauma^shake_trauma_power.
@export var shake_trauma_enemy_kill: float = 0.0
@export var shake_trauma_boss_hit: float = 0.0
@export var shake_trauma_hero_hurt: float = 0.0
## Trauma lost per real second (hit stop does not slow it).
@export var shake_decay_per_sec: float = 0.0
@export var shake_trauma_power: float = 0.0
## Largest h_offset / v_offset (m in the camera plane) at trauma 1.
@export var shake_max_offset_m: float = 0.0
## Noise speed: how many times a second the offset changes direction, roughly.
@export var shake_frequency_hz: float = 0.0

@export_group("Post-processing")
## Applied to a copy of the level's Environment while Effects are ON; OFF puts the original back.
@export var glow_intensity: float = 0.0
@export var glow_strength: float = 0.0
@export var glow_bloom: float = 0.0
## Only pixels brighter than this glow: unshaded laser / markers (<= 1) stay crisp.
@export var glow_hdr_threshold: float = 0.0
@export var adjustment_brightness: float = 0.0
@export var adjustment_contrast: float = 0.0
@export var adjustment_saturation: float = 0.0
## Environment.ToneMapper value (0 Linear, 2 Filmic) and its exposure.
@export var tonemap_mode: int = 0
@export var tonemap_exposure: float = 0.0
## Darkest the screen corners get (vignette alpha at the corners, 0..1).
@export var vignette_strength: float = 0.0
## Distance from the centre (0 centre .. 1 corner) where the darkening starts.
@export var vignette_inner_radius: float = 0.0

@export_group("FPS overlay")
## Seconds between two refreshes of the overlay text (also the averaging window).
@export var overlay_refresh_sec: float = 0.0
## Seconds a finger must rest in the top-left corner to toggle the overlay.
@export var overlay_long_press_sec: float = 0.0
## Side (UI px, 1920 × 1080 base) of the top-left square that takes the long press.
@export var overlay_corner_px: float = 0.0
## A finger that moves further than this (UI px) cancels the long press.
@export var overlay_press_slop_px: float = 0.0

static var _loaded: JuiceData

## The project's tuning, loaded once. A missing or broken file gives an empty resource with an
## error: every effect then stays off instead of the game stopping.
static func get_data() -> JuiceData:
	if _loaded != null:
		return _loaded
	var data: JuiceData = null
	if ResourceLoader.exists(PATH):
		data = load(PATH) as JuiceData
	if data == null:
		push_error("JuiceData: %s is missing or not a JuiceData, effects are off" % PATH)
		data = JuiceData.new()
	for problem in data.validate():
		push_error("JuiceData: %s" % problem)
	_loaded = data
	return _loaded

## True when the hit-stop numbers can be used; otherwise requests are ignored.
func hit_stop_ok() -> bool:
	return hit_stop_time_scale > 0.0 and hit_stop_time_scale < 1.0 and hit_stop_max_sec > 0.0

## Particles reserved by all pools (amount × pool summed).
func particle_reserved() -> int:
	return pickup_amount * pickup_pool + death_amount * death_pool + landing_amount * landing_pool \
		+ hurt_amount * hurt_pool + win_amount * win_pool

func shake_ok() -> bool:
	return shake_decay_per_sec > 0.0 and shake_trauma_power > 0.0 and shake_max_offset_m > 0.0 \
		and shake_frequency_hz > 0.0

func post_ok() -> bool:
	return glow_intensity >= 0.0 and glow_strength > 0.0 and glow_bloom >= 0.0 and glow_hdr_threshold > 0.0 \
		and adjustment_brightness > 0.0 and adjustment_contrast > 0.0 and adjustment_saturation >= 0.0 \
		and tonemap_mode >= Environment.TONE_MAPPER_LINEAR and tonemap_mode <= Environment.TONE_MAPPER_AGX \
		and tonemap_exposure > 0.0 and vignette_strength >= 0.0 and vignette_strength <= 1.0 \
		and vignette_inner_radius >= 0.0 and vignette_inner_radius < 1.0

## True when the overlay numbers can be used; otherwise the overlay stays hidden.
func overlay_ok() -> bool:
	return overlay_refresh_sec > 0.0 and overlay_long_press_sec > 0.0 and overlay_corner_px > 0.0 \
		and overlay_press_slop_px >= 0.0

## Human-readable problems; empty when everything is usable.
## Sparkle colour of a pickup kind; an unknown kind gets the coin colour.
func pickup_color(kind: StringName) -> Color:
	match kind:
		GameEventBus.PICKUP_KEY:
			return pickup_color_key
		GameEventBus.PICKUP_SWORD:
			return pickup_color_sword
		GameEventBus.PICKUP_POTION:
			return pickup_color_potion
	return pickup_color_coin

## A sparkle colour that is visible, has no channel above 1 and does not read as telegraph red.
static func pickup_color_ok(color: Color) -> bool:
	var top: float = maxf(color.r, maxf(color.g, color.b))
	return color.a > 0.0 and top <= 1.0 and top > 0.0 and color.r - maxf(color.g, color.b) < RED_MARGIN

func validate() -> Array[String]:
	var problems: Array[String] = []
	if not hit_stop_ok():
		problems.append("hit_stop_time_scale must be in (0, 1) and hit_stop_max_sec > 0")
	for field in [&"hit_stop_enemy_kill_sec", &"hit_stop_boss_hit_sec", &"hit_stop_hero_hurt_sec"]:
		var value: float = get(field)
		if value < 0.0 or value > hit_stop_max_sec:
			problems.append("%s = %s must be in [0, hit_stop_max_sec]" % [field, value])
	for field in [&"pickup_amount", &"pickup_pool", &"death_amount", &"death_pool", &"landing_amount",
			&"landing_pool", &"hurt_amount", &"hurt_pool", &"win_amount", &"win_pool", &"prewarm_frames"]:
		if int(get(field)) <= 0:
			problems.append("%s must be > 0" % field)
	if particle_total_budget <= 0 or particle_reserved() > particle_total_budget:
		problems.append("pools reserve %d particles, particle_total_budget is %d" % [particle_reserved(), particle_total_budget])
	for field in [&"pickup_color_coin", &"pickup_color_key", &"pickup_color_sword", &"pickup_color_potion"]:
		if not pickup_color_ok(get(field)):
			problems.append("%s must be visible, <= 1 and not red" % field)
	if landing_min_impact_speed < 0.0 or prewarm_depth <= 0.0:
		problems.append("landing_min_impact_speed must be >= 0 and prewarm_depth > 0")
	if hit_flash_peak <= 0.0 or hit_flash_peak > 1.0 or hit_flash_sec <= 0.0:
		problems.append("hit_flash_peak must be in (0, 1] and hit_flash_sec > 0")
	if hit_flash_limit_in_telegraph < 0.0 or hit_flash_limit_in_telegraph >= hit_flash_peak:
		problems.append("hit_flash_limit_in_telegraph must be in [0, hit_flash_peak)")
	for field in [&"shake_trauma_enemy_kill", &"shake_trauma_boss_hit", &"shake_trauma_hero_hurt"]:
		if float(get(field)) < 0.0 or float(get(field)) > 1.0:
			problems.append("%s must be in [0, 1]" % field)
	if not shake_ok():
		problems.append("shake_decay_per_sec, shake_trauma_power, shake_max_offset_m and shake_frequency_hz must be > 0")
	if not post_ok():
		problems.append("glow / adjustment / tonemap / vignette values out of range")
	if not overlay_ok():
		problems.append("overlay_* values must be > 0 (slop >= 0)")
	return problems
