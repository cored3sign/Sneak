shader_type spatial;
// The building: its light is baked into the vertex colors, and it fades to white far away.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

varying float far;

void vertex() {
	far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	ALBEDO = mix(COLOR.rgb, vec3(1.0), smoothstep(5.0, 32.0, far) * 0.75);
}
