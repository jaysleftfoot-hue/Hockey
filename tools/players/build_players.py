"""Builds the skater and goalie models, leg pads and a set of heads, and exports them to assets/players.

    blender-launcher --background --factory-startup --python tools/players/build_players.py -- [skater|goalie|goalie_gear|heads] [preview folder]

Mesh data the game's shaders rely on:
    UV        = where the point sits on the body: (x, height) in metres
    UV2       = (distance along the sleeve 0-1, depth), used for stripes and the name and number.
                On the goalie mask the first value is 1 on the inside of the shell.
                On pads, blocker and catching glove both are measured on the piece itself, and the first value of UV2 is a
                tenth of the panel's number in goalie_gear.py.
    color     = soft shading baked from nearby gear blocking the light
The heads are ordinary textured models instead, see build_heads.py.
"""
import math
import os
import sys
import traceback

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import body
import build_heads
import goalie_gear
import heads
import rig as rigging
import skate
from shapes import merge, smoothstep, unit, vec

OUTPUT = os.path.join(HERE, "..", "..", "assets", "players")
SHADE_RAYS = 20
SHADE_DISTANCE = 0.35
# Kept crisp instead of smoothly shaded.
HARD = {"steel", "holder", "toe", "stick", "tape", "pad_trim"}

PREVIEW_COLORS = {
    "jersey": (0.05, 0.16, 0.42), "pants": (0.03, 0.05, 0.12), "sock": (0.05, 0.16, 0.42), "helmet": (0.04, 0.10, 0.30), "mask": (0.04, 0.10, 0.30), "strap": (0.75, 0.68, 0.52), "glove": (0.04, 0.10, 0.30),
    "glove_trim": (0.8, 0.55, 0.1), "boot": (0.02, 0.02, 0.022), "toe": (0.03, 0.03, 0.03), "holder": (0.8, 0.8, 0.8), "steel": (0.6, 0.62, 0.65),
    "lace": (0.75, 0.75, 0.72), "fitting": (0.02, 0.02, 0.02),
    "base": (0.02, 0.02, 0.022), "visor": (0.7, 0.8, 0.9), "stick": (0.05, 0.05, 0.055), "tape": (0.02, 0.02, 0.02), "pad": (0.82, 0.82, 0.80), "pad_trim": (0.05, 0.16, 0.42),
}


def bone_weights(points, bones, sharpness=7):
    """Up to four bones per point, fading smoothly from one to the next across each joint."""
    distances = []
    for name in bones:
        start, end = np.array(rigging.MODEL_BONES[name][1], dtype=float), np.array(rigging.MODEL_BONES[name][2], dtype=float)
        if name == "pelvis":
            start = vec(0, 0, 0.80)
        line = end - start
        t = np.clip((points - start) @ line / (line @ line), 0, 1)
        distances.append(np.linalg.norm(points - (start + t[:, None] * line), axis=1))
    weights = 1.0 / np.maximum(np.array(distances).T, 0.012) ** sharpness
    if len(bones) > 4:
        cutoff = np.sort(weights, axis=1)[:, -4][:, None]
        weights[weights < cutoff] = 0
    weights /= weights.sum(axis=1, keepdims=True)
    weights[weights < 0.02] = 0
    return weights / weights.sum(axis=1, keepdims=True)


def four_bones(weights):
    """The graphics card takes at most four bones per point. The rest fade out, so neighbours never drop different ones abruptly."""
    weights = np.maximum(weights - np.sort(weights, axis=1)[:, -5][:, None], 0)
    return weights / weights.sum(axis=1, keepdims=True)


