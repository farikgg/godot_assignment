shader_type spatial;

uniform vec3 grass_a : source_color = vec3(0.28, 0.52, 0.27);
uniform vec3 grass_b : source_color = vec3(0.36, 0.58, 0.31);
uniform vec3 clover_tint : source_color = vec3(0.44, 0.63, 0.34);
uniform vec3 earth_edge : source_color = vec3(0.24, 0.20, 0.14);

varying vec3 v_world_pos;
varying vec3 v_world_norm;

float hash2(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.19);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float top_face = smoothstep(0.45, 0.85, v_world_norm.y);
	float n1 = noise2(v_world_pos.xz * 0.9);
	float n2 = noise2(v_world_pos.xz * 3.8);
	float tuft = noise2(v_world_pos.xz * 9.5);
	vec3 meadow = mix(grass_a, grass_b, n1);
	meadow = mix(meadow, clover_tint, smoothstep(0.58, 0.86, n2) * 0.55);
	meadow += (tuft - 0.5) * 0.05;
	vec3 side = earth_edge + (noise2(v_world_pos.xy * 2.5 + v_world_pos.zy * 2.5) - 0.5) * 0.05;
	ALBEDO = mix(side, meadow, top_face);
	ROUGHNESS = mix(0.97, 0.90, top_face);
}
