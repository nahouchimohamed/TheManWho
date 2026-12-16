shader_type canvas_item;
render_mode blend_premul_alpha;

// Anime campfire flame for the title screen: a teardrop of rising, domain-warped noise
// cut into flat cel bands (deep red rim, orange body, pale yellow core) with licking
// tongues that break off at the top. Drawn on a quad whose bottom edge sits on the logs.
// `intensity` is driven by the script's flicker noise (about 0.8 - 1.2).

uniform float intensity = 1.0;
uniform float speed = 1.0;
uniform float seed = 0.0;
uniform float width = 0.78;       // half width of the base, in quad half-widths
uniform vec4 col_rim : source_color = vec4(0.78, 0.13, 0.07, 1.0);
uniform vec4 col_body : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform vec4 col_hot : source_color = vec4(1.0, 0.74, 0.28, 1.0);
uniform vec4 col_core : source_color = vec4(1.0, 0.96, 0.78, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float t = TIME * speed;
	float y = 1.0 - UV.y;            // 0 at the logs, 1 at the top of the quad
	float x = (UV.x - 0.5) * 2.0;
	// Sideways sway grows with height; noise rises through the flame.
	float warp = fbm(vec2(x * 1.4 + seed, y * 2.2 - t * 1.9));
	x += (warp - 0.5) * 0.9 * y + sin(t * 1.3 + seed) * 0.08 * y * y;
	float detail = fbm(vec2(x * 2.6 - seed * 2.0, y * 3.6 - t * 3.2));
	// Teardrop: wide and round at the base, pointed at the top.
	float h = clamp(0.62 + 0.3 * intensity, 0.4, 1.0);
	float yy = y / h;
	float profile = width * sqrt(max(0.0, 1.0 - yy)) * smoothstep(-0.05, 0.16, y);
	float f = profile - abs(x) + (detail - 0.5) * 0.55 * (0.25 + yy);
	// Bottom edge tucked into the logs.
	f -= (1.0 - smoothstep(0.0, 0.07, y)) * 0.3;
	float aa = fwidth(f) * 1.2;
	float rim = smoothstep(-aa, aa, f);
	float body = smoothstep(0.08 - aa, 0.08 + aa, f);
	float hot = smoothstep(0.2 - aa, 0.2 + aa, f + 0.06 * (1.0 - yy));
	float core = smoothstep(0.33 - aa, 0.33 + aa, f + 0.12 * (1.0 - yy) - 0.05 * yy);
	vec3 c = col_rim.rgb;
	c = mix(c, col_body.rgb, body);
	c = mix(c, col_hot.rgb, hot);
	c = mix(c, col_core.rgb, core);
	float a = rim * (0.92 + 0.08 * body);
	// Premultiplied, a little additive: the flame glows over what is behind it.
	COLOR = vec4(c * a * (0.95 + 0.15 * intensity), a * 0.85);
}
