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
uniform float sun_rays     : hint_range(0.0, 2.0) = 0.35;

uniform vec3 moon_color    : source_color = vec3(0.75, 0.85, 1.0);
uniform float moon_size    : hint_range(0.001, 0.2) = 0.03;

uniform float star_density : hint_range(50.0, 600.0) = 260.0;
uniform float star_twinkle : hint_range(0.0, 10.0) = 3.0;
uniform float horizon_curve: hint_range(0.5, 8.0) = 3.0;

// Night deep-sky: Milky Way, galaxies, planets, meteors
uniform float milky_way_intensity : hint_range(0.0, 3.0) = 0.85;
uniform float milky_way_tilt_deg  : hint_range(-90.0, 90.0) = 32.0;
uniform vec3  milky_way_core_col  : source_color = vec3(1.0, 0.78, 0.56);
uniform vec3  milky_way_arm_col   : source_color = vec3(0.36, 0.56, 0.95);
uniform float galaxy_intensity    : hint_range(0.0, 3.0) = 0.9;
uniform float planet_brightness   : hint_range(0.0, 5.0) = 1.6;
uniform float meteor_frequency    : hint_range(0.0, 1.0) = 0.25;

// Daytime extras: atmospheric haze, cirrus wisps, contrails
uniform float day_haze_strength   : hint_range(0.0, 1.5) = 0.35;
uniform float cirrus_strength     : hint_range(0.0, 1.5) = 0.35;
uniform float contrail_strength   : hint_range(0.0, 1.5) = 0.25;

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

vec3 hash33(vec3 p) {
	p = vec3(
		dot(p, vec3(127.1, 311.7, 74.7)),
		dot(p, vec3(269.5, 183.3, 246.1)),
		dot(p, vec3(113.5, 271.9, 124.6))
	);
	return fract(sin(p) * 43758.5453123);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);

	float nxy0 = mix(nx00, nx10, u.y);
	float nxy1 = mix(nx01, nx11, u.y);

	return mix(nxy0, nxy1, u.z);
}

float fbm3(vec3 p) {
	float val = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		val += amp * noise3(p);
		p = p * 2.03 + vec3(13.7, 29.3, 7.1);
		amp *= 0.5;
	}
	return val;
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

// Tilted galactic coordinate space for the Milky Way band
vec3 to_galactic(vec3 dir) {
	float tilt = radians(milky_way_tilt_deg);
	vec3 g = vec3(
		dir.x * cos(tilt) - dir.y * sin(tilt),
		dir.x * sin(tilt) + dir.y * cos(tilt),
		dir.z
	);
	return normalize(g);
}

vec3 get_milky_way(vec3 dir, float night_amt) {
	if (night_amt <= 0.01 || milky_way_intensity <= 0.001 || dir.y <= 0.0) {
		return vec3(0.0);
	}
	vec3 gdir = to_galactic(dir);

	// Band concentrated near galactic latitude gdir.y == 0
	float lat = abs(gdir.y);
	float warp = (fbm3(gdir * 3.5) - 0.5) * 0.22;
	float band = exp(-pow((lat + warp) * 5.2, 2.0));

	// Clumpy star clouds and dark dust lane
	float clouds = fbm3(gdir * 6.0 + vec3(0.0, 0.0, 4.2));
	float fine_stars = noise3(gdir * 28.0);
	float dust_lane = smoothstep(0.38, 0.68, noise3(gdir * 9.5 + vec3(2.1, -1.4, 0.8)));
	float dust_mask = mix(1.0, 0.35, dust_lane * exp(-pow((lat + warp) * 14.0, 2.0)));

	// Brighter bulge toward one galactic longitude
	float core_focus = pow(max(dot(gdir, normalize(vec3(0.75, 0.0, 0.66))), 0.0), 4.0);

	vec3 base_col = mix(milky_way_arm_col, milky_way_core_col, clamp(core_focus * 0.85 + clouds * 0.35, 0.0, 1.0));
	float density = band * (0.35 + 0.85 * clouds) * dust_mask;
	float sparkles = smoothstep(0.76, 0.98, fine_stars) * band * 0.45;

	float above_horizon = smoothstep(0.0, 0.22, dir.y);
	return base_col * (density * 0.28 + sparkles) * milky_way_intensity * above_horizon * night_amt;
}

