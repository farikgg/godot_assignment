shader_type canvas_item;
// Darkens the screen edges. distance: 0 at the centre, 1 in the corners. Nothing changes inside
// inner_radius; from there the black grows smoothly to `strength` (alpha) in the corners.

uniform float strength = 0.3;
uniform float inner_radius = 0.55;
uniform vec3 flash_color = vec3(0.95, 0.12, 0.10);
uniform float flash_strength = 0.0;

void fragment() {
	float distance_from_centre = length(UV - vec2(0.5)) * sqrt(2.0);
	float edge = smoothstep(inner_radius, 1.0, distance_from_centre);
	float dark_a = strength * edge;
	float flash_a = flash_strength * smoothstep(inner_radius * 0.72, 1.0, distance_from_centre);
	float out_a = clamp(dark_a + flash_a * (1.0 - dark_a), 0.0, 1.0);
	vec3 col = out_a > 0.0001 ? (flash_color * flash_a) / out_a : vec3(0.0);
	COLOR = vec4(col, out_a);
}
