// Live 3D characters test: what the sprites' finishing step (zfinish.py, characters/plate/quality) reads from a render,
// worked out here from the 3D depth at full precision (the render keeps only 8 bits a channel). A quad over the camera's
// view, drawn after the figure:
// - metal pixels (form_part) get the sprites' "form light" in place of the lamps: the surface's way, from the depth
//   smoothed over r pixels (never across a step of tau px), against a light from the right and in front, with a share
//   for facing up, falling off toward the feet; written to green as 0.15 + 0.8 x light
// - a pixel of the figure with a neighbour nearer by more than line_depth tiles is marked (red 1): a depth step, drawn
//   dark by finish.gdshader
// Every other pixel is passed on as it was.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float line_depth = 0.014; // unused now (see step_px)
uniform float step_px = 1.2; // zfinish's step: depth in pixels beyond the local slope
uniform float form_part[64]; // 1 for a part lit by the form light
uniform vec3 form_light = vec3(0.5, -0.35, -0.8); // x right, y down, z into the screen (zfinish's)
uniform float up_w = 0.3;
uniform float tau_px = 2.5;
uniform float px_per_tile = 90.5097;
uniform float form_depth = 0.5; // the sprites' depth reads flatter than the true depth: their walls slope about half as much
uniform vec2 fall = vec2(0.14, 0.40); // light less by this at the feet, from this share of the height up
uniform float foot_y = 176.0; // the ground point's row in the view, from the top
uniform float height_px = 96.0;

float far_at(vec2 uv, mat4 inv) {
	float z = texture(depth, uv).r;
	vec4 v = inv * vec4(uv * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}

bool body(vec2 uv) {
	return texture(screen, uv).r > 0.1;
}

// the depth at uv (in pixels) smoothed as zfinish smooths it: a weighted mean of the figure's pixels within tau of it
float smooth_px(vec2 uv, vec2 px, mat4 inv) {
	float z0 = far_at(uv, inv) * px_per_tile * form_depth;
	float acc = 0.0;
	float w = 0.0;
	for (int dy = -2; dy <= 2; dy++) {
		for (int dx = -2; dx <= 2; dx++) {
			vec2 q = uv + vec2(float(dx), float(dy)) * px;
			float zn = far_at(q, inv) * px_per_tile * form_depth;
			if (body(q) && abs(zn - z0) < tau_px) {
				float g = exp(-float(dx * dx + dy * dy) / (2.0 * 1.44));
				acc += zn * g;
				w += g;
			}
		}
	}
	return w > 0.0 ? acc / w : z0;
}

void fragment() {
	vec4 c = texture(screen, SCREEN_UV);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	mat4 inv = INV_PROJECTION_MATRIX;
	vec3 o = c.rgb;
	if (c.r > 0.1) {
		int id = int(round((c.r - 0.15) * 75.0));
		if (form_part[clamp(id, 0, 63)] > 0.5) {
			// screen y runs down: SCREEN_UV's y runs up in this renderer, so "down" is -px.y
			vec2 right = vec2(px.x, 0.0);
			vec2 down = vec2(0.0, px.y);
			float z = smooth_px(SCREEN_UV, px, inv);
			float zr = body(SCREEN_UV + right) ? smooth_px(SCREEN_UV + right, px, inv) : z;
			float zl = body(SCREEN_UV - right) ? smooth_px(SCREEN_UV - right, px, inv) : z;
			float zd = body(SCREEN_UV + down) ? smooth_px(SCREEN_UV + down, px, inv) : z;
			float zu = body(SCREEN_UV - down) ? smooth_px(SCREEN_UV - down, px, inv) : z;
			float gx = abs(zr - z) < tau_px && abs(zl - z) < tau_px ? (zr - zl) / 2.0 : (abs(zr - z) < tau_px ? zr - z : z - zl);
			float gy = abs(zd - z) < tau_px && abs(zu - z) < tau_px ? (zd - zu) / 2.0 : (abs(zd - z) < tau_px ? zd - z : z - zu);
			vec3 n = normalize(vec3(gx, gy, -1.0));
			vec3 l = normalize(form_light);
			float v = (1.0 - up_w) * clamp(dot(n, l), 0.0, 1.0) + up_w * clamp(dot(n, vec3(0.0, -0.866, -0.5)), 0.0, 1.0);
			float row = SCREEN_UV.y / px.y; // from the top
			float span = max(1.0, fall.y * height_px);
			v -= fall.x * clamp((row - (foot_y - span)) / span, 0.0, 1.0);
			o.g = 0.15 + 0.8 * clamp(v, 0.0, 1.0);
		}
		// a depth step as zfinish finds one: a neighbour of the figure nearer by more than the local slope plus step_px,
		// and by 1.5 x step_px at least (the ground and the sky never count)
		float here = far_at(SCREEN_UV, inv) * px_per_tile * form_depth;
		vec2 dirs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
		for (int k = 0; k < 4; k++) {
			vec2 q = SCREEN_UV - dirs[k];
			if (!body(q)) continue;
			float zq = far_at(q, inv) * px_per_tile * form_depth;
			float jump = here - zq;
			vec2 q2 = SCREEN_UV - 2.0 * dirs[k];
			vec2 b = SCREEN_UV + dirs[k];
			float sj = body(q2) ? abs(far_at(q2, inv) * px_per_tile * form_depth - zq) : 0.0;
			float si = body(b) ? abs(here - far_at(b, inv) * px_per_tile * form_depth) : 0.0;
			if (jump - max(si, sj) > step_px && jump > step_px * 1.5) {
				o.r = 1.0;
			}
		}
	}
	ALBEDO = o;
}
