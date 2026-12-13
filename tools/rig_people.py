"""Rig and animate the TRELLIS people (rigless A-pose meshes, height 1.0) in headless Blender.

Run with the bpy module (pip install bpy):
    python3 tools/rig_people.py art_source/characters assets/characters/rigged

For each person_N.glb it builds a humanoid skeleton fitted to the mesh (hands are measured,
the rest uses proportions measured on these models), skins it with distance-based weights
(no bone heat: TRELLIS meshes are not manifold) and keys procedural loop clips. Output:
person_N.glb with the mesh, the armature and every clip as a glTF animation.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

FPS = 30
LEFT, RIGHT = 1.0, -1.0


# --- Skeleton --------------------------------------------------------------------------


def measure(obj):
    co = np.array([obj.matrix_world @ v.co for v in obj.data.vertices])
    torso = co[(np.abs(co[:, 0]) < 0.1) & (co[:, 2] > 0.0) & (co[:, 2] < 0.2)]
    cy = float(torso[:, 1].mean())
    tip_l = co[co[:, 0].argmax()]
    tip_r = co[co[:, 0].argmin()]
    return co, cy, tip_l, tip_r


def build_armature(obj):
    co, cy, tip_l, tip_r = measure(obj)
    arm_data = bpy.data.armatures.new("Skeleton")
    arm = bpy.data.objects.new("Skeleton", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    bones = {}

    def bone(name, head, tail, parent=None, connect=False):
        b = arm_data.edit_bones.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent:
            b.parent = bones[parent]
            b.use_connect = connect
        bones[name] = b

    bone("hips", (0, cy, -0.07), (0, cy, 0.06))
    bone("spine", (0, cy, 0.06), (0, cy, 0.16), "hips", True)
    bone("chest", (0, cy, 0.16), (0, cy, 0.25), "spine", True)
    bone("neck", (0, cy, 0.25), (0, cy, 0.30), "chest", True)
    bone("head", (0, cy - 0.005, 0.30), (0, cy - 0.005, 0.48), "neck", True)
    for side, tip in ((LEFT, tip_l), (RIGHT, tip_r)):
        s = ".L" if side == LEFT else ".R"
        shoulder = Vector((side * 0.085, cy, 0.245))
        tip_v = Vector((float(tip[0]), float(tip[1]), float(tip[2])))
        wrist = shoulder.lerp(tip_v, 0.8)
        elbow = shoulder.lerp(wrist, 0.5) + Vector((0, 0.012, 0))
        bone("shoulder" + s, (side * 0.02, cy, 0.23), shoulder, "chest")
        bone("upper_arm" + s, shoulder, elbow, "shoulder" + s, True)
        bone("forearm" + s, elbow, wrist, "upper_arm" + s, True)
        bone("hand" + s, wrist, tip_v, "forearm" + s, True)
        bone("thigh" + s, (side * 0.055, cy, -0.07), (side * 0.06, cy - 0.005, -0.28), "hips")
        bone("shin" + s, (side * 0.06, cy - 0.005, -0.28), (side * 0.065, cy + 0.005, -0.445), "thigh" + s, True)
        bone("foot" + s, (side * 0.065, cy + 0.005, -0.445), (side * 0.065, cy - 0.065, -0.49), "shin" + s, True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


# --- Skin weights --------------------------------------------------------------------


def segment_distance(points, a, b):
    ab = b - a
    t = np.clip(((points - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    closest = a + t[:, None] * ab
    return np.linalg.norm(points - closest, axis=1)


def smooth_weights(obj, weight, rounds=3):
    """Averages each vertex's normalized weights with its mesh neighbours: where the arm meets the
    body the skin stretches gradually instead of tearing into spikes. Vertices at the same spot
    (split at texture seams) are treated as one, so the seams don't open."""
    weight = weight / np.maximum(weight.sum(axis=1, keepdims=True), 1e-12)
    co = np.array([v.co[:] for v in obj.data.vertices])
    _, uid = np.unique(np.round(co / 1e-5).astype(np.int64), axis=0, return_inverse=True)
    uid = uid.reshape(-1)
    n = uid.max() + 1
    uw = np.zeros((n, weight.shape[1]))
    np.add.at(uw, uid, weight)
    uw /= np.maximum(uw.sum(axis=1, keepdims=True), 1e-12)
    edges = np.array([e.vertices[:] for e in obj.data.edges])
    if len(edges) == 0:
        return weight
    edges = uid[edges]
    edges = edges[edges[:, 0] != edges[:, 1]]
    count = np.zeros(n)
    np.add.at(count, edges[:, 0], 1.0)
    np.add.at(count, edges[:, 1], 1.0)
    for _ in range(rounds):
        acc = np.zeros_like(uw)
        np.add.at(acc, edges[:, 0], uw[edges[:, 1]])
        np.add.at(acc, edges[:, 1], uw[edges[:, 0]])
        mean = acc / np.maximum(count, 1.0)[:, None]
        uw = np.where(count[:, None] > 0, 0.5 * uw + 0.5 * mean, uw)
    return uw[uid]


