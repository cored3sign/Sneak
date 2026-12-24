shader_type spatial;
// A ring in front of the eyes that closes in: grey while walking, red when noticed.
// Only the ring is drawn, so the clear middle costs nothing. UV.x: 0 inner, 1 outer.
render_mode unshaded, shadows_disabled, depth_test_disabled, depth_draw_never, cull_disabled, ambient_light_disabled, fog_disabled;

uniform float hole = 0.6; // radius of the clear middle
uniform vec4 tint : source_color = vec4(0.0);

void vertex() {
	VERTEX.xy *= mix(hole, 3.0, UV.x);
}

void fragment() {
	float r = mix(hole, 3.0, UV.x);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (hole <= 0.001 ? 1.0 : smoothstep(hole, hole + 0.3, r));
}
