shader_type canvas_item;

// Whole-screen ink look (after the Gurei references): grayscale world, strong accent
// colours kept, gentle contrast, vignette and paper grain.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float accent_low = 0.42;   // saturation where colour starts to survive
uniform float accent_high = 0.68;  // saturation where colour fully survives
uniform float contrast = 1.12;
uniform float vignette = 1.15;
uniform float grain = 0.035;
uniform vec3 paper = vec3(1.0, 0.985, 0.955);

void fragment() {
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / (mx + 0.0001);
	float keep = smoothstep(accent_low, accent_high, sat) * smoothstep(0.08, 0.25, mx);
	vec3 col = mix(vec3(l), c, keep);
	col = (col - 0.5) * contrast + 0.5;
	vec2 d = SCREEN_UV - 0.5;
	col *= clamp(1.0 - dot(d, d) * vignette, 0.0, 1.0);
	float n = fract(sin(dot(floor(FRAGCOORD.xy) + floor(TIME * 24.0) * 17.0, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain;
	col *= paper;
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
