shader_type spatial;
// The soft shadow under something that can be moved.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

void fragment() {
	vec2 d = abs(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = 0.42 * smoothstep(1.0, 0.45, d.x) * smoothstep(1.0, 0.45, d.y);
}
