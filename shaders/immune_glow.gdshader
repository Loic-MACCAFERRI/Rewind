// Golden rim glow drawn ON TOP of an object's normal material (material_overlay).
// Used for every time-immune object so the player can spot them instantly.
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never;

uniform vec3 glow_color : source_color = vec3(1.0, 0.75, 0.25);
uniform float intensity = 2.5;

void fragment() {
	// Fresnel: brighter where the surface turns away from the camera (the edges).
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0);
	// Thin moving bands so it reads as "magic" even face-on.
	float bands = smoothstep(0.85, 1.0, sin((VERTEX.y + TIME * 0.8) * 6.0)) * 0.25;
	ALBEDO = glow_color * (0.12 * pulse + rim * intensity * pulse + bands);
}
