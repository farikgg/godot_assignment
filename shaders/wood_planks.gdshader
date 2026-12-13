shader_type spatial;

uniform vec3 plank_a : source_color = vec3(0.68, 0.42, 0.24);
uniform vec3 plank_b : source_color = vec3(0.58, 0.35, 0.20);
uniform vec3 seam_color : source_color = vec3(0.28, 0.16, 0.09);
uniform float plank_width = 0.45;

varying vec3 v_world_pos;

float hash2(vec2 p) {
	p = fract(p * vec2(141.2, 273.5));
	p += dot(p, p + 19.7);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float lane = floor(v_world_pos.z / max(plank_width, 0.1));
	float fz = fract(v_world_pos.z / max(plank_width, 0.1));
	float fx = fract((v_world_pos.x + lane * 0.9) * 0.45);
	float seam_z = smoothstep(0.03, 0.07, min(fz, 1.0 - fz));
	float seam_x = smoothstep(0.015, 0.04, min(fx, 1.0 - fx));
	float seam = seam_z * seam_x;
	float rnd = hash2(vec2(lane, floor((v_world_pos.x + lane * 0.9) * 0.45)));
	float grain = sin(v_world_pos.x * 18.0 + hash2(vec2(lane, 3.0)) * 6.0) * 0.025;
	vec3 wood = mix(plank_a, plank_b, rnd) + grain;
	ALBEDO = mix(seam_color, wood, seam);
	ROUGHNESS = mix(0.95, 0.80 + rnd * 0.08, seam);
}