def drape_hem(points, faces, bones, weights, pants):
    """Makes the bottom of the jersey move with the pants under it, so they never poke through."""
    tree = KDTree(len(pants))
    for i, p in enumerate(pants):
        tree.insert(p, i)
    tree.balance()
    legs = ["pelvis", "thigh_L", "thigh_R"]
    # The arms hang close to the waist but must not pull on it.
    hold = np.where(np.abs(points[:, 0]) < 0.31, smoothstep(1.08, 1.30, points[:, 2]), 1.0)
    weights = weights * np.column_stack([hold if "arm" in bone else np.ones(len(points)) for bone in bones])
    weights /= weights.sum(axis=1, keepdims=True)
    under = bone_weights(np.array([pants[tree.find(p)[1]] for p in points]), legs)
    follow = smoothstep(1.10, 0.99, points[:, 2]) * (np.abs(points[:, 0]) < 0.33)
    names = bones + ["thigh_L", "thigh_R"]
    combined = np.column_stack([weights * (1 - follow)[:, None], under[:, 1:] * follow[:, None]])
    combined[:, bones.index("pelvis")] += under[:, 0] * follow
    # Even it out so the cloth stretches between the legs instead of splitting.
    edges = np.array([(f[i], f[(i + 1) % len(f)]) for f in faces for i in range(len(f))])
    everywhere = np.ones(len(points), dtype=bool)
    for step in range(16):
        # The armpits need it too, though not as much.
        low = everywhere if step < 8 else follow > 0.01
        total, count = np.zeros_like(combined), np.zeros(len(points))
        for a, b in ((0, 1), (1, 0)):
            np.add.at(total, edges[:, a], combined[edges[:, b]])
            np.add.at(count, edges[:, a], 1)
        combined[low] = 0.5 * combined[low] + 0.5 * (total / np.maximum(count, 1)[:, None])[low]
    return names, four_bones(combined)


def tuck_in(points, weights, bones, jersey):
    """Makes the hidden top of the pants move exactly like the jersey over it, easing into its own movement lower down."""
    cloth, names, cloth_weights = jersey
    tree = KDTree(len(cloth))
    for i, p in enumerate(cloth):
        tree.insert(p, i)
    tree.balance()
    own = np.zeros((len(points), len(names)))
    for i, bone in enumerate(bones):
        own[:, names.index(bone)] = weights[:, i]
    copied = cloth_weights[[tree.find(p)[1] for p in points]]
    share = smoothstep(0.76, 0.87, points[:, 2])[:, None]
    combined = own * (1 - share) + copied * share
    return names, four_bones(combined)


def shade_directions():
    golden = math.pi * (3 - math.sqrt(5))
    points = []
    for i in range(SHADE_RAYS):
        z = 1 - (i + 0.5) / SHADE_RAYS
        r = math.sqrt(1 - z * z)
        points.append((math.cos(golden * i) * r, math.sin(golden * i) * r, z))
    return points


def bake_shading(verts, normals, tree):
    directions = shade_directions()
    result = np.ones(len(verts))
    for i, (p, n) in enumerate(zip(verts, normals)):
        n = Vector(n)
        u = n.orthogonal().normalized()
        w = n.cross(u)
        origin = Vector(p) + n * 0.004
        light = 0.0
        for x, y, z in directions:
            hit = tree.ray_cast(origin, u * x + w * y + n * z, SHADE_DISTANCE)
            light += 1.0 if hit[0] is None else min(hit[3] / SHADE_DISTANCE, 1.0) ** 0.7
        result[i] = light / SHADE_RAYS
    return 0.25 + 0.75 * result


def shading_tree(parts, extra):
    solid = merge([(p[1], p[2]) for p in parts if p[3] != ["stick"] and p[0] != "visor"] + extra)
    return BVHTree.FromPolygons([tuple(v) for v in solid[0]], solid[1])


def build(kind, preview):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = rigging.FPS
    parts = body.build(kind == "goalie")
    # The stick is held away from the body, so it shouldn't shade it.
    base = heads.read_obj(heads.BASE)
    face = heads.make(heads.MIDDLE, base, heads.first(base))["skin"]
    extra = [(face[0], [f[0] for f in face[2]])]
    if kind == "goalie":
        extra += [p[1:3] for p in body.pads("flat")]
    tree = shading_tree(parts, extra)

    rig = rigging.make_armature()
    model = make_model("Player", parts, rig, tree)
    if preview:
        render_preview(rig, kind, preview, "rest", None, 0)
    rigging.animate(rig, kind == "goalie")
    print("  reach shortfall:", {"%s in %s" % k: round(x, 3) for k, x in rigging.worst_reach.items() if x > 0.02})
    if preview:
        shots = [("ready", 0), ("save", 12)] if kind == "goalie" else [("ready", 0), ("skate", 6), ("skate", 14), ("shoot", 8), ("shoot", 17), ("cheer", 0)]
        for action, at in shots:
            render_preview(rig, kind, preview, "%s_%d" % (action, at), bpy.data.actions[action], at)

    rig.animation_data.action = None
    for bone in rig.pose.bones:
        bone.matrix_basis.identity()
    export(kind, [rig, model], export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_optimize_animation_size=False, export_def_bones=False)


