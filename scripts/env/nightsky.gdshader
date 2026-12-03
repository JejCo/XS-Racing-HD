shader_type sky;

//Sky gradient
group_uniforms sky;
uniform vec3 zenith_color : source_color = vec3(0.01, 0.015, 0.06);
uniform vec3 horizon_color : source_color = vec3(0.06, 0.09, 0.2);
uniform vec3 ground_color : source_color = vec3(0.005, 0.007, 0.015);
uniform float horizon_falloff : hint_range(0.1, 4.0) = 1.2;

//Stars
group_uniforms stars;
uniform float star_density : hint_range(10.0, 200.0) = 70.0;
uniform float star_amount : hint_range(0.0, 1.0) = 0.25;
uniform float star_brightness : hint_range(0.0, 5.0) = 1.5;
uniform float twinkle_speed : hint_range(0.0, 10.0) = 2.0;
uniform float twinkle_strength : hint_range(0.0, 1.0) = 0.35;

//Milky way 
group_uniforms milky_way;
uniform vec3 band_normal = vec3(0.3, 0.8, 0.5);
uniform vec3 band_color : source_color = vec3(0.35, 0.3, 0.6);
uniform float band_intensity : hint_range(0.0, 2.0) = 0.35;
uniform float band_width : hint_range(1.0, 20.0) = 5.0;

//Moon
group_uniforms moon;
uniform vec3 moon_direction = vec3(0.4, 0.5, -0.75);
uniform vec3 moon_color : source_color = vec3(0.9, 0.93, 1.0);
uniform float moon_size : hint_range(0.01, 0.3) = 0.05;
uniform float moon_glow : hint_range(0.0, 2.0) = 0.6;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1, 0, 0));
	float n010 = hash13(i + vec3(0, 1, 0));
	float n110 = hash13(i + vec3(1, 1, 0));
	float n001 = hash13(i + vec3(0, 0, 1));
	float n101 = hash13(i + vec3(1, 0, 1));
	float n011 = hash13(i + vec3(0, 1, 1));
	float n111 = hash13(i + vec3(1, 1, 1));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z);
}

vec3 stars(vec3 dir, float density, float amount) {
	vec3 p = dir * density;
	vec3 id = floor(p);
	vec3 f = fract(p) - 0.5;

	float rnd = hash13(id);
	if (rnd > amount) return vec3(0.0);

	vec3 offset = (hash33(id) - 0.5) * 0.6;
	float d = length(f - offset);

	float r = rnd / amount; // 0..1 within the visible set
	float size = mix(0.03, 0.12, r * r);
	float star = smoothstep(size, 0.0, d);

	float twinkle = 1.0 - twinkle_strength
		+ twinkle_strength * sin(TIME * twinkle_speed + rnd * 600.0);

	vec3 tint = mix(vec3(1.0, 0.8, 0.65), vec3(0.7, 0.85, 1.0), hash13(id + 7.1));
	return tint * star * twinkle * mix(0.4, 1.0, r);
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	// Gradient
	float h = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, pow(h, horizon_falloff));
	float below = smoothstep(0.0, -0.08, dir.y);
	col = mix(col, ground_color, below);

	// Hide stars/moon near and below the horizon
	float horizon_fade = smoothstep(0.0, 0.2, dir.y);

	// Milky way
	vec3 bn = normalize(band_normal);
	float band = exp(-pow(dot(dir, bn) * band_width, 2.0));
	float dust = value_noise(dir * 6.0) * 0.6 + value_noise(dir * 18.0) * 0.4;
	col += band_color * band * dust * band_intensity * horizon_fade;

	// Stars (extra dense stars inside the band)
	vec3 s = stars(dir, star_density, star_amount);
	s += stars(dir + 3.7, star_density * 1.7, star_amount * 0.5 + band * 0.35) * 0.6;
	col += s * star_brightness * horizon_fade;

	// Moon
	vec3 md = normalize(moon_direction);
	float m = dot(dir, md);
	float edge = cos(moon_size);
	float disc = smoothstep(edge, mix(edge, 1.0, 0.04), m);
	float glow = pow(max(m, 0.0), 24.0 / max(moon_size * 20.0, 0.1)) * moon_glow;
	// Faint surface detail
	float surface = 0.85 + 0.15 * value_noise(dir * 90.0);
	col += moon_color * glow * 0.4;
	col = mix(col, moon_color * surface, disc);

	COLOR = col;
}