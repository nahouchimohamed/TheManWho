shader_type canvas_item;

// Recolours clothing zones of a StripView sheet. zones: red channel = zone id * 40.
// Optionally lights the figure: a moonlit edge on the side facing light_dir, and a lift
// so very dark clothes keep their shape against a night background.
uniform sampler2D zones : filter_nearest;
uniform bool has_zones = false;
uniform vec4 tints[8];      // alpha 1 = recolour this zone with rgb
uniform float ref_lum[8];   // brightness of the zone's drawn colour
uniform vec4 rim_color = vec4(1.0, 1.0, 1.0, 0.0);  // alpha = strength; 0 turns it off
uniform float rim_width = 2.0;                     // in sheet pixels
uniform vec2 light_dir = vec2(0.0, -1.0);          // toward the light, in sheet space
uniform vec3 lift = vec3(0.0);
uniform float gain = 1.0;

varying vec4 tint;  // the node's modulate: COLOR in fragment() already holds the texture

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (has_zones) {
		int id = int(floor(texture(zones, UV).r * 255.0 / 40.0 + 0.5));
		if (id > 0 && id < 8 && tints[id].a > 0.5) {
			float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
			c.rgb = clamp(tints[id].rgb * (l / max(ref_lum[id], 0.02)), 0.0, 1.0);
		}
	}
	if (c.a > 0.0) {
		c.rgb = c.rgb * gain + lift * (1.0 - c.rgb);
		if (rim_color.a > 0.0) {
			// How much empty space lies just toward the light: that edge catches the moon.
			vec2 step = light_dir * TEXTURE_PIXEL_SIZE;
			float open = 0.0;
			for (int i = 1; i <= 3; i++) {
				open += 1.0 - texture(TEXTURE, UV + step * rim_width * float(i) / 1.5).a;
			}
			open = clamp(open / 2.0, 0.0, 1.0);
			c.rgb = mix(c.rgb, max(c.rgb, rim_color.rgb), open * rim_color.a);
		}
	}
	COLOR = c * tint;  // (c * COLOR would count the texture twice and crush dark colours)
}
