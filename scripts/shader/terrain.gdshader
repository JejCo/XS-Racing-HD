shader_type spatial;

// Textures are optional. With none assigned they default to white,
// so the colours below are used on their own.
uniform sampler2D flat_tex  : source_color, hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slope_tex : source_color, hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D high_tex  : source_color, hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec4 flat_color  : source_color = vec4(0.30, 0.48, 0.22, 1.0); // grass
uniform vec4 slope_color : source_color = vec4(0.38, 0.34, 0.30, 1.0); // rock
uniform vec4 high_color  : source_color = vec4(0.92, 0.94, 0.98, 1.0); // snow

uniform float tex_scale : hint_range(0.01, 2.0) = 0.15;   // tiles per world metre

uniform float slope_threshold : hint_range(0.0, 1.0) = 0.65; // normal.y below this = rock
uniform float slope_blend     : hint_range(0.01, 0.5) = 0.12;

uniform float snow_height = 40.0;
uniform float snow_blend = 8.0;
uniform float snow_slope_limit : hint_range(0.0, 1.0) = 0.5; // no snow on very steep faces

uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 4.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;

varying vec3 world_pos;
varying vec3 world_normal;

vec4 triplanar(sampler2D tex, vec3 p, vec3 w) {
    vec4 x = texture(tex, p.zy * tex_scale);
    vec4 y = texture(tex, p.xz * tex_scale);
    vec4 z = texture(tex, p.xy * tex_scale);
    return x * w.x + y * w.y + z * w.z;
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
    vec3 n = normalize(world_normal);

    // Triplanar weights
    vec3 w = pow(abs(n), vec3(triplanar_sharpness));
    w /= (w.x + w.y + w.z);

    vec3 flat_c  = triplanar(flat_tex,  world_pos, w).rgb * flat_color.rgb;
    vec3 slope_c = triplanar(slope_tex, world_pos, w).rgb * slope_color.rgb;
    vec3 high_c  = triplanar(high_tex,  world_pos, w).rgb * high_color.rgb;

    // Rock on steep faces, grass on flat ones
    float rock_mask = 1.0 - smoothstep(slope_threshold - slope_blend,
                                       slope_threshold + slope_blend, n.y);
    vec3 col = mix(flat_c, slope_c, rock_mask);

    // Snow above a height, but only on gentler slopes
    float snow_mask = smoothstep(snow_height, snow_height + snow_blend, world_pos.y);
    snow_mask *= smoothstep(snow_slope_limit - 0.1, snow_slope_limit + 0.1, n.y);
    col = mix(col, high_c, snow_mask);

    ALBEDO = col;
    ROUGHNESS = roughness_value;
    SPECULAR = 0.2;
}