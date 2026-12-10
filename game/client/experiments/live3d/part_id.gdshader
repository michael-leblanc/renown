// Live 3D characters test: what a character's 3D render holds before finish.gdshader colours it. Each pixel keeps which
// part it is (red = (part + 1) / 32, given off as light so no lamp changes it), how lit it is (green / 0.5: the official
// sun with its shadows, the fill and the world's even light, added as blender_style.py's official light adds them) and how
// far it is from the camera (blue, depth_near to depth_far in tiles), for the lines where one part passes before another.
// No colour of its own: the ramps give it.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform float part_id = 0.0;
uniform float depth_near = 2.5;
uniform float depth_far = 5.5;

void fragment() {
	ALBEDO = vec3(0.0, 0.5, 0.0);
	EMISSION = vec3((part_id + 1.0) / 32.0, 0.0, clamp((-VERTEX.z - depth_near) / (depth_far - depth_near), 0.0, 1.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
}
