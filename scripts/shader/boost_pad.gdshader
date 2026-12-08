shader_type spatial;
// Animated boost pad: glowing chevrons scrolling in the direction of travel,
// a pulsing border, and a flash when a racer hits the pad.
//
// Put this on a flat MeshInstance3D (PlaneMesh is fine) lying on the road, sized like the
// pad's collision box. Raise it ~0.02 m above the road to avoid z-fighting.
//
// UV layout expected: U = across the pad, V = along the pad.
//   Arrows going the wrong way?  tick "reverse".
//   Stripes running sideways?    tick "swap_uv".
//
// Additive blending: black = invisible, so colours only ever add light to the road.
// Intensity above 1 glows if your WorldEnvironment has Glow enabled.

render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color_a : source_color = vec4(1.0, 0.45, 0.05, 1.0);   // back of the pad
uniform vec4 color_b : source_color = vec4(1.0, 0.95, 0.35, 1.0);   // front of the pad
uniform float intensity : hint_range(0.0, 8.0) = 2.5;
uniform float base_glow : hint_range(0.0, 1.0) = 0.12;             // faint fill behind the arrows

uniform float chevron_count : hint_range(1.0, 12.0) = 4.0;         // arrows along the pad
uniform float chevron_slope : hint_range(0.0, 3.0) = 0.9;          // 0 = straight bars, higher = sharper arrow
uniform float chevron_width : hint_range(0.05, 0.9) = 0.35;        // thickness of each arrow
uniform float chevron_softness : hint_range(0.01, 0.5) = 0.08;
uniform float scroll_speed = 1.2;                                  // arrows per second
uniform bool reverse = false;
uniform bool swap_uv = false;

uniform float border_width : hint_range(0.0, 0.3) = 0.06;
uniform float border_strength : hint_range(0.0, 2.0) = 1.0;
uniform float edge_fade : hint_range(0.01, 0.5) = 0.15;            // soft fade at the pad ends and sides

uniform float pulse_speed = 4.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.25;

// Set from boost_zone.gd when a racer hits the pad (1 = full flash, fades back to 0).
// "instance" lets every pad share one material but flash independently.
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec2 uv = swap_uv ? UV.yx : UV;

    float across = (uv.x - 0.5) * 2.0;                  // -1 .. 1
    float a = reverse ? 1.0 - uv.y : uv.y;              // 0 .. 1, increases in the travel direction

    // Chevrons: the phase gets larger toward the sides, so the tip leads.
    float p = a * chevron_count + abs(across) * chevron_slope - TIME * scroll_speed;
    float f = fract(p);
    float band = smoothstep(0.0, chevron_softness, f)
               * (1.0 - smoothstep(chevron_width, chevron_width + chevron_softness, f));
    // Brighter on the leading edge of each arrow
    band *= mix(0.35, 1.0, clamp(f / chevron_width, 0.0, 1.0));

    // Fade out toward the sides and ends
    float side_fade = 1.0 - smoothstep(1.0 - edge_fade, 1.0, abs(across));
    float end_fade = smoothstep(0.0, edge_fade, a) * (1.0 - smoothstep(1.0 - edge_fade, 1.0, a));
    float fade = side_fade * end_fade;

    float pulse = 1.0 + pulse_amount * sin(TIME * pulse_speed);

    // Border ring (not faded, so the pad outline stays readable)
    float d = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
    float border = 1.0 - smoothstep(border_width * 0.6, border_width, d);

    float energy = band * fade + base_glow * fade * pulse + border * border_strength * pulse;

    vec3 col = mix(color_a.rgb, color_b.rgb, a);
    col = mix(col, vec3(1.0), flash * 0.6);             // flash goes white-hot

    ALBEDO = col * intensity * (1.0 + flash * 2.0);
    ALPHA = clamp(energy, 0.0, 1.0);
}