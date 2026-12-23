"""
Level generator used to create the first version of the level .tscn files.

You do NOT need this to play or edit the game: the generated .tscn files are
normal Godot scenes, edit them in the editor. Re-running this script OVERWRITES
the level files, so only use it if you prefer editing levels as code.

    python tools/levelgen.py

Coordinates: Y is up, the player starts looking down -Z, so levels go towards -Z.
`plat(x, z, w, d, top)` creates a box whose TOP surface is at height `top`.
"""
import math
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

SCENES = {
    "player": "res://scenes/player/player.tscn",
    "box": "res://scenes/objects/pushable_box.tscn",
    "gold_box": "res://scenes/objects/gold_box.tscn",
    "mover": "res://scenes/objects/moving_platform.tscn",
    "gold_mover": "res://scenes/objects/gold_moving_platform.tscn",
    "crumble": "res://scenes/objects/crumbling_platform.tscn",
    "plate": "res://scenes/objects/pressure_plate.tscn",
    "door": "res://scenes/objects/door.tscn",
    "gold_door": "res://scenes/objects/gold_door.tscn",
    "spikes": "res://scenes/objects/spikes.tscn",
    "enemy": "res://scenes/objects/enemy.tscn",
    "checkpoint": "res://scenes/objects/checkpoint.tscn",
    "goal": "res://scenes/objects/goal_portal.tscn",
    "hint": "res://scenes/objects/hint_trigger.tscn",
    # Worlds 4-6
    "conveyor": "res://scenes/objects/conveyor.tscn",
    "spinner": "res://scenes/objects/spinner.tscn",
    "gold_spinner": "res://scenes/objects/gold_spinner.tscn",
    "bounce": "res://scenes/objects/bounce_pad.tscn",
    "phase": "res://scenes/objects/phase_block.tscn",
    "gold_phase": "res://scenes/objects/gold_phase_block.tscn",
    "switch": "res://scenes/objects/timed_switch.tscn",
    "shard": "res://scenes/objects/time_shard.tscn",
    # Bosses
    "regulator": "res://scenes/bosses/regulator.tscn",
    "sentinel": "res://scenes/bosses/sundial_sentinel.tscn",
}
MATERIALS = ["ground", "ground_alt", "wall", "hazard", "interactive", "crumble", "metal"]

# One look per world: sky/fog environment + the colour, energy and angle of the sun.
WORLDS = [
    # First Light: cool blue dusk
    {"env": "res://environment/default_env.tres", "sun": "Color(1, 0.95, 0.88, 1)", "energy": 1.2, "pitch": -55},
    # High Noon: bright, warm, sun high in the sky (short shadows)
    {"env": "res://environment/world_2_env.tres", "sun": "Color(1, 0.92, 0.78, 1)", "energy": 1.6, "pitch": -72},
    # Midnight: moonlight, dark violet sky
    {"env": "res://environment/world_3_env.tres", "sun": "Color(0.62, 0.7, 1, 1)", "energy": 0.75, "pitch": -40},
    # Clockwork: smoky copper evening, low orange sun (long shadows)
    {"env": "res://environment/world_4_env.tres", "sun": "Color(1, 0.72, 0.48, 1)", "energy": 1.15, "pitch": -30},
    # Skyward: clear mint morning, high in the air
    {"env": "res://environment/world_5_env.tres", "sun": "Color(1, 0.97, 0.9, 1)", "energy": 1.4, "pitch": -60},
    # Eclipse: dark crimson, a dim red sun
    {"env": "res://environment/world_6_env.tres", "sun": "Color(1, 0.55, 0.5, 1)", "energy": 0.7, "pitch": -35},
]


def fmt(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        r = round(float(v), 4)
        return str(int(r)) if r == int(r) else str(r)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    if isinstance(v, tuple):
        kind = {2: "Vector2", 3: "Vector3"}[len(v)]
        return f"{kind}({', '.join(fmt(x) for x in v)})"
    if isinstance(v, Raw):
        return v.s
    raise TypeError(v)


class Raw:
    def __init__(self, s):
        self.s = s


def xform(pos, yaw_deg=0.0, pitch_deg=0.0):
    """Transform3D from a position, a yaw (around Y) and a pitch (around X)."""
    cy, sy = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))
    cp, sp = math.cos(math.radians(pitch_deg)), math.sin(math.radians(pitch_deg))
    # R = Ry * Rx  (row-major)
    m = [
        [cy, sy * sp, sy * cp],
        [0, cp, -sp],
        [-sy, cy * sp, cy * cp],
    ]
    vals = [m[0][0], m[0][1], m[0][2], m[1][0], m[1][1], m[1][2], m[2][0], m[2][1], m[2][2]]
    vals += list(pos)
    return Raw("Transform3D(" + ", ".join(fmt(v) for v in vals) + ")")


class Level:
    def __init__(self, title, kill_y=-20.0, intro="", world=0):
        self.title, self.kill_y, self.intro = title, kill_y, intro
        self.world = WORLDS[world]
        self.geo = []      # (name, pos, size, mat)
        self.objs = []     # (name, scene, xform, props)
        self.counts = {}
        self.scenery_seed = None   # set by scenery(): a landscape built around the level
        self.scenery_props = {}

    def _name(self, base):
        self.counts[base] = self.counts.get(base, 0) + 1
        return f"{base}{self.counts[base]}"

    # --- static geometry (CSGBox3D with collision) ---
    def box(self, pos, size, mat="ground", name="Block"):
        self.geo.append((self._name(name), pos, size, mat))

    def plat(self, x, z, w, d, top=0.0, h=1.0, mat="ground", name="Floor"):
        """Box with its top surface at `top`, centred on (x, z), w along X, d along Z."""
        self.box((x, top - h / 2, z), (w, h, d), mat, name)

    def zplat(self, z0, z1, w=4.0, top=0.0, x=0.0, h=1.0, mat="ground", name="Floor"):
        """Platform spanning z0 (near) to z1 (far, more negative)."""
        self.plat(x, (z0 + z1) / 2, w, abs(z0 - z1), top, h, mat, name)

    # --- objects ---
    def obj(self, scene, pos, yaw=0.0, name=None, **props):
        n = name or self._name(scene.title().replace("_", ""))
        self.objs.append((n, scene, xform(pos, yaw), props))
        return n

    def player(self, pos, yaw=0.0):
        self.objs.append(("Player", "player", xform(pos, yaw), {}))

    def hint(self, pos, size, text):
        return self.obj("hint", pos, size=size, text=text)

    def shard(self, pos, leap_from):
        """The level's hidden shard (time_shard.gd). `leap_from` is solid ground
        to leap for it from: the shard must be reachable from there, and
        impossible to come back from without rewinding. tests/shard_test.gd
        plays every one of them to check both. A running jump lands about 6 m
        out when it ends 3 m lower, and 7 m out when it ends 5.5 m lower."""
        return self.obj("shard", pos, leap_from=leap_from, name="Shard")

    # World 2: how far beyond the exit the Sentinel's arena stands, per level, so
    # it gets closer every level (see landmark_distance in scenery.gd).
    def scenery(self, seed, **props):
        """A whole landscape around the level, built by scripts/level/scenery.gd
        when the level loads. `theme` picks the world's look: gorge (the
        default), desert, night, machine, sky or eclipse. Extra props go to
        the Scenery node (e.g. distant_tower=False)."""
        self.scenery_seed = seed
        self.scenery_props = props

    # --- output ---
    def write(self, filename):
        lines = ['[gd_scene format=3]', '']
        ext = [('Script', 'res://scripts/level/level.gd', 'level'),
               ('Environment', self.world["env"], 'env')]
        if self.scenery_seed is not None:
            ext.append(('Script', 'res://scripts/level/scenery.gd', 'scenery'))
        ext += [('Material', f'res://materials/{m}.tres', f'mat_{m}') for m in MATERIALS]
        used = sorted({o[1] for o in self.objs})
        ext += [('PackedScene', SCENES[s], f'scn_{s}') for s in used]
        for t, p, i in ext:
            lines.append(f'[ext_resource type="{t}" path="{p}" id="{i}"]')
        lines.append('')

        def node(header, props=None):
            lines.append(header)
            for k, v in (props or {}).items():
                lines.append(f"{k} = {fmt(v)}")
            lines.append('')

        node('[node name="Level" type="Node3D"]', {
            "script": Raw('ExtResource("level")'),
            "level_title": self.title,
            "kill_y": self.kill_y,
            "intro_hint": self.intro,
        })
        node('[node name="WorldEnvironment" type="WorldEnvironment" parent="."]',
             {"environment": Raw('ExtResource("env")')})
        node('[node name="Sun" type="DirectionalLight3D" parent="."]', {
            "transform": xform((0, 20, 0), 35, self.world["pitch"]),
            "light_color": Raw(self.world["sun"]),
            "light_energy": self.world["energy"],
            "shadow_enabled": True,
            "directional_shadow_max_distance": 80.0,
        })
        node('[node name="Geometry" type="Node3D" parent="."]')
        for name, pos, size, mat in self.geo:
            node(f'[node name="{name}" type="CSGBox3D" parent="Geometry"]', {
                "transform": xform(pos),
                "use_collision": True,
                "size": size,
                "material": Raw(f'ExtResource("mat_{mat}")'),
            })
        node('[node name="Objects" type="Node3D" parent="."]')
        for name, scene, xf, props in self.objs:
            parent = "." if scene == "player" else "Objects"
            p = {"transform": xf}
            p.update(props)
            node(f'[node name="{name}" parent="{parent}" instance=ExtResource("scn_{scene}")]', p)
        if self.scenery_seed is not None:
            # Last, so it can read the blocks and objects above when it builds.
            node('[node name="Scenery" type="Node3D" parent="."]', {
                "script": Raw('ExtResource("scenery")'),
                "seed": self.scenery_seed,
                **self.scenery_props,
            })

        path = os.path.join(ROOT, "levels", filename)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines))
        print("wrote", path, f"({len(self.geo)} blocks, {len(self.objs)} objects)")


