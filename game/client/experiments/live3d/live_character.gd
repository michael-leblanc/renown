class_name LiveCharacter
extends Node2D
## Live 3D characters test (2026-12-09): one character drawn from its 3D model every frame, in place of a sprite sheet.
## The model is rendered in its own small 3D world (a SubViewport) by the tileset's camera under the official sun, at the
## game's pixel size, then finish.gdshader snaps it to the colour ramps and adds the outline and the shadow. To the 2D
## world it is one Sprite2D whose origin is the character's feet, so it sorts like any sprite.
## An experiment: nothing in the game uses it.

var settings: Dictionary = {}
var viewport := SubViewport.new()
var sprite := Sprite2D.new()
var pivot := Node3D.new() # turns the model to face its way
var player: AnimationPlayer = null
var tile := Vector2.ZERO # where it stands, in tiles (i down to the right, j down to the left)

static var _materials := {} # material key -> ShaderMaterial, shared by every character
static var _parts: Array = [] # [part name, ramp, shift, lowest, highest]: a part's id is its place here
static var _finish: ShaderMaterial = null


func setup(s: Dictionary, model: PackedScene, height_px := 96.0) -> void:
	settings = s
	if _parts.is_empty():
		_parts = parts_of(s)
	var size := Vector2i(int(s.viewport[0]), int(s.viewport[1]))
	var ground := Vector2(s.ground_px[0], s.ground_px[1])
	viewport.size = size
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var ppu: float = s.pixels_per_unit
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = size.y / ppu
	cam.near = 0.1
	cam.far = 100.0
	cam.v_offset = (ground.y - size.y / 2.0) / ppu
	cam.h_offset = (size.x / 2.0 - ground.x) / ppu
	viewport.add_child(cam)
	cam.look_at_from_position(_v3(s.camera_from_target) * 4.0, Vector3.ZERO, Vector3.UP)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = s.world_light
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	viewport.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_energy = s.sun_light
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 10.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.light_angular_distance = 0.0
	sun.light_specular = 0.0
	viewport.add_child(sun)
	sun.basis = Basis.looking_at(-_v3(s.sun_to), Vector3(0, 0, -1))
	var fill := DirectionalLight3D.new()
	fill.light_energy = s.fill_light
	fill.shadow_enabled = false
	fill.light_specular = 0.0
	viewport.add_child(fill)
	fill.basis = Basis.looking_at(-_v3(s.fill_to), Vector3.UP)

	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	plane.mesh = pm
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var catcher := ShaderMaterial.new()
	catcher.shader = load("res://client/experiments/live3d/shadow_catcher.gdshader")
	plane.material_override = catcher
	viewport.add_child(plane)

	var lines := MeshInstance3D.new()
	var quad := QuadMesh.new()
	lines.mesh = quad
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.extra_cull_margin = 1000.0
	var lm := ShaderMaterial.new()
	lm.shader = load("res://client/experiments/live3d/depth_lines.gdshader")
	lm.set_shader_parameter("line_depth", s.get("line_depth", 0.014))
	var form := PackedFloat32Array()
	form.resize(64)
	for p in mini(_parts.size(), 64):
		form[p] = 1.0 if zone_of(_parts[p][0]) >= 0 else 0.0
	lm.set_shader_parameter("form_part", form)
	lm.set_shader_parameter("foot_y", ground.y)
	lm.set_shader_parameter("height_px", height_px)
	lines.material_override = lm
	viewport.add_child(lines)

	viewport.add_child(pivot)
	var body := model.instantiate()
	pivot.add_child(body)
	_paint(body)
	var found := body.find_children("*", "AnimationPlayer", true, false)
	if not found.is_empty():
		player = found[0]
		for clip in ["walk", "idle"]:
			if player.has_animation(clip):
				player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR

	sprite.texture = viewport.get_texture()
	sprite.centered = false
	sprite.offset = -ground
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = _finish_material(s, size, ground)
	if OS.get_cmdline_user_args().has("--raw"):
		sprite.material = null
	add_child(sprite)
	face_deg(45.0)


