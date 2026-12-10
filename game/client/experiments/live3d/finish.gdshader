// Live 3D characters test: turns a character's 3D render (part_id.gdshader) into pixel art as the sprites are finished:
// each part's light snapped to its colour ramp, the 1 px outline round the figure (OUTLINE in style.mjs), a line of the
// same colour where a surface passes before another (the "B" line of the sprites, from the depth), and its shadow on the
// ground at the pack's alpha, paler toward its tip (shadowFade). Ground pixels have red 0 and their light in blue.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D ramps : filter_nearest; // one ramp a row, its tones left to right
uniform vec4 part_info[64]; // per part: ramp row, tone shift, lowest tone, highest tone
uniform vec4 ramp_info[32]; // per ramp: tones
uniform vec4 ramp_cuts[64]; // per ramp, two in a row: the light at which each next tone starts (8 at most; unused 99)
uniform vec4 outline : source_color = vec4(0.149, 0.145, 0.129, 1.0);
uniform vec2 foot_uv = vec2(0.5, 0.85);
uniform vec2 shadow_alpha = vec2(190.0, 120.0); // at the feet, at the tip (of 255)
uniform float shadow_tip_px = 30.0;
uniform vec2 ground_dark = vec2(0.85, 110.0); // light times this at the feet, rising to 1 at this many pixels up
uniform float shadow_below = 1.1; // ground lit less than this (blue / 0.5) is in the shadow
uniform bool piece_lines = true; // the B line: where another piece lies before this one, this pixel takes the outline colour

uniform bool srgb = false; // true if the 3D render arrives sRGB-encoded (it comes linear, 8 bits a channel, in Compatibility)

vec4 raw(sampler2D tex, vec2 uv) {
	vec4 c = texture(tex, uv);
	if (srgb) {
		c.rgb = mix(c.rgb / 12.92, pow((c.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, c.rgb));
	}
	return c;
}

bool body(vec4 c) {
	return c.a > 0.5 && c.r > 0.1;
}

float piece_of(vec4 c) {
	return floor((c.b - 0.15) / 0.1 + 0.05);
}

float depth_of(vec4 c) {
	return (c.b - 0.15) - piece_of(c) * 0.1;
}

// is the neighbour n another piece lying before c? Nearer by depth; at the same depth, the piece further out
bool nearer(vec4 n, vec4 c) {
	if (!body(n) || piece_of(n) == piece_of(c)) {
		return false;
	}
	float d = depth_of(n) - depth_of(c);
	return d < -0.006 || (abs(d) <= 0.006 && piece_of(n) > piece_of(c));
}

void fragment() {
	vec4 c = raw(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;
	if (body(c)) {
		if (c.r > 0.995 || piece_lines && (nearer(raw(TEXTURE, UV + vec2(px.x, 0.0)), c) || nearer(raw(TEXTURE, UV - vec2(px.x, 0.0)), c)
				|| nearer(raw(TEXTURE, UV + vec2(0.0, px.y)), c) || nearer(raw(TEXTURE, UV - vec2(0.0, px.y)), c))) {
			COLOR = outline;
		} else {
			int id = int(round((c.r - 0.15) * 75.0));
			vec4 p = part_info[clamp(id, 0, 63)];
			vec4 r = ramp_info[int(p.x)];
			float lit = c.g / 0.5 * mix(ground_dark.x, 1.0, clamp((foot_uv.y - UV.y) / px.y / ground_dark.y, 0.0, 1.0));
			int row = int(p.x);
			vec4 a = ramp_cuts[row * 2];
			vec4 b = ramp_cuts[row * 2 + 1];
			float t = dot(step(a, vec4(lit)), vec4(1.0)) + dot(step(b, vec4(lit)), vec4(1.0));
			float tone = clamp(t + p.y, p.z, min(p.w, r.x - 1.0));
			COLOR = vec4(texelFetch(ramps, ivec2(int(tone), int(p.x)), 0).rgb, 1.0);
		}
	} else {
		bool edge = body(raw(TEXTURE, UV + vec2(px.x, 0.0))) || body(raw(TEXTURE, UV - vec2(px.x, 0.0)))
				|| body(raw(TEXTURE, UV + vec2(0.0, px.y))) || body(raw(TEXTURE, UV - vec2(0.0, px.y)));
		if (edge) {
			COLOR = outline;
		} else if (c.a > 0.5 && c.b > 0.01 && c.b / 0.5 < shadow_below) {
			float d = length((UV - foot_uv) / px);
			float a = mix(shadow_alpha.x, shadow_alpha.y, clamp(d / shadow_tip_px, 0.0, 1.0)) / 255.0;
			COLOR = vec4(0.0, 0.0, 0.0, a);
		} else {
			COLOR = vec4(0.0);
		}
	}
}
