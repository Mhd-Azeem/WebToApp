shader_type spatial;

uniform sampler2D body_atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 shirt_color : source_color = vec4(1.0);
uniform vec4 cotton : source_color = vec4(0.34, 0.47, 0.44, 1.0);
uniform vec4 denim : source_color = vec4(0.23, 0.28, 0.35, 1.0);
uniform vec4 shoes : source_color = vec4(0.13, 0.14, 0.14, 1.0);
uniform vec4 skin : source_color = vec4(0.65, 0.43, 0.31, 1.0);

void fragment() {
	float height = UV2.y;
	float width = abs(UV2.x);
	float neck_height = 1.50 + 0.055 * smoothstep(0.035, 0.112, width);
	float collar = 1.0 - smoothstep(0.005, 0.014, abs(height-neck_height));
	float sleeve = 1.0 - smoothstep(0.379, 0.389, width);
	float shirt = smoothstep(0.978, 0.989, height) * (1.0 - smoothstep(neck_height, neck_height+0.008, height)) * sleeve;
	float seam = 1.0 - smoothstep(0.001, 0.007, width);
	float hem = 1.0 - smoothstep(0.002, 0.012, abs(height-0.989));
	float pocket = smoothstep(0.073, 0.079, UV2.x) * (1.0-smoothstep(0.121, 0.126, UV2.x));
	pocket *= smoothstep(1.264, 1.275, height) * (1.0-smoothstep(1.337, 1.344, height));
	float jersey = 1.0 + sin(height*220.0)*sin(UV2.x*240.0)*0.032;
	float placket = seam * smoothstep(1.37, 1.42, height);
	vec3 cloth = cotton.rgb * mix(vec3(1.0), shirt_color.rgb, 0.58) * jersey;
	cloth *= 1.0 - 0.22 * max(max(collar, hem), max(pocket*0.50, placket));
	vec3 bare = texture(body_atlas, UV).rgb;
	float forearm = smoothstep(0.375, 0.40, width) * (1.0 - smoothstep(0.62, 0.72, width));
	bare = mix(bare, skin.rgb, forearm);
	float jeans = (1.0 - smoothstep(0.98, 0.99, height)) * smoothstep(0.095, 0.108, height);
	float leg_seam = 1.0 - smoothstep(0.003, 0.012, abs(width-0.17));
	vec3 trousers = denim.rgb * (0.86 + 0.14 * smoothstep(0.2, 0.8, height) - leg_seam * 0.11);
	vec3 boots = shoes.rgb * (0.8 + 0.30 * smoothstep(0.025, 0.045, height));
	ALBEDO = mix(mix(mix(bare, boots, 1.0-smoothstep(0.097, 0.107, height)), trousers, jeans), cloth, shirt);
	ROUGHNESS = mix(0.65, 0.88, max(jeans, shirt));
	SPECULAR = 0.24;
}
