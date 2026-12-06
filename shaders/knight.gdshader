shader_type canvas_item;

// Knight armor recolor. The pack knight uses three steel shades and a wood belt.
// Cosmetic armor swaps the steel ramp and the cape colour replaces the belt.
// Only the knight's columns change; the held sword keeps its steel.
uniform vec4 src_d : source_color = vec4(0.3216, 0.3765, 0.4863, 1.0);
uniform vec4 src_m : source_color = vec4(0.5451, 0.6078, 0.7059, 1.0);
uniform vec4 src_l : source_color = vec4(0.7529, 0.7961, 0.8627, 1.0);
uniform vec4 src_w : source_color = vec4(0.7412, 0.4235, 0.2902, 1.0);
uniform vec4 ramp_d : source_color = vec4(0.3216, 0.3765, 0.4863, 1.0);
uniform vec4 ramp_m : source_color = vec4(0.5451, 0.6078, 0.7059, 1.0);
uniform vec4 ramp_l : source_color = vec4(0.7529, 0.7961, 0.8627, 1.0);
uniform vec4 accent : source_color = vec4(0.7412, 0.4235, 0.2902, 1.0);
uniform float edge = 0.5385; // 14 / 26 art pixels
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);

bool near(vec3 a, vec3 b) {
	return distance(a, b) < 0.03;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 c = tex.rgb;
	if (UV.x < edge) {
		if (near(c, src_d.rgb)) { c = ramp_d.rgb; }
		else if (near(c, src_m.rgb)) { c = ramp_m.rgb; }
		else if (near(c, src_l.rgb)) { c = ramp_l.rgb; }
		else if (near(c, src_w.rgb)) { c = accent.rgb; }
	}
	COLOR = vec4(mix(c, flash_color.rgb, flash), tex.a * COLOR.a);
}