vec3 get_galaxies(vec3 dir, float night_amt) {
	if (night_amt <= 0.01 || galaxy_intensity <= 0.001 || dir.y <= 0.04) {
		return vec3(0.0);
	}

	// Sparse celestial cells holding small spiral/elliptical galaxies
	vec3 cell = floor(dir * 18.0);
	vec3 cell_center = normalize(cell + 0.5);
	float h = hash31(cell);
	if (h < 0.965) {
		return vec3(0.0);
	}

	// Build local tangent basis around the galaxy center
	vec3 up_ref = abs(cell_center.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(up_ref, cell_center));
	vec3 bitangent = cross(cell_center, tangent);

	vec3 delta = dir - cell_center;
	vec2 uv = vec2(dot(delta, tangent), dot(delta, bitangent)) * 42.0;

	// Tilt and stretch into an elliptical/spiral disk
	float ang = h * TAU;
	float ca = cos(ang);
	float sa = sin(ang);
	uv = vec2(uv.x * ca - uv.y * sa, (uv.x * sa + uv.y * ca) * 1.75);

	float r = length(uv);
	float theta = atan(uv.y, uv.x);
	float spiral = 0.5 + 0.5 * sin(theta * 2.0 - r * 3.5 + h * 12.0);

	float core = exp(-r * r * 7.5);
	float disk = exp(-r * 2.4) * mix(0.55, 1.25, spiral) * (1.0 - smoothstep(0.55, 1.2, r));

	vec3 gal_col = mix(vec3(0.62, 0.76, 1.0), vec3(1.0, 0.90, 0.72), core);
	float above_horizon = smoothstep(0.04, 0.25, dir.y);
	return gal_col * (core * 1.1 + disk * 0.45) * galaxy_intensity * above_horizon * night_amt;
}

vec3 get_planets(vec3 dir, float night_amt) {
	if (night_amt <= 0.01 || planet_brightness <= 0.001 || dir.y <= 0.03) {
		return vec3(0.0);
	}

	// A few bright wandering planets near a tilted ecliptic plane
	vec3 p1 = normalize(vec3(0.62, 0.48, 0.62));    // warm amber/mars-like
	vec3 p2 = normalize(vec3(-0.74, 0.55, 0.39));   // bright cream/jupiter-like
	vec3 p3 = normalize(vec3(0.18, 0.72, -0.67));   // pale gold/saturn-like
	vec3 p4 = normalize(vec3(-0.42, 0.38, -0.82));  // cool ice-blue/neptune-like

	float d1 = smoothstep(0.99965, 0.99992, max(dot(dir, p1), 0.0));
	float d2 = smoothstep(0.99955, 0.99990, max(dot(dir, p2), 0.0));
	float d3 = smoothstep(0.99968, 0.99993, max(dot(dir, p3), 0.0));
	float d4 = smoothstep(0.99972, 0.99994, max(dot(dir, p4), 0.0));

	vec3 col = vec3(0.0);
	col += vec3(1.00, 0.56, 0.36) * d1 * 1.4;
	col += vec3(1.00, 0.96, 0.84) * d2 * 2.1;
	col += vec3(0.96, 0.84, 0.58) * d3 * 1.5;
	col += vec3(0.58, 0.80, 1.00) * d4 * 1.2;

	float above_horizon = smoothstep(0.03, 0.2, dir.y);
	return col * planet_brightness * above_horizon * night_amt;
}

vec3 get_meteors(vec3 dir, float night_amt, float t_sec) {
	if (night_amt <= 0.05 || meteor_frequency <= 0.001 || dir.y <= 0.08) {
		return vec3(0.0);
	}

	// 4.5-second cycle per meteor slot
	float cycle_len = 4.5;
	float cycle_id = floor(t_sec / cycle_len);
	float cycle_t = fract(t_sec / cycle_len);

	float slot_h = hash31(vec3(cycle_id, 3.1, 9.7));
	if (slot_h > meteor_frequency) {
		return vec3(0.0);
	}

	// Active during first 28% of the cycle
	float active = step(cycle_t, 0.28);
	if (active <= 0.0) {
		return vec3(0.0);
	}
	float prog = cycle_t / 0.28;
	float fade = sin(prog * PI);

	vec3 rnd = hash33(vec3(cycle_id, 11.3, 5.9));
	vec3 start_dir = normalize(vec3((rnd.x - 0.5) * 1.4, 0.35 + rnd.y * 0.45, (rnd.z - 0.5) * 1.4));
	vec3 travel_dir = normalize(vec3(0.45 + (rnd.x - 0.5) * 0.6, -0.55 - rnd.y * 0.25, 0.35));

	vec3 head_dir = normalize(start_dir + travel_dir * (prog * 0.35));
	vec3 tail_dir = normalize(head_dir - travel_dir * 0.09);

	vec3 seg = head_dir - tail_dir;
	float seg_len2 = max(dot(seg, seg), 0.00001);
	float h_proj = clamp(dot(dir - tail_dir, seg) / seg_len2, 0.0, 1.0);
	vec3 closest = tail_dir + seg * h_proj;

	float dist = length(dir - closest);
	float streak = exp(-dist * dist * 45000.0) * smoothstep(0.0, 0.85, h_proj);

	return vec3(0.85, 0.93, 1.0) * streak * fade * 3.5 * night_amt;
}