def skin(obj, arm):
    co = np.array([obj.matrix_world @ v.co for v in obj.data.vertices])
    names = [b.name for b in arm.data.bones]
    dist = np.zeros((len(co), len(names)))
    for i, b in enumerate(arm.data.bones):
        a = np.array(arm.matrix_world @ b.head_local)
        t = np.array(arm.matrix_world @ b.tail_local)
        d = segment_distance(co, a, t)
        # Each side only takes its own vertices; legs only below the waist, head only above the neck.
        if b.name.endswith(".L"):
            d[co[:, 0] < -0.01] = np.inf
        elif b.name.endswith(".R"):
            d[co[:, 0] > 0.01] = np.inf
        if b.name.startswith(("thigh", "shin", "foot")):
            d[co[:, 2] > 0.0] = np.inf
        if b.name in ("head", "neck"):
            d[co[:, 2] < 0.2] = np.inf
        # The arm does not pull the side of the torso (with the arms up the sweater tore away).
        # Only what is outside the line of the bone (minus the limb's radius) belongs to the arm:
        # the side of the torso and the pants next to the hanging hand stay with the body
        # (otherwise raising the arm dragged them along like a membrane).
        if b.name.startswith("upper_arm"):
            margin = {"upper_arm": 0.035, "forearm": 0.04, "hand": 0.05}[b.name.split(".")[0]]
            head_x, tail_x = abs(a[0]), abs(t[0])
            span = t[2] - a[2]
            k = np.clip((co[:, 2] - a[2]) / span, 0.0, 1.0) if abs(span) > 1e-6 else np.zeros(len(co))
            line_x = head_x + (tail_x - head_x) * k
            own = {"upper_arm": 0.0, "forearm": 0.03, "hand": 0.03}[b.name.split(".")[0]]
            d[(np.abs(co[:, 0]) < line_x - margin) & (d > own)] = np.inf
        if b.name.startswith("shoulder"):
            d = d * 1.6  # deforms little: only the top of the shoulder
        dist[:, i] = d
    weight = 1.0 / (dist + 0.004) ** 8
    weight[~np.isfinite(dist)] = 0.0
    # Hair and head move together.
    head = names.index("head")
    above = co[:, 2] > 0.31
    weight[above] = 0.0
    weight[above, head] = 1.0
    weight = smooth_weights(obj, weight)
    weight[above] = 0.0
    weight[above, head] = 1.0
    top = np.argsort(-weight, axis=1)[:, :3]
    groups = {n: obj.vertex_groups.new(name=n) for n in names}
    for vi in range(len(co)):
        w = weight[vi, top[vi]]
        total = w.sum()
        if total <= 0:
            continue
        for bi, wv in zip(top[vi], w / total):
            if wv > 0.02:
                groups[names[bi]].add([vi], float(wv), "REPLACE")
    measure_palms(co, weight, names, arm)
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    obj.parent = arm


# Palm normal of each hand in its bone's rest frame (measured on the mesh): the hand is flat, so
# the direction of least spread of its vertices is the palm normal. TRELLIS A-pose palms face the
# thighs, so the sign is chosen pointing toward the body.
PALM_LOCAL = {}


