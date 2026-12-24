shader_type spatial;
// Flat facets for guards and hands: every triangle gets its own shade.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform vec3 dark : source_color = vec3(0.45, 0.0, 0.0);
uniform vec3 light : source_color = vec3(1.0, 0.16, 0.08);
uniform vec3 shine : source_color = vec3(1.0, 0.72, 0.6);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(at), dFdx(at)));
	vec3 eye = normalize(CAMERA_POSITION_WORLD - at);
	n = dot(n, eye) < 0.0 ? -n : n;
	float lit = clamp(dot(n, normalize(vec3(0.4, 0.8, 0.3))) * 0.5 + 0.5, 0.0, 1.0);
	float edge = pow(1.0 - max(dot(n, eye), 0.0), 3.0);
	ALBEDO = mix(mix(dark, light, lit), shine, clamp(edge * 0.8 + pow(lit, 14.0) * 0.7, 0.0, 1.0));
}