def paths(*names):
    """Array[NodePath] literal pointing at sibling nodes (e.g. plates for a door)."""
    return Raw("Array[NodePath]([" + ", ".join(f'NodePath("../{n}")' for n in names) + "])")


# =============================================================================
# TEST ROOM: one of everything, for experimenting (run it with F6 in the editor)
# =============================================================================
def test_room():
    L = Level("Test Room", -20, "Test room: every object type in one place.")
    L.plat(0, -10, 40, 40, 0, name="Floor")
    L.player((0, 0, 6))
    L.plat(-12, -4, 4, 4, 1.0, mat="ground_alt", name="Step")
    L.plat(-12, -9, 4, 4, 2.0, mat="ground_alt", name="Step")
    L.obj("box", (4, 0, 0))
    L.obj("gold_box", (7, 0, 0))
    L.obj("plate", (4, 0, -6), name="Plate1")
    L.box((-8.5, 2, -22), (23, 4, 1), "wall", "Wall")
    L.box((14, 2, -22), (12, 4, 1), "wall", "Wall")
    L.obj("door", (5.5, 0, -21.5), size=(4, 4, 0.6), plates=paths("Plate1"))
    L.obj("mover", (-6, 0.25, -14), move_offset=(0, 3, 0), period=4.0)
    L.obj("crumble", (-12, 2.25, -14), size=(3, 0.5, 3))
    L.obj("spikes", (12, 0, -8), size=(3, 3))
    L.obj("enemy", (8, 0, -14), patrol_offset=(8, 0, 0))
    L.obj("checkpoint", (-4, 0, 4), index=1)
    L.obj("goal", (0, 0, -16))
    L.write("test_room.tscn")


# =============================================================================
# LEVEL 1: movement, jumps and the first moving platforms
# =============================================================================
def level_1():
    """Designed in the game's own level editor (the custom level "1-1"), then
    written here. Same platforms in the same places; blocks that touched and
    had the same height are drawn as one. The hints teach the controls: this
    is the first thing a new player sees."""
    L = Level("First Steps", -13,
              "WASD to move, mouse to look, Space to jump.\nPress V any time to switch between first and third person.")
    L.player((0, 0, 1))
    L.zplat(2, -8, 6)                                     # start pad
    L.hint((0, 0, -7), (6, 3, 2), "Hold Space to jump up the steps. A tap is only a short hop.")
    L.zplat(-8, -13, 2)                                   # narrow walkway
    L.plat(-2, -15, 2, 2, 1.0, name="Step")               # three jumps, each 1 m higher
    L.plat(2, -17, 2, 2, 2.0, name="Step")
    # A new hint replaces the one on screen, so they're kept well apart: this
    # one waits on the second step, just before the longest jump.
    L.hint((2, 2, -17), (2, 3, 2),
           "The blue ring under you shows exactly where you will land.")
    L.plat(-1, -21, 2, 2, 3.0, name="Step")
    L.zplat(-24, -27, 7, 3.0, x=0.5)                      # the high ledge...
    L.zplat(-26, -27, 7, 2.0, x=0.5, h=3.0)               # ...and the wall holding it up
    L.zplat(-27, -29, 7, x=0.5, mat="wall")               # drop down behind it
    L.zplat(-29, -32, 7, x=0.5)
    L.hint((0.5, 0, -30), (7, 3, 2),
           "Ride the first blue platform, then step onto the second when they meet.")
    # Two platforms that meet in the middle of the gap: step from one to the other.
    L.obj("mover", (0.5, -0.25, -34.5), size=(3, 0.5, 3), move_offset=(0, 0, -6), period=5.0)
    L.obj("mover", (0.5, -0.25, -50), size=(3, 0.5, 3), move_offset=(0, 0, 6), period=5.0)
    L.zplat(-52, -57, 5, x=0.5)
    L.obj("goal", (0.5, 0, -54.5))
    L.shard((-7.5, 1, -25.5), (-2, 3, -25.5))
    L.scenery(1)
    L.write("level_1.tscn")


# =============================================================================
# LEVEL 2: rewind undoes a bad jump
# =============================================================================
def level_2():
    L = Level("Second Chance", -15,
              "You can rewind time: hold Shift to go back up to 3 seconds.\nThe bar at the bottom is your rewind energy.")
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.hint((0, 0, -5), (4, 3, 2),
           "Jump into the void, then hold Shift before the countdown ends.")
    L.zplat(-4, -10, 4)
    L.zplat(-14, -18, 3)                                  # 4 m long jump
    L.plat(3, -23, 3, 3, 0)                               # sideways jump
    L.zplat(-26.5, -36, 5, 1.5, mat="ground_alt")
    L.obj("checkpoint", (0, 1.5, -32), index=1)
    L.hint((0, 1.5, -35), (5, 3, 1.5), "Red means danger. Touched the spikes? Rewind.")
    L.zplat(-36, -52, 5, 1.5)
    L.obj("spikes", (0, 1.5, -40), size=(5, 1.5))
    L.obj("spikes", (0, 1.5, -45), size=(5, 2.0))
    L.obj("spikes", (0, 1.5, -49.5), size=(5, 1.5))
    L.hint((0, 1.5, -51), (5, 3, 1.5), "Blue platforms move. Ride them to cross.")
    L.obj("mover", (0, 1.25, -54.5), size=(3, 0.5, 3), move_offset=(0, 0, -5), period=5.0)
    L.zplat(-61.5, -68, 5, 1.5)
    L.obj("checkpoint", (0, 1.5, -65), index=2)
    L.plat(0, -71, 1.8, 1.8, 1.5, mat="ground_alt", name="Stone")
    L.plat(2.2, -75, 1.8, 1.8, 2.2, mat="ground_alt", name="Stone")
    L.plat(0, -79, 1.8, 1.8, 2.2, mat="ground_alt", name="Stone")
    L.obj("spikes", (0, 2.2, -79), size=(0.6, 0.6))      # a spike on the last stone: jump PAST it
    L.zplat(-81.5, -88, 6, 1.5)
    L.obj("goal", (0, 1.5, -85))
    L.shard((7, -1, -30), (1.5, 1.5, -30))
    L.scenery(2)
    L.write("level_2.tscn")


# =============================================================================
# LEVEL 3: crumbling platforms (rewind rebuilds them)
# =============================================================================
def level_3():
    L = Level("Crumble", -15,
              "Orange platforms crumble when you stand on them.\nRewinding time rebuilds them.")
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.obj("crumble", (0, -0.25, -6), size=(2.5, 0.5, 2.5))
    L.obj("crumble", (0, -0.25, -9.5), size=(2.5, 0.5, 2.5))
    L.zplat(-11.5, -16, 5)
    L.hint((0, 0, -13), (5, 3, 2),
           "Wait on the orange tile for the blue platform. Too early? It breaks: rewind and try again.")
    L.obj("crumble", (0, -0.25, -19), size=(2.5, 0.5, 2.5), shake_time=0.8)
    L.obj("mover", (0, -0.25, -23), size=(3, 0.5, 3), move_offset=(0, 0, -12), period=8.0)
    L.zplat(-36.5, -44, 6)
    L.obj("checkpoint", (0, 0, -40), index=1)
    L.hint((0, 0, -42.5), (6, 3, 1.5), "Keep moving: these crumble fast.")
    for i, (x, top, z) in enumerate([(0, 1, -46.5), (2.5, 2, -49.5), (0, 3, -52.5), (-2.5, 4, -55.5)]):
        L.obj("crumble", (x, top - 0.25, z), size=(2, 0.5, 2), shake_time=0.45)
    L.zplat(-57.5, -63, 6, 5.0, mat="ground_alt")
    L.obj("checkpoint", (0, 5, -60), index=2)
    # Final bridge: a long crumbling path with gaps and a spike strip on the far side
    L.hint((0, 5, -62), (6, 3, 1.5), "Last stretch. Rewind is your safety net.")
    zs = [-65, -68.5, -72, -75.5, -79]
    xs = [0, 1.5, -1, 1, 0]
    for x, z in zip(xs, zs):
        L.obj("crumble", (x, 4.75, z), size=(2.2, 0.5, 2.2), shake_time=0.35)
    L.zplat(-81, -90, 6, 5.0)
    L.obj("spikes", (0, 5, -84), size=(6, 1.5))
    L.obj("goal", (0, 5, -87.5))
    L.shard((-7.5, -2, -41.5), (-2, 0, -41.5))
    L.scenery(3)
    L.write("level_3.tscn")


