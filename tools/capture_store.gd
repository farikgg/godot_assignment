extends SceneTree
## Google Play store art from the game's own assets, with a window (not --headless):
##   Godot --path . --rendering-method mobile -s res://tools/capture_store.gd -- --out=<abs>/docs/store
## Writes into --out:
##   icon_512.png             512 × 512, the hero with the sword and gold (Kenney CC0 models) over
##                            the menu background (assets/ui_gen/bg_menu.jpg)
##   feature_graphic.png      1024 × 500, the title sign, the hero and the boss with a fireball
##   screenshots/<lang>_<n>_<screen>.jpg   1920 × 1080 (16:9) of the running game for en / ru / kk:
##                            main menu, hero select, level select, level 1, boss fight
## Uses a throwaway save (levels 1-2 played, so the boss level is open); the player's save is
## untouched. The DevicePreview safe-area overlay is hidden in the screenshots.

const OUT_ARG: String = "--out="
const ONLY_ARG: String = "--only="  # art | shots (default: both)
const TEST_SAVE: String = "user://test_capture_store.json"
const LANGUAGES: Array[String] = ["en", "ru", "kk"]
const SHOT_PRESET: String = "phone_16_9"
const SHOT_SIZE: Vector2i = Vector2i(1920, 1080)
const JPG_QUALITY: float = 0.9
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const PLAYER_NAME: String = "Delver"

const BG: Texture2D = preload("res://assets/ui_gen/bg_menu.jpg")
const SIGN: Texture2D = preload("res://assets/ui_gen/sign.png")
const FONT: Font = preload("res://assets/fonts/Rubik-Bold.ttf")
const HERO_MODEL: PackedScene = preload("res://assets/Characters/character-female-a.glb")
const BOSS_MODEL: PackedScene = preload("res://assets/Enemies/character-orc.glb")
const SKELETON_MODEL: PackedScene = preload("res://assets/Enemies/character-skeleton.glb")
const SWORD_MODEL: PackedScene = preload("res://assets/Map/weapon-sword.glb")
const COIN_MODEL: PackedScene = preload("res://assets/Map/coin.glb")
const FIREBALL_SCENE: PackedScene = preload("res://scenes/projectiles/fireball.tscn")
const SWORD_SCENE: PackedScene = preload("res://scenes/weapons/sword.tscn")
const TITLE: String = "Dungeon Delver"
const SETTLE_FRAMES: int = 12

var _out: String = ""
var _only: String = ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(OUT_ARG):
			_out = arg.trim_prefix(OUT_ARG)
		elif arg.begins_with(ONLY_ARG):
			_only = arg.trim_prefix(ONLY_ARG)
	if _out.is_empty() or not _out.is_absolute_path():
		printerr("capture_store: give --out=<absolute dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out.path_join("screenshots"))
	if _only != "shots":
		await _make_icon()
		await _make_feature_graphic()
	if _only != "art":
		await _make_screenshots()
	root.get_node("MusicPlayer").call("stop_all")
	if current_scene != null:
		current_scene.queue_free()
	await create_timer(0.3).timeout
	quit(0)

func _settle(frames: int = SETTLE_FRAMES) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw

# --- art: a 2D composition over a transparent 3D stage ---------------------------------------------

## A SubViewport of `size`: background picture, darkening, the 3D stage on top, then `overlay`.
func _canvas(size: Vector2i) -> SubViewport:
	var canvas := SubViewport.new()
	canvas.size = size
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var bg := TextureRect.new()
	bg.texture = BG
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.size = Vector2(size)
	canvas.add_child(bg)
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.02, 0.02, 0.06, 0.15))
	gradient.set_color(1, Color(0.02, 0.02, 0.06, 0.75))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.45)
	tex.fill_to = Vector2(1.05, 1.05)
	shade.texture = tex
	shade.size = Vector2(size)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	canvas.add_child(shade)
	root.add_child(canvas)
	return canvas

## A transparent 3D SubViewport of `size` shown over the canvas, with its own world and lights.
func _stage(canvas: SubViewport, size: Vector2i) -> SubViewport:
	var stage := SubViewport.new()
	stage.size = size
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.9)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_hdr_threshold = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.7)
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	key.shadow_enabled = true
	stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.45, 0.55, 1.0)
	rim.light_energy = 1.2
	rim.rotation_degrees = Vector3(-20.0, 160.0, 0.0)
	stage.add_child(rim)
	canvas.add_child(stage)
	var view := TextureRect.new()
	view.texture = stage.get_texture()
	view.size = Vector2(canvas.size)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	canvas.add_child(view)
	return stage

func _camera(stage: SubViewport, at: Vector3, look: Vector3, fov: float) -> void:
	var camera := Camera3D.new()
	camera.fov = fov
	stage.add_child(camera)
	camera.look_at_from_position(at, look, Vector3.UP)
	camera.make_current()