def measure_palms(co, weight, names, arm):
    for side, s in ((LEFT, ".L"), (RIGHT, ".R")):
        idx = names.index("hand" + s)
        share = weight[:, idx] / np.maximum(weight.sum(axis=1), 1e-12)
        pts = co[share > 0.6]
        normal = Vector((-side, 0.0, 0.0))
        if len(pts) > 20:
            cov = np.cov((pts - pts.mean(0)).T)
            vals, vecs = np.linalg.eigh(cov)
            n = vecs[:, 0]
            if n[0] * side > 0:
                n = -n
            normal = Vector((float(n[0]), float(n[1]), float(n[2])))
        rest = arm.data.bones["hand" + s].matrix_local.to_3x3()
        PALM_LOCAL[s] = (rest.inverted() @ normal).normalized()


# --- Arm IK --------------------------------------------------------------------------
# A pose may carry pose["ik"] = {".L": {...}, ".R": {...}} with, in armature space and relative
# to the shoulder joint: "wrist" (target), "pole" (where the elbow points), "hand" (direction of
# the fingers) and "palm" (where the palm faces). Solving it after the FK pose places the hands
# exactly (claps that touch without crossing, palms toward the thighs when the arms hang).


def _aim_bone(pb, direction):
    m = pb.matrix.copy()
    y = m.col[1].xyz.normalized()
    rot = y.rotation_difference(direction.normalized()).to_matrix()
    new = rot @ m.to_3x3()
    pb.matrix = Matrix.Translation(m.translation) @ new.to_4x4()
    bpy.context.view_layer.update()


def _orient_hand(pb, side, hand_dir, palm):
    y = hand_dir.normalized()
    n = (palm - y * palm.dot(y)).normalized()
    x = y.cross(n)
    y0 = Vector((0.0, 1.0, 0.0))
    n0 = PALM_LOCAL.get(side, Vector((1.0, 0.0, 0.0)))
    n0 = (n0 - y0 * n0.dot(y0)).normalized()
    x0 = y0.cross(n0)
    local = Matrix((x0, y0, n0)).transposed()  # columns = rest axes in bone space
    wanted = Matrix((x, y, n)).transposed()
    rot = wanted @ local.inverted()
    head = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(head) @ rot.to_4x4()
    bpy.context.view_layer.update()


def solve_arm(arm, side, target):
    bpy.context.view_layer.update()
    ua = arm.pose.bones["upper_arm" + side]
    fa = arm.pose.bones["forearm" + side]
    hand = arm.pose.bones["hand" + side]
    shoulder = ua.head.copy()
    l1, l2 = ua.bone.length, fa.bone.length
    wrist = shoulder + Vector(target["wrist"])
    d = wrist - shoulder
    dist = min(max(d.length, abs(l1 - l2) + 1e-4), l1 + l2 - 1e-4)
    axis = d.normalized()
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    pole = Vector(target["pole"])
    pole = (pole - axis * pole.dot(axis)).normalized()
    elbow = shoulder + axis * a + pole * h
    wrist = shoulder + axis * dist
    _aim_bone(ua, elbow - shoulder)
    _aim_bone(fa, wrist - elbow)
    _orient_hand(hand, side, Vector(target["hand"]), Vector(target["palm"]))


def arm_reach(arm, side):
    return arm.data.bones["upper_arm" + side].length + arm.data.bones["forearm" + side].length


def hang(side, reach, swing=0.0, spread=0.06, lift=0.0):
    """Arm hanging relaxed: a little out from the hip, elbow back and soft, palm toward the thigh."""
    s = LEFT if side == ".L" else RIGHT
    return {
        "wrist": (s * spread, 0.02 - swing, -reach * 0.95 + lift),
        "pole": (s * 0.25, 1.0, 0.0),
        "hand": (s * 0.08, -0.05, -1.0),
        "palm": (-s, 0.25, 0.0),
    }


# Arm reach (shoulder to wrist) of the armature being baked; clip functions use it for IK targets.
REACH = {".L": 0.33, ".R": 0.33}


# --- Clips ---------------------------------------------------------------------------
# A pose is {bone: [(axis, degrees), ...]} with axes in armature space (character faces -Y,
# its left is +X, up is +Z) plus "loc" for the hips offset. Rotations are relative to the parent.
# Arms: upper_arm X-negative raises forward, Y rotates toward the body (+ for .L, - for .R).


def sym(pose, bone, rotations):
    """Same rotation on both sides, mirroring Y and Z."""
    for side, s in ((".L", 1.0), (".R", -1.0)):
        out = []
        for axis, deg in rotations:
            out.append((axis, deg * s if axis in "YZ" else deg))
        pose.setdefault(bone + side, []).extend(out)


