shader_type spatial;

uniform sampler2D body_atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 shirt_color : source_color = vec4(1.0);

void fragment() {
	vec3 base = texture(body_atlas, UV).rgb;
	vec3 atlas_color = pow(max(base, vec3(0.0)), vec3(1.0 / 2.2));
	// Match the three authored fabric palettes while leaving faces and hands untouched.
	vec3 teal = vec3(0.23, 0.35, 0.32);
	vec3 denim = vec3(0.17, 0.22, 0.29);
	vec3 maroon = vec3(0.41, 0.25, 0.23);
	float distance_to_fabric = min(distance(teal, atlas_color),
		min(distance(denim, atlas_color), distance(maroon, atlas_color)));
	float fabric = 1.0 - smoothstep(0.065, 0.105, distance_to_fabric);
	float threads = sin(UV.x * 1550.0) * sin(UV.y * 1290.0);
	float weave = 1.0 - smoothstep(0.001, 0.003, length(fwidth(UV)));
	vec3 clothing = base * mix(vec3(1.0), shirt_color.rgb, shirt_color.a);
	ALBEDO = mix(base, clothing * (1.0 + threads * 0.032 * weave), fabric);
	ROUGHNESS = mix(0.66, 0.88, fabric);
	SPECULAR = mix(0.31, 0.18, fabric);
}
