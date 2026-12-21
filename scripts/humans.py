"""Build MakeHuman glTF sources and GPU walk palettes. See ARTE_PEATONES.md."""

import json, re, sys, subprocess, functools
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageFilter
from scipy.spatial.transform import Rotation
from scipy.spatial import cKDTree

root = Path(sys.argv[1])
mh = root / "mh"
cache = functools.lru_cache(None)


def fetch(name, url):
    file = root / name
    if not file.exists():
        subprocess.run(
            ["curl.exe", "-fsSL", "--retry", "3", url, "-o", str(file)], check=True
        )
    return file


repo = "https://raw.githubusercontent.com/makehumancommunity/mpfb2/30c159e4632ce72a6c0c6ec9650987cf432608cc/src/mpfb/data/"


@cache
def obj(path):
    vertices = []
    uv = []
    faces = []
    groups = {}
    group = "body"
    for line in path.read_text(encoding="utf8", errors="ignore").splitlines():
        a = line.split()
        if not a:
            continue
        if a[0] == "v":
            vertices.append(a[1:4])
        if a[0] == "vt":
            uv.append(a[1:3])
        if a[0] == "g":
            group = a[1]
        if a[0] == "f":
            if path.name == "base.obj" and group != "body":
                groups.setdefault(group, set()).update(
                    int(x.split("/")[0]) - 1 for x in a[1:]
                )
                continue
            f = [list(map(int, x.split("/")[:2])) for x in a[1:]]
            faces.extend([[f[0], f[i - 1], f[i]] for i in range(2, len(f))])
    return np.array(vertices, float), np.array(uv, float), np.array(faces) - 1, groups


base, uv, faces, groups = obj(
    fetch(
        "base.obj",
        "https://raw.githubusercontent.com/makehumancommunity/makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/3dobjs/base.obj",
    )
)


@cache
def target(name):
    name += ".target.gz"
    a = np.loadtxt(fetch(name, repo + "targets/macrodetails/" + name))
    d = np.zeros_like(base)
    d[a[:, 0].astype(int)] = a[:, 1:]
    return d


bones = ["pelvis", "spine", "head"] + [
    k + "_" + s
    for s in "lr"
    for k in ["thigh", "calf", "foot", "upperarm", "lowerarm", "hand"]
]
parents = [-1, 0, 1, 0, 3, 4, 1, 6, 7, 0, 9, 10, 1, 12, 13]
finger_weights = np.zeros((len(base), 5))
weights = np.zeros((len(base), len(bones)))
for name, values in json.load(
    open(fetch("w.json", repo + "rigs/standard/weights.game_engine.json"))
)["weights"].items():
    if not values:
        continue
    if name.startswith(("spine", "clavicle")):
        name = "spine"
    if name.startswith("neck"):
        name = "head"
    if name.startswith("ball"):
        name = "foot" + name[-2:]
    if name not in bones:
        digit = ["thumb", "index", "middle", "ring", "pinky"].index(name.split("_")[0])
        for vertex, amount in values:
            finger_weights[vertex, digit] += amount
        name = "hand" + name[-2:]
    i, v = np.array(values).T
    weights[i.astype(int), bones.index(name)] += v
atlas = Image.new("RGBA", (4096, 4096))
tiles = {}
# Windows High only. Red/green store tangent slopes and blue stores local contrast.
relief = Image.new("RGB", atlas.size, (128, 128, 128))


def surface_detail(path, img):
    value = img.convert("L")
    detail = ImageChops.subtract(
        value, value.filter(ImageFilter.GaussianBlur(2)), 0.6, 128
    )
    normal = path.with_name(path.name.replace("_diffuse.png", "_normal.png"))
    if normal != path and normal.exists():
        x, y, _ = (
            Image.open(normal)
            .convert("RGB")
            .resize(img.size, Image.Resampling.LANCZOS)
            .split()
        )
    else:
        dy, dx = np.gradient(np.asarray(value, dtype=float))
        x, y = [
            Image.fromarray(np.clip(128 - 1.3 * d, 65, 191).astype("uint8"))
            for d in (dx, dy)
        ]
    return Image.merge("RGB", (x, y, detail))


