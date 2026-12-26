shader_type spatial;
// Everything that can be moved, as one mesh. Its light was worked out for where it stood
// at first. Each thing has three texels: where it is and how much brighter it is there
// than at first, how it's turned, and its scale and its glow while a hand is near.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform highp sampler2D places : filter_nearest, repeat_disable;

varying flat vec2 lit;

void vertex() {
	int i = int(UV.x + 0.5);
	vec4 at = texelFetch(places, ivec2(0, i), 0), q = texelFetch(places, ivec2(1, i), 0), more = texelFetch(places, ivec2(2, i), 0);
	vec3 p = VERTEX * more.x;
	VERTEX = p + 2.0 * cross(q.xyz, cross(q.xyz, p) + q.w * p) + at.xyz;
	lit = vec2(at.w, more.y);
}

void fragment() {
	// Undoes the curve that keeps bright light from turning white, see tone() in mesh.js.
	vec3 c = COLOR.rgb;
	if (abs(lit.x - 1.0) > 0.01) {
		c = pow(1.0 - pow(max(1.0 - pow(c, vec3(2.2)), vec3(0.001)), vec3(lit.x)), vec3(1.0 / 2.2));
	}
	ALBEDO = c + lit.y * vec3(0.10, 0.16, 0.24);
}
