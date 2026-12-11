// Menu page background: dark navy, lit softly from the top, with an optional
// perspective floor grid (title screen) that recedes to a horizon.
shader_type canvas_item;

uniform vec3 base_color : source_color = vec3(0.027, 0.043, 0.086);
uniform vec3 glow_color : source_color = vec3(0.055, 0.09, 0.19);  // kept faint: light, not a colour wash
uniform vec3 grid_color : source_color = vec3(0.17, 0.27, 0.45);
uniform float grid_strength = 0.0;
uniform float horizon = 0.64;

void fragment() {
	vec2 uv = UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;

	// Light from above the top edge.
	vec2 p = vec2((uv.x - 0.5) * aspect, uv.y);
	float d = length(p - vec2(0.0, -0.2));
	vec3 col = mix(glow_color, base_color, smoothstep(0.1, 1.1, d));

	// Floor grid: project each pixel below the horizon onto a flat plane.
	if (grid_strength > 0.0 && uv.y > horizon) {
		float y = uv.y - horizon;
		float z = 0.35 / y;                         // distance into the screen
		vec2 g = vec2((uv.x - 0.5) * aspect * z * 2.2, z);
		vec2 w = fwidth(g);
		vec2 l = 1.0 - smoothstep(vec2(0.0), w * 1.2, abs(fract(g - 0.5) - 0.5));
		float line = max(l.x, l.y * 0.8);
		float fade = smoothstep(0.0, 0.2, y);       // lines melt into the horizon
		col = mix(col, grid_color, line * fade * 0.6 * grid_strength);
		col = mix(col, grid_color * 0.6, (1.0 - fade) * 0.25 * grid_strength);
	}

	// Gentle vignette.
	col *= 1.0 - 0.4 * smoothstep(0.5, 1.15, length((uv - 0.5) * vec2(1.3, 1.0)));
	COLOR = vec4(col, 1.0);
}