// High-altitude wispy cirrus clouds for daytime/twilight depth
float get_cirrus(vec3 dir, float t_sec) {
	if (dir.y <= 0.05) {
		return 0.0;
	}
	vec2 uv = dir.xz / (dir.y + 0.35) * 0.55 + cloud_wind * 1.8 * t_sec;
	// Stretch along one axis for fibrous streaks
	vec3 p1 = vec3(uv.x * 1.4, uv.y * 5.2, t_sec * 0.004);
	vec3 p2 = vec3(uv.x * 2.8 + 4.1, uv.y * 9.5 - 2.3, t_sec * 0.006);
	float wisp = fbm3(p1) * 0.65 + noise3(p2) * 0.35;
	float mask = smoothstep(0.56, 0.84, wisp) * smoothstep(0.05, 0.3, dir.y);
	return mask;
}

// Subtle aircraft contrails across the upper sky
float get_contrails(vec3 dir, float t_sec) {
	if (dir.y <= 0.12 || contrail_strength <= 0.001) {
		return 0.0;
	}
	vec2 p = dir.xz / (dir.y + 0.45);
	// Rotate coordinates for an angled flight path + slow wind drift
	float ang = 0.52;
	vec2 r = vec2(
		p.x * cos(ang) - p.y * sin(ang),
		p.x * sin(ang) + p.y * cos(ang)
	) + cloud_wind * 2.5 * t_sec;

	float line_dist = abs(r.y - 0.18);
	float spread = 0.008 + 0.012 * clamp(fract(t_sec * 0.015), 0.0, 1.0);
	float line = exp(-(line_dist * line_dist) / (spread * spread));

	// Break up along the trail with soft noise
	float breakup = smoothstep(0.25, 0.75, noise3(vec3(r * 6.0, 1.7)));
	float bounds = smoothstep(-0.9, -0.4, r.x) * (1.0 - smoothstep(0.3, 0.85, r.x));
	float above_horizon = smoothstep(0.12, 0.35, dir.y);

	return line * breakup * bounds * above_horizon * contrail_strength;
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

	// Daytime atmospheric scattering / horizon haze
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float sun_vis = smoothstep(-0.12, 0.08, sun_dir.y);
	float day_light = clamp(day_amt + (dawn_amt + dusk_amt) * 0.6, 0.0, 1.0);
	float haze_band = pow(1.0 - up, 4.5);
	vec3 haze_col = mix(horizon, sun_color, pow(sun_dot, 5.0) * 0.45);
	col = mix(col, haze_col, haze_band * day_haze_strength * day_light);

	// Storm: grey and darken the base sky, and dim everything that sits behind it
	float clear = 1.0 - storm * 0.85;
	col = mix(col, vec3(dot(col, vec3(0.333))) * 0.55, storm);

	// Night sky features: Milky Way, galaxies, stars, planets, meteors
	float star_mask = 1.0 - smoothstep(0.7, 0.99, sun_dot);
	col += get_milky_way(dir, night_amt) * star_mask * clear;
	col += get_galaxies(dir, night_amt) * star_mask * clear;
	col += vec3(get_stars(dir, night_amt, TIME)) * star_mask * clear;
	col += get_planets(dir, night_amt) * star_mask * clear;
	col += get_meteors(dir, night_amt, TIME) * clear;

	// Daytime upper-atmosphere features: contrails & cirrus wisps
	float cirrus = get_cirrus(dir, TIME);
	float contrail = get_contrails(dir, TIME);
	vec3 wisp_col = mix(vec3(0.86, 0.92, 0.99), sun_color, pow(sun_dot, 4.0) * 0.35 + (dawn_amt + dusk_amt) * 0.4);
	col = mix(col, wisp_col, clamp((cirrus + contrail * 0.65) * day_light * clear, 0.0, 0.85));

	// Sun disc, atmospheric halo, and subtle radial sun rays
	float sun_disc = smoothstep(1.0 - sun_size * 0.5, 1.0 - sun_size * 0.1, sun_dot);
	float sun_halo = pow(sun_dot, 16.0) * sun_glow * 0.35;
	float ray_angle = atan(dir.y - sun_dir.y, dir.x - sun_dir.x);
	float rays = (0.65 + 0.35 * sin(ray_angle * 12.0 + TIME * 0.15)) * pow(sun_dot, 8.0) * sun_rays * day_light;
	col += sun_color * (sun_disc * 4.0 + sun_halo + rays) * sun_vis * clear;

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