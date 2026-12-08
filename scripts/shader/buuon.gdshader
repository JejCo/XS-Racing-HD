shader_type canvas_item;

group_uniforms metallic_chrome_gradient;
uniform vec4 top_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(0.18, 0.84, 1.0, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.05, 0.25, 0.62, 1.0);
uniform float horizon_pos : hint_range(0.05, 0.95) = 0.50;
uniform float horizon_sharpness : hint_range(0.01, 0.5) = 0.14;
uniform float chrome_contrast : hint_range(0.5, 2.0) = 1.15;
uniform float gradient_mix : hint_range(0.0, 1.0) = 1.0;

// Inner bevel, brushed metal grain & specular glint
uniform vec4 bevel_highlight_color : source_color = vec4(1.0, 1.0, 1.0, 0.85);
uniform float bevel_strength : hint_range(0.0, 1.5) = 0.45;
uniform float bevel_offset_px : hint_range(0.5, 6.0) = 1.8;
uniform float metal_grain_strength : hint_range(0.0, 0.5) = 0.08;
uniform float metal_grain_scale : hint_range(10.0, 300.0) = 120.0;
uniform float glint_density : hint_range(0.0, 40.0) = 14.0;
uniform float glint_intensity : hint_range(0.0, 2.5) = 0.65;
uniform float glint_speed : hint_range(0.0, 10.0) = 3.5;

group_uniforms typography_and_motion;
uniform float italic_slant : hint_range(-0.6, 0.6) = 0.18;
uniform float letter_stretch_x : hint_range(0.7, 1.5) = 1.0;
uniform float perspective_x : hint_range(-0.002, 0.002) = 0.0;
uniform float wave_amp : hint_range(0.0, 12.0) = 1.4;
uniform float wave_freq : hint_range(0.0, 30.0) = 6.0;
uniform float wave_speed : hint_range(0.0, 20.0) = 4.5;
uniform float idle_breathe_alpha : hint_range(0.0, 0.6) = 0.12;
uniform float breathe_speed : hint_range(0.0, 10.0) = 2.6;

group_uniforms laser_sheen_and_speedlines;
uniform vec4 laser_color : source_color = vec4(0.65, 0.98, 1.0, 0.95);
uniform float laser_width : hint_range(0.01, 0.4) = 0.075;
uniform float laser_angle : hint_range(-2.0, 2.0) = 0.45;
uniform float laser_speed : hint_range(-5.0, 5.0) = 1.25;
uniform float laser_repeat_gap : hint_range(1.0, 4.0) = 1.8;
uniform float secondary_sheen_mix : hint_range(0.0, 1.0) = 0.35;
uniform float speedline_density : hint_range(0.0, 120.0) = 24.0;
uniform float speedline_strength : hint_range(0.0, 0.6) = 0.12;

group_uniforms edge_glow_and_outline;
uniform vec4 outline_color : source_color = vec4(0.02, 0.08, 0.18, 0.95);
uniform float outline_width : hint_range(0.0, 4.0) = 0.9;
uniform vec4 shadow_color : source_color = vec4(0.0, 0.02, 0.08, 0.75);
uniform vec2 shadow_offset_px = vec2(3.0, 4.0);
uniform vec4 glow_color : source_color = vec4(0.0, 0.88, 1.0, 0.85);
uniform float glow_radius : hint_range(0.0, 8.0) = 2.0;
uniform float glow_intensity : hint_range(0.0, 2.5) = 0.9;
uniform float glow_pulse_speed : hint_range(0.0, 12.0) = 3.2;

group_uniforms scanlines_and_chromatic_shift;
uniform float scanline_density : hint_range(0.0, 150.0) = 48.0;
uniform float scanline_strength : hint_range(0.0, 0.7) = 0.14;
uniform float scanline_scroll : hint_range(-20.0, 20.0) = 6.0;
uniform float chroma_aberration : hint_range(0.0, 4.0) = 0.65;
uniform float glitch_amount : hint_range(0.0, 1.0) = 0.0;
uniform float glitch_speed : hint_range(1.0, 30.0) = 14.0;
uniform float glitch_rgb_split : hint_range(0.0, 6.0) = 2.5;
uniform float scan_wipe : hint_range(0.0, 1.0) = 0.0;
uniform float scan_wipe_edge : hint_range(0.01, 0.25) = 0.06;

