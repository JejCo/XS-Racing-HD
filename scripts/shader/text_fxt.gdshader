shader_type canvas_item;

// Vertical Gradient
uniform vec4 top_color : source_color = vec4(1.0, 0.94, 0.48, 1.0);
uniform vec4 bottom_color : source_color = vec4(1.0, 0.32, 0.25, 1.0);
uniform float gradient_mix : hint_range(0.0, 1.0) = 1.0;

// Wave Motion & Chromatic Split
uniform float wave_amp : hint_range(0.0, 16.0) = 2.5;
uniform float wave_freq : hint_range(0.0, 20.0) = 6.0;
uniform float wave_speed : hint_range(0.0, 15.0) = 4.0;
uniform float chroma_split : hint_range(0.0, 6.0) = 1.5;

// Stylized Scanlines & Edge Glow
uniform float scanline_density : hint_range(0.0, 120.0) = 36.0;
uniform float scanline_strength : hint_range(0.0, 0.8) = 0.22;
uniform vec4 rim_color : source_color = vec4(0.35, 0.95, 1.0, 0.85);
uniform float rim_width : hint_range(0.0, 4.0) = 1.25;
uniform float pulse_speed : hint_range(0.0, 10.0) = 3.0;

// Shine Sweep
uniform vec4 shine_color : source_color = vec4(1.0, 1.0, 1.0, 0.85);
uniform float shine_width : hint_range(0.01, 0.5) = 0.12;
uniform float shine_speed : hint_range(0.0, 5.0) = 1.1;

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
	VERTEX.y += sin(TIME * wave_speed + UV.x * wave_freq) * wave_amp;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float pulse = 0.75 + 0.25 * sin(TIME * pulse_speed);

	// Offset red and blue channels slightly for a stylized arcade/CRT split
	vec2 split_uv = px * chroma_split * (0.6 + 0.4 * sin(TIME * wave_speed + UV.x * wave_freq));
	float r_alpha = texture(TEXTURE, UV + vec2(split_uv.x, 0.0)).a;
	float g_alpha = texture(TEXTURE, UV).a;
	float b_alpha = texture(TEXTURE, UV - vec2(split_uv.x, 0.0)).a;

	float base_alpha = max(g_alpha, max(r_alpha, b_alpha) * 0.75) * COLOR.a;

	// Vertical gradient across glyph UV
	float v_uv = clamp(UV.y, 0.0, 1.0);
	vec3 grad = mix(top_color.rgb, bottom_color.rgb, v_uv);
	vec3 split_tint = vec3(
		r_alpha > 0.01 ? mix(grad.r, 1.0, 0.35) : 0.0,
		g_alpha > 0.01 ? grad.g : 0.0,
		b_alpha > 0.01 ? mix(grad.b, 1.0, 0.35) : 0.0
	);
	vec3 base_rgb = mix(COLOR.rgb, mix(grad, split_tint, 0.65), gradient_mix);

	// Subtle horizontal scanlines across the control
	float scan = 0.5 + 0.5 * sin(local_pos.y * scanline_density * 0.1 - TIME * 6.0);
	base_rgb *= (1.0 - scanline_strength * (1.0 - scan));

	// Edge/rim highlight using nearby alpha falloff
	float neighbor_a = 0.0;
	vec2 r_step = px * rim_width;
	neighbor_a = max(neighbor_a, texture(TEXTURE, UV + vec2(r_step.x, 0.0)).a);
	neighbor_a = max(neighbor_a, texture(TEXTURE, UV - vec2(r_step.x, 0.0)).a);
	neighbor_a = max(neighbor_a, texture(TEXTURE, UV + vec2(0.0, r_step.y)).a);
	neighbor_a = max(neighbor_a, texture(TEXTURE, UV - vec2(0.0, r_step.y)).a);
	float rim_mask = clamp(neighbor_a - g_alpha, 0.0, 1.0) * pulse;
	base_rgb = mix(base_rgb, rim_color.rgb, rim_mask * rim_color.a);

	// Diagonal shine sweep
	float pos = fract(TIME * shine_speed);
	float band = smoothstep(shine_width, 0.0, abs((UV.x + UV.y * 0.35) - (pos * 1.4 - 0.2)));
	vec3 final_rgb = mix(base_rgb, shine_color.rgb, band * shine_color.a);

	// Keep slight edge halo visible when rim_width > 0
	float final_alpha = clamp(base_alpha + rim_mask * rim_color.a * 0.65, 0.0, 1.0);

	COLOR = vec4(final_rgb, final_alpha);
}