// Live 3D characters test: the ground under a character, in blue (finish.gdshader tells it from the character, whose
// blue is 0). Blue / 0.5 is how lit the ground is: low where the sun's shadow falls, and finish.gdshader draws only there.
shader_type spatial;
render_mode specular_disabled, cull_disabled;

void fragment() {
	ALBEDO = vec3(0.0, 0.0, 0.5);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
}