group_uniforms hover_and_press_states;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float press_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hover_top_color : source_color = vec4(1.0, 0.96, 0.72, 1.0);
uniform vec4 hover_bottom_color : source_color = vec4(1.0, 0.48, 0.08, 1.0);
uniform vec4 hover_glow_color : source_color = vec4(1.0, 0.72, 0.15, 1.0);
uniform vec4 press_flash_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float hover_lift_px : hint_range(-10.0, 10.0) = 2.5;
uniform float hover_extra_slant : hint_range(-0.3, 0.3) = 0.06;
uniform float hover_boost : hint_range(0.0, 1.0) = 0.30;
uniform float press_sink_px : hint_range(0.0, 10.0) = 3.0;
uniform float press_dim : hint_range(0.0, 0.6) = 0.16;
uniform float press_flash : hint_range(0.0, 1.0) = 0.0;

varying vec2 local_pos;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i + vec2(0.0, 0.0)), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float star_glint(vec2 cell_uv, float seed, float time_val) {
	float phase = time_val * glint_speed + seed * 6.2831;
	float twinkle = pow(max(0.0, sin(phase)), 8.0);
	vec2 d = abs(cell_uv - 0.5) * 2.0;
	float cross_ray = 1.0 - smoothstep(0.0, 0.28, min(d.x, d.y)) * smoothstep(0.15, 0.95, max(d.x, d.y));
	float core = 1.0 - smoothstep(0.0, 0.45, length(cell_uv - 0.5) * 2.0);
	return max(cross_ray * 0.75, core) * twinkle * step(0.62, hash11(seed + 9.1));
}