## Plays an animation clip of the model (walk, swing, idle), from its start.
func play(clip: String, speed := 1.0) -> void:
	if player != null and player.has_animation(clip):
		player.play(clip, 0.0, speed)


## Turned that many degrees from facing the viewer (0 S, 45 SE, 90 E, ...), as the sprite sides are counted.
func face_deg(turn: float) -> void:
	pivot.rotation.y = deg_to_rad(45.0 + turn)


## Faces a way on the ground, given in tiles (i, j).
func face_tiles(way: Vector2) -> void:
	if way.length() > 0.0001:
		pivot.rotation.y = atan2(way.x, way.y)


## Where a tile point is on the screen, from the screen position of tile (0, 0).
static func screen_of(t: Vector2, origin: Vector2) -> Vector2:
	return origin + Vector2((t.x - t.y) * 64.0, (t.x + t.y) * 32.0)


## The parts the settings make: a material is one part ([ramp, shift, lowest, highest]), or one part a ramp it chooses
## from by its texture ({"choose": [ramps]}), or a part and its marks ({"ramp": [...], "mask": file, "marks": {...}}).
static func parts_of(s: Dictionary) -> Array:
	var out: Array = []
	for name in s.materials:
		var m = s.materials[name]
		if m is Array:
			out.append([name] + m)
		elif m.has("choose"):
			for r in m.choose:
				out.append(["%s:%s" % [name, r], r, 0, 0, 9])
		else:
			out.append([name] + m.ramp)
			for mark in m.marks:
				out.append(["%s:%s" % [name, mark], m.marks[mark][1], 0, 0, 9])
	return out


const ZONES := ["Slit", "Mail", "Belt", "Alt", "Plate", "Cap", "Trim"]


## A part's zone of the plate suit (PZ_Cap is Cap), -1 for none; a belt is drawn as a cap (a steel band, as the sprites').
static func zone_of(part: String) -> int:
	if not part.begins_with("PZ_"):
		return -1
	var z := ZONES.find(part.substr(3))
	return ZONES.find("Cap") if z == ZONES.find("Belt") else z


static func _id(key: String) -> int:
	for k in _parts.size():
		if _parts[k][0] == key:
			return k
	return -1


func _paint(node: Node) -> void:
	# every surface gets the part shader with its part's id; a part is a material name (PZ_Cap.001 is PZ_Cap)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			var nm := mat.resource_name.get_slice(".", 0) if mat != null else ""
			if not settings.materials.has(nm):
				push_warning("live3d: no ramp for material '%s' on %s" % [nm, m.name])
				m.visible = false
				continue
			m.set_surface_override_material(i, _material(nm, mat, _piece(m.name)))


## A mesh's piece (settings.pieces: the first word its name starts with); 0, the body, when none does.
func _piece(mesh: String) -> int:
	for p in settings.pieces:
		if mesh.begins_with(p):
			return int(settings.pieces[p])
	return 0


