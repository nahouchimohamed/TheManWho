shader_type canvas_item;

// Recolours clothing zones of a StripView sheet. zones: red channel = zone id * 40.
uniform sampler2D zones : filter_nearest;
uniform bool has_zones = false;
uniform vec4 tints[8];      // alpha 1 = recolour this zone with rgb
uniform float ref_lum[8];   // brightness of the zone's drawn colour

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (has_zones) {
		int id = int(floor(texture(zones, UV).r * 255.0 / 40.0 + 0.5));
		if (id > 0 && id < 8 && tints[id].a > 0.5) {
			float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
			c.rgb = clamp(tints[id].rgb * (l / max(ref_lum[id], 0.02)), 0.0, 1.0);
		}
	}
	COLOR = c * COLOR;
}
