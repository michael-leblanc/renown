// Live 3D characters test: lines where one surface passes before another, from the 3D depth at full precision (the
// render keeps only 8 bits a channel, too few to tell plates apart). A quad over the camera's view, drawn after the
// figure: a pixel of the figure with a neighbour nearer by more than line_depth tiles is marked (red 1) for
// finish.gdshader to draw in the outline colour. Every other pixel is passed on as it was.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float line_depth = 0.04;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

float far_at(vec2 uv, mat4 inv) {
	float z = texture(depth, uv).r;
	vec4 v = inv * vec4(uv * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec4 c = texture(screen, SCREEN_UV);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float here = far_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float near = min(min(far_at(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX), far_at(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX)),
			min(far_at(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX), far_at(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX)));
	ALBEDO = (c.r > 0.1 && here - near > line_depth) ? vec3(1.0, c.g, c.b) : c.rgb;
}
