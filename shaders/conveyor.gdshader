// Conveyor belt: dark belt with chevrons that scroll the way the belt moves.
// The chevrons are drawn in the mesh's own (local) coordinates, so they always
// point along the belt however it is rotated. `offset` is set per conveyor
// from its script (an instance uniform: one material, many belts).
shader_type spatial;

uniform vec3 belt_color : source_color = vec3(0.13, 0.14, 0.18);
uniform vec3 arrow_color : source_color = vec3(0.25, 0.6, 1.0);
uniform float chevron_spacing = 1.2;
instance uniform float offset = 0.0;

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	float top = step(0.5, local_normal.y);
	// Lines where z - |x| * 0.7 is constant form a "V" pointing towards -Z.
	float v = fract((local_pos.z - abs(local_pos.x) * 0.7 + offset) / chevron_spacing);
	float band = 1.0 - smoothstep(0.0, 0.04, abs(v - 0.5) - 0.14);
	float a = band * top;
	ALBEDO = mix(belt_color, arrow_color, a);
	EMISSION = arrow_color * a * 0.7;
	ROUGHNESS = 0.7;
}
