"""Rigby2D Python script: author the VESPER 2.5D aim_0 pilot animations.

Run:
  node bin/rigby.js run build/rigby25d/aim_0/skeleton/aim_0.rigby \
      --script tools/rigby25d/anim_aim_0.py --out build/rigby25d/aim_0/aim_0_anim.rigby --force

Clips: idle (2.0s loop), run (0.6s loop), cast (0.6s one-shot), hit (0.35s one-shot).
All keys are relative to the setup pose; Rigby angles are degrees (CCW positive), Y-up.
"""
import rigby


def key(bone_name, channel, time, value, anim, curve="ease_in_out"):
    rigby.bone(bone_name).key(channel, value, time=time, animation=anim, curve=curve)


def make_idle():
    a = rigby.add_animation("idle", 2.0)
    n = a.name
    # whole body breathing bob (root translate y: up is +)
    for t, v in [(0, 0), (1.0, 2.5), (2.0, 0)]:
        key("root", "translate", t, (0, v), n)
    # torso subtle sway
    for t, v in [(0, 0), (0.5, 0.6), (1.0, 0), (1.5, -0.6), (2.0, 0)]:
        key("torso", "rotate", t, v, n)
    # head tiny nod
    for t, v in [(0, 0), (0.8, -0.8), (1.6, 0.5), (2.0, 0)]:
        key("head", "rotate", t, v, n)
    # hair sways behind
    for t, v in [(0, 0), (0.5, 2.2), (1.0, 0), (1.5, -2.2), (2.0, 0)]:
        key("hair", "rotate", t, v, n)
    # wings gentle flap (mirrored)
    for t, v in [(0, 0), (0.5, 3.0), (1.0, 0), (1.5, -1.8), (2.0, 0)]:
        key("wing_l", "rotate", t, v, n)
    for t, v in [(0, 0), (0.5, -2.2), (1.0, 0), (1.5, 2.8), (2.0, 0)]:
        key("wing_r", "rotate", t, v, n)
    # staff tiny sway
    for t, v in [(0, 0), (0.6, 1.2), (1.4, -0.9), (2.0, 0)]:
        key("staff", "rotate", t, v, n)
    print("idle keys done")


def make_run():
    a = rigby.add_animation("run", 0.6)
    n = a.name
    # two-step bounce: |sin| style double pulse + slight x sway
    for t, v in [(0, (0, 0)), (0.15, (1.5, 7.0)), (0.30, (0, 0)), (0.45, (-1.5, 7.0)), (0.60, (0, 0))]:
        key("root", "translate", t, v, n)
    # torso rock
    for t, v in [(0, 0), (0.15, -2.4), (0.30, 0), (0.45, 2.4), (0.60, 0)]:
        key("torso", "rotate", t, v, n)
    # legs alternate swing around hip pivots
    for t, v in [(0, 0), (0.15, 9.0), (0.30, 0), (0.45, -8.0), (0.60, 0)]:
        key("leg_l", "rotate", t, v, n, curve="linear")
    for t, v in [(0, 0), (0.15, -8.0), (0.30, 0), (0.45, 9.0), (0.60, 0)]:
        key("leg_r", "rotate", t, v, n, curve="linear")
    # hair trailing sway (lagged)
    for t, v in [(0, 2.5), (0.15, -3.5), (0.30, 2.8), (0.45, -3.8), (0.60, 2.5)]:
        key("hair", "rotate", t, v, n)
    # wings flap
    for t, v in [(0, -2.0), (0.15, 5.0), (0.30, -2.0), (0.45, 5.0), (0.60, -2.0)]:
        key("wing_l", "rotate", t, v, n)
    for t, v in [(0, 2.0), (0.15, -5.0), (0.30, 2.0), (0.45, -5.0), (0.60, 2.0)]:
        key("wing_r", "rotate", t, v, n)
    # staff carried swing
    for t, v in [(0, 0), (0.15, 2.6), (0.30, 0), (0.45, -2.6), (0.60, 0)]:
        key("staff", "rotate", t, v, n)
    for t, v in [(0, 0), (0.15, 1.5), (0.30, 0), (0.45, 1.5), (0.60, 0)]:
        key("staff", "translate", t, (0, v), n)
    # head bob
    for t, v in [(0, 0), (0.15, 1.4), (0.30, 0), (0.45, 1.4), (0.60, 0)]:
        key("head", "rotate", t, v, n)
    print("run keys done")


def make_cast():
    a = rigby.add_animation("cast", 0.6)
    n = a.name
    # 0.0 rest -> 0.12 lean back / raise staff -> 0.26 thrust -> 0.42 hold -> 0.6 settle
    for t, v in [(0, 0), (0.12, -3.5), (0.26, 4.0), (0.42, 2.0), (0.6, 0)]:
        key("torso", "rotate", t, v, n)
    for t, v in [(0, 0), (0.12, 3.0), (0.26, 4.0), (0.6, 0)]:
        key("root", "translate", t, (0, v), n)
    for t, v in [(0, 0), (0.12, 7.0), (0.26, -6.0), (0.42, -2.0), (0.6, 0)]:
        key("staff", "rotate", t, v, n)
    for t, v in [(0, (0, 0)), (0.12, (-2, 10)), (0.26, (8, 20)), (0.42, (4, 10)), (0.6, (0, 0))]:
        key("staff", "translate", t, v, n)
    for t, v in [(0, 0), (0.12, 2.0), (0.26, -5.0), (0.42, -2.0), (0.6, 0)]:
        key("hair", "rotate", t, v, n)
    for t, v in [(0, 0), (0.12, 6.0), (0.26, -2.0), (0.6, 0)]:
        key("wing_l", "rotate", t, v, n)
    for t, v in [(0, 0), (0.12, -6.0), (0.26, 2.0), (0.6, 0)]:
        key("wing_r", "rotate", t, v, n)
    for t, v in [(0, 0), (0.12, -3.0), (0.26, 2.5), (0.6, 0)]:
        key("head", "rotate", t, v, n)
    print("cast keys done")


def make_hit():
    a = rigby.add_animation("hit", 0.35)
    n = a.name
    for t, v in [(0, 0), (0.05, 6.0), (0.16, -3.5), (0.26, 1.5), (0.35, 0)]:
        key("torso", "rotate", t, v, n)
    for t, v in [(0, (0, 0)), (0.05, (7, 0)), (0.16, (-4, 0)), (0.26, (2, 0)), (0.35, (0, 0))]:
        key("root", "translate", t, v, n)
    for t, v in [(0, 0), (0.05, -5.0), (0.16, 3.0), (0.35, 0)]:
        key("head", "rotate", t, v, n)
    for t, v in [(0, 0), (0.05, 6.0), (0.16, -4.0), (0.26, 1.5), (0.35, 0)]:
        key("hair", "rotate", t, v, n)
    for t, v in [(0, 0), (0.05, 8.0), (0.16, 2.0), (0.35, 0)]:
        key("wing_l", "rotate", t, v, n)
    for t, v in [(0, 0), (0.05, -8.0), (0.16, -2.0), (0.35, 0)]:
        key("wing_r", "rotate", t, v, n)
    for t, v in [(0, 0), (0.05, -5.0), (0.18, 2.0), (0.35, 0)]:
        key("staff", "rotate", t, v, n)
    print("hit keys done")


make_idle()
make_run()
make_cast()
make_hit()
rigby.status("VESPER aim_0 pilot: idle/run/cast/hit keyed")
print("ANIMATIONS", [x.name for x in rigby.animations()])