def wave(t, period, phase=0.0):
    return math.sin(2.0 * math.pi * (t / period + phase))


def arms_down(pose, swing=0.0):
    sym(pose, "upper_arm", [("Y", 20.0), ("X", swing)])
    sym(pose, "forearm", [("X", -10.0)])


def breathe(pose, t, period=4.0, amount=1.5):
    pose.setdefault("chest", []).append(("X", -amount * wave(t, period)))


def clip_idle(t, length):
    pose = {}
    swing = 0.006 * wave(t, length, 0.25)
    pose["ik"] = {s: hang(s, REACH[s], swing) for s in (".L", ".R")}
    breathe(pose, t, length / 2)
    pose["hips"] = [("Y", 2.0 * wave(t, length))]
    pose["head"] = [("Z", 10.0 * wave(t, length, 0.1)), ("X", 3.0 * wave(t, length / 2))]
    pose["loc"] = (0.004 * wave(t, length), 0.0, 0.002 * wave(t, length / 2))
    return pose


def clip_drive(t, length):
    """Driver holding the gamepad: wrists close together in front of the belly (a gamepad is
    ~15 cm wide), palms toward each other and down on the grips, thumbs moving a little."""
    pose = {}
    pose["ik"] = {}
    for side, sgn in ((".L", LEFT), (".R", RIGHT)):
        thumb = 0.004 * wave(t, 0.7 if side == ".L" else 0.9, 0.0 if side == ".L" else 0.3)
        pose["ik"][side] = {
            "wrist": (-sgn * 0.01, -0.15 + thumb, -0.15),
            "pole": (sgn * 0.5, 0.4, -1.0),
            "hand": (-sgn * 0.05, -0.95, -0.3),
            "palm": (-sgn * 0.7, 0.0, -0.7),
        }
    pose["spine"] = [("X", 6.0), ("Z", 4.0 * wave(t, length))]
    pose["head"] = [("X", 12.0), ("Z", 15.0 * wave(t, length, 0.2))]
    breathe(pose, t, 2.0)
    pose["loc"] = (0.003 * wave(t, length), 0.0, 0.0)
    return pose


def clip_clap(t, length):
    """Two claps per second. The hands come together in front of the chest with the palms facing
    and fingers up-forward; at the clap the wrists stop at 1.3 cm from the middle each (the palms
    just touch), so they never cross."""
    pose = {}
    phase = (t * 2.0) % 1.0
    close = smooth(1.0 - abs(phase - 0.5) * 2.0) ** 2  # 1 at the clap, quick and snappy
    gap = 0.013 + 0.075 * (1.0 - close)
    pose["ik"] = {}
    for side, sgn in ((".L", LEFT), (".R", RIGHT)):
        pose["ik"][side] = {
            "wrist": (sgn * (gap - 0.085 * 1.0), -0.2, -0.12 + 0.01 * close),
            "pole": (sgn * 0.6, 0.2, -1.0),
            "hand": (sgn * -0.08 * (1.0 - close), -0.55, 0.85),
            "palm": (-sgn, 0.0, 0.0),
        }
    breathe(pose, t, 2.0, 2.0)
    pose["head"] = [("X", -4.0), ("Z", 6.0 * wave(t, length))]
    pose["loc"] = (0.0, 0.0, 0.003 * close)
    return pose


def clip_cheer(t, length):
    """Celebration: small jumps while clapping fast above the chest. (Raising the hands over the
    head is avoided: in these models the hand and sleeve are fused to the hip, and lifting them
    high stretched the mesh.)"""
    pose = clip_clap(t * 1.5, length)
    hop = max(0.0, wave(t, 0.8))
    for side in (".L", ".R"):
        x, y, z = pose["ik"][side]["wrist"]
        pose["ik"][side]["wrist"] = (x, y - 0.02, z + 0.05 + 0.03 * hop)
    pose["head"] = [("X", -12.0)]
    crouch = 1.0 - hop
    sym(pose, "thigh", [("X", -25.0 * crouch)])
    sym(pose, "shin", [("X", 45.0 * crouch)])
    sym(pose, "foot", [("X", -20.0 * crouch)])
    pose["loc"] = (0.0, 0.0, 0.05 * hop - 0.03 * crouch)
    return pose


