shader_type canvas_item;

// Whole-screen grade for the "anime" art set: keeps the painted colours, cools the
// shadows toward navy, adds a soft vignette. No grain, no desaturation.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec3 shadow_tint = vec3(0.05, 0.07, 0.17);
uniform float shadow_lift = 0.35;
uniform float contrast = 1.06;
uniform float saturation = 1.08;
uniform float vignette = 1.25;
uniform vec3 vignette_color = vec3(0.01, 0.015, 0.05);

void fragment() {
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	// Lift the deepest shadows toward navy, as a cel-shaded night scene would.
	float dark = 1.0 - smoothstep(0.0, 0.28, l);
	c = mix(c, max(c, shadow_tint), dark * shadow_lift);
	vec2 d = SCREEN_UV - 0.5;
	d.x *= 1.25;
	float v = clamp(dot(d, d) * vignette, 0.0, 1.0);
	c = mix(c, vignette_color, v * v * 1.6);
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