void vertex() {
	local_pos = VERTEX;

	// Horizontal stretch + aerodynamic forward slant + subtle perspective pinch
	float active_slant = italic_slant + hover_amount * hover_extra_slant;
	float persp_scale = 1.0 + VERTEX.y * perspective_x;
	VERTEX.x = (VERTEX.x * letter_stretch_x - VERTEX.y * active_slant) * persp_scale;

	// High-speed wave + hover lift + tactile press sink
	float wave = sin(TIME * wave_speed - VERTEX.x * wave_freq * 0.02) * wave_amp;
	VERTEX.y += wave * (0.45 + hover_amount * 0.55) - hover_amount * hover_lift_px + press_amount * press_sink_px;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 uv = UV;

	// Micro-glitch horizontal jitter bursts
	float glitch_burst = 0.0;
	if (glitch_amount > 0.001) {
		float t_step = floor(TIME * glitch_speed);
		float slice = floor(local_pos.y * 0.18 + t_step * 3.7);
		float trigger = step(0.84 - glitch_amount * 0.18, hash11(slice + t_step));
		float offset_px = (hash11(slice + 17.3 + t_step) - 0.5) * 18.0 * glitch_amount * trigger;
		uv.x += offset_px * px.x;
		glitch_burst = trigger * glitch_amount;
	}

	// Chromatic RGB sampling on glyph alpha
	float split_px = chroma_aberration * (1.0 + hover_amount * 0.8 + press_amount * 0.5) + glitch_burst * glitch_rgb_split;
	float a_r = texture(TEXTURE, uv + vec2(px.x * split_px, 0.0)).a;
	float a_g = texture(TEXTURE, uv).a;
	float a_b = texture(TEXTURE, uv - vec2(px.x * split_px, 0.0)).a;
	float glyph_a = a_g;

	// Drop-shadow alpha sample (offset behind the glyph & outline)
	float shadow_a = texture(TEXTURE, uv - px * shadow_offset_px).a * shadow_color.a;

	// Tight dark outline sample
	vec2 out_step = px * outline_width;
	float out_a = 0.0;
	if (outline_width > 0.01) {
		out_a = max(out_a, texture(TEXTURE, uv + vec2(out_step.x, 0.0)).a);
		out_a = max(out_a, texture(TEXTURE, uv - vec2(out_step.x, 0.0)).a);
		out_a = max(out_a, texture(TEXTURE, uv + vec2(0.0, out_step.y)).a);
		out_a = max(out_a, texture(TEXTURE, uv - vec2(0.0, out_step.y)).a);
		vec2 out_diag = out_step * 0.7071;
		out_a = max(out_a, texture(TEXTURE, uv + out_diag).a);
		out_a = max(out_a, texture(TEXTURE, uv - out_diag).a);
	}

	// Outer holographic glow sample (8-tap)
	vec2 g_step = px * glow_radius;
	float glow_a = 0.0;
	if (glow_radius > 0.01) {
		glow_a = max(glow_a, texture(TEXTURE, uv + vec2(g_step.x, 0.0)).a);
		glow_a = max(glow_a, texture(TEXTURE, uv - vec2(g_step.x, 0.0)).a);
		glow_a = max(glow_a, texture(TEXTURE, uv + vec2(0.0, g_step.y)).a);
		glow_a = max(glow_a, texture(TEXTURE, uv - vec2(0.0, g_step.y)).a);
		vec2 diag_step = g_step * 0.7071;
		glow_a = max(glow_a, texture(TEXTURE, uv + diag_step).a);
		glow_a = max(glow_a, texture(TEXTURE, uv - diag_step).a);
		glow_a = max(glow_a, texture(TEXTURE, uv + vec2(diag_step.x, -diag_step.y)).a);
		glow_a = max(glow_a, texture(TEXTURE, uv + vec2(-diag_step.x, diag_step.y)).a);
	}

	// 3-stop chrome horizon gradient
	float v = clamp(uv.y, 0.0, 1.0);
	float low_edge = max(0.0, horizon_pos - horizon_sharpness);
	float high_edge = min(1.0, horizon_pos + horizon_sharpness);
	vec3 upper = mix(top_color.rgb, mid_color.rgb, smoothstep(0.0, max(low_edge, 0.001), v));
	vec3 lower = mix(mid_color.rgb, bottom_color.rgb, smoothstep(min(high_edge, 0.999), 1.0, v));
	vec3 idle_grad = v < horizon_pos ? upper : lower;

	// Blend toward hover nitro/gold gradient when hovered
	vec3 hover_grad = mix(hover_top_color.rgb, hover_bottom_color.rgb, v);
	vec3 target_grad = mix(idle_grad, hover_grad, hover_amount);
	target_grad = clamp((target_grad - 0.5) * chrome_contrast + 0.5, 0.0, 1.5);
	vec3 base_rgb = mix(COLOR.rgb, target_grad, gradient_mix);

	// Brushed horizontal metal grain
	if (metal_grain_strength > 0.001) {
		float grain = value_noise(vec2(uv.x * metal_grain_scale * 0.15, uv.y * metal_grain_scale));
		base_rgb *= (1.0 - metal_grain_strength * (0.5 - grain));
	}

	// Inner top/left bevel highlight
	float bevel_alpha = 0.0;
	if (bevel_strength > 0.001 && bevel_offset_px > 0.01) {
		vec2 b_step = px * bevel_offset_px;
		float shifted_a = texture(TEXTURE, uv - vec2(b_step.x * 0.6, b_step.y)).a;
		bevel_alpha = clamp(glyph_a - shifted_a, 0.0, 1.0) * bevel_strength;
		base_rgb = mix(base_rgb, bevel_highlight_color.rgb, clamp(bevel_alpha * bevel_highlight_color.a, 0.0, 1.0));
	}

	// Horizontal speed-streaks + CRT micro-scanlines
	float streak = 0.5 + 0.5 * sin(local_pos.y * speedline_density * 0.25 + local_pos.x * 0.03 - TIME * 14.0);
	base_rgb *= (1.0 - speedline_strength * (1.0 - streak));

	float scan = 0.5 + 0.5 * sin(local_pos.y * scanline_density * 0.15 - TIME * scanline_scroll);
	base_rgb *= (1.0 - scanline_strength * (1.0 - scan));

	// Primary + secondary offset laser sheen sweeps
	float sweep_coord = (local_pos.x * 0.0022) + (local_pos.y * 0.004 * laser_angle);
	float speed_mod = laser_speed + hover_amount * 0.55;
	float cycle = fract(TIME * speed_mod) * laser_repeat_gap - (laser_repeat_gap * 0.25);
	float laser_band = 1.0 - smoothstep(0.0, laser_width, abs(sweep_coord - cycle));

	float cycle_2 = fract(TIME * speed_mod + 0.45) * laser_repeat_gap - (laser_repeat_gap * 0.25);
	float laser_band_2 = (1.0 - smoothstep(0.0, laser_width * 0.55, abs(sweep_coord - cycle_2))) * secondary_sheen_mix;

	vec3 active_laser = mix(laser_color.rgb, vec3(1.0), 0.45);
	float total_laser = clamp(laser_band + laser_band_2, 0.0, 1.0);
	base_rgb = mix(base_rgb, active_laser, total_laser * laser_color.a * (0.75 + hover_amount * 0.25));

	// Specular star glints inside the glyph silhouette
	if (glint_density > 0.01 && glint_intensity > 0.001) {
		vec2 glint_grid = uv * glint_density;
		vec2 cell_id = floor(glint_grid);
		vec2 cell_f = fract(glint_grid);
		float glint = star_glint(cell_f, hash21(cell_id), TIME) * glyph_a;
		base_rgb += vec3(1.0, 0.98, 0.92) * glint * glint_intensity * (1.0 + hover_amount * 0.4);
	}

	// Layer drop shadow, outline, and outer neon glow
	float outline_mask = clamp(out_a - glyph_a, 0.0, 1.0);
	float glow_pulse = 0.8 + 0.2 * sin(TIME * glow_pulse_speed);
	float glow_mask = clamp(glow_a - max(glyph_a, out_a), 0.0, 1.0) * glow_pulse;
	float shadow_mask = clamp(shadow_a - max(glyph_a, max(out_a, glow_mask)), 0.0, 1.0);
	vec3 active_glow = mix(glow_color.rgb, hover_glow_color.rgb, hover_amount);

	vec3 comp_rgb = mix(shadow_color.rgb, base_rgb, smoothstep(0.05, 0.45, glyph_a));
	comp_rgb = mix(comp_rgb, outline_color.rgb, outline_mask * outline_color.a);
	comp_rgb += active_glow * glow_mask * glow_intensity * (1.0 + hover_amount * 0.5);

	// Chromatic edge fringe tint + glitch flash
	vec3 fringe = vec3(
		clamp(a_r - glyph_a, 0.0, 1.0),
		0.0,
		clamp(a_b - glyph_a, 0.0, 1.0)
	);
	comp_rgb += fringe * (0.55 + glitch_burst * 0.6);

	if (press_flash > 0.001) {
		comp_rgb = mix(comp_rgb, press_flash_color.rgb, press_flash * glyph_a * 0.75);
	}

	// State brightness & idle arcade "Press Start" breathe
	float breathe = 1.0 - idle_breathe_alpha * (0.5 - 0.5 * cos(TIME * breathe_speed)) * (1.0 - hover_amount);
	comp_rgb *= (1.0 + hover_amount * hover_boost - press_amount * press_dim);

	// Optional horizontal wipe reveal/transition (0.0 = hidden, 1.0 = full)
	float wipe_alpha = 1.0;
	if (scan_wipe < 0.999) {
		float edge_pos = scan_wipe * (1.0 + scan_wipe_edge * 2.0) - scan_wipe_edge;
		wipe_alpha = smoothstep(edge_pos - scan_wipe_edge, edge_pos + scan_wipe_edge, uv.x);
	}

	float total_alpha = max(glyph_a, max(outline_mask * outline_color.a, max(glow_mask * glow_color.a * 0.65, shadow_mask)));
	COLOR = vec4(comp_rgb, clamp(total_alpha * wipe_alpha, 0.0, 1.0) * COLOR.a * breathe);
}