def texture(path, size):
    if path in tiles:
        return tiles[path]
    for y in range(0, 4096, size):
        for x in range(0, 4096, size):
            if any(
                x < a + c and y < b + c and x + size > a and y + size > b
                for a, b, c in tiles.values()
            ):
                continue
            img = (
                Image.open(path)
                .convert("RGBA")
                .resize((size, size), Image.Resampling.LANCZOS)
            )
            ao = path.with_name(path.name.replace("_diffuse.png", "_ao.png"))
            if ao != path and ao.exists():
                occ = (
                    Image.open(ao)
                    .convert("RGB")
                    .resize(img.size, Image.Resampling.LANCZOS)
                )
                occ = Image.blend(Image.new("RGB", img.size, "white"), occ, 0.72)
                img = ImageChops.multiply(img, occ.convert("RGBA"))
            if "clothes" in path.parts or "skins" in path.parts:
                relief.paste(surface_detail(path, img), (x, y))
                img = img.filter(ImageFilter.UnsharpMask(1.25, 53, 4))
            atlas.paste(img, (x, y))
            tiles[path] = (x, y, size)
            return tiles[path]
    raise ValueError(path)


def attachment(name, v):
    path = next(mh.glob("*/*/" + name + ".mhclo"))
    src = path.read_text(encoding="utf8", errors="ignore")
    _, u, f, _ = obj(path.with_suffix(".obj"))
    scale = np.ones(3)
    for axis, a, b, c in re.findall(r"([xyz])_scale (\d+) (\d+) ([\d.]+)", src):
        k = "xyz".index(axis)
        scale[k] = abs(v[int(a), k] - v[int(b), k]) / float(c)
    vs = []
    ws = []
    for line in src.split("\nverts")[1].splitlines()[1:]:
        a = line.split()
        if not a or a[0].startswith("#"):
            continue
        if not a[0].isdigit():
            if vs:
                break
            continue
        if len(a) == 1:
            vs.append(v[int(a[0])])
            ws.append(weights[int(a[0])])
        else:
            j = np.array(a[:3], int)
            w = np.array(a[3:6], float)
            vs.append(w @ v[j] + scale * np.array(a[6:9], float))
            ws.append(w @ weights[j])
    deleted = set()
    if "delete_verts" in src:
        for a, b in re.findall(r"(\d+)(?:\s+-\s+(\d+))?", src.split("delete_verts")[1]):
            deleted.update(range(int(a), int(b or a) + 1))
    tex = next(path.parent.glob("*diffuse.png"), path.with_suffix(".png"))
    if name == "low-poly":
        tex = next(mh.rglob("brown_eye.png"))
    return np.array(vs), u, f, np.array(ws), deleted, tex


def leg_pose(pivots, pelvis, side, cycle, stride):
    """Two-link IK with a planted stance, toe-off and heel landing."""
    hip = 3 if side == 1 else 9
    a, b, c = pivots[hip : hip + 3]
    origin = pelvis[:3, :3] @ a + pelvis[:3, 3]
    stance = 0.56
    reach = stride * stance * 0.5
    if cycle < stance:
        z = reach - stride * cycle
        lift = 0.0
        pitch = (
            -11 * max(0, 1 - cycle / 0.09) ** 2
            + 21 * max(0, (cycle - 0.42) / 0.14) ** 2
        )
    else:
        u = (cycle - stance) / (1 - stance)
        z = -reach + stride * (u * u * (3 - 2 * u) - (1 - stance) * u)
        lift = 0.077 * np.sin(np.pi * u) ** 2 * (1.25 - 0.6 * u)
        pitch = 5 + 16 * np.cos(np.pi * u) + 18 * np.sin(2 * np.pi * u)
    foot = Rotation.from_euler("x", pitch, degrees=True).as_matrix()
    contact = np.array([c[0], 0, 0.18 if pitch > 0 else -0.032])
    height = -(foot @ (contact - c))[1] + lift
    goal = np.array([0.066 * side, height, c[2] + z])
    along = goal - origin
    upper, lower = np.linalg.norm(b - a), np.linalg.norm(c - b)
    length = min(np.linalg.norm(along), upper + lower - 0.001)
    along /= np.linalg.norm(along)
    forward = np.array([side * 0.069, 0, 1.0])
    forward -= along * np.dot(along, forward)
    forward /= np.linalg.norm(forward)
    d = (upper**2 - lower**2 + length**2) / (2 * length)
    knee = origin + along * d + forward * np.sqrt(max(0, upper**2 - d * d))
    end = origin + along * length

    def transform(start, point, rot):
        m = np.eye(4)
        m[:3, :3] = rot
        m[:3, 3] = point - rot @ start
        return m

    def align(rest, pose):
        axis = np.cross(rest, pose)
        return Rotation.from_quat(
            [*axis, np.linalg.norm(rest) * np.linalg.norm(pose) + rest @ pose]
        ).as_matrix()

    return [
        transform(a, origin, align(b - a, knee - origin)),
        transform(b, knee, align(c - b, end - knee)),
        transform(c, end, foot),
    ]


