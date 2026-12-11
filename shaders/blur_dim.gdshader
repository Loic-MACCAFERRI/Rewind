// Blurs and darkens whatever is behind this rect (pause / complete screens).
// Uses the screen texture's mipmaps: a higher LOD = a smaller, blurrier copy.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_lod = 3.5;
uniform vec4 tint : source_color = vec4(0.027, 0.043, 0.086, 0.78);

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb;
	COLOR = vec4(mix(c, tint.rgb, tint.a), 1.0);
}
