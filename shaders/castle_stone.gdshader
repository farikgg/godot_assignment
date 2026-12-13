shader_type spatial;

uniform vec3 stone_a : source_color = vec3(0.49, 0.47, 0.54);
uniform vec3 stone_b : source_color = vec3(0.41, 0.39, 0.47);
uniform vec3 mortar_color : source_color = vec3(0.24, 0.22, 0.29);
uniform float tile_size = 1.1;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

float hash2(vec2 p) {
	p = fract(p * vec2(173.1, 359.7));
	p += dot(p, p + 29.4);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv_w = v_world_pos.xz / max(tile_size, 0.1);
	float top_face = smoothstep(0.5, 0.85, abs(v_world_norm.y));
	if (top_face < 0.5) {
		uv_w = (abs(v_world_norm.x) > 0.5) ? v_world_pos.zy / max(tile_size, 0.1) : v_world_pos.xy / max(tile_size, 0.1);
	}
	float row = floor(uv_w.y);
	uv_w.x += mod(row, 2.0) * 0.38;
	vec2 cell = floor(uv_w);
	vec2 f = fract(uv_w);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float seam = smoothstep(0.03, 0.075, edge);
	float rnd = hash2(cell);
	float weather = hash2(floor(v_world_pos.xz * 5.0)) * 0.07 - 0.035;
	vec3 stone = mix(stone_a, stone_b, rnd) + weather;
	ALBEDO = mix(mortar_color, stone, seam);
	ROUGHNESS = mix(0.96, 0.84 + rnd * 0.08, seam);
}
