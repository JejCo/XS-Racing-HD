shader_type sky;

// 0.0 = Midnight, 6.0 = Sunrise (east), 12.0 = Noon, 18.0 = Sunset (west)
uniform float time_of_day : hint_range(0.0, 24.0) = 12.0;

// Sun path. day_night.gd sets both every frame, so the light and the sky always agree.
uniform float path_tilt_degrees : hint_range(-60.0, 60.0) = 20.0;
uniform float compass_offset_degrees : hint_range(-180.0, 180.0) = 0.0;

uniform vec3 night_zenith  : source_color = vec3(0.01, 0.02, 0.06);
uniform vec3 night_horizon : source_color = vec3(0.04, 0.07, 0.16);

uniform vec3 dawn_zenith   : source_color = vec3(0.18, 0.28, 0.55);
uniform vec3 dawn_horizon  : source_color = vec3(0.98, 0.58, 0.32);

uniform vec3 day_zenith    : source_color = vec3(0.14, 0.45, 0.88);
uniform vec3 day_horizon   : source_color = vec3(0.65, 0.85, 0.98);

uniform vec3 dusk_zenith   : source_color = vec3(0.16, 0.18, 0.44);
uniform vec3 dusk_horizon  : source_color = vec3(0.92, 0.36, 0.38);

uniform vec3 sun_color     : source_color = vec3(1.0, 0.92, 0.72);
uniform float sun_size     : hint_range(0.001, 0.2) = 0.035;
uniform float sun_glow     : hint_range(0.0, 5.0) = 1.5;

uniform vec3 moon_color    : source_color = vec3(0.75, 0.85, 1.0);
uniform float moon_size    : hint_range(0.001, 0.2) = 0.03;

uniform float star_density : hint_range(50.0, 600.0) = 260.0;
uniform float star_twinkle : hint_range(0.0, 10.0) = 3.0;
uniform float horizon_curve: hint_range(0.5, 8.0) = 3.0;

// Clouds. weather.gd drives cloud_coverage and storm.
// cloud_noise: NoiseTexture2D, FastNoiseLite (FBM), 512x512, Seamless ON.
uniform sampler2D cloud_noise : repeat_enable, filter_linear;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.35;
uniform float cloud_softness : hint_range(0.01, 0.5) = 0.15;
uniform float cloud_scale    : hint_range(0.05, 2.0) = 0.25;
uniform vec2  cloud_wind = vec2(0.008, 0.003);
uniform float storm : hint_range(0.0, 1.0) = 0.0;

