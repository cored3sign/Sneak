shader_type spatial;
// The building. Its light is worked out by the server and comes in the vertex colors.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

void fragment() {
	ALBEDO = COLOR.rgb;
}