def build_goalie_gear():
    """One model for every construction of leg pads, on the same skeleton, so the game can give any goalie any pads."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = body.build(True)
    rig = rigging.make_armature()
    models = []
    for construction in goalie_gear.CONSTRUCTIONS:
        pads = body.pads(construction)
        models.append(make_model("pads_" + construction, pads, rig, shading_tree(parts + pads, [])))
    models.append(make_model("throat_guard", [("visor", *body.throat_guard(), ["head"])], rig, None))
    export("goalie_gear", [rig] + models, export_animations=False)


def export(kind, wanted, **settings):
    os.makedirs(OUTPUT, exist_ok=True)
    for obj in list(bpy.data.objects):
        if obj not in wanted:
            bpy.data.objects.remove(obj)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUTPUT, kind + ".glb"), export_format="GLB", export_vertex_color="ACTIVE", export_yup=True, **settings)
    print("exported", kind)


def make_model(name, parts, rig, tree):
    """Joins parts into one object with soft shading, places for the shaders and bones."""
    objects, triangles = [], 0
    for material_name, verts, faces, bones, *extra in parts:
        mesh = bpy.data.meshes.new(material_name)
        mesh.from_pydata([tuple(v) for v in verts], [], faces)
        mesh.materials.append(bpy.data.materials.get(material_name) or make_material(material_name))
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        if material_name in HARD:
            mesh.set_sharp_from_angle(angle=math.radians(40))
        mesh.update()

        normals = np.array([n.vector for n in mesh.vertex_normals])
        shading = np.ones(len(verts)) if bones == ["stick"] or material_name == "visor" else bake_shading(verts, normals, tree)
        color = mesh.color_attributes.new("shade", "BYTE_COLOR", "POINT")
        color.data.foreach_set("color_srgb", np.column_stack([shading, shading, shading, np.ones(len(verts))]).ravel())

        # Prints and stripes are placed on cloth as it was before it creased, so they crease with it.
        flat = extra[0] if extra else verts
        if len(extra) > 1:
            # Goalie gear lists (across, along, depth).
            flat = flat[:, [0, 2, 1]]
        side = flat * vec(1, 1, 1)
        side[:, 0] = np.abs(side[:, 0])
        along = np.clip((side - body.SHOULDER) @ body.ARM / 0.57, 0, 1)
        # Only points close to the arm count as sleeve, not the sides of the body.
        from_arm = np.linalg.norm(side - body.SHOULDER - np.outer(along * 0.57, body.ARM), axis=1)
        along[(from_arm > 0.15) | (side[:, 0] < 0.235)] = 0
        if material_name == "mask":
            # Marks the inside of the shell, which is not painted.
            along = (np.einsum("ij,ij->i", normals, verts - vec(0, 0, 1.78)) < 0).astype(float)
        elif len(extra) > 1:
            along = extra[1] / 10
        corner = np.empty(len(mesh.loops), dtype=int)
        mesh.loops.foreach_get("vertex_index", corner)
        for layer, values in (("place", np.column_stack([flat[:, 0], flat[:, 2]])), ("detail", np.column_stack([along, flat[:, 1]]))):
            mesh.uv_layers.new(name=layer).data.foreach_set("uv", values[corner].ravel())

        obj = bpy.data.objects.new(material_name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        # Loose cloth bends more gradually than padding.
        weights = bone_weights(verts, bones, 4.5 if material_name == "jersey" else 7)
        if material_name == "jersey":
            bones, weights = drape_hem(verts, faces, bones, weights, next(p[1] for p in parts if p[0] == "pants"))
            jersey = (verts, bones, weights)
        elif material_name == "pants":
            bones, weights = tuck_in(verts, weights, bones, jersey)
        elif material_name == "sock":
            # The bottom of the sock stays inside the boot when the ankle bends.
            hold = skate.held(verts)[:, None]
            bones, weights = bones + [bones[1].replace("shin", "foot")], np.column_stack([weights * (1 - hold), hold])
        elif bones[0].startswith("shin") and len(bones) == 2:
            # The boot of a leg pad bends with the skate.
            follow = goalie_gear.boot_share(verts)
            weights = np.column_stack([1 - follow, follow])
        elif bones[0].startswith("foot") and len(bones) == 2:
            follow = skate.flex(verts)
            weights = np.column_stack([1 - follow, follow])
        for index, bone in enumerate(bones):
            group = obj.vertex_groups.new(name=bone)
            for i in np.nonzero(weights[:, index])[0]:
                group.add([int(i)], float(weights[i, index]), "REPLACE")
        if bones != ["stick"]:
            mesh.vertices.foreach_set("co", body.proportioned(verts).ravel())
            mesh.update()
        objects.append(obj)
        count = sum(len(f) - 2 for f in faces)
        triangles += count
        print("  %-11s %6d triangles" % (material_name, count))

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    model = bpy.context.view_layer.objects.active
    model.name = name
    model.parent = rig
    model.modifiers.new("Skeleton", "ARMATURE").object = rig
    print("%s: %d triangles" % (name, triangles))
    return model


def make_material(name):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*PREVIEW_COLORS[name], 1)
    shader.inputs["Roughness"].default_value = {"helmet": 0.25, "mask": 0.2, "visor": 0.05, "steel": 0.2}.get(name, 0.7)
    shader.inputs["Metallic"].default_value = 1.0 if name == "steel" else 0.0
    if name == "visor":
        shader.inputs["Alpha"].default_value = 0.18
        material.surface_render_method = "BLENDED"
    else:
        tree = material.node_tree
        shade = tree.nodes.new("ShaderNodeVertexColor")
        shade.layer_name = "shade"
        multiply = tree.nodes.new("ShaderNodeMix")
        multiply.data_type = "RGBA"
        multiply.blend_type = "MULTIPLY"
        multiply.inputs["Factor"].default_value = 1.0
        multiply.inputs[6].default_value = (*PREVIEW_COLORS[name], 1)
        tree.links.new(shade.outputs["Color"], multiply.inputs[7])
        tree.links.new(multiply.outputs[2], shader.inputs["Base Color"])
    return material


def render_preview(rig, kind, folder, label, action, at):
    scene = bpy.context.scene
    if "PreviewCamera" not in bpy.data.objects:
        camera = bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera"))
        camera.data.lens = 60
        scene.collection.objects.link(camera)
        scene.camera = camera
        for name, energy, direction in (("Key", 3.2, (-0.5, 0.8, -1)), ("Fill", 1.1, (0.9, 0.3, -0.4)), ("Rim", 2.0, (0.2, -1, -0.5))):
            light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
            light.data.energy = energy
            light.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(light)
        world = bpy.data.worlds.new("World")
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.5, 0.56, 1)
        world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
        scene.world = world
        scene.render.resolution_x, scene.render.resolution_y = 620, 760
        scene.view_settings.view_transform = "Standard"
    if action:
        rig.animation_data.action = action
        scene.frame_set(at)
    views = {"front": 25, "back": 200} if label != "rest" else {"front": 20, "back": 180, "side": 90}
    height = 1.0
    for name, angle in views.items():
        a = math.radians(angle)
        position = Vector((math.sin(a) * 4.9, -math.cos(a) * 4.9, 1.45))
        scene.camera.location = position
        scene.camera.rotation_euler = (Vector((0, -0.15 if action else 0, height)) - position).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(folder, "%s_%s_%s.png" % (kind, label, name))
        bpy.ops.render.render(write_still=True)
    if label == "rest":
        for name, position in {"face": (0.28, -0.95, 1.86), "side": (-0.98, -0.12, 1.86), "nape": (0.25, 0.95, 1.90)}.items():
            scene.camera.location = position
            scene.camera.rotation_euler = (Vector((0, 0, 1.83)) - scene.camera.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(folder, "%s_head_%s.png" % (kind, name))
            bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    known = ["skater", "goalie", "goalie_gear", "heads"]
    kinds = [a for a in arguments if a in known] or known
    folders = [a for a in arguments if a not in known]
    if folders:
        # Blender's launcher hides printed text, so keep a log next to the previews.
        sys.stdout = sys.stderr = open(os.path.join(folders[0], "%s_log.txt" % "_".join(kinds)), "w", buffering=1)
    try:
        for item in kinds:
            if item == "heads":
                build_heads.build(OUTPUT, bake_shading, shading_tree)
            elif item == "goalie_gear":
                build_goalie_gear()
            else:
                build(item, folders[0] if folders else None)
        print("DONE")
    except Exception:
        traceback.print_exc()
        raise SystemExit(1)
