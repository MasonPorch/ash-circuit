shader_type canvas_item;

// Subtle vignette, stepped and dithered on a 6px grid so it sits with the pixel art.
uniform float hurt : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.5;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / 6.0);
	vec2 d = (UV - vec2(0.5)) * vec2(1.0, 1.25);
	float r = length(d);
	float v = smoothstep(0.42, 0.86, r);
	float steps = 4.0;
	float q = floor(v * steps + bayer4(cell)) / steps;
	float a = q * strength;
	vec3 col = vec3(0.05, 0.025, 0.035);
	col = mix(col, vec3(0.45, 0.05, 0.08), hurt);
	a = max(a, hurt * 0.32 * (0.35 + 0.65 * v));
	COLOR = vec4(col, a);
}
