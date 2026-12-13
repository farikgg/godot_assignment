shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform vec4 beam_color : source_color = vec4(1.0, 0.72, 0.25, 0.42);
uniform float pulse_speed = 2.6;

void fragment() {
	float fade_y = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.15, UV.y);
	float swirl = 0.78 + 0.22 * sin(UV.x * 12.56637 + TIME * pulse_speed);
	float pulse = 0.82 + 0.18 * sin(TIME * (pulse_speed * 0.9));
	ALBEDO = beam_color.rgb;
	ALPHA = beam_color.a * fade_y * swirl * pulse;
}
