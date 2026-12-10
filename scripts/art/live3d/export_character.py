# One character as ONE animated 3D file for the game to draw live (the live 3D characters test, 2026-12-09):
# the race's body and what it wears bound to one skeleton, the held weapon on the hand, sized as the sprites are, with its
# animations (the Universal Animation Library's) as named clips. Godot imports the .glb as it is.
# Blender here is the Python module (scripts/art/setup_blender.sh); run from the repo root:
#   python3.11 scripts/art/live3d/export_character.py --pipeline <dir with held_gear.py> --assets <models dir> \
#       --model orc_model_1/orc_ours.glb --model plate/pf2body_orc.glb ... \
#       --hold '{"name": "plain_sword", "file": "quaternius_weapons/FBX/Sword.fbx", "bone": "hand_r", "length": 0.95}' \
#       --gear-scale 1.15 --sized-by 0.7127866837079203 --grow "" \
#       [--keep "SuperHero_Male=Head+neck_01+spine_*+clavicle_*+upperarm_*@0.5"]  (that mesh keeps only the points that
#       follow those bones, as the sprites' --keep: a body under clothes loses what the clothes cover)
#       --anim "walk=ual1/UAL1_Standard.glb|Walk_Loop" --anim "swing=ual2/UAL2_Standard.glb|Sword_Regular_A+Sword_Regular_A_Rec" \
#       --out game/client/experiments/live3d/models/orc_knight.glb
#   Every material keeps its name, so the game can give it its colour ramp (steel, skin_orc, ...).
#   Sizes: one unit is one tile, as in the sprite renders (blender_style.py). The figure faces -Y (south-east on screen is
#   the game's turn of 45 degrees, done in the game).
import json
import math
import os
import sys

import bpy
from mathutils import Matrix


def args(name, default=None, many=False):
    a = sys.argv
    got = [a[i + 1] for i in range(len(a) - 1) if a[i] == name]
    return got if many else (got[-1] if got else default)


def load(path):
    before = set(bpy.data.objects)
    ext = os.path.splitext(path)[1].lower()
    if ext in (".gltf", ".glb"):
        bpy.ops.import_scene.gltf(filepath=path, disable_bone_shape=True)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        raise SystemExit(f"cannot load {path}")
    return [o for o in bpy.data.objects if o not in before]


def chain(pieces, name):
    """Several actions one after the other, as one (a strike and its recovery)."""
    act, at = bpy.data.actions.new(name), 0.0
    for a in pieces:
        f0, f1 = a.frame_range
        for fc in a.fcurves:
            to = act.fcurves.find(fc.data_path, index=fc.array_index) or act.fcurves.new(fc.data_path, index=fc.array_index, action_group=fc.group.name if fc.group else "")
            k0 = len(to.keyframe_points)
            to.keyframe_points.add(len(fc.keyframe_points))
            for k, kp in enumerate(fc.keyframe_points):
                q = to.keyframe_points[k0 + k]
                q.co = (kp.co.x - f0 + at, kp.co.y)
                q.handle_left = (kp.handle_left.x - f0 + at, kp.handle_left.y)
                q.handle_right = (kp.handle_right.x - f0 + at, kp.handle_right.y)
                q.interpolation = kp.interpolation
        at += f1 - f0 + 1
    for fc in act.fcurves:
        fc.update()
    return act


