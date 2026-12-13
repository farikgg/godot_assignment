extends SceneTree
## Renders Chapter 3 (Castle) 3D diorama background (bg_castle.jpg, 1920x1080)
## using Kenney Castle Kit models & balanced dusk lighting in Forward Mobile:
##   Godot --path . --rendering-method mobile -s res://tools/render_castle_assets.gd

const OUT_DIR: String = "res://assets/ui_gen"
const CASTLE_DIR: String = "res://assets/Castle"
const COIN_SCENE: PackedScene = preload("res://assets/Map/coin.glb")
const CHEST_SCENE: PackedScene = preload("res://assets/Map/chest.glb")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	await _render_castle_bg()
	print("DONE castle background generation")
	quit(0)

func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func _spawn_glb(parent: Node, path: String, pos: Vector3, yaw_deg: float = 0.0, scl: float = 1.0) -> void:
	if not ResourceLoader.exists(path):
		return
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return
	var node: Node3D = packed.instantiate() as Node3D
	node.position = pos
	node.rotation_degrees.y = yaw_deg
	node.scale = Vector3.ONE * scl
	parent.add_child(node)

func _render_castle_bg() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1920, 1080)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.06, 0.14, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.44, 0.65, 1.0)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.09, 0.06, 0.15, 1.0)
	env.fog_depth_begin = 18.0
	env.fog_depth_end = 42.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.80, 0.62)
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-38.0, -38.0, 0.0)
	sun.shadow_enabled = true
	vp.add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.55, 0.56, 1.0)
	rim.light_energy = 0.55
	rim.rotation_degrees = Vector3(-22.0, 150.0, 0.0)
	vp.add_child(rim)

	# Smooth matte slate courtyard floor + large subtle stone slab inlays on left/right edges
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.18, 0.16, 0.24)
	floor_mat.roughness = 0.92
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(44.0, 36.0)
	var floor_inst := MeshInstance3D.new()
	floor_inst.mesh = floor_mesh
	floor_inst.material_override = floor_mat
	vp.add_child(floor_inst)

	# Raised stone tile walkways framing left & right diorama clusters
	var tile_mat := StandardMaterial3D.new()
	tile_mat.albedo_color = Color(0.32, 0.29, 0.38)
	tile_mat.roughness = 0.88
	for tx in [-5.6, -4.2, -5.6, -4.2, 5.6, 4.2, 5.6, 4.2]:
		pass
	for pos in [
		Vector3(-5.2, 0.02, -1.6), Vector3(-5.2, 0.02, 0.8), Vector3(-3.8, 0.02, 0.8),
		Vector3(5.2, 0.02, -1.2), Vector3(5.2, 0.02, 1.2), Vector3(3.8, 0.02, 1.2)
	]:
		var tile := BoxMesh.new()
		tile.size = Vector3(2.8, 0.08, 2.8)
		var ti := MeshInstance3D.new()
		ti.mesh = tile
		ti.material_override = tile_mat
		ti.position = pos
		vp.add_child(ti)

	# Left castle wing: tall tower with blue roof, doorway wall, banner, ballista, chest & coins
	_spawn_glb(vp, CASTLE_DIR + "/tower-square-base.glb", Vector3(-6.4, 0.0, -2.0), 0.0, 1.5)
	_spawn_glb(vp, CASTLE_DIR + "/tower-square-mid-windows.glb", Vector3(-6.4, 1.5, -2.0), 0.0, 1.5)
	_spawn_glb(vp, CASTLE_DIR + "/tower-square-top-roof-high.glb", Vector3(-6.4, 3.0, -2.0), 0.0, 1.5)
	_spawn_glb(vp, CASTLE_DIR + "/wall-doorway.glb", Vector3(-4.8, 0.0, -2.8), 0.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall.glb", Vector3(-3.4, 0.0, -2.8), 0.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall.glb", Vector3(-6.4, 0.0, -0.4), 90.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall-corner.glb", Vector3(-6.4, 0.0, 1.1), 90.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall.glb", Vector3(-5.0, 0.0, 1.4), 0.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/flag-banner-long.glb", Vector3(-4.1, 1.15, -2.1), 0.0, 1.55)
	_spawn_glb(vp, CASTLE_DIR + "/stairs-stone.glb", Vector3(-4.9, 0.0, -0.7), 90.0, 1.2)
	_spawn_glb(vp, CASTLE_DIR + "/siege-ballista.glb", Vector3(-3.8, 0.0, 0.7), 35.0, 1.15)
	var chest := CHEST_SCENE.instantiate() as Node3D
	chest.position = Vector3(-5.1, 0.0, -1.4)
	chest.rotation_degrees.y = 38.0
	chest.scale = Vector3.ONE * 1.1
	vp.add_child(chest)
	_spawn_coin_cluster(vp, Vector3(-4.1, 0.0, -1.2), 5)

	# Right castle wing: round watchtower with blue roof, battlements, catapult, rocks & coins
	_spawn_glb(vp, CASTLE_DIR + "/tower-hexagon-base.glb", Vector3(6.2, 0.0, -1.6), 180.0, 1.5)
	_spawn_glb(vp, CASTLE_DIR + "/tower-hexagon-mid.glb", Vector3(6.2, 1.5, -1.6), 180.0, 1.5)
	_spawn_glb(vp, CASTLE_DIR + "/tower-hexagon-roof.glb", Vector3(6.2, 3.0, -1.6), 180.0, 1.5)
	_spawn_glb(vp, CASTLE_DIR + "/wall.glb", Vector3(4.7, 0.0, -2.6), 0.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall-pillar.glb", Vector3(3.3, 0.0, -2.6), 0.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall.glb", Vector3(6.2, 0.0, 0.0), 90.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/wall-pillar.glb", Vector3(6.2, 0.0, 1.4), 90.0, 1.4)
	_spawn_glb(vp, CASTLE_DIR + "/flag-banner-long.glb", Vector3(5.2, 1.15, -1.8), -90.0, 1.55)
	_spawn_glb(vp, CASTLE_DIR + "/siege-catapult.glb", Vector3(4.1, 0.0, 1.0), -128.0, 1.18)
	_spawn_glb(vp, CASTLE_DIR + "/rocks-large.glb", Vector3(3.7, 0.0, -1.1), 22.0, 1.1)
	_spawn_coin_cluster(vp, Vector3(4.6, 0.0, -0.3), 6)

	# Gentle warm torch pools (no clipping/blowout)
	for lpos in [Vector3(-4.6, 2.0, -0.6), Vector3(4.6, 2.0, -0.4)]:
		var torch := OmniLight3D.new()
		torch.position = lpos
		torch.light_color = Color(1.0, 0.62, 0.28)
		torch.light_energy = 1.8
		torch.omni_range = 6.0
		vp.add_child(torch)

	var cam := Camera3D.new()
	cam.fov = 25.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 10.6, 13.8), Vector3(0.0, 0.35, -0.3), Vector3.UP)
	cam.make_current()

	root.add_child(vp)
	await _settle()
	var img: Image = vp.get_texture().get_image()
	_apply_center_vignette(img)
	var abs_path: String = ProjectSettings.globalize_path(OUT_DIR.path_join("bg_castle.jpg"))
	img.save_jpg(abs_path, 0.92)
	print("Wrote bg_castle.jpg ", img.get_size())
	vp.queue_free()
	await process_frame

func _spawn_coin_cluster(parent: Node, base: Vector3, count: int) -> void:
	for i in count:
		var c := COIN_SCENE.instantiate() as Node3D
		var angle: float = float(i) * 1.25
		c.position = base + Vector3(cos(angle) * 0.30 * float(i % 2), 0.08 * float(i / 2), sin(angle) * 0.28)
		c.scale = Vector3.ONE * 1.1
		parent.add_child(c)

func _apply_center_vignette(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	for y in h:
		for x in w:
			var nx: float = (float(x) / float(w) - 0.5) * 2.0
			var ny: float = (float(y) / float(h) - 0.5) * 2.0
			var c: Color = img.get_pixel(x, y)
			var center_dim: float = 1.0 - 0.24 * exp(-(nx * nx * 2.2 + ny * ny * 1.8))
			var edge_dim: float = 1.0 - 0.18 * clampf((sqrt(nx * nx + ny * ny) - 0.85) / 0.5, 0.0, 1.0)
			var mult: float = center_dim * edge_dim
			img.set_pixel(x, y, Color(c.r * mult, c.g * mult, c.b * mult, 1.0))