def clip_point(t, length):
    pose = {}
    pose["upper_arm.R"] = [("X", -80.0 + 4.0 * wave(t, 0.6)), ("Y", -8.0)]
    pose["forearm.R"] = [("X", -8.0)]
    pose["ik"] = {".L": hang(".L", REACH[".L"], 0.004 * wave(t, length))}
    pose["spine"] = [("Z", -6.0)]
    pose["head"] = [("Z", -8.0), ("X", 4.0 * wave(t, 0.6))]
    breathe(pose, t, 2.0)
    return pose


def sit_base(pose):
    sym(pose, "thigh", [("X", -90.0)])
    sym(pose, "shin", [("X", 90.0)])
    pose["loc"] = (0.0, 0.0, -0.205)


def clip_sit(t, length):
    pose = {}
    sit_base(pose)
    sym(pose, "upper_arm", [("Y", 12.0), ("X", -25.0)])
    sym(pose, "forearm", [("X", -50.0)])
    pose["spine"] = [("X", 8.0 + 2.0 * wave(t, length))]
    breathe(pose, t, length / 2)
    pose["head"] = [("Z", 14.0 * wave(t, length, 0.3)), ("X", -4.0)]
    return pose


def clip_sit_cheer(t, length):
    pose = {}
    sit_base(pose)
    bounce = max(0.0, wave(t, 0.6))
    sym(pose, "upper_arm", [("X", -140.0 + 25.0 * bounce), ("Y", -15.0)])
    sym(pose, "forearm", [("X", -20.0)])
    pose["head"] = [("X", -10.0)]
    pose["spine"] = [("X", -3.0 * bounce)]
    pose["loc"] = (0.0, 0.0, -0.205 + 0.015 * bounce)
    return pose


def clip_watch(t, length):
    pose = {}
    pose["ik"] = {
        ".L": hang(".L", REACH[".L"], 0.004 * wave(t, length), 0.07),
        ".R": hang(".R", REACH[".R"], -0.004 * wave(t, length), 0.05),
    }
    breathe(pose, t, length / 3)
    pose["head"] = [("Z", 28.0 * wave(t, length)), ("X", 5.0)]
    pose["hips"] = [("Y", 3.0 * wave(t, length, 0.25))]
    pose["loc"] = (0.006 * wave(t, length, 0.25), 0.0, 0.0)
    return pose


def clip_talk(t, length):
    pose = {}
    pose["upper_arm.R"] = [("Y", -10.0), ("X", -25.0 - 10.0 * wave(t, 1.1))]
    pose["forearm.R"] = [("X", -70.0 + 20.0 * wave(t, 0.55)), ("Z", 20.0)]
    pose["ik"] = {".L": hang(".L", REACH[".L"], 0.004 * wave(t, 1.1, 0.3))}
    pose["head"] = [("X", 6.0 * wave(t, 0.9)), ("Z", 12.0 * wave(t, length))]
    breathe(pose, t, 2.0)
    return pose


def clip_ready(t, length):
    pose = {}
    pose["spine"] = [("X", 22.0)]
    pose["chest"] = [("X", 6.0 + 1.5 * wave(t, 1.5))]
    sym(pose, "thigh", [("X", -22.0)])
    sym(pose, "shin", [("X", 38.0)])
    sym(pose, "foot", [("X", -16.0)])
    sym(pose, "upper_arm", [("X", -40.0), ("Y", 8.0)])
    sym(pose, "forearm", [("X", -20.0)])
    pose["head"] = [("X", -18.0), ("Z", 10.0 * wave(t, length))]
    pose["loc"] = (0.0, 0.025, -0.03 + 0.004 * wave(t, 1.5))
    return pose


def clip_wave(t, length):
    pose = {}
    sway = wave(t, 0.7)
    pose["ik"] = {
        ".L": hang(".L", REACH[".L"]),
        # Right hand up in front of the shoulder, palm to the front, rocking side to side
        # (not higher: these meshes tear when the arm is raised over the head).
        ".R": {
            "wrist": (RIGHT * (0.07 + 0.03 * sway), -0.17, -0.02),
            "pole": (RIGHT * 0.3, 0.3, -1.0),
            "hand": (RIGHT * 0.3 * sway, -0.2, 1.0),
            "palm": (0.0, -1.0, 0.0),
        },
    }
    pose["head"] = [("Z", -6.0), ("X", -6.0)]
    breathe(pose, t, 2.0)
    return pose