## Model instance with an animation frozen at `phase` (0..1 of the clip), if it has that clip.
func _model(stage: Node, scene: PackedScene, at: Vector3, yaw: float, scale: float = 1.0,
		clip: String = "", phase: float = 0.0) -> Node3D:
	var model: Node3D = scene.instantiate() as Node3D
	stage.add_child(model)
	model.position = at
	model.rotation_degrees.y = yaw
	model.scale = Vector3.ONE * scale
	var anim: AnimationPlayer = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null and clip != "" and anim.has_animation(clip):
		anim.play(clip)
		anim.seek(anim.get_animation(clip).length * phase, true)
		anim.pause()
	return model

func _title(canvas: SubViewport, rect: Rect2, font_size: int) -> void:
	var sign := TextureRect.new()
	sign.texture = SIGN
	sign.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sign.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sign.position = rect.position
	sign.size = rect.size
	canvas.add_child(sign)
	var label := Label.new()
	label.text = TITLE
	label.add_theme_font_override(&"font", FONT)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.82))
	label.add_theme_color_override(&"font_outline_color", Color(0.25, 0.1, 0.03))
	label.add_theme_constant_override(&"outline_size", maxi(font_size / 6, 4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position
	label.size = rect.size
	canvas.add_child(label)

func _save_png(canvas: SubViewport, file: String) -> void:
	await _settle()
	var image: Image = canvas.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	# Play wants an opaque icon / graphic: flatten any alpha onto the picture
	for y in image.get_height():
		for x in image.get_width():
			var c: Color = image.get_pixel(x, y)
			if c.a < 1.0:
				image.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	image.convert(Image.FORMAT_RGB8)
	var path: String = _out.path_join(file)
	image.save_png(path)
	print("capture_store: %s (%d × %d)" % [path, image.get_width(), image.get_height()])
	canvas.queue_free()
	await process_frame

## Same look as in the game: Boss._tint_model() colours the orc (the raw model is white here).
func _tint(model: Node3D, color: Color) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var source: BaseMaterial3D = mesh_instance.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material: BaseMaterial3D = source.duplicate() as BaseMaterial3D
			material.albedo_color = color
			material.emission_enabled = true
			material.emission = color * 0.35
			mesh_instance.set_surface_override_material(surface, material)

func _coins(stage: Node, at: Vector3, count: int, spread: float, scale: float) -> void:
	for i in count:
		var t: float = float(i) / maxf(count - 1, 1)
		var coin: Node3D = _model(stage, COIN_MODEL, at + Vector3((t - 0.5) * spread, 0.0, (i % 2) * 0.12), i * 47.0, scale)
		coin.rotation_degrees.x = 90.0 if i % 3 == 1 else 0.0

func _make_icon() -> void:
	var size := Vector2i(512, 512)
	var canvas: SubViewport = _canvas(size)
	var stage: SubViewport = _stage(canvas, size)
	_model(stage, HERO_MODEL, Vector3.ZERO, 15.0, 1.0, "idle", 0.3)
	# the sword crossed behind the hero, like an emblem
	var sword: Node3D = _model(stage, SWORD_MODEL, Vector3(0.05, 0.5, -0.3), 0.0, 1.35)
	sword.rotation_degrees = Vector3(0.0, 0.0, -38.0)
	_coins(stage, Vector3(0.0, 0.0, 0.3), 5, 0.8, 0.3)
	_camera(stage, Vector3(0.0, 0.75, 2.15), Vector3(0.0, 0.42, 0.0), 30.0)
	await _save_png(canvas, "icon_512.png")

func _make_feature_graphic() -> void:
	var size := Vector2i(1024, 500)
	var canvas: SubViewport = _canvas(size)
	var stage: SubViewport = _stage(canvas, size)
	var hero_at := Vector3(0.9, 0.0, 0.3)
	_model(stage, HERO_MODEL, hero_at, 65.0, 1.0, "attack-melee-right", 0.3)
	var sword: Node3D = _model(stage, SWORD_MODEL, hero_at + Vector3(0.3, 0.45, 0.15), 0.0, 1.2)
	sword.rotation_degrees = Vector3(0.0, 65.0, -60.0)
	var boss: Node3D = _model(stage, BOSS_MODEL, Vector3(2.45, 0.0, -0.4), -60.0, 1.7, "idle", 0.2)
	_tint(boss, Color(0.55, 0.12, 0.1))
	_model(stage, SKELETON_MODEL, Vector3(3.25, 0.0, -1.5), -45.0, 1.0, "idle", 0.5)
	var ball: Node3D = FIREBALL_SCENE.instantiate() as Node3D
	stage.add_child(ball)
	ball.position = Vector3(1.7, 0.85, -0.15)
	ball.scale = Vector3.ONE * 0.7
	# its particle trail draws square quads on a transparent stage; the glowing ball is enough
	var trail: Node3D = ball.get_node_or_null("Trail") as Node3D
	if trail != null:
		trail.visible = false
	_coins(stage, Vector3(1.75, 0.0, 0.45), 6, 1.4, 0.3)
	_camera(stage, Vector3(1.2, 1.3, 3.4), Vector3(1.2, 0.65, 0.0), 32.0)
	# the sign on the left, inside the area Play keeps when it crops the graphic
	_title(canvas, Rect2(28.0, 135.0, 400.0, 210.0), 46)
	await _save_png(canvas, "feature_graphic.png")

# --- screenshots of the running game ---------------------------------------------------------------

func _make_screenshots() -> void:
	var save: Node = root.get_node("SaveGame")
	var flow: Node = root.get_node("GameFlow")
	var old_path: String = save.get("save_path")
	save.set("save_path", TEST_SAVE)
	save.call("load_game")
	save.call("record_level_result", &"level_1", 9, 96.4)
	save.call("record_level_result", &"level_2", 13, 141.0)
	save.call("set_player_name", PLAYER_NAME)
	var preview: Node = root.get_node("DevicePreview")
	preview.call("apply_preset", SHOT_PRESET)
	var overlay: CanvasItem = preview.get_node_or_null("Overlay") as CanvasItem
	if overlay != null:
		overlay.visible = false
	for code in LANGUAGES:
		save.call("set_language", code)
		change_scene_to_file(MENU_SCENE)
		await _settle()
		var menu: Node = current_scene
		await _shot(code, 1, "menu")
		menu.call("_on_button_heroes_pressed")
		await _shot(code, 2, "heroes")
		menu.get_node("SafeArea/Content/CharacterSelect").call("close")
		menu.call("_on_button_start_pressed")
		await _shot(code, 3, "levels")
		flow.call("start_level", 0)
		await _settle(30)
		var hero: Node = get_first_node_in_group("player")
		hero.call("equip_weapon", SWORD_SCENE)
		await _settle(20)
		_hide_debug()
		await _shot(code, 4, "level_1")
		flow.call("start_level", 2)
		await _settle(30)
		await _boss_moment()
		await _shot(code, 5, "boss")
	save.call("set_language", "en")
	save.set("save_path", old_path)
	DirAccess.remove_absolute(TEST_SAVE)
	preview.call("clear_preset")

## The hero, sword in hand, a few metres from the awake boss, a fan of fireballs and fire rain coming.
func _boss_moment() -> void:
	var hero: Node3D = get_first_node_in_group("player") as Node3D
	var boss: Node3D = null
	for enemy in get_nodes_in_group("enemy"):
		if enemy is Boss:
			boss = enemy
	if hero == null or boss == null:
		push_warning("capture_store: no hero or boss on level 3")
		return
	hero.call("equip_weapon", SWORD_SCENE)
	# between the boss and the camera (a little to the side of the arena's middle column), so both
	# are in the picture with the boss above the hero
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	var toward_camera: Vector3 = camera.global_basis.z if camera != null else Vector3.BACK
	var side: Vector3 = camera.global_basis.x if camera != null else Vector3.RIGHT
	toward_camera.y = 0.0
	side.y = 0.0
	hero.global_position = boss.global_position + toward_camera.normalized() * 4.0 \
		+ side.normalized() * 1.6 + Vector3.UP * 0.2
	# a picture, not a fight: nothing may take a heart while it is staged (tool only)
	var health: Node = hero.get_node_or_null("Health")
	if health != null:
		health.set("_invincible", true)
	boss.call("awaken")
	await _settle(10)
	var toast: Node = current_scene.find_child("Toast", true, false)
	if toast != null:
		toast.call("hide_toast")
	await _wait_ms(900)
	boss.call("fire_fan")
	boss.call("_call_rain")
	# the fireballs need a moment to leave the boss
	await _wait_ms(250)
	_hide_debug()

func _wait_ms(ms: int) -> void:
	var until: int = Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame

## Enemy state labels and vision lines exist only in debug builds (Enemy.show_debug); a store
## picture shows the game as a release build draws it.
func _hide_debug() -> void:
	for enemy in get_nodes_in_group("enemy"):
		for child in enemy.get_children():
			if child is Label3D or child is VisionDebug:
				(child as Node3D).visible = false

func _shot(code: String, index: int, screen: String) -> void:
	await _settle()
	var image: Image = root.get_texture().get_image()
	if image.get_size() != SHOT_SIZE:
		image.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGB8)
	var path: String = _out.path_join("screenshots/%s_%d_%s.jpg" % [code, index, screen])
	image.save_jpg(path, JPG_QUALITY)
	print("capture_store: %s" % path)
