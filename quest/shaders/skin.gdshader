shader_type spatial;
// Skin: light goes in, and comes out a little redder further on. COLOR.rgb is the skin's
// own color (see hand.gd), and COLOR.a is how much it shines.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform vec3 glow = vec3(0.7);

varying vec3 at;
varying vec3 normal;
varying vec3 own; // place on the hand, which doesn't move with the fingers

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal = mat3(MODEL_MATRIX) * NORMAL;
	own = vec3(UV * 0.2, 0.0);
}

float grain(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)), dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + 1.0, vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	vec3 eye = normalize(CAMERA_POSITION_WORLD - at);
	float spots = grain(own.xy * 900.0) * 0.6 + grain(own.xy * 2600.0) * 0.4;
	vec3 n = normalize(normal + (spots - 0.5) * 0.16 * normalize(vec3(1.0, 0.4, -0.7)));
	vec3 sun = normalize(vec3(0.2, 0.92, 0.3));
	float d = dot(n, sun);
	// Red reaches further round into the shade than green and blue.
	vec3 lit = clamp((vec3(d) + vec3(0.62, 0.36, 0.28)) / (1.0 + vec3(0.62, 0.36, 0.28)), 0.0, 1.0);
	lit = 0.3 + lit * 0.95;
	float edge = pow(1.0 - max(dot(n, eye), 0.0), 4.0);
	float shine = pow(max(dot(n, normalize(sun + eye)), 0.0), mix(14.0, 60.0, COLOR.a)) * mix(0.10, 0.5, COLOR.a);
	vec3 skin = pow(COLOR.rgb, vec3(2.2)) * (0.93 + spots * 0.14);
	vec3 c = skin * lit * glow * 1.25 + glow * (shine + edge * 0.10);
	ALBEDO = pow(1.0 - exp(-c * 0.72), vec3(1.0 / 2.2));
}