// East (+X) at 6:00, overhead at 12:00, west (-X) at 18:00.
// Must stay identical to get_sun_dir() in day_night.gd.
vec3 get_sun_dir(float t) {
	float e = ((t - 6.0) / 24.0) * TAU;
	vec3 d = vec3(cos(e), sin(e), 0.0);

	float a = radians(path_tilt_degrees);   // same as Vector3.rotated(RIGHT, a)
	d = vec3(d.x, d.y * cos(a) - d.z * sin(a), d.y * sin(a) + d.z * cos(a));

	float b = radians(compass_offset_degrees);   // same as Vector3.rotated(UP, b)
	d = vec3(d.x * cos(b) + d.z * sin(b), d.y, -d.x * sin(b) + d.z * cos(b));
	return normalize(d);
}

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float get_stars(vec3 dir, float night_amt, float t_sec) {
	if (night_amt <= 0.01 || dir.y <= 0.02) {
		return 0.0;
	}
	vec3 cell = floor(dir * star_density);
	vec3 local = fract(dir * star_density) - 0.5;
	float h = hash31(cell);

	if (h < 0.992) {
		return 0.0;
	}
	float dist = length(local);
	float star = 1.0 - smoothstep(0.02, 0.22, dist);   // edge0 < edge1 is the defined order
	float twinkle = 0.75 + 0.25 * sin(t_sec * star_twinkle + h * 62.8318);
	float above_horizon = smoothstep(0.02, 0.25, dir.y);
	return star * twinkle * above_horizon * night_amt;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = get_sun_dir(time_of_day);
	vec3 moon_dir = -sun_dir;

	// Sky color blending across 24h
	float up = clamp(dir.y, 0.0, 1.0);
	float horizon_mix = pow(1.0 - up, horizon_curve);

	// x * x instead of pow(x, 2.0): pow() with a negative base is undefined in GLSL,
	// which broke the dawn blend before 6:00 and the dusk blend before 18:00 on some GPUs.
	float dx = (time_of_day - 6.0) / 1.4;
	float ux = (time_of_day - 18.0) / 1.4;
	float day_amt = clamp(sin(((time_of_day - 6.0) / 12.0) * PI), 0.0, 1.0);
	float dawn_amt = exp(-(dx * dx));
	float dusk_amt = exp(-(ux * ux));
	float night_amt = clamp(1.0 - max(day_amt, max(dawn_amt, dusk_amt)), 0.0, 1.0);

	vec3 zenith = mix(night_zenith, day_zenith, day_amt);
	vec3 horizon = mix(night_horizon, day_horizon, day_amt);

	zenith = mix(zenith, dawn_zenith, clamp(dawn_amt, 0.0, 1.0));
	horizon = mix(horizon, dawn_horizon, clamp(dawn_amt, 0.0, 1.0));

	zenith = mix(zenith, dusk_zenith, clamp(dusk_amt, 0.0, 1.0));
	horizon = mix(horizon, dusk_horizon, clamp(dusk_amt, 0.0, 1.0));

	vec3 col = mix(zenith, horizon, horizon_mix);

	// Storm: grey and darken the base sky, and dim everything that sits behind it
	float clear = 1.0 - storm * 0.85;
	col = mix(col, vec3(dot(col, vec3(0.333))) * 0.55, storm);

	// Stars (faded out near sun/moon so they don't cut through discs)
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float star_mask = 1.0 - smoothstep(0.7, 0.99, sun_dot);
	col += vec3(get_stars(dir, night_amt, TIME)) * star_mask * clear;

	// Sun disc and atmospheric halo
	float sun_disc = smoothstep(1.0 - sun_size * 0.5, 1.0 - sun_size * 0.1, sun_dot);
	float sun_halo = pow(sun_dot, 16.0) * sun_glow * 0.35;
	float sun_vis = smoothstep(-0.12, 0.08, sun_dir.y);
	col += sun_color * (sun_disc * 4.0 + sun_halo) * sun_vis * clear;

	// Moon disc and soft glow
	float moon_dot = max(dot(dir, moon_dir), 0.0);
	float moon_disc = smoothstep(1.0 - moon_size * 0.5, 1.0 - moon_size * 0.1, moon_dot);
	float moon_halo = pow(moon_dot, 24.0) * 0.25;
	float moon_vis = smoothstep(-0.12, 0.08, moon_dir.y);
	col += moon_color * (moon_disc * 2.2 + moon_halo) * moon_vis * clear;

	// Clouds. Drawn last so they cover the sun, moon and stars.
	if (dir.y > 0.0) {
		vec2 cuv = dir.xz / (dir.y + 0.2) * cloud_scale + cloud_wind * TIME;
		float n = textureLod(cloud_noise, cuv, 0.0).r * 0.65
				+ textureLod(cloud_noise, cuv * 2.7 + 3.1, 0.0).r * 0.35;

		float thr = 1.0 - cloud_coverage;
		float dens = smoothstep(thr, thr + cloud_softness, n);
		float thin = 1.0 - smoothstep(thr, thr + 0.35, n);   // thin edges catch more light

		float light_amt = clamp(day_amt + (dawn_amt + dusk_amt) * 0.7, 0.0, 1.0);
		float silver = pow(sun_dot, 6.0) * sun_vis;

		vec3 day_cloud = mix(vec3(0.74, 0.78, 0.86), vec3(1.0), clamp(thin + silver * 0.5, 0.0, 1.0));
		day_cloud = mix(day_cloud, vec3(0.30, 0.32, 0.37), storm);

		vec3 night_cloud = night_horizon * 1.8 + moon_color * pow(moon_dot, 6.0) * 0.25 * moon_vis * clear;
		vec3 cloud_col = mix(night_cloud, day_cloud, light_amt);

		// Sunrise / sunset tint, strongest toward the sun
		float twi = clamp(dawn_amt + dusk_amt, 0.0, 1.0);
		cloud_col = mix(cloud_col, horizon * 1.2, twi * (0.3 + 0.7 * pow(sun_dot, 3.0)) * 0.7);

		dens *= smoothstep(0.0, 0.15, dir.y);   // fade into the horizon
		col = mix(col, cloud_col, dens * 0.95);
	}

	COLOR = col;
}