# =============================================================================
# LEVEL 4: time-immune (gold) objects
# =============================================================================
def pit_room(L, x0, x1, z0, z1, floor_top, rim_top=0.5):
    """A sunken room you can drop into but not climb out of."""
    w, d = abs(x1 - x0), abs(z0 - z1)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    L.plat(cx, cz, w, d, floor_top, mat="ground_alt", name="PitFloor")
    h = rim_top - floor_top
    outer = x1 if abs(x1) > abs(x0) else x0
    L.box((outer + (0.5 if outer > 0 else -0.5), floor_top + h / 2 - 0.5, cz), (1, h + 1, d + 2), "wall", "PitWall")
    L.box((cx, floor_top + h / 2 - 0.5, z0 + 0.5), (w, h + 1, 1), "wall", "PitWall")
    L.box((cx, floor_top + h / 2 - 0.5, z1 - 0.5), (w, h + 1, 1), "wall", "PitWall")


def level_4():
    L = Level("Out of Time", -20,
              "Gold objects are immune to time.\nThey keep doing their thing while you rewind.")
    L.player((0, 0, 2))
    L.zplat(4, -4, 10)
    L.hint((0, 0, -3), (10, 3, 1.5), "Rewind while watching both platforms.")
    L.obj("mover", (-2.5, -0.25, -5.5), size=(3, 0.5, 3), move_offset=(0, 0, -8), period=6.0)
    L.obj("gold_mover", (2.5, -0.25, -5.5), size=(3, 0.5, 3), move_offset=(0, 0, -8), period=6.0)
    # Upper walkway (tall, so its side is the pit's inner wall)
    L.zplat(-16, -31, 6, 0, h=6)
    L.hint((0, 0, -17), (6, 3, 1.5),
           "The plate below opens this door. Once you drop down you can't climb back...\n...unless you rewind. Gold objects stay where you leave them.")
    pit_room(L, 3, 11, -19, -31, -4)
    L.obj("gold_box", (5.5, -4, -24))
    L.obj("plate", (5.5, -4, -27), name="Plate1")
    L.hint((7, -4, -25), (8, 3, 12), "Stuck down here? Hold Shift to rewind, or press R to go back to the last checkpoint.")
    L.obj("door", (0, 0, -30.5), size=(5.8, 4, 0.6), plates=paths("Plate1"), name="Door1")
    L.box((-4, 2, -30.5), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 2, -30.5), (2, 8, 0.8), "wall", "DoorPost")
    L.zplat(-31, -47, 6, 0, h=6)
    L.obj("checkpoint", (0, 0, -34), index=1)
    L.hint((0, 0, -37), (6, 3, 1.5),
           "This door is GOLD: rewinding won't close it, and it closes very slowly.")
    pit_room(L, -3, -11, -38, -47, -4)
    L.obj("plate", (-6.5, -4, -42.5), name="Plate2")
    L.obj("gold_door", (0, 0, -47.25), size=(5.8, 4, 0.6), plates=paths("Plate2"),
          open_speed=2.0, close_speed=0.1, name="GoldDoor")
    L.box((-4, 2, -47.25), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 2, -47.25), (2, 8, 0.8), "wall", "DoorPost")
    L.zplat(-47, -58, 6)
    L.obj("goal", (0, 0, -54))
    L.shard((7, -2.5, -51), (2, 0, -51))
    L.scenery(4)
    L.write("level_4.tscn")


# =============================================================================
# LEVEL 5: everything combined
# =============================================================================
def level_5():
    L = Level("Paradox", -15,
              "Everything you have learned, in one level.")
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    # Arena with patrolling enemies and pillars blocking the view
    L.zplat(-4, -24, 16)
    L.hint((0, 0, -4.5), (16, 3, 1.5),
           "Patrols guard this place, and chase you if they see you.\nHold {sneak} to sneak: they only notice you up close.")
    for (x, z) in [(-2, -10.5), (3, -15.5), (-3.5, -20.5), (5, -5.5), (-6, -15.5)]:
        L.box((x, 1.5, z), (1.6, 3, 1.6), "wall", "Pillar")
    L.obj("enemy", (-6.5, 0, -8), patrol_offset=(13, 0, 0), speed=4.0)
    L.obj("enemy", (6.5, 0, -13), patrol_offset=(-13, 0, 0), speed=5.0)
    L.obj("enemy", (-6.5, 0, -18), patrol_offset=(13, 0, 0), speed=3.5, start_progress=0.5)
    L.obj("enemy", (0, 0, -22.5), patrol_offset=(0, 0, 14), speed=3.0, start_progress=0.3)
    L.zplat(-24, -30, 6)
    L.obj("checkpoint", (0, 0, -27), index=1)
    # First-person precision pillars
    L.hint((0, 0, -29), (6, 3, 1.5), "Tiny pillars: first person (V) helps you place your feet.")
    for (x, top, z) in [(0, 0.5, -32.5), (1.6, 1.0, -35), (0, 1.5, -37.6), (-1.6, 2.0, -40.2), (0, 2.5, -42.8)]:
        L.plat(x, z, 0.9, 0.9, top, h=12, mat="ground_alt", name="Post")
    L.zplat(-44.8, -50, 6, 2.5)
    L.obj("checkpoint", (0, 2.5, -47.5), index=2)
    # Moving platform then fast-crumbling tiles
    L.obj("mover", (0, 2.25, -52), size=(3, 0.5, 3), move_offset=(0, 0, -10), period=7.0)
    L.obj("crumble", (0, 2.25, -65.5), size=(2.2, 0.5, 2.2), shake_time=0.4)
    L.obj("crumble", (0.8, 2.25, -68.5), size=(2.2, 0.5, 2.2), shake_time=0.4)
    L.zplat(-70.5, -77, 6, 2.5, h=6)
    L.obj("checkpoint", (-1.5, 2.5, -73), index=3)
    # Gold-box drop puzzle with spikes in the pit
    L.hint((0, 2.5, -71.5), (6, 3, 1.5),
           "One more golden puzzle. Mind the spikes down there.")
    pit_room(L, 3, 11, -70.5, -77, -1.5, rim_top=3.0)
    L.obj("gold_box", (6, -1.5, -72.6))
    L.obj("plate", (6, -1.5, -75.3), name="Plate1")
    L.obj("spikes", (9.5, -1.5, -73.75), size=(3, 6.5))
    L.obj("enemy", (4, -1.5, -76), patrol_offset=(0, 0, 4.5), speed=1.5)
    L.obj("door", (0, 2.5, -77.0), size=(5.8, 4, 0.6), plates=paths("Plate1"), name="Door1")
    L.box((-4, 4.5, -77.0), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 4.5, -77.0), (2, 8, 0.8), "wall", "DoorPost")
    L.zplat(-77, -86, 6, 2.5)
    L.obj("goal", (0, 2.5, -83))
    L.shard((-7.5, -2.5, -28), (-2, 0, -28))
    L.scenery(5)
    L.write("level_5.tscn")


# =============================================================================
# WORLD 2: HIGH NOON (timing: lifts, ferries, regrowing tiles, plates)
# Jump reach for reference: about 5.4 m long and 2.2 m high at full speed.
# Gaps here stay at 3 m or less and steps up at 1.1 m or less.
# =============================================================================
def level_6():
    L = Level("Rush Hour", -15,
              "Blue platforms never wait for you.\nMistimed a hop? Rewind and try again.", world=1)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.zplat(-4, -10, 4)
    L.hint((0, 0, -8), (4, 3, 2), "Ferries slide side to side. Jump when one lines up")
    # Three ferries moving along X. The third is out of step with the first two.
    L.obj("mover", (-4, -0.25, -13), size=(3, 0.5, 3), move_offset=(8, 0, 0), period=4.0)
    L.obj("mover", (4, -0.25, -17.5), size=(3, 0.5, 3), move_offset=(-8, 0, 0), period=4.0, phase=0.5)
    L.obj("mover", (-4, -0.25, -22), size=(3, 0.5, 3), move_offset=(8, 0, 0), period=4.0, phase=0.25)
    L.zplat(-25, -31, 6)
    L.obj("checkpoint", (0, 0, -28), index=1)
    L.hint((0, 0, -30), (6, 3, 1.5), "Lifts go up and down. Step on at the bottom")
    L.obj("mover", (0, -0.25, -33.5), size=(3, 0.5, 3), move_offset=(0, 3, 0), period=5.0)
    L.zplat(-36, -42, 6, 3.0, mat="ground_alt")
    L.obj("mover", (0, 2.75, -44.5), size=(3, 0.5, 3), move_offset=(0, 3, 0), period=5.0, phase=0.5)
    L.zplat(-47, -54, 6, 6.0, mat="ground_alt")
    L.obj("checkpoint", (0, 6, -50), index=2)
    L.obj("mover", (0, 5.75, -57), size=(3, 0.5, 3), move_offset=(0, 0, -8), period=5.0)
    L.zplat(-68, -75, 7, 6.0)
    L.obj("goal", (0, 6, -72))
    L.shard((7.5, 1, -39), (2, 3, -39))
    L.scenery(6, theme="desert", landmark_distance=150)
    L.write("level_6.tscn")


