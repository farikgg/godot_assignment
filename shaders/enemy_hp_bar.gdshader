shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

instance uniform float fill : hint_range(0.0, 1.0) = 1.0;

uniform vec4 bg_color : source_color = vec4(0.08, 0.08, 0.12, 0.88);
uniform vec4 fill_high : source_color = vec4(0.28, 0.90, 0.46, 0.98);
uniform vec4 fill_low : source_color = vec4(0.95, 0.26, 0.20, 0.98);

void vertex() {
	// True camera-facing billboard with a slight bias towards the camera so nearby walls behind
	// the enemy never slice the bar, while foreground walls still properly occlude hidden enemies.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(MAIN_CAM_INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(MAIN_CAM_INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(MAIN_CAM_INV_VIEW_MATRIX[2].xyz * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX[3].z += 0.22;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float inside = step(UV.x, clamp(fill, 0.0, 1.0));
	float border = step(0.04, UV.x) * step(UV.x, 0.96) * step(0.16, UV.y) * step(UV.y, 0.84);
	vec4 fill_col = mix(fill_low, fill_high, smoothstep(0.25, 0.65, fill));
	vec4 inner = mix(bg_color, fill_col, inside);
	vec4 col = mix(vec4(0.03, 0.03, 0.06, 0.95), inner, border);
	ALBEDO = col.rgb;
	ALPHA = col.a;
}
