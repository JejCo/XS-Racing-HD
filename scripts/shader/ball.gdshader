shader_type spatial;

uniform vec4 albedo_color : source_color = vec4(0.18, 0.65, 0.95, 1.0);
uniform float roughness : hint_range(0.05, 1.0) = 0.25;
uniform float metallic : hint_range(0.0, 1.0) = 0.05;

// Driven from GDScript on player contact (0.0 = normal, 1.0 = peak squash)
uniform float hit_squash : hint_range(0.0, 0.5) = 0.0;

void vertex() {
	float scale_y = 1.0 - hit_squash;
	float scale_xz = 1.0 / sqrt(max(scale_y, 0.25));
	vec3 scale_vec = vec3(scale_xz, scale_y, scale_xz);

	VERTEX *= scale_vec;
	NORMAL = normalize(NORMAL / scale_vec);
}

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}