def level_7():
    L = Level("Regrowth", -15,
              "Orange tiles here grow back by themselves after a few seconds.", world=1)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    for z in (-6, -9.5, -13):
        L.obj("crumble", (0, -0.25, z), size=(2.5, 0.5, 2.5), shake_time=0.5, respawn_time=3.0)
    L.zplat(-15.5, -20, 5)
    L.hint((0, 0, -17), (5, 3, 2), "Too slow? Wait for the tiles to grow back, or rewind")
    # Zigzag staircase of tiles.
    for x, top, z in [(2, 0.5, -23), (-1.5, 1.0, -26.5), (1.5, 1.5, -30)]:
        L.obj("crumble", (x, top - 0.25, z), size=(2.5, 0.5, 2.5), shake_time=0.5, respawn_time=3.0)
    L.zplat(-33, -40, 6, 1.5, mat="ground_alt")
    L.obj("checkpoint", (0, 1.5, -36), index=1)
    # A spiked floor with regrowing stepping stones above it.
    L.zplat(-40, -62, 6, 1.5)
    L.obj("spikes", (0, 1.5, -47.5), size=(6, 12))
    for z in (-43, -46.5, -50):
        L.obj("crumble", (0, 2.35, z), size=(2.2, 0.5, 2.2), shake_time=0.45, respawn_time=2.5)
    L.hint((0, 1.5, -39), (6, 3, 1.5), "Stepping stones over spikes. Don't stop")
    L.obj("goal", (0, 1.5, -59))
    L.shard((-7.5, -1, -57), (-2, 1.5, -57))
    L.scenery(7, theme="desert", landmark_distance=105)
    L.write("level_7.tscn")


def level_8():
    L = Level("Noon Spire", -10,
              "Up is the only way.", world=1)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    # Spiral of steps, each 1 m higher than the last.
    L.plat(0, -6, 3, 3, 1.0, mat="ground_alt", name="Step")
    L.plat(3.5, -9, 3, 3, 2.0, mat="ground_alt", name="Step")
    L.plat(0.5, -12.5, 3, 3, 3.0, mat="ground_alt", name="Step")
    L.plat(-3, -11.5, 3, 3, 4.0, mat="ground_alt", name="Step")
    L.plat(-1, -16, 6, 4, 4.0, name="Landing")
    L.obj("checkpoint", (-1, 4, -16), index=1)
    L.obj("mover", (-1, 3.75, -20), size=(3, 0.5, 3), move_offset=(0, 4, 0), period=6.0)
    L.plat(-1, -24, 6, 4, 8.0, name="Landing")
    L.hint((-1, 8, -24), (6, 3, 3),
           "This lift is golden: rewinding will not bring it back down")
    L.obj("gold_mover", (-1, 7.75, -28), size=(3, 0.5, 3), move_offset=(0, 4, 0), period=6.0)
    L.plat(-1, -32, 6, 4, 12.0, name="Landing")
    L.obj("checkpoint", (-1, 12, -32), index=2)
    for x, z in [(-1, -36.5), (1.5, -40), (-1, -43.5)]:
        L.obj("crumble", (x, 11.75, z), size=(2.4, 0.5, 2.4), shake_time=0.5)
    L.zplat(-45.5, -52, 6, 12.0, x=-1)
    L.obj("goal", (-1, 12, -49))
    # The tower itself: a tall column under the steps, purely for looks.
    L.box((6, 4, -22), (3, 16, 3), "wall", "Tower")
    L.shard((9, 2.5, -25.2), (0, 8, -25.2))           # behind the tower
    L.scenery(8, theme="desert", landmark_distance=65)
    L.write("level_8.tscn")


def level_9():
    L = Level("Relay", -15,
              "Some doors need every plate pressed at once.\nBoxes count, and so do you.", world=1)
    L.player((0, 0, 2))
    # Room 1: two boxes, two plates.
    L.zplat(4, -20, 12)
    L.obj("box", (-3, 0, -6))
    L.obj("gold_box", (3, 0, -6))
    L.obj("plate", (-3, 0, -12), name="Plate1")
    L.obj("plate", (3, 0, -12), name="Plate2")
    L.box((-4.5, 2, -20.5), (3, 4, 1), "wall", "Wall")
    L.box((4.5, 2, -20.5), (3, 4, 1), "wall", "Wall")
    L.obj("door", (0, 0, -20.5), size=(6, 4, 0.6), plates=paths("Plate1", "Plate2"), name="Door1")
    # Room 2: one box, two plates. You are the second weight.
    L.zplat(-20, -40, 12)
    L.obj("checkpoint", (0, 0, -23), index=1)
    L.hint((0, 0, -25), (12, 3, 1.5), "Two plates, one box. Stand on the other plate, then run")
    L.obj("box", (-3, 0, -27))
    L.obj("plate", (-3, 0, -33), name="Plate3")
    L.obj("plate", (3, 0, -37.5), name="Plate4")
    L.box((-4.5, 2, -40.5), (3, 4, 1), "wall", "Wall")
    L.box((4.5, 2, -40.5), (3, 4, 1), "wall", "Wall")
    L.obj("door", (0, 0, -40.5), size=(6, 4, 0.6), plates=paths("Plate3", "Plate4"), name="Door2")
    L.zplat(-40, -50, 12)
    L.obj("goal", (0, 0, -46))
    L.shard((-10.5, -2.5, -29.8), (-5, 0, -29.8))
    L.scenery(9, theme="desert", landmark_distance=35)
    L.write("level_9.tscn")


def level_10():
    L = Level("Sundial", -15,
              "A full turn of the clock: everything from this world.", world=1)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    L.obj("mover", (-4, -0.25, -6.5), size=(3, 0.5, 3), move_offset=(8, 0, 0), period=3.5)
    L.obj("mover", (4, -0.25, -10.5), size=(3, 0.5, 3), move_offset=(-8, 0, 0), period=3.5, phase=0.25)
    L.zplat(-13, -21, 6)
    L.obj("enemy", (-2.5, 0, -16.5), patrol_offset=(5, 0, 0), speed=3.0)
    L.obj("checkpoint", (0, 0, -20), index=1)
    L.obj("mover", (0, -0.25, -22.5), size=(3, 0.5, 3), move_offset=(0, 3, 0), period=4.5)
    L.zplat(-25, -31, 6, 3.0, mat="ground_alt")
    for x, z in [(0, -33), (2, -36.5), (0, -40), (-2, -43.5)]:
        L.obj("crumble", (x, 2.75, z), size=(2.4, 0.5, 2.4), shake_time=0.45, respawn_time=2.5)
    L.zplat(-45.5, -52, 6, 3.0, mat="ground_alt")
    L.obj("checkpoint", (0, 3, -49), index=2)
    L.obj("mover", (0, 2.75, -54), size=(3, 0.5, 3), move_offset=(0, 0, -8), period=5.0)
    L.zplat(-64, -72, 6, 3.0)
    L.obj("enemy", (-2.5, 3, -66.5), patrol_offset=(5, 0, 0), speed=3.5)
    L.obj("goal", (0, 3, -69.5))
    L.shard((7.5, 0.5, -47), (2, 3, -47))
    L.scenery(10, theme="desert", landmark_distance=14)
    L.write("level_10.tscn")


# =============================================================================
# WORLD 3: MIDNIGHT (enemies, falls, golden puzzles, a final gauntlet)
# =============================================================================
def level_11():
    L = Level("Night Watch", -15,
              "Patrols cross the path. Hold {sneak} to sneak:\nthey only notice you up close. Slip past behind their backs.", world=2)
    L.player((0, 0, 2))
    L.zplat(4, -4, 6)
    L.zplat(-4, -24, 4)
    for z, speed, start in [(-9, 2.5, 0.0), (-14, 3.0, 0.5), (-19, 3.5, 0.25)]:
        L.obj("enemy", (-1.5, 0, z), patrol_offset=(3, 0, 0), speed=speed, start_progress=start)
    L.zplat(-24, -30, 6)
    L.obj("checkpoint", (0, 0, -27), index=1)
    L.zplat(-30, -48, 14)
    L.hint((0, 0, -31), (14, 3, 1.5), "Pillars hide the guards. Third person (V) shows more")
    for x, z in [(-3, -36), (3, -42), (-5, -41), (5, -33)]:
        L.box((x, 1.5, z), (1.6, 3, 1.6), "wall", "Pillar")
    L.obj("enemy", (-6, 0, -34), patrol_offset=(12, 0, 0), speed=4.0)
    L.obj("enemy", (6, 0, -39), patrol_offset=(-12, 0, 0), speed=4.5, start_progress=0.5)
    L.obj("enemy", (-4, 0, -45), patrol_offset=(8, 0, 0), speed=3.0, start_progress=0.3)
    L.zplat(-48, -56, 6)
    L.obj("goal", (0, 0, -53))
    L.shard((-7.5, -2.5, -51), (-2, 0, -51))
    L.scenery(11, theme="night")
    L.write("level_11.tscn")


def level_12():
    L = Level("Free Fall", -45,
              "Drop down, one ledge at a time.\nThe blue ring shows where you will land.", world=2)
    L.player((0, 0, 2))
    L.zplat(4, -4, 6)
    L.plat(0, -8, 3, 3, -4, mat="ground_alt", name="Ledge")
    L.plat(0, -13, 3, 3, -8, mat="ground_alt", name="Ledge")
    L.obj("crumble", (2.5, -12.25, -17.5), size=(3, 0.5, 3), shake_time=0.4)
    L.plat(0, -22, 4, 4, -16, name="Ledge")
    L.obj("checkpoint", (0, -16, -22), index=1)
    L.obj("mover", (-4, -20.25, -27), size=(3, 0.5, 3), move_offset=(8, 0, 0), period=4.0)
    L.plat(0, -32, 4, 4, -24, mat="ground_alt", name="Ledge")
    L.obj("crumble", (0, -28.25, -37), size=(2.5, 0.5, 2.5), shake_time=0.4)
    L.plat(0, -42, 6, 6, -32, name="Ledge")
    L.obj("goal", (0, -32, -43))
    L.shard((-7, -28, -32), (-1.2, -24, -32))
    L.scenery(12, theme="night")
    L.write("level_12.tscn")


