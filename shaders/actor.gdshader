shader_type canvas_item;

// Pixel actor shader, shared by the knight, his sword and every foe.
// Everything works on the art-pixel grid of the source tile, so motion stays
// pixel-snapped no matter how big the sprite is drawn:
//   squash  > 0 grows the sprite taller by that many art pixels, < 0 shorter.
//           Anchored at the feet (the bottom padding line).
//   widen   > 0 grows it wider by that many art pixels around the centre column.
//   lean    shifts the rows above the waist sideways (art pixels, texture space).
//   outline draws a one-art-pixel rim around the silhouette when its alpha > 0.
//   recolor swaps the pack's steel ramp + wood belt for cosmetic colours
//           (knight only; columns at or past `edge` keep their own colours).
// Sprites must carry `pad` empty art pixels on each side so nothing is clipped.

uniform float art_px = 6.0;
uniform float pad = 2.0;
uniform float squash = 0.0;
uniform float widen = 0.0;
uniform float lean = 0.0;
uniform float waist = 0.45;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);

uniform bool recolor = false;
uniform float edge = 1000.0;
uniform vec4 src_d : source_color = vec4(0.3216, 0.3765, 0.4863, 1.0);
uniform vec4 src_m : source_color = vec4(0.5451, 0.6078, 0.7059, 1.0);
uniform vec4 src_l : source_color = vec4(0.7529, 0.7961, 0.8627, 1.0);
uniform vec4 src_w : source_color = vec4(0.7412, 0.4235, 0.2902, 1.0);
uniform vec4 ramp_d : source_color = vec4(0.3216, 0.3765, 0.4863, 1.0);
uniform vec4 ramp_m : source_color = vec4(0.5451, 0.6078, 0.7059, 1.0);
uniform vec4 ramp_l : source_color = vec4(0.7529, 0.7961, 0.8627, 1.0);
uniform vec4 accent : source_color = vec4(0.7412, 0.4235, 0.2902, 1.0);

// In fragment() COLOR arrives already multiplied by the texture sample, which would
// hide everything drawn into the empty padding. Keep the bare modulate instead.
varying vec4 modulate;

void vertex() {
	modulate = COLOR;
}

bool near(vec3 a, vec3 b) {
	return distance(a, b) < 0.03;
}

bool inside(vec2 c, vec2 grid) {
	return c.x >= 0.0 && c.y >= 0.0 && c.x < grid.x && c.y < grid.y;
}

// Sampling stays in fragment() through this macro (TEXTURE cannot be passed to a
// function on the Compatibility renderer).
#define CELL(c, grid) (inside(c, grid) ? texture(TEXTURE, ((c) + 0.5) / (grid)) : vec4(0.0))

// Destination art cell -> source art cell.
vec2 remap(vec2 cell, vec2 grid) {
	float h = max(1.0, grid.y - 2.0 * pad);
	float w = max(1.0, grid.x - 2.0 * pad);
	float foot = grid.y - pad;
	float d = foot - (cell.y + 0.5);
	float sd = d * h / max(1.0, h + squash);
	float sy = floor(foot - sd);
	float cx = grid.x * 0.5;
	float sx = floor(cx + (cell.x + 0.5 - cx) * w / max(1.0, w + widen));
	if (d > h * waist) {
		sx -= lean;
	}
	return vec2(sx, sy);
}

void fragment() {
	vec2 grid = floor(vec2(1.0) / TEXTURE_PIXEL_SIZE / art_px + 0.5);
	vec2 cell = floor(UV * grid);
	vec2 src = remap(cell, grid);
	vec4 tex = CELL(src, grid);
	vec3 c = tex.rgb;
	float a = tex.a;
	bool rim = false;
	if (a < 0.5 && outline_color.a > 0.0) {
		float n = CELL(remap(cell + vec2(1.0, 0.0), grid), grid).a
			+ CELL(remap(cell - vec2(1.0, 0.0), grid), grid).a
			+ CELL(remap(cell + vec2(0.0, 1.0), grid), grid).a
			+ CELL(remap(cell - vec2(0.0, 1.0), grid), grid).a;
		if (n > 0.5) {
			c = outline_color.rgb;
			a = outline_color.a;
			rim = true;
		}
	} else if (recolor && src.x < edge) {
		if (near(c, src_d.rgb)) { c = ramp_d.rgb; }
		else if (near(c, src_m.rgb)) { c = ramp_m.rgb; }
		else if (near(c, src_l.rgb)) { c = ramp_l.rgb; }
		else if (near(c, src_w.rgb)) { c = accent.rgb; }
	}
	// Hit flash: tints the sprite's own interior pixels only. The silhouette
	// edge, the pack's dark ink and the knight's cream rim keep their colours, so a
	// flashing foe of any size still reads as a drawn sprite, never a filled block.
	if (flash > 0.0 && a >= 0.5 && !rim) {
		float m = min(min(CELL(remap(cell + vec2(1.0, 0.0), grid), grid).a,
				CELL(remap(cell - vec2(1.0, 0.0), grid), grid).a),
				min(CELL(remap(cell + vec2(0.0, 1.0), grid), grid).a,
				CELL(remap(cell - vec2(0.0, 1.0), grid), grid).a));
		float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		if (m >= 0.5 && lum > 0.2) {
			c = mix(c, flash_color.rgb, flash);
		}
	}
	COLOR = vec4(c * modulate.rgb, a * modulate.a);
}
