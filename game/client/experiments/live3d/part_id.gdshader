// Live 3D characters test: what a character's 3D render holds before finish.gdshader colours it. Each pixel keeps which
// part it is (red = 0.15 + part / 75, clear of the target's crushed dark end, given off as light so no lamp changes it), how lit it is (green / 0.5: the official
// sun with its shadows, the fill and the world's even light, added as blender_style.py's official light adds them) and how
// far it is from the camera (blue, depth_near to depth_far in tiles), for the lines where one part passes before another.
// No colour of its own: the ramps give it.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform float part_id = 0.0;
// a textured material that holds several colours (the Peasant's cloth, leather and iron in one picture): each pixel is
// the part whose ramp has the tone nearest its texture's colour (choices: how many; choice_tones: 8 tones a choice)
uniform sampler2D albedo_tex : filter_nearest;
uniform int choices = 0;
uniform vec3 choice_tones[32];
uniform float choice_id[4];
// small things painted into a texture (a goblin's eyes and fangs): a mask over the same UVs, one flat colour each
uniform sampler2D mask_tex : filter_nearest;
uniform int marks = 0;
uniform vec3 mark_colour[4];
uniform float mark_id[4];
uniform float depth_near = 2.5;
uniform float depth_far = 5.5;
uniform float piece = 0.0; // which worn piece (0 the body, higher further out: legs, boots, chest, gauntlets, helm, the held thing)

void fragment() {
	ALBEDO = vec3(0.0, 0.5, 0.0);
	float id = part_id;
	if (choices > 0) {
		vec3 c = texture(albedo_tex, UV).rgb;
		float best = 99.0;
		for (int k = 0; k < choices; k++) {
			for (int t = 0; t < 8; t++) {
				float d = distance(c, choice_tones[k * 8 + t]);
				if (d < best) {
					best = d;
					id = choice_id[k];
				}
			}
		}
	}
	if (marks > 0) {
		vec3 m = texture(mask_tex, UV).rgb;
		for (int k = 0; k < marks; k++) {
			if (distance(m, mark_colour[k]) < 0.1) {
				id = mark_id[k];
			}
		}
	}
	EMISSION = vec3(0.15 + id / 75.0, 0.0, 0.15 + piece * 0.1 + 0.09 * clamp((-VERTEX.z - depth_near) / (depth_far - depth_near), 0.0, 1.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
}
