class_name ChapterTheme
extends RefCounted
## Builds and caches chapter-specific Theme overrides for Chapter 2 (Forest) and
## Chapter 3 (Castle), leaving Chapter 1 (Dungeon) on the default project ui_theme.tres.

const CHAPTER_ASSETS: Dictionary = {
	2: {
		"button": "res://assets/ui_gen/forest_button.png",
		"frame_small": "res://assets/ui_gen/forest_frame_small.png",
		"frame_large": "res://assets/ui_gen/forest_frame_large.png",
		"accent": Color(0.55, 0.92, 0.56, 1.0),
		"tex_margin_large": 82.0,
		"tex_margin_small": 41.0,
		"margin_h": 104.0,
		"margin_v": 96.0,
	},
	3: {
		"button": "res://assets/ui_gen/castle_button.png",
		"frame_small": "res://assets/ui_gen/castle_frame_small.png",
		"frame_large": "res://assets/ui_gen/castle_frame_large.png",
		"accent": Color(0.95, 0.78, 0.30, 1.0),
		"tex_margin_large": 76.0,
		"tex_margin_small": 38.0,
		"margin_h": 96.0,
		"margin_v": 88.0,
	},
}

const BG_PATHS: Dictionary = {
	1: "res://assets/ui_gen/bg_menu.jpg",
	2: "res://assets/ui_gen/bg_forest.jpg",
	3: "res://assets/ui_gen/bg_castle.jpg",
}

static var _cache: Dictionary = {}
static var _bg_cache: Dictionary = {}

## Returns the background artwork texture for `chapter` (1 = Dungeon, 2 = Forest, 3 = Castle).
static func bg_texture(chapter: int) -> Texture2D:
	var key: int = chapter if BG_PATHS.has(chapter) else 1
	if _bg_cache.has(key):
		return _bg_cache[key] as Texture2D
	var path: String = BG_PATHS[key]
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex != null:
		_bg_cache[key] = tex
	return tex

## Returns a Theme for `chapter` (2 = Forest, 3 = Castle), or null for Chapter 1 (Dungeon).
static func get_theme(chapter: int) -> Theme:
	if not CHAPTER_ASSETS.has(chapter):
		return null
	if _cache.has(chapter):
		return _cache[chapter] as Theme
	var spec: Dictionary = CHAPTER_ASSETS[chapter]
	var tex_btn: Texture2D = load(spec["button"]) as Texture2D if ResourceLoader.exists(spec["button"]) else null
	var tex_small: Texture2D = load(spec["frame_small"]) as Texture2D if ResourceLoader.exists(spec["frame_small"]) else null
	var tex_large: Texture2D = load(spec["frame_large"]) as Texture2D if ResourceLoader.exists(spec["frame_large"]) else null
	if tex_btn == null or tex_small == null or tex_large == null:
		return null

	var theme := Theme.new()
	var t_large: float = spec.get("tex_margin_large", 68.0)
	var t_small: float = spec.get("tex_margin_small", 34.0)
	var m_h: float = spec.get("margin_h", 84.0)
	var m_v: float = spec.get("margin_v", 84.0)
	var panel_large := _make_frame_style(tex_large, m_h, m_v, t_large)
	theme.set_stylebox(&"panel", &"PanelContainer", panel_large)

	var panel_small := _make_frame_style(tex_small, 42.0, 38.0, t_small)
	theme.set_type_variation(&"HudPanel", &"PanelContainer")
	theme.set_stylebox(&"panel", &"HudPanel", panel_small)

	theme.set_stylebox(&"normal", &"Button", _make_button_style(tex_btn, 10.0, Color(1.0, 1.0, 1.0, 1.0)))
	theme.set_stylebox(&"hover", &"Button", _make_button_style(tex_btn, 10.0, Color(1.12, 1.12, 1.2, 1.0)))
	theme.set_stylebox(&"pressed", &"Button", _make_button_style(tex_btn, 13.0, Color(0.82, 0.82, 0.9, 1.0)))
	theme.set_stylebox(&"disabled", &"Button", _make_button_style(tex_btn, 10.0, Color(0.6, 0.6, 0.65, 1.0)))

	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = spec["accent"] as Color
	focus.set_corner_radius_all(14)
	theme.set_stylebox(&"focus", &"Button", focus)

	_cache[chapter] = theme
	return theme

static func title_color(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.66, 0.96, 0.62, 1.0)
		3:
			return Color(0.98, 0.82, 0.36, 1.0)
		_:
			return Color(0.91, 0.914, 0.96, 1.0)

static func ready_color(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.45, 0.98, 0.68, 1.0)
		3:
			return Color(1.0, 0.84, 0.35, 1.0)
		_:
			return Color(0.45, 0.96, 0.72, 1.0)

static func dim_color(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.04, 0.10, 0.06, 0.65)
		3:
			return Color(0.12, 0.05, 0.10, 0.65)
		_:
			return Color(0.0784314, 0.0823529, 0.137255, 0.65)

static func boss_track_color(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.09, 0.18, 0.11, 1.0)
		3:
			return Color(0.20, 0.10, 0.18, 1.0)
		_:
			return Color(0.145098, 0.14902, 0.227451, 1.0)

static func boss_fill_color(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.24, 0.78, 0.34, 1.0)
		3:
			return Color(0.84, 0.20, 0.32, 1.0)
		_:
			return Color(0.78, 0.16, 0.12, 1.0)

static func boss_border_color(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.05, 0.10, 0.06, 1.0)
		3:
			return Color(0.12, 0.05, 0.10, 1.0)
		_:
			return Color(0.07, 0.07, 0.12, 1.0)

static func win_bg_tint(chapter: int) -> Color:
	match chapter:
		2:
			return Color(0.76, 1.02, 0.80, 1.0)
		3:
			return Color(1.02, 0.82, 0.86, 1.0)
		_:
			return Color(1.0, 1.0, 1.0, 1.0)

static func _make_frame_style(tex: Texture2D, margin_h: float, margin_v: float, tex_margin: float) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	box.texture_margin_left = tex_margin
	box.texture_margin_top = tex_margin
	box.texture_margin_right = tex_margin
	box.texture_margin_bottom = tex_margin
	return box

static func _make_button_style(tex: Texture2D, top_margin: float, mod: Color) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.content_margin_left = 48.0
	box.content_margin_top = top_margin
	box.content_margin_right = 48.0
	box.content_margin_bottom = 10.0
	box.texture_margin_left = 48.0
	box.texture_margin_top = 30.0
	box.texture_margin_right = 48.0
	box.texture_margin_bottom = 30.0
	box.modulate_color = mod
	return box
