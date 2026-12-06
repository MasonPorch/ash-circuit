shader_type canvas_item;

// Hit flash: keep the sprite's silhouette, push its colour to white.
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	COLOR = vec4(mix(tex.rgb, flash_color.rgb, amount), tex.a * COLOR.a);
}