def walk(pivots, style):
    # Consistent variations in upper body posture and opposing arm swing.
    older = style in (10, 11)
    energy = 0.78 if older else 0.91 + 0.12 * np.sin(style * 1.83)
    lean = 5.0 if older else 1.9 + 1.45 * np.cos(style * 1.23)
    lag = 0.12 + 0.08 * np.cos(style * 0.9)
    frames = []
    for step in range(32):
        phase = step / 32.0
        t = 2 * np.pi * (phase + 0.25)
        turn = 5.4 * np.sin(t - lag)
        roll = 2.5 * np.cos(t - 0.27)
        rot = [
            (0, -turn, roll),
            (
                lean + 0.65 * np.cos(2 * t),
                turn + 5 * energy * np.sin(t - 0.29),
                -1.38 * roll,
            ),
            (
                -lean * 0.82 - 0.52 * np.cos(2 * t - 0.4),
                -4.3 * energy * np.sin(t - 0.29),
                0.28 * roll,
            ),
        ]
        spread = (1.7 if style in [6, 8, 14, 18] else 0.65) if style % 2 == 0 else -0.9
        for side in [1, -1]:
            swing = side * np.sin(t - lag) * energy
            elbow = side * np.sin(t - lag - 0.48)
            rot.extend(
                [None] * 3
                + [
                    (
                        16.5 * swing + 9,
                        side * (2.5 - 3 * swing),
                        side * (spread - 1.45 + 1.2 * swing * swing),
                    ),
                    (15 + 8 * elbow - 2.5 * np.cos(2 * t), 0, 0),
                    (
                        -4 + 4 * side * np.sin(t - 0.83),
                        side * (7 + 3 * elbow),
                        side * 2.5,
                    ),
                ]
            )

        mats = []
        for i, r in enumerate(rot):
            if i in (3, 9):
                side = 1 if i == 3 else -1
                mats.extend(
                    leg_pose(
                        pivots,
                        mats[0],
                        side,
                        (phase + (0 if side == 1 else 0.5)) % 1.0,
                        1.23,
                    )
                )
            if r is None:
                continue
            m = np.eye(4)
            m[:3, :3] = Rotation.from_euler("xyz", r, degrees=True).as_matrix()
            m[:3, 3] = pivots[i] - m[:3, :3] @ pivots[i]
            if i == 0:
                m[:3, 3] += [
                    0.024 * np.sin(phase * 2 * np.pi),
                    -0.035 - 0.022 * np.cos(phase * 4 * np.pi),
                    0,
                ]
            else:
                m = mats[parents[i]] @ m
            mats.append(m)
        frames.append(np.array(mats)[:, :3])
    return np.array(frames, dtype="f")


@cache
def expression(race, name):
    filename = name + ".target.gz"
    path = fetch(
        race + "-" + filename,
        repo + "targets/expression/units/" + race + "/" + filename,
    )
    rows = np.loadtxt(path)
    delta = np.zeros_like(base)
    delta[rows[:, 0].astype(int)] = rows[:, 1:]
    return delta


