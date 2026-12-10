extends Node2D
## Live 3D characters test (2026-12-09). Run from the repo root (see README.md beside this file):
##   scripts/godot.sh --path game res://client/experiments/live3d/live3d_test.tscn -- --mode=compare
## --mode=compare   human, goblin and orc, in the knight suit and in plain clothes: the finished sprite (left) and the
##                  live 3D (right) of each, walking then swinging, facing south-east
## --mode=house     the live 3D orc walking round House 1: behind it on the far side, in front of it on the near side
## --mode=perf      --count=N orcs walking about at once; prints the frames a second over --seconds=S (default 6)
## --frames=<dir>   saves every frame as <dir>/NNNN.png (run with --fixed-fps 30 for an even clock) for --length=N frames
## --scale=K        the whole picture K times bigger, pixels kept square (default 2)

const DIR := "res://client/experiments/live3d/"
const LOCAL := "res://client/experiments/live3d/local/"

var settings: Dictionary = {}
var models := {} # name -> PackedScene
var mode := "compare"
var frames_dir := ""
var length := 120
var count := 1
var seconds := 6.0
var world := Node2D.new() # what the camera looks at, scaled by --scale
var walkers: Array = [] # [LiveCharacter, path (Array of Vector2 tiles), leg index, progress]
var house_box := Rect2() # the house's footprint in tiles
var house_at := Vector2.ZERO # screen position of tile (0, 0): the house's front corner tile
var _frame := 0
var _clock := 0.0
var _fps_frames := 0
var _pairs: Array = [] # sprite and live side by side: sprite, live, race, row, clip, frames
var _clip_clock := 0.0


func _ready() -> void:
	world.scale = Vector2(2, 2)
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		var v := kv[1] if kv.size() > 1 else ""
		match kv[0]:
			"mode": mode = v
			"frames": frames_dir = v
			"length": length = int(v)
			"count": count = int(v)
			"seconds": seconds = float(v)
			"scale": world.scale = Vector2.ONE * float(v)
	settings = JSON.parse_string(FileAccess.get_file_as_string(DIR + "live3d.json"))
	RenderingServer.set_default_clear_color(Color("#3f6b35"))
	add_child(world)
	match mode:
		"compare": _compare()
		"house": _house()
		"perf": _perf()
	if not frames_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(frames_dir)


func _process(delta: float) -> void:
	_clock += delta
	for w in walkers:
		_walk(w, delta)
	if not _pairs.is_empty():
		_tick_strip()
	if mode == "perf":
		_fps_frames += 1
		if _clock >= seconds:
			print("perf: %d orcs, %.1f frames a second (%d frames in %.1f s), %s" % [count, _fps_frames / _clock, _fps_frames, _clock, RenderingServer.get_video_adapter_name()])
			get_tree().quit(0)
		return
	if not frames_dir.is_empty():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%04d.png" % [frames_dir, _frame])
		_frame += 1
		if _frame >= length:
			get_tree().quit(0)


func _compare() -> void:
	# a column a race; in each, the sprite (left) and the live 3D (right); the knight suit above, plain clothes below
	var races := ["human", "goblin", "orc"]
	get_window().size = Vector2i(Vector2(560, 330) * world.scale)
	world.add_child(_ground(Rect2(-6, -6, 16, 16), Vector2(280, -20)))
	for col in races.size():
		for row in 2:
			var race: String = races[col]
			var base := Vector2(40 + col * 185, 150 + row * 160)
			var live := _character(race + ("_knight" if row == 0 else "_plain"))
			live.position = base + Vector2(105, 0)
			world.add_child(live)
			live.play("walk")
			var strip := Sprite2D.new()
			strip.centered = false
			strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			strip.position = base + Vector2(40, 0)
			world.add_child(strip)
			var pair := {"sprite": strip, "live": live, "race": race, "row": 0 if row == 0 else 9, "clip": "walk", "frames": []}
			_pairs.append(pair)
			_load_strip(pair, "walk")
	for t in [["Sprite now / live 3D", 6.0, 2.0], ["Human", 70.0, 16.0], ["Goblin", 255.0, 16.0], ["Orc", 440.0, 16.0]]:
		var l := Label.new()
		l.text = t[0]
		l.position = Vector2(t[1], t[2])
		l.add_theme_font_size_override("font_size", 8)
		world.add_child(l)


