shader_type spatial;
// Guards and things to use: flat facets, lit by the room they're in. `glow` is how bright
// it is there (see Building.light_at), so someone in a dark corner is hard to make out.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.5);
uniform vec3 glow = vec3(0.6);
uniform float shine = 0.15;
uniform float alight = 0.0;  // 1 gives its own light

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(at), dFdx(at)));
	vec3 eye = normalize(CAMERA_POSITION_WORLD - at);
	n = dot(n, eye) < 0.0 ? -n : n;
	float lit = 0.35 + 0.65 * clamp(dot(n, normalize(vec3(0.25, 0.9, 0.35))) * 0.6 + 0.4, 0.0, 1.0);
	float edge = pow(1.0 - max(dot(n, eye), 0.0), 3.0);
	vec3 ink = tint * COLOR.rgb;
	vec3 c = pow(ink, vec3(2.2)) * glow * lit * 1.5 + glow * shine * (edge * 0.5 + pow(max(dot(reflect(-eye, n), normalize(vec3(0.1, 1.0, 0.1))), 0.0), 18.0));
	ALBEDO = mix(pow(1.0 - exp(-c * 0.72), vec3(1.0 / 2.2)), ink, alight);
}
