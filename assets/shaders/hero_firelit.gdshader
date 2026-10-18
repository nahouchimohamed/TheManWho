shader_type canvas_item;

// Title key-art character lit by a campfire at night (Sprite2D showing one frame of a
// sheet). Night grade, a warm fill that falls off with distance from the fire, a strong
// warm rim on the edges that face the fire, and a cool moonlight rim on the far side.
// Frames are crossfaded (blend toward the frame `next_step` away in UV) so a slow loop
// drawn at a low frame rate moves smoothly.

uniform vec2 next_step = vec2(0.0);    // UV offset from this frame to the next one
uniform vec2 grid = vec2(1.0);         // columns, rows of the sheet: frame edges are kept clear
uniform float blend = 0.0;
uniform vec2 fire_local = vec2(-300.0, 0.0); // fire position in the sprite's local pixels
uniform float fire_radius = 260.0;
uniform float fire_energy = 1.0;      // flicker, driven by the script
uniform vec4 fire_color : source_color = vec4(1.0, 0.56, 0.24, 1.0);
uniform vec4 rim_fire : source_color = vec4(1.0, 0.72, 0.38, 1.0);
uniform float fire_fill = 1.6;
uniform float fire_rim = 0.9;
uniform float fire_rim_width = 5.0;   // texels
uniform vec3 night_tint = vec3(0.62, 0.68, 0.9);
uniform vec2 moon_dir = vec2(0.7, -0.7); // toward the moon/sky light, texture space
uniform vec4 rim_moon : source_color = vec4(0.66, 0.8, 1.0, 1.0);
uniform float moon_rim = 0.55;
uniform float moon_rim_width = 4.0;
uniform vec4 hair_rect = vec4(0.0);   // x0, y0, x1, y1 in local pixels; the hair stirs in the wind here
uniform float hair_wave = 0.0;        // texels

varying vec2 local_pos;
varying vec4 vertex_color;

void vertex() {
	local_pos = VERTEX;
	vertex_color = COLOR;
}

float alpha_at(sampler2D tex, vec2 uv) {
	return mix(texture(tex, uv).a, texture(tex, uv + next_step).a, blend);
}

float edge_toward(sampler2D tex, vec2 uv, vec2 dir, vec2 px, float width) {
	float e = 0.0;
	for (int i = 1; i <= 4; i++) {
		float k = width * float(i) / 4.0;
		e = max(e, 1.0 - alpha_at(tex, uv + dir * px * k));
	}
	return e;
}

void fragment() {
	vec2 uv = UV;
	if (hair_wave > 0.0) {
		float hx = smoothstep(hair_rect.x, hair_rect.x + 20.0, local_pos.x) * (1.0 - smoothstep(hair_rect.z - 20.0, hair_rect.z, local_pos.x));
		float hy = 1.0 - smoothstep(hair_rect.y, hair_rect.w, local_pos.y);
		float m = hx * hy * hy;
		float w = sin(TIME * 2.1 + local_pos.y * 0.09) * 0.7 + sin(TIME * 0.9 + local_pos.x * 0.05) * 0.5;
		uv += vec2(w, w * 0.3) * hair_wave * m * TEXTURE_PIXEL_SIZE;
	}
	vec4 c = mix(texture(TEXTURE, uv), texture(TEXTURE, uv + next_step), blend);
	// Never show texels bled from a neighbouring frame at this frame's border.
	vec2 cell = fract(UV * grid);
	vec2 border = min(cell, 1.0 - cell) / (grid * TEXTURE_PIXEL_SIZE);
	c *= smoothstep(1.0, 3.0, min(border.x, border.y));
	if (c.a < 0.004) {
		discard;
	}
	vec3 rgb = c.rgb;
	vec2 to_fire = fire_local - local_pos;
	float d = length(to_fire);
	float fall = 1.0 / (1.0 + pow(d / fire_radius, 2.0) * 2.2);
	vec2 fdir = to_fire / max(d, 1.0);
	vec2 px = TEXTURE_PIXEL_SIZE;
	float e_fire = edge_toward(TEXTURE, uv, fdir, px, fire_rim_width);
	float e_moon = edge_toward(TEXTURE, uv, normalize(moon_dir), px, moon_rim_width);
	// Keep the ink outline dark: only light texels that are not themselves outline.
	float ink = 1.0 - smoothstep(0.03, 0.09, dot(rgb, vec3(0.299, 0.587, 0.114)));
	float lit_ok = 1.0 - ink * 0.75;
	vec3 base = rgb * night_tint;
	vec3 warm = rgb * fire_color.rgb * fire_fill * fall * fire_energy;
	vec3 col = base + warm;
	col += rim_fire.rgb * e_fire * fire_rim * fall * fire_energy * lit_ok;
	col = mix(col, max(col, rim_moon.rgb * 0.8), e_moon * moon_rim * (1.0 - e_fire) * lit_ok);
	COLOR = vec4(col, c.a) * vertex_color;
}
