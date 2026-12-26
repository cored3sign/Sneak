shader_type spatial;
// Computer screens that nobody sits at: a wallpaper, or a glitch. INSTANCE_CUSTOM.x is
// which picture, y a random number, z is 1 for a glitch.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

varying flat vec4 which;

void vertex() { which = INSTANCE_CUSTOM; }

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float ridge(float x, float salt) {
	return sin(x * 5.0 + salt) * 0.5 + sin(x * 11.0 + salt * 2.3) * 0.28 + sin(x * 23.0 + salt * 4.1) * 0.13;
}

vec3 hills(vec2 p, vec3 high, vec3 low, vec3 near, float salt) {
	vec3 c = mix(low, high, smoothstep(0.25, 1.0, p.y));
	vec2 sun = vec2(0.3 + 0.4 * fract(salt * 1.7), 0.66);
	c += vec3(1.0, 0.8, 0.5) * exp(-distance(p * vec2(1.77, 1.0), sun * vec2(1.77, 1.0)) * 9.0) * 0.55;
	for (int i = 0; i < 4; i++) {
		float k = float(i) / 3.0;
		float top = 0.52 - k * 0.14 + ridge(p.x * (0.7 + k * 0.5), salt + k * 7.0) * (0.11 - k * 0.03);
		c = mix(c, mix(low * 0.9, near, k * 0.8 + 0.2), smoothstep(-0.004, 0.004, top - p.y));
	}
	return c;
}

vec3 sea(vec2 p, float salt) {
	float line = 0.42;
	vec3 sky = mix(vec3(0.98, 0.72, 0.5), vec3(0.28, 0.45, 0.72), smoothstep(line, 1.0, p.y));
	sky += vec3(1.0, 0.75, 0.4) * exp(-distance(p * vec2(1.77, 1.0), vec2(0.6 * 1.77, line + 0.05)) * 12.0);
	float wave = sin((p.x + sin(p.y * 90.0) * 0.02) * 60.0 / (0.25 + (line - p.y) * 5.0)) * sin(p.y * 260.0 + TIME * 0.7);
	vec3 water = mix(vec3(0.55, 0.5, 0.5), vec3(0.05, 0.2, 0.33), smoothstep(line, 0.05, p.y));
	water += vec3(1.0, 0.75, 0.45) * max(wave, 0.0) * exp(-abs(p.x - 0.6) * 7.0) * 0.55;
	vec3 c = p.y > line ? sky : water;
	float sand = 0.1 + 0.03 * sin(p.x * 4.0 + 1.0) + 0.006 * sin(TIME * 0.6 + p.x * 9.0);
	return mix(c, vec3(0.8, 0.68, 0.5), smoothstep(0.0, 0.01, sand - p.y));
}

vec3 night(vec2 p, float salt) {
	vec3 c = mix(vec3(0.05, 0.05, 0.14), vec3(0.01, 0.01, 0.05), p.y);
	c += vec3(0.1, 0.55, 0.4) * exp(-abs(p.y - 0.62 - 0.09 * sin(p.x * 6.0 + salt + TIME * 0.12)) * 11.0) * (0.6 + 0.4 * sin(p.x * 40.0));
	vec2 cell = floor(p * vec2(240.0, 135.0));
	c += step(0.994, rand(cell + salt)) * step(0.4, p.y) * (0.3 + 0.7 * rand(cell));
	float top = 0.25 + ridge(p.x, salt) * 0.09 + 0.05 * abs(fract(p.x * 14.0) - 0.5);
	return mix(c, vec3(0.01, 0.015, 0.03), step(p.y, top));
}

vec3 wallpaper(vec2 p, float n, float salt) {
	if (n < 0.5) return hills(p, vec3(0.32, 0.5, 0.75), vec3(0.9, 0.78, 0.66), vec3(0.12, 0.27, 0.22), salt);
	if (n < 1.5) return sea(p, salt);
	if (n < 2.5) return night(p, salt);
	return hills(p, vec3(0.42, 0.22, 0.45), vec3(0.96, 0.55, 0.38), vec3(0.18, 0.08, 0.2), salt);
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float salt = which.y * 20.0;
	vec3 c = wallpaper(p, which.x, salt);
	// A few icons and a bar along the bottom
	vec2 g = vec2(p.x * 16.0, p.y * 9.0);
	vec2 cell = floor(g), in_cell = fract(g) - 0.5;
	if (cell.x == 0.0 && cell.y > 3.0 && cell.y < 8.0) c = mix(c, vec3(0.92, 0.94, 0.97), step(max(abs(in_cell.x), abs(in_cell.y)), 0.27) * 0.9);
	if (p.y < 0.055) c = mix(vec3(0.08, 0.1, 0.14), vec3(0.5, 0.65, 0.85), step(abs(fract(p.x * 22.0) - 0.5), 0.28) * step(p.x, 0.2) * step(abs(p.y - 0.027), 0.015));
	if (which.z > 0.5) {
		// Slow enough not to flash: something new about twice a second
		float now = floor(TIME * 2.2 + which.y * 7.0), band = floor(p.y * 14.0);
		float slip = (rand(vec2(band, now)) - 0.5) * step(0.62, rand(vec2(band, now + 3.0))) * 0.3;
		vec2 q = vec2(fract(p.x + slip), p.y);
		c = vec3(wallpaper(q + vec2(0.012, 0.0), which.x, salt).r, wallpaper(q, which.x, salt).g, wallpaper(q - vec2(0.012, 0.0), which.x, salt).b);
		vec2 block = floor(q * vec2(20.0, 14.0));
		float bad = step(0.93, rand(block + now));
		c = mix(c, vec3(rand(block), rand(block + 1.0), rand(block + 2.0)), bad * 0.8);
		c = mix(c, vec3(0.05, 0.12, 0.5), step(0.93, rand(vec2(band * 0.3, now))) * 0.8);
		c *= 0.85 + 0.15 * sin(p.y * 520.0);
	}
	ALBEDO = c * 0.85;
}
