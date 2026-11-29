#!/usr/bin/env python3
"""One-shot fix of two things in soldier_animated.glb (Vadim, 29.11.2026). Running it twice applies both twice.

    /opt/bpy/bin/python tools/fix_hero_strafe_and_uzi.py models/objects/characters/soldier_animated.glb

1. Waist pinch in the Run_/Walk_ clips. The authored clips keep the torso (Spine, Spine1, Spine2) still in space while the
   pelvis swings up to 84 degrees (strafe) in one go: all of that twist sits in the single Hips->Spine joint, so the skin
   at the belt collapses and the legs look squeezed. The pelvis now takes only TWIST_KEPT (0.2 after Vadim saw the pinch on a light tap) of the twist; the legs are
   re-expressed against the new pelvis, so their world motion and the torso, arms and gun stay exactly as they were.
2. The Uzi in the hand is UZI_SCALE of its size: the gun's scale keys (1 shown, 0 hidden) are multiplied.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation as R

sys.path.insert(0, str(Path(__file__).parent))
from rework_soldier_stances import Glb, Rig  # noqa: E402

TWIST_KEPT = 0.2
UZI_SCALE = 0.95
LOCOMOTION = re.compile(r"^(Run|Walk)_\w+_(Pistol|Uzi|M4|AK|Shotgun|Launcher|Sniper|Minigun)$")


def channel(clip: dict, node: int, path: str) -> dict:
    """The sampler of one channel, copied first: the clips share a sampler between channels (the gun scales and the Root
    translation are one), and editing a shared one scaled the whole hero."""
    for item in clip["channels"]:
        if item["target"]["node"] == node and item["target"]["path"] == path:
            clip["samplers"].append(dict(clip["samplers"][item["sampler"]]))
            item["sampler"] = len(clip["samplers"]) - 1
            return clip["samplers"][-1]
    raise KeyError((clip["name"], node, path))


def rotations(glb: Glb, clip: dict, node: int) -> R:
    item = next(i for i in clip["channels"] if i["target"]["node"] == node and i["target"]["path"] == "rotation")
    return R.from_quat(glb.read(clip["samplers"][item["sampler"]]["output"]).astype(float))


def store(glb: Glb, clip: dict, node: int, value: R) -> None:
    sampler = channel(clip, node, "rotation")
    sampler["output"] = glb.append(value.as_quat().astype(np.float32), sampler["output"])


def limit_twist(glb: Glb, rig: Rig, clips: dict) -> int:
    hips, spine = rig.id["Hips"], rig.id["Spine"]
    legs = [rig.id["LeftUpLeg"], rig.id["RightUpLeg"]]
    done = 0
    for name, clip in clips.items():
        if not LOCOMOTION.match(name):
            continue
        idle_spine = rotations(glb, clips["Idle_" + name.rsplit("_", 1)[1]], spine)[0]
        h, s = rotations(glb, clip, hips), rotations(glb, clip, spine)
        pelvis_like_idle = h * s * idle_spine.inv()  # the pelvis that keeps the idle twist under this torso
        new = pelvis_like_idle * R.from_rotvec((pelvis_like_idle.inv() * h).as_rotvec() * TWIST_KEPT)
        carry = new.inv() * h
        store(glb, clip, hips, new)
        store(glb, clip, spine, carry * s)
        for leg in legs:
            store(glb, clip, leg, carry * rotations(glb, clip, leg))
        done += 1
    return done


def shrink_uzi(glb: Glb, rig: Rig, clips: dict) -> int:
    node = rig.id["Weapon_Uzi"]
    done = 0
    for clip in clips.values():
        try:
            sampler = channel(clip, node, "scale")
        except KeyError:
            continue
        sampler["output"] = glb.append(glb.read(sampler["output"]).astype(float) * UZI_SCALE, sampler["output"])
        done += 1
    return done


def main() -> None:
    glb = Glb(sys.argv[1])
    rig = Rig(glb)
    clips = {clip["name"]: clip for clip in glb.json["animations"]}
    print("twist limited in", limit_twist(glb, rig, clips), "clips; Uzi scaled in", shrink_uzi(glb, rig, clips), "clips")
    glb.save(sys.argv[1])


if __name__ == "__main__":
    main()