def model(i):
    sex = ["female", "male"][i % 2]
    age = "old" if i in [10, 11] else "young"
    race = ["caucasian", "african", "asian"][
        [0, 0, 2, 0, 1, 2, 1, 0, 0, 1, 0, 0, 0, 2, 1, 0, 2, 1, 0, 0][i]
    ]
    v = base + target(f"{race}-{sex}-{age}")
    if i in [3, 8, 13, 14, 18]:
        v += 0.52 * target(f"universal-{sex}-young-averagemuscle-maxweight")

    # Resting expression and asymmetric brow height are constant per adult.
    smile = [0.57, 0.31, 0.09, 0.23, 0.43, 0.16, 0.33, 0.07, 0.41, 0.19][i % 10]
    v += smile * expression(race, "mouth-corner-puller")
    v += 0.23 * expression(race, "eyebrows-left-up") + 0.14 * expression(
        race, "eyebrows-right-up"
    )
    blink = expression(race, "eye-left-closure") + expression(race, "eye-right-closure")
    lashes = attachment("eyelashes01", v + blink)[0] - attachment("eyelashes01", v)[0]
    deltas = []

    def center(g):
        return v[list(groups["joint-" + g])].mean(0)

    piv = [center("pelvis"), center("spine-3"), center("l-eye") * [0, 1, 1]]
    for side in "lr":
        piv.extend(
            center(side + "-" + n)
            for n in ["upper-leg", "knee", "ankle", "shoulder", "elbow", "hand"]
        )
    piv = np.array(piv)
    garment = (
        sex
        + "_"
        + [
            "sportsuit01",
            "casualsuit06",
            "sportsuit01",
            "casualsuit01",
            "sportsuit01",
            "elegantsuit01",
            "elegantsuit01",
            "casualsuit04",
            "casualsuit01",
            "casualsuit05",
            "casualsuit01",
            "casualsuit03",
            "sportsuit01",
            "worksuit01",
            "casualsuit01",
            "casualsuit02",
            "sportsuit01",
            "casualsuit06",
            "elegantsuit01",
            "casualsuit05",
        ][i]
    )
    hair = [
        "ponytail01",
        "short02",
        "long01",
        "short01",
        "braid01",
        "short02",
        "afro01",
        "short04",
        "long01",
        "afro01",
        "ponytail01",
        "short01",
        "bob02",
        "short02",
        "braid01",
        "short01",
        "long01",
        "short04",
        "braid01",
        "short02",
    ][i]
    skin = next(
        mh.rglob(
            age
            + "_"
            + ("dark" if race == "african" else "light")
            + "skinned_"
            + sex
            + "_diffuse.png"
        )
    )
    parts = []
    hide = set()
    for k, name in enumerate(
        [
            garment,
            "shoes0" + str([5, 6, 2, 1][i % 4]),
            hair,
            "low-poly",
            "eyebrow00" + str(i % 4 + 1),
            "eyelashes01",
        ]
    ):
        pos, u, f, w, d, tex = attachment(name, v)
        if k < 2:
            hide.update(d)
        parts.append((pos, u, f, w, tex, k + 1))
    f = faces[~np.isin(faces[:, :, 0], list(hide)).all(axis=1)]
    parts.append((v, uv, f, weights, skin, 0))
    bottom = parts[1][0][:, 1].min()
    scale = 1.76 / (v[:13380, 1].max() - bottom)
    origin = np.array([0, bottom, 0])
    arrays = []
    indices = []
    offset = 0
    for pos, u, f, w, tex, k in parts:
        if w.sum(1).min() < 0.001:
            missing = w.sum(1) < 0.001
            w = w.copy()
            w[missing] = weights[cKDTree(v[:13380]).query(pos[missing])[1]]
        pos = pos.copy()
        for j, sign in [(6, 1), (12, -1)]:
            r = Rotation.from_euler("z", -sign * 26, degrees=True)
            pos += ((r.apply(pos - piv[j]) + piv[j]) - pos) * w[:, j : j + 3].sum(1)[
                :, None
            ]
        pos = (pos - origin) * scale
        if k == 0:
            # Finger flexion around the actual knuckles after lowering the arm.
            for sign, j, side in [(1, 6, "l"), (-1, 12, "r")]:
                lower = Rotation.from_euler("z", -sign * 26, degrees=True)
                for digit, angle in enumerate([15, 20, 27, 32, 36]):
                    ids = (finger_weights[:, digit] > 0.001) & (pos[:, 0] * sign > 0)
                    knuckle = center(f"{side}-finger-{digit+1}-1")
                    pivot = (lower.apply(knuckle - piv[j]) + piv[j] - origin) * scale
                    local = pos[ids] - pivot
                    amount = finger_weights[ids, digit, None]
                    if digit == 0:
                        bend = Rotation.from_euler(
                            "xy", [angle, sign * 18], degrees=True
                        )
                        pos[ids] += amount * (bend.apply(local) - local)
                    else:
                        length = np.linalg.norm(local, axis=1)
                        curl = np.radians(angle) * np.clip(length / 0.074, 0, 1)
                        axis = np.array([0, -0.62, -0.785]) * sign
                        bent = Rotation.from_rotvec(curl[:, None] * axis).apply(local)
                        pos[ids] += amount * (bent - local)
            if "sportsuit" in garment:
                h = pos[f[:, :, 0], 1].mean(1)
                f = f[
                    (h > 0.928) | (h < 0.04) | (abs(pos[f[:, :, 0], 0].mean(1)) > 0.221)
                ]
        if k == 1:
            # Allow room at side seams and cuffs without moving the neckline.
            waist = np.clip(1.0 - np.abs(pos[:, 1] - 0.965) / 0.145, 0, 1)
            core = 1.0 - np.clip(w[:, 6:9].sum(1) + w[:, 12:15].sum(1), 0, 1)
            pos[:, 0] *= 1.0 + 0.024 * waist * core
            pos[:, 2] += (pos[:, 2] - 0.04) * 0.045 * waist * core
            if "elegantsuit" in garment and sex == "female":
                hem = np.clip((0.83 - pos[:, 1]) / 0.27, 0, 1)
                pos[:, 2] += (pos[:, 2] - 0.04) * 0.12 * hem
                pos[:, 0] *= 1.0 + 0.045 * hem
        if k == 2 and "elegant" not in garment:
            # Tuck the upper sock under the trouser leg.
            cuff = np.clip((pos[:, 1] - 0.078) / 0.044, 0, 1)
            pos[:, 0] += (np.sign(pos[:, 0]) * 0.175 - pos[:, 0]) * 0.52 * cuff
            pos[:, 2] += (0.033 - pos[:, 2]) * 0.55 * cuff
        if k == 1 and "sportsuit" in garment:
            pos[pos[:, 1] < 0.24, 1] -= 0.025
            belt = (pos[:, 1] > 0.84) & (pos[:, 1] < 1.025)
            pos[belt, 0] *= 1.035
            pos[belt, 2] = (pos[belt, 2] - 0.04) * 1.06 + 0.04
        norm = np.zeros_like(pos)
        a, b, c = pos[f[:, :, 0]].transpose(1, 0, 2)
        normals = np.cross(b - a, c - a)
        for q in range(3):
            np.add.at(norm, f[:, q, 0], normals)
        norm /= np.maximum(1e-10, np.linalg.norm(norm, axis=1, keepdims=True))
        pairs, inv = np.unique(f.reshape(-1, 2), axis=0, return_inverse=True)
        vi, ti = pairs.T
        delta = blink if k == 0 else lashes if k == 6 else np.zeros_like(pos)
        deltas.append(delta[vi] * scale)
        x, y, size = texture(tex, 1024 if k == 0 else 512 if k in [1, 3] else 256)
        coords = (
            np.clip(u[ti] * [1, -1] + [0, 1], 0, 1) * (size - 2) + [x + 1, y + 1]
        ) / 4096
        joints = np.argsort(-w[vi])[:, :4]
        blend = np.take_along_axis(w[vi], joints, axis=1)
        blend /= np.maximum(1e-8, blend.sum(1, keepdims=True))
        arrays.append(
            np.column_stack(
                [pos[vi], norm[vi], coords, joints, blend, np.full(len(vi), k)]
            )
        )
        indices.append(inv.flatten() + offset)
        offset += len(vi)
    for j, sign in [(6, 1), (12, -1)]:
        piv[j + 1 : j + 3] = (
            Rotation.from_euler("z", -sign * 26, degrees=True).apply(
                piv[j + 1 : j + 3] - piv[j]
            )
            + piv[j]
        )
    piv = (piv - origin) * scale

    np.vstack(deltas).astype("f").tofile(root / f"{i}-blink.raw")
    gltf(i, np.vstack(arrays), np.concatenate(indices), piv)
    return ground_walk(walk(piv, i), arrays[1])


