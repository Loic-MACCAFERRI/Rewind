// World-space grid material for level geometry.
// A 1 m grid makes distances readable, which is a big help when judging jumps.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.36, 0.40, 0.48);
uniform vec3 line_color : source_color = vec3(0.47, 0.52, 0.62);
uniform float grid_size = 1.0;
uniform float line_width = 0.025;
uniform float roughness_value = 0.85;
uniform vec3 emission_color : source_color = vec3(0.0);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid(vec2 p) {
	vec2 g = abs(fract(p / grid_size - 0.5) - 0.5) * grid_size;
	float d = min(g.x, g.y);
	float aa = fwidth(d) * 1.5;
	return 1.0 - smoothstep(line_width, line_width + aa, d);
}

void fragment() {
	vec3 n = abs(world_normal);
	float l;
	if (n.y > n.x && n.y > n.z) {
		l = grid(world_pos.xz);
	} else if (n.x > n.z) {
		l = grid(world_pos.zy);
	} else {
		l = grid(world_pos.xy);
	}
	// Side faces slightly darker than tops, so ledges are easy to read.
	float side = 1.0 - 0.18 * (1.0 - n.y);
	ALBEDO = mix(base_color, line_color, l) * side;
	ROUGHNESS = roughness_value;
	EMISSION = emission_color;
}
