shader_type canvas_item;

// Void darkness: everything past `radius` from the knight sinks into the dark,
// stepped and dithered on the 6 px art grid like the vignette.
uniform vec2 center = vec2(0.0);
uniform float radius = 480.0;
uniform float strength : hint_range(0.0, 1.0) = 0.86;
varying vec2 world;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec2 cell = floor(world / 6.0);
	float d = distance(floor(world / 6.0) * 6.0, center);
	float v = smoothstep(radius * 0.72, radius * 1.18, d);
	float q = floor(v * 4.0 + bayer4(cell)) / 4.0;
	COLOR = vec4(0.03, 0.015, 0.05, clamp(q, 0.0, 1.0) * strength);
}