def level_13():
    L = Level("Golden Gate", -20,
              "Gold boxes and gold doors keep their state when you rewind.\nUse that.", world=2)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    # Pit A: push the gold box onto the plate, then rewind back up.
    L.zplat(-4, -20, 6, 0, h=6)
    pit_room(L, 3, 11, -6, -18, -4)
    L.obj("gold_box", (5.5, -4, -11))
    L.obj("plate", (5.5, -4, -14), name="Plate1")
    L.obj("door", (0, 0, -19.5), size=(5.8, 4, 0.6), plates=paths("Plate1"), name="Door1")
    L.box((-4, 2, -19.5), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 2, -19.5), (2, 8, 0.8), "wall", "DoorPost")
    # Pit B: stand on the plate, rewind up, run before the gold door closes.
    L.zplat(-20, -36, 6, 0, h=6)
    L.obj("checkpoint", (0, 0, -23), index=1)
    pit_room(L, -3, -11, -26, -36, -4)
    L.obj("plate", (-6.5, -4, -31), name="Plate2")
    L.obj("gold_door", (0, 0, -36.25), size=(5.8, 4, 0.6), plates=paths("Plate2"),
          open_speed=2.0, close_speed=0.1, name="GoldDoor1")
    L.box((-4, 2, -36.25), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 2, -36.25), (2, 8, 0.8), "wall", "DoorPost")
    # Both at once: the last gold door needs both plates.
    L.zplat(-36, -56, 6, 0, h=6)
    L.obj("checkpoint", (0, 0, -39), index=2)
    L.hint((0, 0, -40), (6, 3, 1.5), "This door needs both plates. Gold remembers")
    pit_room(L, 3, 11, -42, -54, -4)
    L.obj("gold_box", (5.5, -4, -45))
    L.obj("plate", (5.5, -4, -48), name="Plate3")
    pit_room(L, -3, -11, -42, -54, -4)
    L.obj("plate", (-6.5, -4, -48), name="Plate4")
    L.obj("gold_door", (0, 0, -56.25), size=(5.8, 4, 0.6), plates=paths("Plate3", "Plate4"),
          open_speed=2.0, close_speed=0.1, name="GoldDoor2")
    L.box((-4, 2, -56.25), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 2, -56.25), (2, 8, 0.8), "wall", "DoorPost")
    L.zplat(-56, -64, 6)
    L.obj("goal", (0, 0, -61))
    L.shard((2.2, -8.5, -59), (2, 0, -59))            # under the floor
    L.scenery(13, theme="night")
    L.write("level_13.tscn")


def level_14():
    L = Level("Spike Garden", -15,
              "Weave between the spikes.", world=2)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    L.zplat(-4, -30, 10)
    for i, z in enumerate([-7, -11, -15, -19, -23]):
        L.obj("spikes", (-2 if i % 2 == 0 else 2, 0, z), size=(6, 2))
    L.obj("checkpoint", (0, 0, -28), index=1)
    # Platforms riding over a floor of spikes.
    L.zplat(-30, -54, 8, -3)
    L.obj("spikes", (0, -3, -42), size=(8, 24))
    L.hint((0, 0, -29), (10, 3, 1.5), "Ride across. The floor below is not friendly")
    L.obj("mover", (0, -0.25, -32), size=(3, 0.5, 3), move_offset=(0, 0, -8), period=4.5)
    L.plat(0, -43, 2.5, 2.5, 0, h=3, mat="ground_alt", name="Pillar")
    L.obj("mover", (0, -0.25, -46), size=(3, 0.5, 3), move_offset=(0, 0, -6), period=4.0, phase=0.5)
    L.zplat(-54, -62, 8)
    L.obj("checkpoint", (0, 0, -56), index=2)
    L.obj("enemy", (-3, 0, -59), patrol_offset=(6, 0, 0), speed=3.5)
    L.obj("goal", (0, 0, -61))
    L.shard((-9.5, -2.5, -27), (-4, 0, -27))
    L.scenery(14, theme="night")
    L.write("level_14.tscn")


def level_15():
    L = Level("Last Second", -15,
              "The final run. Everything you have, all at once.", world=2)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    for top, z in [(0.0, -6), (0.5, -9.5), (1.0, -13)]:
        L.obj("crumble", (0, top - 0.25, z), size=(2.4, 0.5, 2.4), shake_time=0.35)
    L.zplat(-15.5, -34, 6, 1.0)
    L.obj("enemy", (-2.5, 1, -23), patrol_offset=(5, 0, 0), speed=3.5)
    L.obj("enemy", (2.5, 1, -27), patrol_offset=(-5, 0, 0), speed=4.0, start_progress=0.5)
    L.obj("checkpoint", (0, 1, -32), index=1)
    L.obj("mover", (0, 0.75, -36.5), size=(3, 0.5, 3), move_offset=(0, 4, 0), period=5.0)
    L.zplat(-39, -45, 6, 5.0, mat="ground_alt")
    L.hint((0, 5, -40), (6, 3, 1.5), "Golden ferry: it keeps moving while you rewind")
    L.obj("gold_mover", (-4, 4.75, -48), size=(3, 0.5, 3), move_offset=(8, 0, 0), period=4.0)
    # Walkway with a pit on its left; the gold door at the end.
    L.zplat(-51, -70, 6, 5.0, h=8)
    L.obj("checkpoint", (0, 5, -54), index=2)
    pit_room(L, -3, -11, -60, -70, 1, rim_top=5.5)
    L.obj("plate", (-6.5, 1, -65), name="Plate1")
    L.obj("gold_door", (0, 5, -70.25), size=(5.8, 4, 0.6), plates=paths("Plate1"),
          open_speed=2.0, close_speed=0.1, name="GoldDoor")
    L.box((-4, 7, -70.25), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 7, -70.25), (2, 8, 0.8), "wall", "DoorPost")
    L.zplat(-70, -82, 6, 5.0)
    L.obj("spikes", (0, 5, -74), size=(6, 1.5))
    L.obj("goal", (0, 5, -79))
    L.shard((-7.5, 2.5, -43), (-2, 5, -43))
    L.scenery(15, theme="night")
    L.write("level_15.tscn")


# =============================================================================
# WORLDS 4-6: new mechanics
#   conveyor  belt carrying you along its local -Z (yaw 90 = pushes -X, -90 = +X)
#   spinner   red bar turning round a hub at knee height: jump it
#   bounce    spring pad: launch_speed 16 reaches ~4.9 m up
#   phase     block that blinks: on_time solid, off_time gone
#   switch    clock switch: stays pressed `duration` s after you step off
# Positions: conveyors and phase blocks are centred (top = y + 0.25), spinners,
# pads and switches sit on the floor surface.
# =============================================================================
def belt(L, x, z, length, width=4.0, top=0.0, speed=3.5, yaw=0.0):
    """A conveyor `length` long (along its travel), `width` wide, top at `top`."""
    return L.obj("conveyor", (x, top - 0.25, z), yaw=yaw, size=(width, 0.5, length), speed=speed)


def cross_belt(L, x, z, depth, width, top=0.0, speed=3.0, to_left=True):
    """A belt that pushes sideways: `depth` along Z, `width` along X."""
    return L.obj("conveyor", (x, top - 0.25, z), yaw=90 if to_left else -90,
                 size=(depth, 0.5, width), speed=speed)


def blink(L, x, z, top, phase=0.0, on=2.0, off=1.5, size=3.0, gold=False):
    """A phase block. `phase` here is how far this block LAGS behind a block with
    phase 0, as a fraction of the cycle. So blocks given 0, 0.2, 0.4... along a path
    appear and vanish one after the other in the direction you walk.
    (The block's own `phase` property is the opposite: how far into its cycle it
    starts, i.e. how much sooner it vanishes. Hence the minus sign.)"""
    return L.obj("gold_phase" if gold else "phase", (x, top - 0.25, z),
                 size=(size, 0.5, size), on_time=on, off_time=off, phase=(-phase) % 1.0)


def floor_around(L, x0, x1, z0, z1, top, holes, mat="ground"):
    """A floor from x0..x1 / z0..z1 (z0 near, z1 far) with rectangular holes
    (hx0, hx1, hz0, hz1) left open, e.g. for a belt that must BE the floor there.
    (If a belt sat on top of a floor at the same height, things standing on it
    could pick the floor as what they stand on, and never ride the belt.)"""
    zs = sorted({z0, z1, *[h[2] for h in holes], *[h[3] for h in holes]}, reverse=True)
    for za, zb in zip(zs, zs[1:]):
        inside = [h for h in holes if h[2] >= za and h[3] <= zb]
        xs = sorted({x0, x1, *[h[0] for h in inside], *[h[1] for h in inside]})
        for xa, xb in zip(xs, xs[1:]):
            if any(h[0] <= xa and h[1] >= xb for h in inside):
                continue
            L.plat((xa + xb) / 2, (za + zb) / 2, xb - xa, za - zb, top, mat=mat)


def door_wall(L, z, top, floor_w, plates, door_w=6.0, gold=False, name=None, **props):
    """A wall across the path at `z` with a door in the middle."""
    side = (floor_w - door_w) / 2
    for sx in (-1, 1):
        L.box((sx * (door_w + side) / 2, top + 2, z), (side, 4, 1), "wall", "Wall")
    return L.obj("gold_door" if gold else "door", (0, top, z), size=(door_w, 4, 0.6),
                 plates=paths(*plates), name=name, **props)


