// Stylised running water, for the river at the bottom of the gorge and for
// waterfalls, recoloured for each world (see scripts/level/scenery.gd): the
// desert's matte sandfalls, a moonlit lake, glowing molten metal, a dark sea.
// No textures: the ripples are a couple of sine waves slid along `flow`.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 deep : source_color = vec3(0.16, 0.27, 0.42);   // the water's own colour
uniform vec3 foam : source_color = vec3(0.62, 0.74, 0.9);    // the light streaks
uniform vec2 tiling = vec2(1.0, 1.0);   // how many ripple patterns fit across the UVs
uniform vec2 flow = vec2(0.0, 0.25);    // how fast the pattern slides (UV units / second)
uniform float streaks = 0.35;           // 0 = flat colour, 1 = lots of foam
uniform float roughness_value = 0.2;    // low = shiny water; 1 = matte (pouring sand)
uniform float specular_value = 0.6;     // 0 = no sky reflections (sand)
uniform float emission_strength = 0.0;  // > 0: it shines by itself (molten metal)

void fragment() {
	vec2 uv = UV * tiling + flow * TIME;
	// Two crossed waves, the first one wobbled by the second, give long uneven
	// streaks instead of a regular grid.
	float wave = sin(uv.x * 13.0 + sin(uv.y * 3.1) * 2.0) * sin(uv.y * 7.0 + uv.x * 1.7);
	float s = smoothstep(0.55, 0.95, wave * 0.5 + 0.5);
	ALBEDO = mix(deep, foam, s * streaks);
	EMISSION = ALBEDO * emission_strength;
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
}