def ground_walk(frames, shoes):
    """Remove the last millimetres of foot drift using the actual skinned sole."""
    points = np.column_stack([shoes[:, :3], np.ones(len(shoes))])
    joints = shoes[:, 8:10].astype(int)
    blend = shoes[:, 12:14].copy()
    blend /= blend.sum(axis=1, keepdims=True)
    # Match the 8-bit two-bone blend encoded by import_people.gd.
    blend[:, 0] = np.round(blend[:, 0] * 255) / 255
    blend[:, 1] = 1.0 - blend[:, 0]
    for palette in frames:
        floor = np.einsum("nac,nc,na->n", palette[joints, 1, :], points, blend).min()
        palette[:, 1, 3] -= floor
    return frames


def gltf(i, a, indices, piv):
    buf = bytearray()
    views = []
    access = []

    def add(x, kind="VEC3", dtype="f"):
        x = np.asarray(x, dtype=dtype)
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes))
        acc = dict(
            bufferView=len(views) - 1,
            componentType={"f": 5126, "H": 5123, "I": 5125}[dtype],
            count=len(x),
            type=kind,
        )
        if kind == "VEC3":
            acc.update(min=x.min(0).tolist(), max=x.max(0).tolist())
        access.append(acc)
        buf.extend(x.tobytes())
        while len(buf) % 4:
            buf.append(0)
        return len(views) - 1

    nodes = [
        dict(
            name=n,
            translation=(piv[j] - (piv[parents[j]] if j else 0)).tolist(),
            children=[l for l, p in enumerate(parents) if p == j],
        )
        for j, n in enumerate(bones)
    ]
    for n in nodes:
        if not n["children"]:
            del n["children"]
    ib = np.tile(np.eye(4), (len(piv), 1, 1))
    ib[:, 3, :3] = -piv
    skin = dict(joints=list(range(15)), inverseBindMatrices=add(ib, "MAT4"), skeleton=0)
    attrs = dict(
        POSITION=add(a[:, :3]),
        NORMAL=add(a[:, 3:6]),
        TEXCOORD_0=add(a[:, 6:8], "VEC2"),
        JOINTS_0=add(a[:, 8:12], "VEC4", "H"),
        WEIGHTS_0=add(a[:, 12:16], "VEC4"),
        TEXCOORD_1=add(
            np.column_stack([a[:, 16] / 8, np.full(len(a), i / 32)]), "VEC2"
        ),
    )
    meshes = [
        dict(
            primitives=[
                dict(attributes=attrs, indices=add(indices, "SCALAR", "I"), material=0)
            ]
        )
    ]
    nodes.append(dict(mesh=0, skin=0))
    doc = dict(
        asset=dict(version="2.0"),
        nodes=nodes,
        skins=[skin],
        scene=0,
        scenes=[dict(nodes=[0, 15])],
        meshes=meshes,
        accessors=access,
        bufferViews=views,
        buffers=[dict(uri=f"{i}.bin", byteLength=len(buf))],
        images=[dict(uri="atlas.png")],
        textures=[dict(source=0)],
        materials=[
            dict(
                doubleSided=True,
                alphaMode="MASK",
                pbrMetallicRoughness=dict(
                    baseColorTexture=dict(index=0), metallicFactor=0
                ),
            )
        ],
    )
    (root / f"{i}.bin").write_bytes(buf)
    (root / f"{i}.gltf").write_text(json.dumps(doc))


if __name__ == "__main__":
    count = int(sys.argv[2])
    np.stack([model(i) for i in range(count)]).tofile(root / "walk.raw")
    relief.save("assets/peatones/relieve.webp", lossless=True, method=3)
    atlas.save(root / "atlas.png", compress_level=1)
    atlas.save("assets/peatones/atlas.webp", quality=90, method=4)
    subprocess.run(
        ["node", Path(__file__).with_name("lod.mjs"), root, str(count)], check=True
    )
