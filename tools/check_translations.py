"""Lists English text in the game that has no French in locale/fr.po yet.

Run it from the project folder:  python tools/check_translations.py

It looks at every string in quotes in the scripts (and, in the scenes, the
`text = "..."` of Labels, Buttons and hint triggers, and the
`intro_hint = "..."` of each level) that looks like a sentence or a menu word,
and prints the ones fr.po doesn't have. Not everything it prints is shown to players (some
are names of nodes or settings in the code): IGNORE lists the ones that aren't.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP_DIRS = {".godot", "tests", "tools", "addons", "launcher", "docs", "firebase",
             "audio"}      # (scripts/audio: music, written as notes in quotes)
# Strings in the code that players never see (node names, sound buses, ids...),
# and controller button names, printed the same on every pad (View, Menu).
IGNORE = set("""
View Menu Master Music Sfx World Recorder Rewindable Mesh GeometryInstance3D MovingPlatform
DirectionalLight3D WorldEnvironment Level Sun Geometry Objects Player Scenery Land
Glow Horizon Decor GoalPortal PreviewNext PreviewPrev PreviousExit Base Ring Light
CrumblingPlatform PushableBox Door PressurePlate Sand River Waterfall SandPiles Motes
SentinelEye ArenaShadow Clock Smoke BigGear SmallGear Gear Body Head Arm ArmL ArmR LegL LegR
Tick WindKey BaseBody Movement Camera Blending Idle Run Death TimeGlow MeshInstance3D
ClockHands Hall Gorge Keeper Skeleton3D Chest AnimationPlayer KeeperMesh UpperArm
LowerArm Hand Grip Wrist Elbow LeftHand RightHand Proximal Intermediate ChestGear
Pendulum Label PanelContainer HSlider LineEdit Bahnschrift Arial Inter BOSS REWIND
Escape XII II III IV VI VII VIII IX XI Debug English Français F3 Mode Quota
Hands Arena GreatClock Stranger BlackSun
""".split()) | {
    # Several words, but still never shown to players (debug, logs, fonts...).
    "that code is taken", "how much are we running", "not reassembling", "not a ghost",
    "Debug fly", "Jump and fall", "Time glow", "First-person arm", "DIN Alternate",
    "Arial Narrow", "Segoe UI", "Helvetica Neue", "Unknown sound: ", "tick tick",
    "fresh start", "checkpoint reload", "a while", "Web API key",
    "Authorization: Bearer ", "Content-Type: ", "%s: plate %s not found",
    # Names that stay the same in every language (the credits).
    "Rewind Runner", "Godot Engine",
}

# Lines of a .tscn scene that hold text shown to players: `text` (Labels,
# Buttons, hint triggers) and `intro_hint` (the hint a level shows when it
# starts). A "\n" in the scene stays "\n" in the msgid, as in fr.po.
SCENE_TEXT = ("text = ", "intro_hint = ")


def po_ids(path):
    ids = set()
    text = open(path, encoding="utf-8").read()
    for m in re.finditer(r'^msgid(?:_plural)? "((?:[^"\\]|\\.)*)"', text, re.M):
        ids.add(m.group(1).encode().decode("unicode_escape").encode("latin-1").decode("utf-8"))
    return ids

def looks_like_text(s):
    if len(s) < 2 or not re.search(r"[A-Za-z]", s) or s in IGNORE:
        return False
    if "://" in s or s.startswith(("res:", "user:", ":", "*.")):   # paths, file filters
        return False
    if re.fullmatch(r"[^A-Za-z]*(%[-+0-9.]*[sdf][^A-Za-z]*)+", s):   # only numbers to fill in
        return False
    if " " not in s:
        # One word: a menu word starts with a capital and goes on in small
        # letters ("Play"). Not ids ("level_1"), database fields ("stringValue"),
        # constants ("ASCENDING") or paths ("Body/Head").
        return bool(re.fullmatch(r"[A-Z][a-z]+[.!?…]?", s))
    return True

def main():
    known = po_ids(os.path.join(ROOT, "locale", "fr.po"))
    missing = 0
    for dp, dn, fn in os.walk(ROOT):
        dn[:] = [d for d in dn if d not in SKIP_DIRS and not d.startswith(".")]
        for f in sorted(fn):
            if not (f.endswith(".gd") or f.endswith(".tscn")):
                continue
            path = os.path.join(dp, f)
            for n, line in enumerate(open(path, encoding="utf-8"), 1):
                s = line.strip()
                if s.startswith("#") or "debug_menu" in f:
                    continue
                # In a scene, only these properties hold text shown to players.
                # The others are numbers, paths and node settings.
                if f.endswith(".tscn") and not s.startswith(SCENE_TEXT):
                    continue
                code = re.sub(r'\s#.*$', "", line) if line.count('"') % 2 == 0 else line
                for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', code):
                    t = m.group(1).replace('\\"', '"').replace("\\n", "\n")
                    if looks_like_text(t) and t not in known:
                        print("%s:%d  %s" % (os.path.relpath(path, ROOT), n, t.replace("\n", "\\n")))
                        missing += 1
    print("\n%d string(s) without French (some may be names the player never sees)" % missing)
    return 0

if __name__ == "__main__":
    sys.exit(main())
