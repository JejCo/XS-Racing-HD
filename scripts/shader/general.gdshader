shader_type spatial;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform vec2 scroll_speed = vec2(0.0, 0.0);   // e.g. conveyor belts, water, lava

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.8;
uniform bool use_roughness_tex = false;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;

uniform float detail_scale : hint_range(1.0, 32.0) = 8.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.0;  // 0 = off

uniform bool use_triplanar = false;           // ignores mesh UVs, projects from world space
uniform float triplanar_scale : hint_range(0.01, 2.0) = 0.2;
uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 4.0;

uniform float wetness : hint_range(0.0, 1.0) = 0.0;  // darker and glossier

uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength : hint_range(0.0, 8.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

vec3 triplanar(sampler2D tex, vec3 p, vec3 w, float s) {
    vec3 x = texture(tex, p.zy * s).rgb;
    vec3 y = texture(tex, p.xz * s).rgb;
    vec3 z = texture(tex, p.xy * s).rgb;
    return x * w.x + y * w.y + z * w.z;
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_nrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
    vec2 uv = UV * uv_scale + uv_offset + TIME * scroll_speed;

    vec3 w = pow(abs(normalize(world_nrm)), vec3(triplanar_sharpness));
    w /= (w.x + w.y + w.z);

    vec3 col;
    float rough = roughness_value;

    if (use_triplanar) {
        col = triplanar(albedo_tex, world_pos, w, triplanar_scale);
        if (use_roughness_tex) {
            rough *= triplanar(roughness_tex, world_pos, w, triplanar_scale).r;
        }
    } else {
        col = texture(albedo_tex, uv).rgb;
        if (use_roughness_tex) {
            rough *= texture(roughness_tex, uv).r;
        }
        // Normal map works in UV mode only
        NORMAL_MAP = texture(normal_tex, uv).rgb;
        NORMAL_MAP_DEPTH = normal_strength;
    }

    // Detail overlay: 50% grey is neutral, lighter/darker adds variation
    if (detail_strength > 0.0) {
        vec3 d = use_triplanar
            ? triplanar(detail_tex, world_pos, w, triplanar_scale * detail_scale)
            : texture(detail_tex, uv * detail_scale).rgb;
        col *= mix(vec3(1.0), d * 2.0, detail_strength);
    }

    col *= tint.rgb;

    // Wet surfaces are darker and shinier
    col *= mix(1.0, 0.65, wetness);
    rough = mix(rough, 0.08, wetness);

    ALBEDO = col;
    ROUGHNESS = clamp(rough, 0.0, 1.0);
    METALLIC = metallic_value;
    EMISSION = emission_color.rgb * emission_strength;
}