# ----------------------------------------------------------------- World 4
def level_16():
    L = Level("Conveyor", -15,
              "Arrows on the floor are conveyor belts.\nThey carry you, and boxes, the way the arrows point.", world=3)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    belt(L, 0, -10, 12, 4, speed=3.5)                       # z -4 .. -16, with you
    L.zplat(-16, -22, 6)
    L.hint((0, 0, -18), (6, 3, 2), "This belt pushes sideways. Steer against it")
    cross_belt(L, 0, -28, 12, 6, speed=3.0)                 # z -22 .. -34, pushes left
    L.zplat(-34, -40, 6)
    L.obj("checkpoint", (0, 0, -37), index=1)
    L.hint((0, 0, -39), (6, 3, 1.5), "This one runs against you")
    belt(L, 0, -46, 12, 3, speed=-3.0)                      # z -40 .. -52, against you
    L.zplat(-52, -56, 6)
    belt(L, 0, -60, 4, 3, 1.0, speed=4.0)                   # a short fast belt, one step up
    L.zplat(-64.5, -72, 6, 1.0, mat="ground_alt")           # 2.5 m gap after it
    L.obj("goal", (0, 1, -69))
    L.shard((7.5, -2.5, -36.5), (2, 0, -36.5))
    L.scenery(16, theme="machine")
    L.write("level_16.tscn")


def level_17():
    L = Level("Sweepers", -15,
              "Red bars sweep round at knee height.\nJump over them as they come round.", world=3)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.zplat(-4, -30, 7)
    L.hint((0, 0, -5), (7, 3, 1.5), "Watch the bar, then jump as it passes under you")
    L.obj("spinner", (0, 0, -11), length=3.3, turn_speed=80.0)
    L.obj("spinner", (0, 0, -19), length=3.3, two_sided=True, turn_speed=-70.0)
    L.obj("checkpoint", (0, 0, -27), index=1)
    L.zplat(-30, -46, 4)                                    # a bridge with a fast sweeper
    L.obj("spinner", (0, 0, -38), length=2.4, two_sided=True, turn_speed=120.0)
    L.zplat(-46, -52, 7)
    L.obj("checkpoint", (0, 0, -49), index=2)
    L.zplat(-52, -72, 9)
    L.obj("spinner", (-2.5, 0, -56), length=2.5, turn_speed=100.0)
    L.obj("spinner", (2.5, 0, -61.5), length=2.5, turn_speed=-100.0, start_angle=90.0)
    L.obj("spinner", (0, 0, -67), length=3.2, two_sided=True, turn_speed=60.0)
    L.zplat(-72, -78, 7)
    L.obj("goal", (0, 0, -75))
    L.shard((-8, -2.5, -49.5), (-2.5, 0, -49.5))
    L.scenery(17, theme="machine")
    L.write("level_17.tscn")


def level_18():
    L = Level("Assembly Line", -15,
              "Belts carry boxes too.\nLet them do the pushing.", world=3)
    L.player((0, 0, 2))
    L.zplat(4, -4, 12)
    # Room 1: push the box onto the belt; it rides to the plate.
    floor_around(L, -6, 6, -4, -20, 0, [(-4.2, -1.8, -8, -15)])
    L.hint((0, 0, -3), (12, 3, 2), "Push the box onto the belt")
    L.obj("box", (-3, 0, -6))
    belt(L, -3, -11.5, 7, 2.4, speed=2.5)                   # z -8 .. -15
    L.obj("plate", (-3, 0, -15.3), name="Plate1")             # boxes stop where the belt ends
    door_wall(L, -20.5, 0, 12, ["Plate1"], name="Door1")
    # Room 2: a sideways belt takes the box to its plate; you are the other weight.
    floor_around(L, -6, 6, -20, -40, 0, [(-1.5, 3.5, -29.8, -32.2)])
    L.obj("checkpoint", (0, 0, -23), index=1)
    L.obj("box", (0, 0, -27))
    cross_belt(L, 1.0, -31, 2.4, 5, speed=2.5, to_left=False)  # x -1.5 .. 3.5, pushes +X
    L.obj("plate", (3.9, 0, -31), name="Plate2")
    L.hint((0, 0, -25), (12, 3, 1.5), "Box to the right, you on the left plate, then run")
    L.obj("plate", (-3, 0, -37.5), name="Plate3")
    door_wall(L, -40.5, 0, 12, ["Plate2", "Plate3"], name="Door2")
    L.zplat(-40, -50, 12)
    L.obj("goal", (0, 0, -46))
    L.shard((10.5, -2.5, -44), (5, 0, -44))
    L.scenery(18, theme="machine")
    L.write("level_18.tscn")


def level_19():
    L = Level("Gearbox", -15,
              "Belts and sweepers together.\nWatch where the floor is taking you.", world=3)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    belt(L, 0, -12, 16, 6, speed=3.0)                       # z -4 .. -20
    L.obj("spinner", (0, 0, -12), length=2.8, two_sided=True, turn_speed=60.0)
    L.zplat(-20, -29, 6)
    L.obj("checkpoint", (0, 0, -24), index=1)
    # A raised belt that runs against you, with a sweeper on it.
    belt(L, 0, -36, 14, 3, 1.0, speed=-2.5)                 # z -29 .. -43
    L.obj("spinner", (0, 1.0, -36), length=1.9, turn_speed=100.0)
    L.zplat(-43, -49, 6, 1.0, mat="ground_alt")
    L.obj("checkpoint", (0, 1, -46), index=2)
    # Two sideways belts, pushing opposite ways, with gaps between.
    cross_belt(L, 0, -53, 4, 6, 1.0, speed=3.0, to_left=True)    # z -51 .. -55
    cross_belt(L, 0, -59, 4, 6, 1.0, speed=3.0, to_left=False)   # z -57 .. -61
    L.zplat(-63, -70, 6, 1.0)
    L.obj("goal", (0, 1, -67))
    L.shard((-7.5, -1.5, -45), (-2, 1, -45))
    L.scenery(19, theme="machine")
    L.write("level_19.tscn")


def level_20():
    L = Level("Overtime", -15,
              "The gold sweeper ignores your rewinds.\nIt keeps turning while you go back.", world=3)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    belt(L, 0, -9, 10, 4, speed=4.0)                        # z -4 .. -14
    L.zplat(-14, -28, 8)
    L.obj("gold_spinner", (0, 0, -21), length=3.6, two_sided=True, turn_speed=75.0)
    L.obj("checkpoint", (0, 0, -26.5), index=1)
    # Box on a belt to a plate, with a sweeper guarding the right side.
    floor_around(L, -5, 5, -28, -44, 0, [(-4.2, -1.8, -33, -39)])
    L.obj("box", (-3, 0, -31))
    belt(L, -3, -36, 6, 2.4, speed=2.5)                     # z -33 .. -39
    L.obj("plate", (-3, 0, -39.3), name="Plate1")
    L.obj("spinner", (3, 0, -37), length=2.2, turn_speed=90.0)
    door_wall(L, -44.5, 0, 10, ["Plate1"], name="Door1")
    L.zplat(-44, -50, 8)
    L.obj("checkpoint", (0, 0, -47), index=2)
    belt(L, 0, -57, 14, 4, speed=4.0)                       # z -50 .. -64
    L.obj("gold_spinner", (0, 0, -57), length=2.4, two_sided=True, turn_speed=110.0)
    L.zplat(-64, -72, 7)
    L.obj("goal", (0, 0, -69))
    L.shard((3.2, -8.5, -46.5), (3, 0, -46.5))        # under the floor
    L.scenery(20, theme="machine")
    L.write("level_20.tscn")


# ----------------------------------------------------------------- World 5
def level_21():
    L = Level("Spring Step", -15,
              "Green pads are springs: land on one and it throws you high.\nSteer in the air to reach the ledge.", world=4)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.zplat(-4, -12, 7)
    L.obj("bounce", (0, 0, -9))
    L.zplat(-12, -18, 7, 4.0, h=5, mat="ground_alt")
    L.obj("checkpoint", (0, 4, -16), index=1)
    # Drop to a small island, bounce to a higher cliff.
    L.plat(0, -21.5, 4, 4, 1.0, name="Island")
    L.obj("bounce", (0, 1, -21.5))
    L.zplat(-24.5, -33, 6, 5.0, h=6, mat="ground_alt")
    # Over a wall.
    L.zplat(-33, -48, 6, 5.0)
    L.obj("bounce", (0, 5.0, -36.5))
    L.box((0, 7.0, -42), (6, 4, 1), "wall", "Wall")
    L.obj("checkpoint", (0, 5.0, -46), index=2)
    # Over spikes: jump onto the pad in the middle, bounce over the rest.
    L.zplat(-48, -62, 6, 5.0)
    L.hint((0, 5.0, -49), (6, 3, 1.5), "Land on the pad, not the spikes")
    L.obj("spikes", (0, 5.0, -52.3), size=(6, 2.6))
    L.obj("bounce", (0, 5.0, -55))
    L.obj("spikes", (0, 5.0, -57.7), size=(6, 2.6))
    L.zplat(-62, -68, 6, 5.0)
    L.obj("goal", (0, 5.0, -65))
    L.shard((5.5, 3.5, -21.5), (0, 1, -21.5))         # off the spring
    L.scenery(21, theme="sky")
    L.write("level_21.tscn")