def clip_wait(t, length):
    """Driver during AUTO: hands empty (the controller is on the floor), watching the field."""
    pose = {}
    arms_down(pose, 2.0 * wave(t, length, 0.25))
    breathe(pose, t, length / 2)
    pose["head"] = [("X", 6.0), ("Z", 14.0 * wave(t, length, 0.1))]
    pose["hips"] = [("Y", 1.5 * wave(t, length))]
    return pose


def drive_pose():
    """clip_drive at t = 0: the pickup ends exactly here so it blends into "drive" without a jump."""
    return resolve_ik(clip_drive(0.0, 4.0))


def wait_pose():
    return clip_wait(0.0, 4.0)


def squat_pose():
    """Crouched with the hands on the floor in front of the toes (feet stay planted).

    Thigh -70 and shin +120 (degrees about X) leave the foot 0.07 in front of the hips and
    0.179 below them, so the hips go down 0.197 and back 0.07 (model height = 1.0).
    """
    pose = {}
    sym(pose, "thigh", [("X", -70.0)])
    sym(pose, "shin", [("X", 120.0)])
    sym(pose, "foot", [("X", -50.0)])
    pose["spine"] = [("X", 30.0)]
    pose["chest"] = [("X", 18.0)]
    # Arms straight down to the floor (they cancel the 48 degrees of trunk lean) and a bit forward.
    sym(pose, "upper_arm", [("X", -62.0), ("Y", 6.0)])
    sym(pose, "forearm", [("X", -12.0)])
    pose["head"] = [("X", 8.0)]
    pose["loc"] = (0.0, 0.07, -0.197)
    return pose


def _fk_quat(rotations):
    q = Quaternion()
    for axis, deg in rotations:
        vec = {"X": Vector((1, 0, 0)), "Y": Vector((0, 1, 0)), "Z": Vector((0, 0, 1))}[axis]
        q = Quaternion(vec, math.radians(deg)) @ q
    return q


# Armature being baked: resolve_ik() needs it to turn an IK pose into plain rotations.
ARM = [None]


def resolve_ik(pose):
    """Same pose with the IK solved into per-bone rotations ("Q"), so it can be blended."""
    if "ik" not in pose or ARM[0] is None:
        return pose
    arm = ARM[0]
    apply_pose(arm, pose)
    bpy.context.view_layer.update()
    out = {k: v for k, v in pose.items() if k != "ik"}
    for side in pose["ik"]:
        for name in ("upper_arm", "forearm", "hand"):
            pb = arm.pose.bones[name + side]
            rest = pb.bone.matrix_local.to_quaternion()
            q = rest @ pb.rotation_quaternion @ rest.inverted()
            out[name + side] = [("Q", (q.w, q.x, q.y, q.z))]
    return out


def blend_pose(a, b, w):
    """Per-axis linear blend of two poses (missing rotations count as 0)."""
    out = {}
    for bone in set(a) | set(b):
        if bone == "loc":
            la, lb = a.get("loc", (0.0, 0.0, 0.0)), b.get("loc", (0.0, 0.0, 0.0))
            out["loc"] = tuple(x + (y - x) * w for x, y in zip(la, lb))
            continue
        if bone == "ik":
            continue
        qa = [v for axis, v in a.get(bone, []) if axis == "Q"]
        qb = [v for axis, v in b.get(bone, []) if axis == "Q"]
        if qa or qb:
            # Huesos resueltos con IK: se mezclan como cuaterniones (el resto de ejes se ignora).
            q0 = Quaternion(qa[0]) if qa else _fk_quat(a.get(bone, []))
            q1 = Quaternion(qb[0]) if qb else _fk_quat(b.get(bone, []))
            q = q0.slerp(q1, w)
            out[bone] = [("Q", (q.w, q.x, q.y, q.z))]
            continue
        axes = {}
        for axis, deg in a.get(bone, []):
            axes.setdefault(axis, [0.0, 0.0])[0] += deg
        for axis, deg in b.get(bone, []):
            axes.setdefault(axis, [0.0, 0.0])[1] += deg
        out[bone] = [(axis, v[0] + (v[1] - v[0]) * w) for axis, v in axes.items()]
    return out


def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