def main():
    sys.path.insert(0, os.path.abspath(args("--pipeline", "scripts/art")))
    from held_gear import hold, size
    assets = args("--assets", ".")
    at = lambda p: p if os.path.isabs(p) else os.path.join(assets, p)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    # the body first: its skeleton is the one everything is bound to
    models = args("--model", many=True)
    added = load(at(models[0]))
    arm = next(o for o in added if o.type == "ARMATURE")
    arm.name = "Skeleton"
    meshes = [o for o in added if o.type == "MESH"]
    for m in models[1:]:
        obs = load(at(m))
        for o in obs:
            if o.type != "MESH":
                continue
            o.parent = arm
            o.matrix_parent_inverse = Matrix.Identity(4)
            for mod in o.modifiers:
                if mod.type == "ARMATURE":
                    mod.object = arm
            meshes.append(o)
        for o in obs:
            if o.type in ("ARMATURE", "EMPTY"):
                bpy.data.objects.remove(o)
    print(f"{len(meshes)} meshes on one skeleton: {', '.join(o.name for o in meshes)}")

    # --keep: of that mesh only the points that follow those bones (the points are removed, not masked)
    from fnmatch import fnmatch
    for part in args("--keep", many=True):
        name, rest = part.split("=")
        pats, _, least = rest.partition("@")
        pats = [b.strip() for b in pats.split("+")]
        ob = bpy.data.objects[name.strip()]
        groups = {g.index for g in ob.vertex_groups if any(fnmatch(g.name, b) for b in pats)}
        gone = [v.index for v in ob.data.vertices if sum(g.weight for g in v.groups if g.group in groups) < float(least or 0.5)]
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.verts[i] for i in gone], context="VERTS")
        bm.to_mesh(ob.data)
        bm.free()
        print(f"{name}: kept {len(ob.data.vertices)} points, removed {len(gone)}")
    for o in [o for o in meshes if o.name in (args("--drop") or "").split(",")]:
        meshes.remove(o)
        bpy.data.objects.remove(o)

    # the head's size (the sprites' --grow; "" for the model's own); kept as a key in every clip, so the game sees it
    grown = {}
    for part in (args("--grow") or "").split(";"):
        if part.strip():
            bone, k = part.split("=")
            grown[bone.strip()] = float(k)
            arm.pose.bones[bone.strip()].scale = (float(k),) * 3

    gear_scale = float(args("--gear-scale", "1"))
    holds = []
    for spec in args("--hold", many=True):
        spec = json.loads(spec)
        spec.setdefault("unit_tiles", 0.6515691720198784 * gear_scale)   # wardrobe.json render.gear_unit_tiles x the race's
        ob = hold(load(at(spec["file"])), arm, spec["bone"], spec)
        holds.append((ob, spec))

    # sized as the sprites are: the pinned "sized by" (one tile = one unit)
    k = float(args("--sized-by"))
    arm.scale = (k, k, k)
    bpy.context.view_layer.update()
    for ob, spec in holds:
        size(ob, arm, spec)
        meshes.append(ob)
    # the scale is made the skeleton's own, so the game gets a figure of 1 unit = 1 tile with no scaled node
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # the animations, each a clip named as the game calls it
    mine = set(bpy.data.objects)
    arm.animation_data_create()
    clips = []
    for spec in args("--anim", many=True):
        clip, rest = spec.split("=", 1)
        path, names = rest.split("|")
        before = set(bpy.data.actions)
        for o in [o for o in load(at(path)) if o not in mine]:
            bpy.data.objects.remove(o)
        new = {a.name.split("_Armature")[0]: a for a in bpy.data.actions if a not in before}
        pieces = [new[n.strip()] for n in names.split("+")]
        act = pieces[0] if len(pieces) == 1 else chain(pieces, clip)
        for fc in [fc for fc in act.fcurves if fc.data_path.endswith(".scale")]:
            act.fcurves.remove(fc)                      # the library never scales a bone; a grown head keeps its size
        for bone, g in grown.items():
            for i in range(3):
                fc = act.fcurves.new(f'pose.bones["{bone}"].scale', index=i, action_group=bone)
                fc.keyframe_points.insert(act.frame_range[0], g)
        # the skeleton's scale was applied, so a bone's moves (the hips' bob and sway) are scaled as the figure was
        for fc in act.fcurves:
            if fc.data_path.endswith(".location"):
                for kp in fc.keyframe_points:
                    kp.co.y *= k; kp.handle_left.y *= k; kp.handle_right.y *= k
        act.name = clip
        act.use_fake_user = True
        track = arm.animation_data.nla_tracks.new()
        track.name = clip
        track.strips.new(clip, int(act.frame_range[0]), act)
        clips.append((clip, act.frame_range[1] - act.frame_range[0]))
    arm.animation_data.action = None
    # leftover actions of the libraries are not exported
    keep = {c for c, _ in clips}
    for a in list(bpy.data.actions):
        if a.name not in keep:
            bpy.data.actions.remove(a)

    out = args("--out")
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_apply=False, export_yup=True, export_skins=True, export_def_bones=False)
    print(f"wrote {out}: {len(meshes)} meshes, {sum(len(o.data.polygons) for o in meshes)} faces; clips "
          + ", ".join(f"{c} ({n:.0f} frames)" for c, n in clips))


main()
