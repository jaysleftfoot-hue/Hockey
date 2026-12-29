"""Builds the players' head and hairstyles into assets/players/heads.glb. Run by build_players.py.

There is one head, the middle of all faces. Every face, feature and expression is a "blend shape" of it: how far each point
moves. match/head_shapes.gd adds them up in a player's own amounts. Besides the picture's texture points the skin holds:
    UV2       = where the point sits on the middle head: (x, height) in metres, so that beards and hairlines can be placed
    color     = soft shading in red, where a beard grows in green, and how far above the hairline it is in blue
Locks of hair have the picture in UV, their root's (x, height) in UV2, shade in red, luck in green and the hairline in blue.
"""
import os

import bpy
import numpy as np

import beards
import body
import hair
import heads
import rig as rigging
import shapes

def add(name, material, verts, faces, corner_uvs, colors, weights, facing=None):
    """One object. corner_uvs are two arrays with a row for every corner of every face. facing replaces the normals."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.materials.append(bpy.data.materials.get(material) or bpy.data.materials.new(material))
    for layer, values in zip(("first", "second"), corner_uvs):
        mesh.uv_layers.new(name=layer).data.foreach_set("uv", np.round(np.asarray(values, dtype=np.float32), 5).ravel())
    color = mesh.color_attributes.new("shade", "FLOAT_COLOR", "POINT")
    color.data.foreach_set("color", np.column_stack([colors, np.ones(len(verts))]).astype(np.float32).ravel())
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()
    if facing is not None:
        mesh.normals_split_custom_set_from_vertices([tuple(n) for n in facing])
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for bone, amounts in (("head", weights), ("neck", 1 - weights)):
        group = obj.vertex_groups.new(name=bone)
        for i in np.nonzero(amounts > 0.01)[0]:
            group.add([int(i)], float(amounts[i]), "REPLACE")
    return obj


def smoothed(verts, faces, uvs, colors):
    """The same surface with four times the faces. The original points come first, in the same order."""
    obj = add("temp", "temp", verts, faces, uvs, colors, np.ones(len(verts)))
    obj.modifiers.new("Smooth", "SUBSURF").levels = 1
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    read = lambda items, field, size, kind=np.float32: _read(items, field, size, kind)
    points = read(mesh.vertices, "co", 3)
    normals = read(mesh.vertex_normals, "vector", 3)
    made = [read(layer.data, "uv", 2) for layer in mesh.uv_layers]
    tones = read(mesh.color_attributes["shade"].data, "color", 4)[:, :3]
    faces = [tuple(p.vertices) for p in mesh.polygons]
    bpy.data.objects.remove(obj)
    return points, normals, faces, made, tones


def _read(items, field, size, kind):
    values = np.empty(len(items) * size, dtype=kind)
    items.foreach_get(field, values)
    return values.reshape(-1, size)


def finish(obj, rig):
    """Moves the points to real proportions and ties the object to the skeleton."""
    mesh = obj.data
    points = _read(mesh.vertices, "co", 3, np.float32)
    mesh.vertices.foreach_set("co", body.proportioned(points).astype(np.float32).ravel())
    mesh.update()
    obj.parent = rig
    obj.modifiers.new("Skeleton", "ARMATURE").object = rig
    return obj


def corners(faces, values):
    return values[[i for f in faces for i in f]]


def build(output, bake_shading, shading_tree):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    faces_folder = os.path.join(output, "faces")
    heads.textures(faces_folder)
    hair.strands(faces_folder)
    beards.whiskers(faces_folder)
    gear = body.build(False)
    base = heads.read_obj(heads.BASE)
    rig = rigging.make_armature()
    first = heads.first(base)
    points, normals, polygons, growth = head(base, first, gear, rig, bake_shading, shading_tree)
    face = beards.Face(points, normals, polygons, growth)
    grown = [beards.grow(face, name, seed) for seed, name in enumerate(beards.SETS)]
    kept = np.unique(np.concatenate([g[4].ravel() for g in grown]))
    for name, values in zip(beards.SETS, grown):
        beard(face, name, values, kept, rig)
    skin_points(face, kept, rig)

    verts, _, faces, _ = heads.make(heads.MIDDLE, base, first)["skin"]
    polygons = [f[0] for f in faces]
    points, _, fine, _, _ = smoothed(verts, polygons, (np.zeros((sum(map(len, polygons)), 2)),) * 2, np.zeros((len(verts), 3)))
    scalp = hair.Scalp(points, fine)
    squash = lambda p: heads.tuck_hair(p, 0.0015)
    for seed, style in enumerate(hair.RIBBONS):
        stack, copies, spots, tones, roots, facing = hair.ribbon(scalp, style, seed)
        tones[:, 2] = np.clip((tones[:, 2] + 0.04) / 0.08, 0, 1)
        finish(add("hair_" + style, "hair", stack, copies, (corners(copies, spots), corners(copies, roots[:, [0, 2]])), tones, np.ones(len(stack)), facing), rig)
        moved, left = hair.under_helmet(stack, copies, squash)
        moved, left, spots, roots, tones, facing = only_used(left, moved, spots, roots, tones, facing)
        finish(add("under_" + style, "hair", moved, left, (corners(left, spots), corners(left, roots[:, [0, 2]])), tones, np.ones(len(moved)), facing), rig)
        print("%s: %d faces, %d under a helmet" % (style, len(copies), len(left)))
    extras(rig)
    bpy.ops.export_scene.gltf(filepath=os.path.join(output, "heads.glb"), export_format="GLB", export_animations=False, export_vertex_color="ACTIVE", export_yup=True,
                              export_morph=True, export_morph_normal=True, export_morph_tangent=False, export_try_sparse_sk=True)


def only_used(faces, *values):
    """Drops the points that no face uses. Returns the points, the faces and then the other values."""
    kept = np.unique([i for f in faces for i in f])
    index = np.zeros(len(values[0]), dtype=int)
    index[kept] = np.arange(len(kept))
    left = [v[kept] for v in values]
    return [left[0], [tuple(int(index[i]) for i in f) for f in faces]] + left[1:]


def beard(face, name, grown, kept, rig):
    """One set of beard hair. It has the picture in UV, its root's (x, height) in UV2, and in color how deep inside it is, luck, how
    thickly a beard grows at the root, and how much the chin strap presses on it. The third and fourth layers hold the numbers
    of three skin points, each with its share behind the point, and how high above the skin it is. The points themselves
    are stored without that height."""
    points, spots, roots, tones, holds, shares, rises, faces = grown
    held = np.searchsorted(kept, holds) + 0.98 * shares
    corner = lambda x, y: corners(faces, np.column_stack([x, y]))
    mesh = bpy.data.meshes.new("beard_" + name)
    mesh.from_pydata([tuple(p) for p in points], [], faces)
    mesh.materials.append(bpy.data.materials.get("beard") or bpy.data.materials.new("beard"))
    # The exporter turns the second value of every layer upside down.
    for layer, values in (("first", corners(faces, spots)), ("second", corner(roots[:, 0], roots[:, 2])), ("third", corner(held[:, 0], 1 - held[:, 1])), ("fourth", corner(held[:, 2], 1 - rises * 1000))):
        mesh.uv_layers.new(name=layer).data.foreach_set("uv", values.astype(np.float32).ravel())
    color = mesh.color_attributes.new("shade", "FLOAT_COLOR", "POINT")
    color.data.foreach_set("color", tones.astype(np.float32).ravel())
    _tied(mesh, rig, heads.weights(face.points[holds[:, 0]]))
    print("beard %s: %d faces" % (name, len(faces)))


def skin_points(face, kept, rig):
    """The skin points that beards hold on to, with their numbers in UV: the model file stores points in another order."""
    index = {int(i): n for n, i in enumerate(kept)}
    faces = [tuple(index[int(i)] for i in t) for t in face.triangles if all(int(i) in index for i in t)]
    print("beards hold on to %d points" % len(kept))
    mesh = bpy.data.meshes.new("beard_points")
    mesh.from_pydata([tuple(p) for p in body.proportioned(face.points[kept])], [], faces)
    mesh.materials.append(bpy.data.materials["beard"])
    mesh.uv_layers.new(name="first").data.foreach_set("uv", corners(faces, np.column_stack([np.arange(len(kept)), kept * 0 + 1])).astype(np.float32).ravel())
    _tied(mesh, rig, np.ones(len(kept)))


def _tied(mesh, rig, weights):
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()
    obj = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for bone, amounts in (("head", weights), ("neck", 1 - weights)):
        group = obj.vertex_groups.new(name=bone)
        for i in np.nonzero(amounts > 0.01)[0]:
            group.add([int(i)], float(amounts[i]), "REPLACE")
    obj.parent = rig
    obj.modifiers.new("Skeleton", "ARMATURE").object = rig


def head(base, first, gear, rig, bake_shading, shading_tree):
    """The middle head with everything it can become: "face_1" to "face_20", and the shapes in heads.py."""
    growth, above = heads.beard(first), hair.hairline(first)
    middle = heads.make(heads.MIDDLE, base, first)
    verts, places, faces, used = middle["skin"]
    polygons = [f[0] for f in faces]
    picture = np.array([places[i] for f in faces for i in f[1]])
    tones = np.column_stack([np.ones(len(verts)), growth[used], np.clip((above[used] + 0.04) / 0.08, 0, 1)])

    def rounded(points):
        """The points moved onto a smooth surface through them."""
        made = smoothed(points, polygons, (picture, picture), tones)
        return made[0][:len(points)], made[1][:len(points)]

    def all_points(made):
        return np.vstack([rounded(made["skin"][0])[0]] + [made[part][0] for part in made if part != "skin"])

    tree = shading_tree(gear, [(verts, polygons)])
    points, normals = rounded(verts)
    tones[:, 0] = bake_shading(points, normals, tree)
    start = all_points(middle)
    mesh = bpy.data.meshes.new("face")
    everything, materials, uvs, seconds, colors, count = [], [], [], [], [], 0
    for number, (part, (p, t, f, _)) in enumerate(middle.items()):
        mesh.materials.append(bpy.data.materials.new(part))
        everything += [tuple(i + count for i in g[0]) for g in f]
        materials += [number] * len(f)
        uvs.append(np.array([t[i] for g in f for i in g[1]]))
        seconds.append(corners([g[0] for g in f], first[used][:, [0, 2]]) if part == "skin" else uvs[-1] * 0)
        shade = np.ones(len(p))
        if part == "eye":
            shade = bake_shading(p, _normals(p, [g[0] for g in f]), tree)
        colors.append(tones if part == "skin" else np.column_stack([shade] * 3))
        count += len(p)
    mesh.from_pydata([tuple(p) for p in body.proportioned(start)], [], everything)
    mesh.polygons.foreach_set("material_index", materials)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    for layer, values in (("first", uvs), ("second", seconds)):
        mesh.uv_layers.new(name=layer).data.foreach_set("uv", np.round(np.vstack(values).astype(np.float32), 5).ravel())
    color = mesh.color_attributes.new("shade", "FLOAT_COLOR", "POINT")
    color.data.foreach_set("color", np.column_stack([np.vstack(colors), np.ones(count)]).astype(np.float32).ravel())
    mesh.update()
    # Not "head", because a bone has that name.
    obj = bpy.data.objects.new("face", mesh)
    bpy.context.scene.collection.objects.link(obj)
    share = np.concatenate([heads.weights(points), np.ones(count - len(points))])
    for bone, amounts in (("head", share), ("neck", 1 - share)):
        group = obj.vertex_groups.new(name=bone)
        for i in np.nonzero(amounts > 0.01)[0]:
            group.add([int(i)], float(amounts[i]), "REPLACE")
    obj.shape_key_add(name="Basis")

    def shape(name, moved):
        change = moved - start
        change[np.linalg.norm(change, axis=1) < 0.00004] = 0
        key = obj.shape_key_add(name=name)
        key.data.foreach_set("co", body.proportioned(start + change).astype(np.float32).ravel())

    for number, settings in enumerate(heads.HEADS, 1):
        shape("face_%d" % number, all_points(heads.make(settings, base, first)))
    for name in heads.SHAPES:
        more, less = [all_points(heads.make(heads.with_shape(name, amount), base, first)) for amount in (1, -1)]
        shape(name, start + (more - less) / 2)
    obj.parent = rig
    obj.modifiers.new("Skeleton", "ARMATURE").object = rig
    print("head: %d points, %d shapes" % (count, len(obj.data.shape_keys.key_blocks) - 1))
    return points, normals, polygons, growth[used]

def extras(rig):
    """Gear that only some players wear, with the same texture points as in build_players.py."""
    front = body.guard_point
    # The edge of the cage runs down in front of the ears and then in under the chin.
    edge = (0, 25, 45, 60, 72), (1.634, 1.637, 1.650, 1.680, 1.735)
    low = lambda azimuth: float(np.interp(abs(azimuth), *edge))
    bars = []
    for z in (1.800, 1.776, 1.752, 1.728, 1.704, 1.680, 1.656):
        reach = np.interp(z, edge[1], edge[0])
        bars.append([front(a, z) for a in np.linspace(-reach, reach, 25)])
    for a in (-56, -34, -12, 12, 34, 56):
        bars.append([front(a, z, 0.0022) for z in np.linspace(low(a), 1.822, 14)])
    side = [front(72, z, 0.001) for z in np.linspace(1.822, 1.745, 6)]
    rim = side + [front(a, low(a), 0.001) for a in np.linspace(72, -72, 41)] + [p * (-1, 1, 1) for p in side[::-1]]
    top = [front(a, 1.822, 0.001) for a in np.linspace(-72, 72, 25)]
    wires = [shapes.tube(b, [0.0014] * len(b), 6, 1) for b in bars] + [shapes.tube(b, [0.0026] * len(b), 8, 1) for b in (rim, top)]
    cage = shapes.merge(wires)
    shield = body.guard_sheet(lambda a: 1.636 + 0.060 * (abs(a) / 72) ** 2, 1.811, 72, 0.0014, 48, 16, True)
    neck = shapes.loft([shapes.ring((0, y, z), w, d) for y, z, w, d in ((0.016, 1.592, 0.086, 0.087), (0.014, 1.606, 0.0815, 0.084), (0.012, 1.634, 0.0755, 0.080), (0.011, 1.648, 0.0725, 0.077), (0.011, 1.652, 0.066, 0.070))], 40, 4)
    plate = shapes.fuse([shapes.blob((0, -0.146, 1.566), (0.066, 0.006, 0.050), 3.2)], 0.003, 3, 0.5)
    plate = (plate[0] + np.column_stack([plate[0][:, 0] * 0, 9.0 * plate[0][:, 0] ** 2, plate[0][:, 0] * 0]), plate[1])
    for name, material, (verts, faces) in (("cage", "steel", cage), ("bubble", "visor", shield), ("neck_guard", "neck_guard", neck), ("throat_guard", "throat_guard", plate)):
        verts = np.array(verts)
        weights = np.ones(len(verts)) if name != "neck_guard" else np.zeros(len(verts))
        uvs = (corners(faces, verts[:, [0, 2]]), corners(faces, np.column_stack([verts[:, 0] * 0, verts[:, 1]])))
        finish(add("gear_" + name, material, verts, faces, uvs, np.ones((len(verts), 3)), weights), rig)


def _normals(verts, faces):
    mesh = bpy.data.meshes.new("temp")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    result = _read(mesh.vertex_normals, "vector", 3, np.float32)
    bpy.data.meshes.remove(mesh)
    return result