func _load_strip(pair: Dictionary, clip: String) -> void:
	pair.clip = clip
	pair.frames = []
	var path := ProjectSettings.globalize_path(LOCAL + "sprites/%s.%s.SE.png" % [pair.race, clip])
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		var fw := img.get_width() / 15
		var fh := img.get_height() / 10 # 10 versions down: row 0 the whole suit, row 9 clothes only
		for k in 15:
			pair.frames.append(ImageTexture.create_from_image(img.get_region(Rect2i(k * fw, pair.row * fh, fw, fh))))
	var foot: Array = settings.sprites[pair.race].foot
	pair.sprite.offset = -Vector2(foot[0], foot[1])
	pair.sprite.visible = not pair.frames.is_empty()


func _tick_strip() -> void:
	var lead: LiveCharacter = _pairs[0].live
	var length := lead.player.current_animation_length
	var done: bool = not lead.player.is_playing() or (_pairs[0].clip == "walk" and _clip_clock > 2.0 * length)
	_clip_clock += get_process_delta_time()
	if done:
		_clip_clock = 0.0
		var next: String = "swing" if _pairs[0].clip == "walk" else "walk"
		for pair in _pairs:
			_load_strip(pair, next)
			pair.live.play(next)
	for pair in _pairs:
		var live: LiveCharacter = pair.live
		if pair.frames.is_empty() or not live.player.is_playing():
			continue
		var k := clampi(int(live.player.current_animation_position / live.player.current_animation_length * 15.0), 0, 14)
		pair.sprite.texture = pair.frames[k]


func _house() -> void:
	get_window().size = Vector2i(Vector2(1100, 820) * world.scale)
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LOCAL + "house1.json"))
	house_at = Vector2(640, 680)
	world.add_child(_ground(Rect2(-14, -12, 24, 22), house_at))
	var w: int = info.w
	var d: int = info.d
	house_box = Rect2(-w + 0.5, -d + 0.5, w, d)
	var house := Sprite2D.new()
	house.texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(LOCAL + "house1.png")))
	house.centered = false
	house.position = house_at
	house.offset = -Vector2(info.ax, info.ay)
	house.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	world.add_child(house)
	var live := _character()
	world.add_child(live)
	var path := [Vector2(1.6, 1.4), Vector2(-6.6, 1.4), Vector2(-6.6, -4.6), Vector2(1.6, -4.6)]
	walkers.append([live, path, 0, 0.0])
	live.play("walk")


func _perf() -> void:
	get_window().size = Vector2i(1280, 720)
	var origin := Vector2(320, 40)
	world.scale = Vector2.ONE
	world.add_child(_ground(Rect2(-2, -2, 18, 14), origin))
	house_at = origin
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for n in count:
		var live := _character()
		world.add_child(live)
		var a := Vector2(rng.randf_range(0, 12), rng.randf_range(0, 10))
		var b := Vector2(rng.randf_range(0, 12), rng.randf_range(0, 10))
		walkers.append([live, [a, b], 0, rng.randf()])
		live.play("walk")
		live.player.seek(rng.randf() * live.player.current_animation_length)


func _character(name := "orc_knight") -> LiveCharacter:
	if not models.has(name):
		models[name] = load(settings.models[name])
	var c := LiveCharacter.new()
	c.setup(settings, models[name], settings.heights[name.get_slice("_", 0)])
	return c


func _walk(w: Array, delta: float) -> void:
	var live: LiveCharacter = w[0]
	var path: Array = w[1]
	var a: Vector2 = path[w[2]]
	var b: Vector2 = path[(w[2] + 1) % path.size()]
	var tiles_a_second: float = settings.walk_px_per_second / 71.55 # a tile's edge is 71.55 px on screen
	w[3] += delta * tiles_a_second / a.distance_to(b)
	if w[3] >= 1.0:
		w[3] = 0.0
		w[2] = (w[2] + 1) % path.size()
	live.tile = a.lerp(b, w[3])
	live.face_tiles(b - a)
	live.position = LiveCharacter.screen_of(live.tile, house_at)
	live.z_index = _layer(live.tile)


## In front of the house (drawn after it) or behind: a point is in front of a box on the ground when it is past the box's
## near edge either way (i or j bigger), behind when past its far edge, as the tileset's boxes sort.
func _layer(t: Vector2) -> int:
	if house_box.size == Vector2.ZERO:
		return 0
	return 1 if (t.x > house_box.end.x or t.y > house_box.end.y) else -1


func _ground(tiles: Rect2, origin: Vector2) -> Node2D:
	var g := Node2D.new()
	g.z_index = -10
	var tex := ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(LOCAL + "grass.png")))
	for j in range(int(tiles.position.y), int(tiles.end.y)):
		for i in range(int(tiles.position.x), int(tiles.end.x)):
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.offset = -Vector2(128, 208)
			s.position = LiveCharacter.screen_of(Vector2(i, j), origin)
			s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			g.add_child(s)
	return g
