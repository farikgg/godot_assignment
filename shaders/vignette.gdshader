shader_type canvas_item;
// Darkens the screen edges. distance: 0 at the centre, 1 in the corners. Nothing changes inside
// inner_radius; from there the black grows smoothly to `strength` (alpha) in the corners.

uniform float strength = 0.3;
uniform float inner_radius = 0.55;

void fragment() {
	float distance_from_centre = length(UV - vec2(0.5)) * sqrt(2.0);
	COLOR = vec4(0.0, 0.0, 0.0, strength * smoothstep(inner_radius, 1.0, distance_from_centre));
}
