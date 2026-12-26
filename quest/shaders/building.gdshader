shader_type spatial;
// The building. Its light is worked out by the server and comes in the vertex colors.
// Alpha is how much of it comes from the lamps of its own room, UV.x which room that is.
// The grain of carpet and plaster and the lamps' reflection in hard floors are added here.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform float off[32]; // 1 where the lamps are off
uniform float hard[32]; // 1 where the floor is vinyl
uniform sampler2D grain : filter_linear_mipmap, repeat_enable; // carpet, vinyl, plaster
uniform sampler2D lamps : filter_linear, repeat_disable; // the ceiling, from above
uniform sampler2D owners : filter_nearest, repeat_disable; // the zone below it, plus 1
uniform vec2 size = vec2(1.0); // metres
uniform float high = 2.8;

varying vec3 dark;
varying vec3 at; // in the building
varying vec3 ray; // from the eye
varying float ground;
varying flat vec3 floor_kind; // its zone or -1, vinyl or not, its lamps

void vertex() {
	int z = int(UV.x + 0.5);
	bool none = UV.x < -0.5;
	float gone = none ? 0.0 : off[z] * COLOR.a;
	dark = pow(vec3(1.0 - gone) * mix(vec3(1.0), vec3(0.78, 0.92, 1.2), gone), vec3(1.0 / 2.2));
	at = VERTEX;
	ray = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	ground = step(abs(VERTEX.y), 0.0005);
	floor_kind = none ? vec3(-1.0, 0.0, 0.0) : vec3(float(z), hard[z], 1.0 - off[z]);
}

void fragment() {
	vec3 c = COLOR.rgb * dark;
	vec3 g = texture(grain, (at.xz + at.y * vec2(0.83, 1.0)) * 1.6).rgb - 0.5;
	if (ground < 0.999) {
		c *= 1.0 + g.b * 0.09;
	} else if (floor_kind.y < 0.5) {
		c *= 1.0 + g.r * 0.42;
	} else {
		c *= 1.0 + g.g * 0.16;
		// Where the view ends up after bouncing off the floor, if that's in the same room
		vec2 p = (at.xz + ray.xz * (high / max(-ray.y, 0.05))) / size;
		if (p == clamp(p, vec2(0.0), vec2(0.999))) {
			int owner = int(texelFetch(owners, ivec2(p * vec2(textureSize(owners, 0))), 0).r * 255.0 + 0.5) - 1;
			if (owner == int(floor_kind.x + 0.5)) {
				float away = 1.0 + ray.y / length(ray);
				c += texture(lamps, p).r * floor_kind.z * (0.07 + 0.4 * away * away * away) * (1.0 + g.g * 0.5) * vec3(1.0, 0.95, 0.85);
			}
		}
	}
	ALBEDO = c;
}