def level_22():
    L = Level("Blink", -15,
              "Teal blocks blink in and out. They flicker just before they go.\nFell? Rewind, and the block comes back with you.", world=4)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    for i, z in enumerate((-6.5, -10.5, -14.5)):
        blink(L, 0, z, 0.0, phase=i * 0.25, on=2.5, off=1.5)
    L.zplat(-16.5, -22, 6)
    L.obj("checkpoint", (0, 0, -20), index=1)
    # Two lanes, always out of step: one of them is there.
    L.hint((0, 0, -21), (6, 3, 1.5), "Two lanes: hop across when yours fades")
    for i, z in enumerate((-25, -29, -33, -37)):
        blink(L, -2, z, 0.0, phase=i * 0.25, on=2.0, off=2.0)
        blink(L, 2, z, 0.0, phase=0.5 + i * 0.25, on=2.0, off=2.0)
    L.zplat(-39.5, -45, 6)
    L.obj("checkpoint", (0, 0, -43), index=2)
    # A staircase that comes and goes.
    for i, (top, z) in enumerate([(0.6, -47.5), (1.2, -51), (1.8, -54.5), (2.4, -58)]):
        blink(L, 0, z, top, phase=i * 0.2, on=2.2, off=1.3, size=2.5)
    L.zplat(-60, -66, 6, 2.4, mat="ground_alt")
    L.obj("goal", (0, 2.4, -63))
    L.shard((7.5, -2.5, -42), (2, 0, -42))
    L.scenery(22, theme="sky")
    L.write("level_22.tscn")


def level_23():
    L = Level("Updraft", -5,
              "Springs and blinking blocks.\nBounce when the block above is there.", world=4)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.zplat(-4, -14, 7)
    L.obj("bounce", (0, 0, -7.5))
    blink(L, 0, -11, 3.5, on=2.0, off=2.0)                  # a stepping stone in the air
    L.zplat(-14, -26, 6, 4.5, h=5.5, mat="ground_alt")
    L.obj("checkpoint", (0, 4.5, -16.5), index=1)
    L.obj("bounce", (0, 4.5, -19.5))
    blink(L, 0, -23, 8.5, phase=0.3, on=2.0, off=1.5)
    L.zplat(-26, -32, 6, 9.0, h=5)
    L.obj("checkpoint", (0, 9, -29), index=2)
    L.zplat(-32, -36, 6, 9.0)
    for i, z in enumerate((-38, -42, -46)):
        blink(L, 0, z, 9.0, phase=i * 0.33, on=2.5, off=1.5)
    L.zplat(-48, -54, 6, 9.0)
    L.obj("bounce", (0, 9, -51))
    L.zplat(-54, -60, 6, 13.0, h=5, mat="ground_alt")
    L.obj("goal", (0, 13, -57))
    L.shard((-6, 11.5, -51), (0, 9, -51))             # off the spring
    L.scenery(23, theme="sky")
    L.write("level_23.tscn")


def level_24():
    L = Level("Flicker Bridge", -10,
              "Gold blocks keep their rhythm when you rewind.\nTeal ones rewind with you.", world=4)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    for i, z in enumerate((-6.5, -10.5, -14.5, -18.5)):
        blink(L, 0, z, 0.0, phase=i * 0.2, on=1.8, off=1.2, gold=True)
    L.zplat(-20.5, -26, 6)
    L.obj("checkpoint", (0, 0, -24), index=1)
    L.hint((0, 0, -25), (6, 3, 1.5), "Teal blocks come back when you rewind. Gold ones don't wait")
    for i, (z, gold) in enumerate([(-28.5, False), (-32.5, True), (-36.5, False), (-40.5, True)]):
        if gold:
            blink(L, 0, z, 0.0, phase=0.5 + i * 0.1, on=2.0, off=1.3, gold=True)
        else:
            blink(L, 0, z, 0.0, phase=i * 0.15, on=1.2, off=2.0)
    L.zplat(-42.5, -49, 6)
    L.obj("checkpoint", (0, 0, -44), index=2)
    L.obj("bounce", (0, 0, -47))
    blink(L, 0, -51.5, 4.0, on=2.0, off=1.5, gold=True)
    L.zplat(-54, -60, 6, 4.5, h=5, mat="ground_alt")
    L.obj("goal", (0, 4.5, -57))
    L.shard((6, 2.5, -47), (0, 0, -47))               # off the spring
    L.scenery(24, theme="sky")
    L.write("level_24.tscn")


def level_25():
    L = Level("Cloudbreak", -10,
              "The highest climb. Springs, blinks and a long way down.", world=4)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.zplat(-4, -9, 7)
    L.obj("bounce", (0, 0, -6.5))
    L.zplat(-9, -15, 6, 4.0, h=5, mat="ground_alt")
    for i, z in enumerate((-17.5, -21.5, -25.5)):
        blink(L, 0, z, 4.0, phase=i * 0.33, on=2.2, off=1.4)
    L.zplat(-27.5, -36, 6, 4.0)
    L.obj("checkpoint", (0, 4, -29.5), index=1)
    L.obj("bounce", (0, 4, -33.5))
    blink(L, 0, -37.5, 8.0, on=2.0, off=1.5, gold=True)
    L.zplat(-40, -46, 6, 8.5, h=5)
    L.obj("checkpoint", (0, 8.5, -43), index=2)
    for x, z, ph in [(0, -48.5, 0.0), (0, -52.5, 0.25), (2, -56.5, 0.5)]:
        blink(L, x, z, 8.5, phase=ph, on=1.8, off=1.2)
    L.plat(0, -60.5, 4, 4, 8.5, name="Island")
    L.obj("bounce", (0, 8.5, -60.5))
    L.zplat(-63.5, -70, 6, 12.5, h=5, mat="ground_alt")
    L.obj("goal", (0, 12.5, -67))
    L.shard((-6, 11, -60.5), (0, 8.5, -60.5))         # off the spring
    L.scenery(25, theme="sky")
    L.write("level_25.tscn")


# ----------------------------------------------------------------- World 6
def level_26():
    L = Level("Countdown", -15,
              "Clock switches hold their door open for a few seconds after you step off.\nThe number above shows how long.", world=5)
    L.player((0, 0, 2))
    L.zplat(4, -4, 10)
    L.zplat(-4, -24, 10)
    L.obj("switch", (3, 0, -8), duration=4.0, name="Switch1")
    door_wall(L, -24.5, 0, 10, ["Switch1"], name="Door1", open_speed=3.0, close_speed=2.0)
    L.zplat(-24, -44, 10)
    L.obj("checkpoint", (0, 0, -27), index=1)
    L.hint((0, 0, -28.5), (10, 3, 1.5), "Too slow? Rewind: the clock winds back with you")
    L.obj("switch", (-3, 0, -31), duration=4.5, name="Switch2")
    L.obj("spikes", (2, 0, -35), size=(6, 1.5))
    L.obj("spikes", (-2, 0, -39), size=(6, 1.5))
    door_wall(L, -44.5, 0, 10, ["Switch2"], name="Door2", open_speed=3.0, close_speed=2.0)
    L.zplat(-44, -56, 10)
    L.obj("checkpoint", (0, 0, -47), index=2)
    L.plat(3.5, -51, 3, 3, 1.0, mat="ground_alt", name="Step")
    L.obj("switch", (3.5, 1, -51), duration=2.5, name="Switch3")
    door_wall(L, -56.5, 0, 10, ["Switch3"], name="Door3", open_speed=3.0, close_speed=2.0)
    L.zplat(-56, -64, 8)
    L.obj("goal", (0, 0, -61))
    L.shard((-9.5, -2.5, -51), (-4, 0, -51))
    L.scenery(26, theme="eclipse")
    L.write("level_26.tscn")


def level_27():
    L = Level("Race the Clock", -15,
              "Belts and springs are faster than your legs.\nUse them to beat the countdown.", world=5)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    L.obj("switch", (0, 0, -5.5), duration=4.5, name="Switch1")
    belt(L, 0, -14, 12, 4, speed=5.0)                       # z -8 .. -20
    L.zplat(-4, -8, 8)
    L.zplat(-20, -26, 8)
    L.obj("bounce", (0, 0, -23.5))
    L.zplat(-26.5, -34.5, 8, 4.0, h=5)
    door_wall(L, -34.5, 4.0, 8, ["Switch1"], name="Door1", open_speed=3.0, close_speed=2.0)
    L.zplat(-34.5, -40.5, 8, 4.0)
    L.obj("checkpoint", (0, 4, -36.5), index=1)
    L.obj("switch", (2.5, 4, -39), duration=6.0, name="Switch2")
    blink(L, 0, -42.5, 4.0, on=2.0, off=1.0)
    blink(L, 0, -46.5, 4.0, phase=0.5, on=2.0, off=1.0)
    L.zplat(-48.5, -54.5, 8, 4.0)
    door_wall(L, -54.5, 4.0, 8, ["Switch2"], name="Door2", open_speed=3.0, close_speed=2.0)
    L.zplat(-54.5, -62, 8, 4.0)
    L.obj("goal", (0, 4, -59))
    L.shard((6.5, 2.5, -23.5), (0, 0, -23.5))         # off the spring
    L.scenery(27, theme="eclipse")
    L.write("level_27.tscn")


