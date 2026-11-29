shader_type spatial;
// Drawn over an enemy model as its material_overlay. One shared material for every enemy; each mesh
// keeps its own state in the instance uniforms. A wind-up telegraph tints the model red; a hit flash
// whitens it; while a telegraph runs the flash is capped, so the warning stays the main colour.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

instance uniform vec4 telegraph_color : source_color = vec4(1.0, 0.15, 0.1, 1.0);
instance uniform float telegraph_amount = 0.0;
instance uniform float flash_amount = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_limit_in_telegraph = 0.35;

void fragment() {
	float telegraphing = step(0.001, telegraph_amount);
	float flash = min(flash_amount, mix(1.0, flash_limit_in_telegraph, telegraphing));
	vec3 base = mix(flash_color.rgb, telegraph_color.rgb, telegraphing);
	ALBEDO = mix(base, flash_color.rgb, flash);
	ALPHA = max(telegraph_amount, flash);
}