func _material(name: String, source: Material, piece: int) -> ShaderMaterial:
	var key := "%s#%d" % [name, piece]
	if _materials.has(key):
		return _materials[key]
	var spec = settings.materials[name]
	var sm := ShaderMaterial.new()
	sm.shader = load("res://client/experiments/live3d/part_id.gdshader")
	sm.set_shader_parameter("part_id", float(maxi(_id(name), 0)))
	sm.set_shader_parameter("piece", float(piece))
	if spec is Dictionary and spec.has("choose"):
		var tones := PackedVector3Array()
		tones.resize(32)
		var ids := PackedFloat32Array([0, 0, 0, 0])
		for k in spec.choose.size():
			var ramp: Array = settings.ramps[spec.choose[k]].tones
			for t in 8:
				var c := Color(ramp[mini(t, ramp.size() - 1)])
				tones[k * 8 + t] = Vector3(c.r, c.g, c.b)
			ids[k] = _id("%s:%s" % [name, spec.choose[k]])
		sm.set_shader_parameter("choices", spec.choose.size())
		sm.set_shader_parameter("choice_tones", tones)
		sm.set_shader_parameter("choice_id", ids)
		if source is BaseMaterial3D:
			sm.set_shader_parameter("albedo_tex", (source as BaseMaterial3D).albedo_texture)
	elif spec is Dictionary and spec.has("mask"):
		var cols := PackedVector3Array()
		cols.resize(4)
		var ids := PackedFloat32Array([0, 0, 0, 0])
		var k := 0
		for mark in spec.marks:
			var rgb: Array = spec.marks[mark][0]
			cols[k] = Vector3(rgb[0], rgb[1], rgb[2]) / 255.0
			ids[k] = _id("%s:%s" % [name, mark])
			k += 1
		var img := Image.load_from_file(ProjectSettings.globalize_path(spec.mask))
		sm.set_shader_parameter("marks", k)
		sm.set_shader_parameter("mark_colour", cols)
		sm.set_shader_parameter("mark_id", ids)
		sm.set_shader_parameter("mask_tex", ImageTexture.create_from_image(img))
	_materials[key] = sm
	return sm


static func _finish_material(s: Dictionary, size: Vector2i, ground: Vector2) -> ShaderMaterial:
	if _finish != null:
		return _finish
	var ramp_names: Array = s.ramps.keys()
	var img := Image.create(8, 32, false, Image.FORMAT_RGBA8)
	var ramp_info := PackedVector4Array()
	ramp_info.resize(32)
	var ramp_cuts := PackedVector4Array()
	ramp_cuts.resize(64)
	ramp_cuts.fill(Vector4(99, 99, 99, 99))
	for r in ramp_names.size():
		var ramp: Dictionary = s.ramps[ramp_names[r]]
		var tones: Array = ramp.tones
		for k in tones.size():
			img.set_pixel(k, r, Color(tones[k]))
		ramp_info[r] = Vector4(tones.size(), 0, 0, 0)
		# the tones split the light evenly from lit[0] to lit[1], unless the ramp gives its own cuts
		var cuts: Array = ramp.get("cuts", [])
		if cuts.is_empty():
			for k in range(1, tones.size()):
				cuts.append(lerpf(ramp.lit[0], ramp.lit[1], float(k) / tones.size()))
		var c8 := cuts.duplicate()
		c8.resize(8)
		for k in 8:
			if c8[k] == null:
				c8[k] = 99.0
		ramp_cuts[r * 2] = Vector4(c8[0], c8[1], c8[2], c8[3])
		ramp_cuts[r * 2 + 1] = Vector4(c8[4], c8[5], c8[6], c8[7])
	var part_info := PackedVector4Array()
	part_info.resize(64)
	for p in mini(_parts.size(), 64):
		var m: Array = _parts[p]
		part_info[p] = Vector4(ramp_names.find(m[1]), m[2], m[3], m[4])
	_finish = ShaderMaterial.new()
	_finish.shader = load("res://client/experiments/live3d/finish.gdshader")
	_finish.set_shader_parameter("ramps", ImageTexture.create_from_image(img))
	_finish.set_shader_parameter("ramp_info", ramp_info)
	_finish.set_shader_parameter("ramp_cuts", ramp_cuts)
	_finish.set_shader_parameter("part_info", part_info)
	var zones := PackedFloat32Array()
	zones.resize(64)
	zones.fill(-1.0)
	for p in mini(_parts.size(), 64):
		zones[p] = zone_of(_parts[p][0])
	_finish.set_shader_parameter("part_zone", zones)
	_finish.set_shader_parameter("outline", Color(s.outline))
	_finish.set_shader_parameter("foot_uv", ground / Vector2(size))
	_finish.set_shader_parameter("shadow_alpha", Vector2(s.shadow_alpha[0], s.shadow_alpha[1]))
	_finish.set_shader_parameter("shadow_tip_px", s.shadow_tip_px)
	return _finish


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