def level_28():
    L = Level("Totality", -15,
              "Sweepers and blinking blocks, in the dark.", world=5)
    L.player((0, 0, 2))
    L.zplat(4, -4, 7)
    L.zplat(-4, -18.5, 8)
    L.obj("spinner", (0, 0, -10.5), length=3.6, two_sided=True, turn_speed=80.0)
    L.obj("checkpoint", (0, 0, -16.5), index=1)
    for i, z in enumerate((-20.5, -24.5, -28.5)):
        blink(L, 0, z, 0.0, phase=i * 0.25, on=2.2, off=1.4)
    L.zplat(-30.5, -46.5, 8)
    L.obj("spinner", (-2, 0, -35), length=2.4, turn_speed=100.0)
    L.obj("spinner", (2, 0, -40), length=2.4, turn_speed=-100.0, start_angle=180.0)
    L.obj("checkpoint", (0, 0, -45), index=2)
    blink(L, 0, -49, 0.0, on=2.0, off=1.3, gold=True)
    blink(L, 0, -53, 0.0, phase=0.4, on=2.0, off=1.3, gold=True)
    L.zplat(-55, -69, 8)
    L.obj("gold_spinner", (0, 0, -60.5), length=3.6, two_sided=True, turn_speed=90.0)
    L.obj("goal", (0, 0, -66.5))
    L.shard((3.2, -8.5, -45), (3, 0, -45))            # under the floor
    L.scenery(28, theme="eclipse")
    L.write("level_28.tscn")


def level_29():
    L = Level("Penumbra", -20,
              "The switch is down in the pit. The gold door remembers.\nPress it, rewind back up, and run.", world=5)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    L.zplat(-4, -20, 6, 0, h=6)
    pit_room(L, 3, 11, -6, -18, -4)
    L.obj("switch", (6.5, -4, -12), duration=3.0, name="Switch1")
    L.obj("gold_door", (0, 0, -20.25), size=(5.8, 4, 0.6), plates=paths("Switch1"),
          open_speed=2.0, close_speed=0.12, name="GoldDoor1")
    L.box((-4, 2, -20.25), (2, 8, 0.8), "wall", "DoorPost")
    L.box((4, 2, -20.25), (2, 8, 0.8), "wall", "DoorPost")
    L.zplat(-20, -30, 6)
    L.obj("checkpoint", (0, 0, -23), index=1)
    L.obj("bounce", (0, 0, -27.5))
    L.zplat(-30.5, -38, 6, 4.0, h=5, mat="ground_alt")
    L.obj("switch", (2, 4, -34), duration=6.0, name="Switch2")
    blink(L, 0, -40.5, 4.0, on=2.0, off=1.0)
    blink(L, 0, -44.5, 4.0, phase=0.5, on=2.0, off=1.0)
    L.zplat(-46.5, -52.5, 6, 4.0)
    door_wall(L, -52.5, 4.0, 6, ["Switch2"], door_w=4.0, name="Door2", open_speed=3.0, close_speed=2.0)
    L.zplat(-52.5, -60, 6, 4.0)
    L.obj("goal", (0, 4, -57))
    L.shard((-6, 2.5, -27.5), (0, 0, -27.5))          # off the spring
    L.scenery(29, theme="eclipse")
    L.write("level_29.tscn")


def level_30():
    L = Level("Zero Hour", -15,
              "Everything, one last time.", world=5)
    L.player((0, 0, 2))
    L.zplat(4, -4, 8)
    belt(L, 0, -10, 12, 4, speed=4.0)                       # z -4 .. -16
    L.obj("spinner", (0, 0, -10), length=1.8, two_sided=True, turn_speed=120.0)
    L.zplat(-16, -26, 8)
    L.obj("checkpoint", (0, 0, -18.5), index=1)
    L.obj("bounce", (0, 0, -23.5))
    L.zplat(-26.5, -34, 6, 4.0, h=5, mat="ground_alt")
    blink(L, 0, -36.5, 4.0, on=2.0, off=1.3)
    blink(L, 0, -40.5, 4.0, phase=0.35, on=2.0, off=1.3, gold=True)
    blink(L, 0, -44.5, 4.0, phase=0.7, on=2.0, off=1.3)
    L.zplat(-46.5, -56, 8, 4.0)
    L.obj("checkpoint", (0, 4, -48.5), index=2)
    L.obj("switch", (3, 4, -52.5), duration=5.0, name="Switch1")
    cross_belt(L, 0, -59, 4, 8, 4.0, speed=3.0)             # z -57 .. -61, pushes left
    L.zplat(-61, -66.5, 8, 4.0)
    door_wall(L, -66.5, 4.0, 8, ["Switch1"], name="Door1", open_speed=3.0, close_speed=2.0)
    L.zplat(-66.5, -79, 8, 4.0)
    L.obj("gold_spinner", (0, 4, -71.5), length=3.6, two_sided=True, turn_speed=100.0)
    L.obj("goal", (0, 4, -77))
    L.shard((-8.5, 1.5, -50), (-3, 4, -50))
    L.scenery(30, theme="eclipse")
    L.write("level_30.tscn")


# =============================================================================
# BOSSES (one per world, played as its 6th level; listed after level 30 in
# GameState.LEVELS so old save files stay valid)
# =============================================================================

def level_31():
    """World 1 boss: The Regulator. A square arena of crumbling tiles that only
    the pendulum breaks (crumble_on_touch off; they regrow after 4 s). Three
    plates on solid pedestals, three boxes at the entrance, the exit hidden on
    the solid centre tile until the boss is beaten."""
    L = Level("The Regulator", -15,
              "Push a box onto each glowing plate to jam the clock.\n"
              "The gold pendulum ignores your rewind, but the floor doesn't.", world=0)
    L.player((0, 0, 7))
    cx, cz, tile, n = 0.0, -12.0, 2.5, 9                  # arena centre, 9 x 9 tiles
    half = tile * n / 2                                   # 11.25
    L.zplat(9, cz + half, 10)                             # entrance, z 9 .. -0.75
    for x in (-3, 0, 3):
        L.obj("box", (x, 0, 2.5))
    # Solid tiles: the three plate pedestals and the centre (where the exit appears).
    plates = [(-7.5, 0.0), (7.5, 0.0), (0.0, -7.5)]
    solid = plates + [(0.0, 0.0)]
    for i in range(n):
        for j in range(n):
            ox, oz = -half + tile * (i + 0.5), -half + tile * (j + 0.5)
            if (ox, oz) in solid:
                L.plat(cx + ox, cz + oz, tile, tile, 0.0, mat="ground_alt", name="Pedestal")
            else:
                L.obj("crumble", (cx + ox, -0.25, cz + oz), size=(tile, 0.5, tile),
                      crumble_on_touch=False, respawn_time=4.0)
    for k, (ox, oz) in enumerate(plates):
        L.obj("plate", (cx + ox, 0, cz + oz), name=f"Plate{k + 1}")
    # A low rim keeps boxes in (open towards the entrance). It's wide because
    # the boss's gears lie on it (Regulator.RIM must match).
    rim, top = 2.4, 0.6
    L.plat(cx - half - rim / 2, cz, rim, 2 * half + 2 * rim, top, 1.6, "wall", "Rim")
    L.plat(cx + half + rim / 2, cz, rim, 2 * half + 2 * rim, top, 1.6, "wall", "Rim")
    L.plat(cx, cz - half - rim / 2, 2 * half, rim, top, 1.6, "wall", "Rim")
    for side in (-1, 1):
        L.plat(side * (5 + (half - 5) / 2), cz + half + rim / 2, half - 5, rim, top, 1.6, "wall", "Rim")
    L.obj("goal", (cx, 0, cz), name="Goal")
    L.obj("regulator", (cx, 0, cz), name="Regulator",
          plates=paths("Plate1", "Plate2", "Plate3"), goal=Raw('NodePath("../Goal")'), open_air=True)
    # The boss builds an open frame (the ruined tower) around the arena, and
    # the gorge shows through it. No distant tower here: you're inside it.
    L.scenery(31, distant_tower=False)
    L.write("level_31.tscn")


def level_32():
    """World 2 boss: The Sundial Sentinel. The boss builds the dial, the rim and
    the column itself (SundialSentinel); this only adds the player, four lifts
    up to the rim (on the diagonals, between the hour plates) and the hidden exit."""
    L = Level("The Sundial Sentinel", -15,
              "When the sun flares, only the Sentinel's shadow is safe.\n"
              "Stand on the glowing hour plate as the shadow points at it.", world=1)
    L.player((0, 0, 9))
    # Lifts: from the dial floor (top 0) to the rim (top 4), r = 10.9 from the centre.
    for k, (sx, sz) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)]):
        L.obj("mover", (sx * 7.7, -0.23, sz * 7.7), size=(3, 0.5, 3), move_offset=(0, 4, 0),
              period=5.0, phase=k * 0.25)
    L.obj("goal", (0, 0, 6.5), name="Goal")
    L.obj("sentinel", (0, 0, 0), name="SundialSentinel", goal=Raw('NodePath("../Goal")'))
    # The canyon around the Sentinel's dial (it builds the dial itself, so tell
    # the scenery how much room it takes). No obelisk: the Sentinel is the landmark.
    L.scenery(32, theme="desert", distant_tower=False,
              extra_area=Raw("AABB(-17, -1, -17, 34, 6, 34)"))
    L.write("level_32.tscn")


if __name__ == "__main__":
    test_room()
    level_1()
    level_2()
    level_3()
    level_4()
    level_5()
    for make in (level_6, level_7, level_8, level_9, level_10,
                 level_11, level_12, level_13, level_14, level_15,
                 level_16, level_17, level_18, level_19, level_20,
                 level_21, level_22, level_23, level_24, level_25,
                 level_26, level_27, level_28, level_29, level_30,
                 level_31, level_32):
        make()
