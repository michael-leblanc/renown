# Live 3D characters test (2026-12-09)

An experiment, not used by the game. Michael asked whether characters could be live 3D models in Godot instead of
pre-rendered sprites. This draws the orc in the knight suit (full plate trial + knight helm, plain sword) from ONE
animated 3D file, every frame, with the sprites' look: the tileset's camera, the official sun, colour ramps, the
1 px outline, a line where one plate passes before another, and the fading ground shadow. To the 2D world it is one
`Sprite2D` (its origin at the feet), so it sorts like any sprite.

## How it works
- `live_character.gd`: a small `SubViewport` (224 x 208, own 3D world) per character: orthographic camera at the
  tileset's angle (30 down, 45 round, 90.51 px a tile), the official sun with shadows, a fill and an even world light,
  a ground plane that only shows the sun's shadow.
- `part_id.gdshader`: the 3D render holds which part (red), how lit (green) and how far (blue); no colour.
- `finish.gdshader`: turns that into pixel art: each part's light snapped to its ramp (`live3d.json`), outline, lines, shadow.
- `live3d.json`: every number (camera, light, ramps and where each tone starts, materials to ramps). Settings, none final.

## Run it (Linux/macOS, repo root)
```
node scripts/art/live3d/house1.mjs        # House 1 and grass into local/ (bought art: never committed)
python3.11 scripts/art/live3d/export_character.py ...   # the orc as one .glb (the command is in the PR); or copy
                                          # the six .glb files from /mnt/project-files/characters/live3d/ into local/models/
# the finished sprite strips for the side by side go in local/sprites/<race>.<walk or swing>.SE.png;
# the goblin mask: copy characters/models/goblin_simple/masks/G_MatUp_mask.png into local/
scripts/godot.sh --headless --import --path game
scripts/godot.sh --path game res://client/experiments/live3d/live3d_test.tscn -- --mode=compare
scripts/godot.sh --path game res://client/experiments/live3d/live3d_test.tscn -- --mode=house --scale=1
scripts/godot.sh --path game res://client/experiments/live3d/live3d_test.tscn -- --mode=perf --count=50
```
`--frames=<dir> --length=N` with `--fixed-fps 30` saves the frames as PNGs.

## Known limits
- Metal (PZ_* zones) takes the sprites' zfinish finish live: a form light from the smoothed depth (depth_lines.gdshader; `form_depth` 0.5 = the sprites' depth reads half as steep), banded by zone with zfinish's cuts and lifts (finish.gdshader; `form_gain` 1.3, `form_lift` 0.04 match the sprites' tone shares within ~5%), plate lines, upper rim, helm slit, and depth steps found zfinish's way (beyond the local slope, figure pixels only). Not ported: line_min / patch speck cleanup. Other parts are still lit by the lamps.
- One SubViewport per character. For crowds, the next step is one shared viewport (an atlas) rendered once a frame.
- Sorting against a house uses its footprint (in front if past its near edge); the game needs the same for sprites.
