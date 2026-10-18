shader_type canvas_item;

// Key-art character on the title screen: night colour grade, a cool moon rim light on
// the edges that face the moon, a faint warm bounce from the other side, and a gentle
// wind ripple confined to the hair region, and an optional flutter of a cloth region
// (jacket hem) whose amplitude grows toward its lower edge.

uniform vec3 night_tint = vec3(0.9, 0.92, 1.0);
uniform vec2 light_dir = vec2(-1.0, -0.55);   // toward the moon, in texture space
uniform vec4 rim_color : source_color = vec4(0.74, 0.86, 1.0, 1.0);
uniform float rim_width = 7.0;                // texels
uniform float rim_strength = 1.0;
uniform float rim_inset = 0.0;                // texels of ink outline kept dark outside the rim
uniform vec4 bounce_color : source_color = vec4(1.0, 0.72, 0.42, 1.0);
uniform float bounce_strength = 0.22;
uniform vec4 hair_rect = vec4(0.22, 0.0, 0.78, 0.17); // x0, y0, x1, y1 (UV)
uniform float hair_wave = 0.0045;
uniform float wind_speed = 2.3;
uniform vec4 hem_rect = vec4(0.0, 0.9, 1.0, 0.95);   // x0, y0, x1, y1 (UV); off while hem_wave = 0
uniform float hem_wave = 0.0;

varying vec4 vertex_color;  // modulate; in fragment() COLOR already holds the texel

void vertex() {
	vertex_color = COLOR;
}

float alpha_at(sampler2D tex, vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(tex, uv).a;
}

void fragment() {
	vec2 uv = UV;
	// Hair ripple: strongest at the top of the head, fading to nothing at the face.
	float in_x = smoothstep(hair_rect.x, hair_rect.x + 0.06, uv.x) * (1.0 - smoothstep(hair_rect.z - 0.06, hair_rect.z, uv.x));
	float in_y = 1.0 - smoothstep(hair_rect.y, hair_rect.w, uv.y);
	float m = in_x * in_y * in_y;
	uv.x += sin(TIME * wind_speed + uv.y * 38.0) * hair_wave * m + sin(TIME * wind_speed * 0.5) * hair_wave * 0.6 * m;
	// Cloth flutter: a travelling ripple, still at the top of the region.
	float hx = smoothstep(hem_rect.x, hem_rect.x + 0.05, uv.x) * (1.0 - smoothstep(hem_rect.z - 0.05, hem_rect.z, uv.x));
	float hy = smoothstep(hem_rect.y, hem_rect.w, uv.y) * (1.0 - smoothstep(hem_rect.w, hem_rect.w + 0.02, uv.y));
	float hm = hx * hy;
	uv.x += (sin(TIME * wind_speed * 1.3 + uv.x * 46.0) * 0.6 + sin(TIME * wind_speed * 0.45) * 0.4) * hem_wave * hm;
	uv.y += sin(TIME * wind_speed * 1.7 + uv.x * 60.0) * hem_wave * 0.5 * hm;
	vec4 c = texture(TEXTURE, uv);
	c.rgb *= night_tint;

	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 dir = normalize(light_dir);
	float a_light = 0.0;
	float a_dark = 0.0;
	for (int i = 1; i <= 3; i++) {
		float k = rim_inset + (rim_width - rim_inset) * float(i) / 3.0;
		a_light = max(a_light, 1.0 - alpha_at(TEXTURE, uv + dir * px * k));
		a_dark = max(a_dark, 1.0 - alpha_at(TEXTURE, uv - dir * px * k * 0.75));
	}
	float rim = a_light * c.a * rim_strength;
	if (rim_inset > 0.0) {
		rim *= alpha_at(TEXTURE, uv + dir * px * rim_inset);
	}
	float bounce = a_dark * c.a * bounce_strength * (0.4 + 0.6 * UV.y);
	c.rgb = mix(c.rgb, rim_color.rgb, rim * 0.85);
	c.rgb += bounce_color.rgb * bounce * 0.6;
	COLOR = c * vertex_color;
}
