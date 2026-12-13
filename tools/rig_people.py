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
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    obj.parent = arm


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
    arms_down(pose, 2.5 * wave(t, length, 0.25))
    breathe(pose, t, length / 2)
    pose["hips"] = [("Y", 2.0 * wave(t, length))]
    pose["head"] = [("Z", 10.0 * wave(t, length, 0.1)), ("X", 3.0 * wave(t, length / 2))]
    pose["loc"] = (0.004 * wave(t, length), 0.0, 0.002 * wave(t, length / 2))
    return pose


def clip_drive(t, length):
    pose = {}
    sym(pose, "upper_arm", [("Y", 12.0), ("X", -30.0 + 2.0 * wave(t, 1.3))])
    sym(pose, "forearm", [("X", -75.0), ("Z", -25.0)])
    pose["hand.L"] = [("Z", 8.0 * wave(t, 0.7))]
    pose["hand.R"] = [("Z", -8.0 * wave(t, 0.9, 0.3))]
    pose["spine"] = [("X", 6.0), ("Z", 4.0 * wave(t, length))]
    pose["head"] = [("X", 12.0), ("Z", 15.0 * wave(t, length, 0.2))]
    breathe(pose, t, 2.0)
    pose["loc"] = (0.003 * wave(t, length), 0.0, 0.0)
    return pose


def clip_clap(t, length):
    pose = {}
    beat = 0.5 + 0.5 * wave(t, 0.5)  # 2 claps per second
    sym(pose, "upper_arm", [("X", -45.0), ("Z", -(18.0 + 18.0 * beat))])
    sym(pose, "forearm", [("X", -45.0), ("Z", -(10.0 + 10.0 * beat))])
    breathe(pose, t, 2.0, 2.0)
    pose["head"] = [("X", -4.0), ("Z", 6.0 * wave(t, length))]
    pose["loc"] = (0.0, 0.0, 0.004 * beat)
    return pose


def clip_cheer(t, length):
    pose = {}
    hop = max(0.0, wave(t, 0.8))  # jumps
    sym(pose, "upper_arm", [("X", -150.0), ("Y", -20.0 - 15.0 * hop)])
    sym(pose, "forearm", [("X", -15.0 - 20.0 * (1.0 - hop))])
    pose["head"] = [("X", -12.0)]
    pose["spine"] = [("X", -4.0)]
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
    pose["upper_arm.L"] = [("Y", 20.0), ("X", 3.0 * wave(t, length))]
    pose["forearm.L"] = [("X", -15.0)]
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
    sym(pose, "upper_arm", [("Y", 22.0), ("X", 12.0)])
    sym(pose, "forearm", [("X", -35.0), ("Z", 30.0)])
    breathe(pose, t, length / 3)
    pose["head"] = [("Z", 28.0 * wave(t, length)), ("X", 5.0)]
    pose["hips"] = [("Y", 1.5 * wave(t, length, 0.25))]
    return pose


def clip_talk(t, length):
    pose = {}
    pose["upper_arm.R"] = [("Y", -10.0), ("X", -25.0 - 10.0 * wave(t, 1.1))]
    pose["forearm.R"] = [("X", -70.0 + 20.0 * wave(t, 0.55)), ("Z", 20.0)]
    pose["upper_arm.L"] = [("Y", 18.0), ("X", -10.0)]
    pose["forearm.L"] = [("X", -40.0 + 10.0 * wave(t, 1.1, 0.3))]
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
    pose["upper_arm.R"] = [("X", -20.0), ("Z", 0.0), ("Y", -100.0)]
    pose["forearm.R"] = [("Y", -30.0 - 25.0 * wave(t, 0.7))]
    pose["upper_arm.L"] = [("Y", 20.0)]
    pose["forearm.L"] = [("X", -12.0)]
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
    return clip_drive(0.0, 4.0)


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


def blend_pose(a, b, w):
    """Per-axis linear blend of two poses (missing rotations count as 0)."""
    out = {}
    for bone in set(a) | set(b):
        if bone == "loc":
            la, lb = a.get("loc", (0.0, 0.0, 0.0)), b.get("loc", (0.0, 0.0, 0.0))
            out["loc"] = tuple(x + (y - x) * w for x, y in zip(la, lb))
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
            vec = {"X": Vector((1, 0, 0)), "Y": Vector((0, 1, 0)), "Z": Vector((0, 0, 1))}[axis]
            q = Quaternion(vec, math.radians(deg)) @ q
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = rest.inverted() @ q @ rest
        pb.location = (0, 0, 0)
    loc = pose.get("loc", (0.0, 0.0, 0.0))
    hips = arm.pose.bones["hips"]
    rest = hips.bone.matrix_local.to_3x3()
    hips.location = rest.inverted() @ Vector(loc)


def bake_clips(arm):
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
