// Full-screen post-process drawn by a ColorRect on top of the 3D view.
// strength = rewind effect (0..1), death = red "you died" effect (0..1).
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float death : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;

	// 1. Distortion: a gentle horizontal wave that scrolls (like a rewinding tape).
	uv.x += sin(uv.y * 38.0 + TIME * 14.0) * 0.0022 * strength;
	uv.y += sin(uv.x * 20.0 - TIME * 9.0) * 0.0012 * strength;

	// 2. Chromatic aberration: sample R, G, B at slightly different spots,
	//    stronger towards the screen edges.
	vec2 off = c * (0.012 * strength + 0.004 * death);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;

	// 3. Desaturate + blue tint.
	float gray = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(gray), 0.75 * strength);
	col *= mix(vec3(1.0), vec3(0.62, 0.86, 1.3), strength);

	// 4. Moving scan bands and a vignette.
	float band = step(0.5, fract(uv.y * 160.0 + TIME * 5.0));
	col += vec3(0.02, 0.05, 0.1) * band * strength;
	float vig = smoothstep(0.85, 0.25, length(c));
	col *= mix(1.0, 0.35 + 0.65 * vig, max(strength, death) * 0.9);

	// 5. Death: drain colour and push towards red.
	float g2 = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g2) * vec3(1.2, 0.45, 0.45), death * 0.75);

	COLOR = vec4(col, 1.0);
}