# Pickup timeline (seconds): crouch, hold while the hands close on the controller, stand up.
PICKUP_DOWN = 0.7
PICKUP_HOLD = 0.95
PICKUP_LENGTH = 1.8


def clip_pickup(t, length):
    """Played once at "drivers, pick up your controllers": wait pose -> squat -> drive pose."""
    if t < PICKUP_DOWN:
        return blend_pose(wait_pose(), squat_pose(), smooth(t / PICKUP_DOWN))
    if t < PICKUP_HOLD:
        return squat_pose()
    return blend_pose(squat_pose(), drive_pose(), smooth((t - PICKUP_HOLD) / (length - PICKUP_HOLD)))


CLIPS = {
    "wait": (clip_wait, 4.0),
    "pickup": (clip_pickup, PICKUP_LENGTH),
    "idle": (clip_idle, 4.0),
    "drive": (clip_drive, 4.0),
    "clap": (clip_clap, 2.0),
    "cheer": (clip_cheer, 1.6),
    "point": (clip_point, 3.0),
    "sit": (clip_sit, 5.0),
    "sit_cheer": (clip_sit_cheer, 1.8),
    "watch": (clip_watch, 6.0),
    "talk": (clip_talk, 4.4),
    "ready": (clip_ready, 3.0),
    "wave": (clip_wave, 2.8),
}


# Clips that play once (not loops): their last frame is the end pose, not the first one again.
ONE_SHOT = {"pickup"}


def apply_pose(arm, pose):
    for pb in arm.pose.bones:
        rest = pb.bone.matrix_local.to_quaternion()
        q = Quaternion()
        for axis, deg in pose.get(pb.name, []):
            if axis == "Q":
                q = Quaternion(deg) @ q
                continue
            vec = {"X": Vector((1, 0, 0)), "Y": Vector((0, 1, 0)), "Z": Vector((0, 0, 1))}[axis]
            q = Quaternion(vec, math.radians(deg)) @ q
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = rest.inverted() @ q @ rest
        pb.location = (0, 0, 0)
    loc = pose.get("loc", (0.0, 0.0, 0.0))
    hips = arm.pose.bones["hips"]
    rest = hips.bone.matrix_local.to_3x3()
    hips.location = rest.inverted() @ Vector(loc)
    for side, target in pose.get("ik", {}).items():
        solve_arm(arm, side, target)


def bake_clips(arm):
    ARM[0] = arm
    for side in (".L", ".R"):
        REACH[side] = arm_reach(arm, side)
    arm.animation_data_create()
    for name, (func, seconds) in CLIPS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        arm.animation_data.action = action
        frames = int(round(seconds * FPS))
        for f in range(0, frames + 1, 2):
            t = (f if name in ONE_SHOT else f % frames) / FPS
            apply_pose(arm, func(t, seconds))
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=f + 1)
                if pb.name == "hips":
                    pb.keyframe_insert("location", frame=f + 1)
    arm.animation_data.action = None
    apply_pose(arm, {})


def process(src, dst):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=src)
    obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    # Some models face +X: turn them to face -Y like the rest (measured from the toes).
    co = np.array([obj.matrix_world @ v.co for v in obj.data.vertices])
    feet = co[co[:, 2] < co[:, 2].min() + 0.02]
    shins = co[(co[:, 2] > co[:, 2].min() + 0.08) & (co[:, 2] < co[:, 2].min() + 0.12)]
    toe = feet.mean(0) - shins.mean(0)
    # Bake the world transform into the mesh first, then turn the vertices themselves
    # (rotating the object and applying it was not reliable on these imports).
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    if abs(toe[0]) > abs(toe[1]):
        angle = -math.pi / 2 if toe[0] > 0 else math.pi / 2
        obj.data.transform(Matrix.Rotation(angle, 4, "Z"))
    obj.data.update()
    arm = build_armature(obj)
    skin(obj, arm)
    bake_clips(arm)
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_skins=True,
        export_frame_step=2,
        export_image_format="JPEG",
        export_jpeg_quality=85,
    )


def main():
    src_dir, dst_dir = sys.argv[-2], sys.argv[-1]
    os.makedirs(dst_dir, exist_ok=True)
    for name in sorted(os.listdir(src_dir)):
        if name.endswith(".glb"):
            process(os.path.join(src_dir, name), os.path.join(dst_dir, name))
            print("rigged", name)


if __name__ == "__main__":
    main()
