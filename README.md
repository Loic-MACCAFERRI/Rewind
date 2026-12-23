# Rewind Runner

A 3D platformer for Godot 4.7 (GDScript) where you can rewind time by up to 3 seconds.

## How to open and run it

1. Start Godot 4.7 (download it from godotengine.org if you don't have it).
2. In the Project Manager, click **Import**, pick this folder's `project.godot`, then **Open**.
3. Press **F5** (Run Project) to start at the title screen.
   To test a single level, open it (e.g. `levels/level_3.tscn`) and press **F6** (Run Current Scene).
   `levels/test_room.tscn` has one of every object, so you can experiment there.

Levels unlock one by one. To unlock all of them while testing, set `UNLOCK_ALL := true` in `autoload/game_state.gd`.

### On another computer: the launcher

`launcher/RewindLauncher.exe` is a small debug launcher. Copy it to any Windows PC (or
download it from the repository on GitHub) and run it: nothing else needs installing.
It's in English, or French when Windows is (`--lang fr` / `--lang en` to choose).
When something goes wrong it says what to do in plain words ("Can't reach GitHub.
Check your internet connection...") instead of Windows' own message, which still goes
in its log, and offers the website's direct download.
Each time it starts, it checks GitHub for a newer version of the game and downloads it
if there is one. The first time, it also downloads Godot (about 70 MB, from Godot's
official releases). Then:
- **Play** runs the game from its source files, like F5 in the editor (a debug build,
  so F3's save editor works);
- **Play with debug console** does the same with a console window showing Godot's log;
- **Open in Godot editor** opens the project.

Everything goes in `%LOCALAPPDATA%\RewindLauncher`. Saves stay where Godot always
keeps them (`%APPDATA%\Godot\app_userdata\Rewind Runner`), so updates never touch
them. The Godot version comes from `launcher/godot_version.txt`. The source is
`launcher/RewindLauncher.cs`; `launcher/build.bat` rebuilds the exe with the C#
compiler that comes with Windows. Windows may warn about an unknown program the
first time (it isn't signed): **More info → Run anyway**.

### The standalone download (for when an antivirus blocks the launcher)

Some antivirus programs flag the launcher by mistake: it's an unsigned program that
downloads and starts other programs, which is what malware does too. So the website
also offers the whole game as one zip, from the repository's latest GitHub release
(`releases/latest/download/RewindRunner-Windows.zip`). That copy is a normal release
build: faster to start, no F3 save editor, and it doesn't update itself.

**The easy way: let GitHub build it.** `.github/workflows/release.yml` does steps 1-4
below by itself on GitHub's computers. Raise the version (step 0), write what's new in
`RELEASE_NOTES.md` (it becomes the release's text), push, then push a tag with the same
name:
```
git tag v0.3
git push origin v0.3
```
In about 5 minutes the release "Rewind Runner v0.3" is published with the zip, those
notes and a link to the commits since the last one. The repository's **Actions** tab shows it
running (and why, if it fails). It refuses a tag that doesn't match `config/version`,
so the two can't drift apart. **Run workflow** in that tab builds the zip without
publishing anything: it's kept for a week on the run's page, under Artifacts, to try.
It downloads Godot and its export templates from Godot's own releases (the version in
`launcher/godot_version.txt`, checked against Godot's published checksums), and writes
the same export settings as below.

By hand, after changing the game:
0. **Raise the version number** in Project Settings → Application → Config →
   **Version** (`config/version` in `project.godot`), like `0.1` → `0.2`. It's the
   game's one version number: the title screen shows it, the launcher shows it next
   to the exact commit, and the export writes it into the `.exe`'s properties. Name
   the release after it (step 4), so "v0.2" means the same thing everywhere.
1. Godot needs its **export templates** once (Editor → Manage Export Templates →
   Download, or the `.tpz` from Godot's releases). They go in
   `%APPDATA%\Godot\export_templates\4.7.2.stable`.
2. Project → Export → **Windows Desktop** → Export Project, into `export/windows/`.
   The preset is `export_presets.cfg`, which stays on your computer (`.gitignore`:
   export settings can hold signing keys). If it's missing, add a Windows Desktop
   preset with **Embed PCK** on, the exclude filter
   `tests/*, tools/*, launcher/*, docs/*, firebase/*, reference/*`, and the include
   filter `locale/*.po` (the translations).
3. Zip `RewindRunner.exe` as `RewindRunner-Windows.zip` (keep that exact name: the
   website's link asks GitHub for the file with that name in the latest release).
4. On GitHub: Releases → **Draft a new release**, a new tag `v` + the version (`v0.2`), drop the
   zip in, **Publish release**. The website's link moves to it by itself.

The `export/` folder is in `.gitignore`: builds don't belong in the repository.

## Controls

| Action | Key |
|---|---|
| Move | WASD (or arrow keys) |
| Look | Mouse |
| Jump | Space (hold for a higher jump) |
| Rewind | **Hold Shift** (or right mouse button) |
| Sneak (hold) | C |
| Switch first/third person | V |
| Back to the last checkpoint | R |
| Restart the level | U |
| Pause / settings | Esc |
| Debug fly mode (debug builds) | F4 |

**With a game controller** (Xbox names; PlayStation and Switch pads have the same
buttons in the same places):

| Action | Button |
|---|---|
| Move | Left stick or D-pad |
| Look | Right stick (speed follows the Mouse sensitivity slider; Invert Y works too) |
| Jump | A |
| Rewind | **Hold RT** (or RB) |
| Sneak | **Hold LT** |
| Switch first/third person | Y |
| Back to the last checkpoint | View |
| Pause | Menu |
| Menus | Left stick or D-pad, A to choose, B to go back |
| World map | LB / RB change world |

The keys on screen follow what you're using: touch the controller and the HUD says
"hold RT"; touch the keyboard or the mouse and it says "hold Shift" again
(`Settings.using_pad`, and its `device_changed` signal). The controller's buttons are
added in code when the game starts (`Settings._add_pad_controls`), so they're all in
one readable place; rebinding only changes keyboard keys, so it never touches them.

Jump, Rewind, Sneak, Switch camera, Last checkpoint, Restart level and Pause can be rebound in **Settings > Key bindings**
(click a key, then press the new one). Key names follow your keyboard layout, so an AZERTY
keyboard shows ZQSD. Dying sends you back to the last checkpoint.

## Project layout

```
autoload/        global singletons (Project Settings > Globals)
  time_manager.gd  THE rewind clock: decides when to rewind, records, meter, death freeze
  shift_guard.gd   works around a Godot bug on Windows that could leave Shift stuck down
  game_state.gd    level flow, checkpoints, timer, best times (user://save.cfg)
  settings.gd      sensitivity, FOV, camera, language, volumes, video, key bindings (user://settings.cfg)
  sfx.gd           all sounds, synthesised in code (no audio files), and which music plays when
scripts/
  audio/music_maker.gd every piece of music, written as notes and turned into sound by code
  time/rewindable.gd   reusable rewind component (ring buffer of 180 snapshots)
  player/player.gd     movement, camera rig, view toggle, death
  player/tick_animator.gd  procedural animation of Tick, glow, first-person arm, death debris
  objects/             platforms, crumbling platforms, plates, doors, boxes, enemy, spikes,
                       conveyor, spinner, bounce pad, phase block, timed switch...
  level/level.gd       base script on every level root (spawns UI, handles checkpoints)
  level/scenery.gd     the landscape around every level, built in code from the
                       level's blocks, one theme per world: "gorge" (spires, river,
                       pines, mountains, clock tower), "desert" (striped rock, dunes,
                       cacti, buttes, and the Sentinel's arena drawing closer level by
                       level), "night" (basalt, lake, crystals, moon, stars),
                       "machine" (iron pillars, molten metal, turning gears, factory
                       skyline), "sky" (floating islands over a sea of cloud) and
                       "eclipse" (obsidian, glowing rifts, the eclipsed sun);
                       and the stone look of the level's own platforms
  bosses/regulator.gd  World 1 boss: the pendulum, plates, the machine, defeat animation
  bosses/gear_train.gd gears that really mesh (ratios, tooth alignment, jams)
  bosses/sundial_sentinel.gd  World 2 boss: the dial, the turning sun, flares, sunset
  bosses/echo.gd     World 6 boss: follows 3 s behind, the light, the shades, the dawn
  bosses/echo_ghost.gd  the black copy of Tick that replays his past
  bosses/keeper.gd   World 7 (final) boss: the clock face, the keys, the hands that drag you back
  online/
    online.gd          the Online autoload: accounts, upload, browse, download, report
    online_config.gd   which Firebase project (fill in, see FIREBASE_SETUP.md)
    account_page.gd    sign in, create an account, confirm the email, sign out
    community_page.gd  the newest uploaded levels: Play, Report, Remove
    room.gd            building together: a room, and keeping everyone's level the same
    build_together_page.gd  host a room for one of your levels, or join one with a code
  editor/
    custom_levels.gd   your own levels: the data, saving, building them into real levels
    level_list.gd      the "Level editor" page: your levels, New, Edit, Play, Export, Delete, Import
    level_editor.gd    the 3D editor (scenes/menus/level_editor.tscn)
  ui/
    ui_style.gd        palette, fonts, spacing helpers: the one place to restyle the UI
    title_screen.gd    title page (hosts the world map and settings pages)
    intro_cutscene.gd  the opening cutscene (scenes/menus/intro.tscn), played on the first Play
    ending.gd          both endings (scenes/menus/ending.tscn): the fake one after the Echo
                       (the credits jam and roll back), and the true one after the Keeper
    clock_restarts.gd  the true ending's montage: the bosses, freed, back at work
    level_cutscene.gd  the base of every cutscene played inside a level (holds the game,
                       camera, subtitles, skip, the hand-over to the player's camera)
    tick_story.gd      Tick's story: the second cutscene, played inside level 1-1 right after
    regulator_intro.gd the Regulator's introduction (World 1's boss, the first time)
    warden_intro.gd    the Night Warden's introduction (World 3's boss)
    sentinel_intro.gd, foreman_intro.gd, stormcaller_intro.gd, echo_intro.gd
                       the other bosses' introductions (Worlds 2, 4, 5 and 6)
    keeper_intro.gd    the Keeper of Dawn makes its case, before the last fight
    noon_arrival.gd    arriving at High Noon (2-1, the first time): why it's a desert
    world_arrival.gd   the base of the other arrivals in a new world (the sky changes,
                       an hour gate, the land, what's ahead)
    midnight_arrival.gd, clockwork_arrival.gd, skyward_arrival.gd, eclipse_arrival.gd
                       arriving at Worlds 3 to 6 (3-1, 4-1, 5-1, 6-1, the first time)
    memory_scene.gd    the base of the six memories of Tick and the Keeper, one per world
    memory_hall.gd     the hall as Tick remembers it: faded, with little Tick and the workbench
    memory_first_steps.gd, memory_noon.gd, memory_night.gd, memory_big_key.gd,
    memory_tomorrow.gd, memory_good_night.gd
                       the memories (1-4, 2-3, 3-3, 4-3, 5-3, 6-3, the first time)
    cutscene_list.gd   the "Cutscenes" page: watch again what you've seen
    clock_hall.gd      the Great Clock's hall and its Keeper (both cutscenes use it)
    keeper_rig.gd      turns the Keeper's chest gear, pendulum and chest through its bones
    keeper_grip.gd     turns the Keeper's hands to the crank's bar and closes its fingers round it
    cutscene_screen.gd letterbox bars, subtitles, fades and the skip hint (both cutscenes)
    debug_menu.gd      debug save editor (F3 on the title page, debug builds only)
    settings_menu.gd   three cards: gameplay, audio + video, key bindings
    pause_menu.gd      pause over a blurred game
    level_complete.gd  time, best time, back to the map
    game_ui.gd         HUD, rewind meter, death prompt, hints, post-process
    widgets/           keycap, menu button, toggle, segmented control, key button,
                       world tab, logo, title illustration (all drawn in code)
  map/                 the level select, a 3D world map:
    world_map.gd       controller + 2D overlay (tabs, info panel, keys, mouse)
    map_world.gd       islands, pads, paths, bridges, decor, camera, sky blending
    map_props.gd       decorations built from primitive meshes (clocks, gears, sundial...)
    map_tick.gd        Tick on the map: a light walk / hop animation
    map_motion.gd      makes a prop spin or bob
assets/characters/Tick.glb  the player robot (rigid parts, no skeleton)
assets/characters/Keeper_rigged.glb  the Keeper of Dawn, rigged (the one the game uses)
assets/characters/Keeper.glb  the first, unrigged Keeper (made by tools/build_keeper.gd)
reference/       the Keeper's reference sheet (PNG + SVG); Godot ignores this folder
scenes/          player, objects (each is a small .tscn using the scripts above), title screen
levels/          test_room + level_1..30, level_31..36 = the six worlds' bosses (.tscn, edit them in the editor)
environment/     one sky + fog per world (default_env, world_2_env .. world_6_env)
materials/       colour palette: grey = ground, red = hazard, blue = interactive,
                 gold = time-immune, orange = crumbling, green = checkpoint, violet = goal,
                 lime = spring pad, teal = phase block
shaders/         grid ground, golden immune glow, rewind post-process,
                 menu backdrop (light + floor grid), blur behind pause, water,
                 cut stone (World 1's platforms)
tests/           automated tests (see below)
tools/levelgen.py  script used to generate the first version of the levels (optional)
tools/build_keeper.gd  builds assets/characters/Keeper.glb from code
tools/level_from_file.tscn  turns an exported level file (.rwlevel) into a level scene for the story
tools/keeper_sheet.py  draws the Keeper's reference sheet (reference/keeper_reference.svg)
```

## Languages (English and French)

The game is in English or French: **Settings → Gameplay → Language** (Auto follows
the computer's language; anything other than French means English).

- **The French is in `locale/fr.po`**, a standard translation file (Poedit and most
  translation tools open it). Each entry is the English text exactly as written in the
  code (`msgid`) and its French (`msgstr`). `project.godot` lists it under
  Internationalization, and Godot reads it as it is (nothing to import).
- **Most text translates itself.** Godot's "auto translate": a Label or Button whose
  text is an English sentence from fr.po shows the French. That's how menus, level
  hints (the `text` of each `HintTrigger`) and the story lines work, with no code.
- **Text put together in code goes through `tr()` first**: `tr("Level %d-%d") % [2, 3]`
  ("Niveau 2-3"). The whole sentence is translated with its blanks, not word by word,
  because word order changes between languages. In static functions, where `tr()`
  doesn't exist, it's `TranslationServer.translate()`.
- **Counts**: `UIStyle.count(n, "%d block", "%d blocks")` picks the right form ("1
  bloc", "3 blocs"; in French 0 is singular too).
- **Capitals**: titles are made uppercase with the Label's `uppercase` setting, not
  `.to_upper()` on the text, so the translation still finds "Settings" (it wouldn't
  find "SETTINGS"). Menu buttons (`UIMenuButton`) translate, then capitalise, by hand.
- **Names players type** (levels, accounts) are never translated: their labels have
  `auto_translate_mode` switched off.
- **One English word, two meanings** can't have two French ones. The editor's "Look"
  (a block's appearance) became "Style", and the facing "Back" became "Towards you",
  so "Look" and "Back" keep one meaning each.
- **Adding text**: write it in English as usual, then run
  `python tools/check_translations.py`: it lists every sentence fr.po doesn't have yet.
  Add each one to fr.po with its French.
- **The website** has a French copy, `docs/fr.html`, linked from the top of each page
  ("Français" / "English"): change both when you change one. The Privacy Policy and
  Terms of Use stay in English only.
- **The launcher** has its own English and French (`T("...", "...")` in
  `RewindLauncher.cs`).
- Not translated: the F3 debug menu (a tool for the developer).

## Key design choices (short version)

**1. One clock, many recorders.** `TimeManager` runs *first* every physics frame
(`process_physics_priority = -1000`) and decides whether this frame is a rewind
frame. If it is, every `Rewindable` pops its newest snapshot and applies it.
Then all objects run their own logic, skipping it while `rewindable.is_halted()`.
Finally a helper node runs *last* (priority +1000) and records a snapshot of
everything. Snapshots are *popped* while rewinding, so when you release Shift the
"future" frames are already gone. No special case is needed.

**2. Rewindable is a component.** To make anything rewindable, add a child node
with `scripts/time/rewindable.gd`. It records the parent's transform, velocity
and (optionally) an `AnimationPlayer` automatically. For extra state, the parent
defines two functions:
```gdscript
func _rewind_capture() -> Dictionary: return {"open": open_amount}
func _rewind_apply(s: Dictionary) -> void: open_amount = s.open
```
Tick **Time Immune** on the Rewindable and the object ignores rewind and gets a
golden glow (the `gold_*.tscn` scenes are just that checkbox ticked).

**3. Derived state isn't recorded.** Pressure plates have no history: they check
every frame what's standing on them. Since bodies are rewound, plates are always
correct. Fewer recorded things means fewer bugs.

**4. Death is a pause, not a reload.** When you die, the world freezes and recording
stops, so the full 3 seconds before death is kept. Holding Shift rewinds out of
death. The rewind stops the moment you let go, so a quick tap may drop you back into
danger: just hold longer. If you
don't, the scene reloads and `GameState` puts you at the last checkpoint.

**4b. Running out locks the rewind.** If the meter (or the 3 s of history) runs dry
mid-rewind, you are pushed out of it and can't rewind again for 1 second
(`EXHAUSTED_COOLDOWN` in `time_manager.gd`), and not until you let go of the key.
The HUD meter turns red and reads RECHARGING meanwhile.

**5. The camera is never rewound.** Only the player root position and the
`BodyPivot` rotation are recorded. The camera yaw/pitch nodes are not, so you keep
looking where you want during a rewind.

**6. First/third person is one number.** `view_blend` (0 = third, 1 = first) is
tweened over 0.3 s. The SpringArm length, mesh visibility (shadow only in first
person) etc. are all computed from it.

**7. Tick is animated in code.** The robot has no skeleton, so `TickAnimator`
rotates its parts directly. Each physics frame it builds a target pose from the
player's state (idle, run, jump, fall) and lerps every part towards it, which is
what blends the states. The pose is saved in the player's rewind snapshots, so a
rewind replays it backwards exactly. The wind-up key, clock hands and glow are not
recorded, so they can spin backwards and flicker during a rewind. All tuning values
(swing angles, bob heights, speeds, glow) are exported: select the **TickAnimator**
node in `scenes/player/player.tscn`.

**8. Boxes are CharacterBody3D, not RigidBody3D.** Kinematic boxes move exactly as
told, which makes puzzles predictable and rewinding trivial.

**9. The level select is a 3D map built from data.** `MapWorld` builds one floating
island per world from `GameState.WORLDS`, and one pad per level from
`GameState.LEVELS`, so a new level or world shows up on the map by itself (pad
spots are listed in `MapWorld.PADS`; extra levels get a zig-zag). Each path is a
curve (a quadratic Bézier) sampled every half metre: the same points are used to lay
the tiles and to walk Tick along. Arrow keys are matched to the path's direction **on
screen** (`WorldMap._dir_for`), so "up" works where the path goes up and left/right
always work. The sky is never stored per island: every frame it is mixed between the
two nearest worlds' own Environment files, so walking a bridge turns dusk into noon.
The map is a `Node3D` inside the menu `Control`: it draws into the same window,
behind the 2D overlay, with no SubViewport needed.

**10. Bosses are time-immune, and play order is separate from save order.** A boss
ignores the rewind completely: the pendulum keeps swinging while you rewind and a hit
is never undone (the boss script simply has no `Rewindable`). Only death pauses it,
like everything else. The floor tiles *are* rewindable, so rewinding is how you undo
a hole or a hit from the pendulum.
**And rewinding is how you beat them.** A boss can't be rewound, but what it *does* to
the world can. Each boss undoes your attack, and you rewind its move to land the hit:
the Regulator's gear spits your box out, and rewinding flies the box back against its
teeth; the Sentinel holds its sun, and rewinding drags the sun backwards over its
hour; the Warden swallows the crystal's light, and rewinding to before the swallow
tears the light back out; the Foreman's hammer crushes your crate flat, and rewinding
while the hammer is still down makes the crate spring back and crack it; the Stormcaller
throws *you* off the sky, and rewinding drags you back right through it. The last one,
the Echo, turns the rule around: it's made of rewound time, so rewinding feeds it, and
you beat it by letting time run forward. The final boss, the Keeper of Dawn, does it
too: it turns the clock back, and its hands force a rewind on Tick
(`TimeManager.pull_back`), which unwinds the keys he's winding. In code, each boss checks for its hit *while*
`TimeManager.is_rewinding` (in the other levels, objects mostly sit still then). Boss levels were added after all 30 levels existed,
so they sit at the **end** of `GameState.LEVELS` (old saves stay valid) but are
**played** as the 6th level of their world: `GameState.play_order` gives the real
order, and `next_of` / `prev_of` / `position_of` walk it. `unlocked` counts in play
order, and the save stores the furthest open level by its index (`frontier`), so
adding more bosses later won't shift anyone's progress. Old saves (`unlocked` as a
count) are converted on load.

**11. Gears that really mesh.** `GearTrain` keeps one number, `drive`, and every
gear's angle is `ratio * drive + offset`. Meshing gears roll without slipping, so
`ratio_B = -ratio_A * r_A / r_B` (the minus: they turn opposite ways), and the offset is
picked so a gap of B faces A whenever a tooth of A faces B. Every gear has the same
number of teeth per metre and the same tooth depth, so teeth line up across sizes. All gears of one size share
one mesh, built once by merging a disc, a hub and the teeth with `SurfaceTool`.
`add_chain()` lays gears from a gear towards a list of points and sizes the last two so
the chain ends exactly on the target.

**12. Tick on the title screen is drawn, not rendered.** The title illustration is
flat 2D (`UITitleArt._draw`), so Tick there is the 3D model redrawn as a side view in
the same rounded shapes: white shell, dark visor with one cyan eye, antenna, the
wind-up key on his back, mid-stride towards the right. Parts are drawn back to front
(far arm and leg darker, then the body, then the near limbs). His two after-images use
**solid** colours mixed with the background rather than transparency, because a
see-through silhouette shows a darker spot everywhere two of its parts overlap.

**13. World 1 is a place, not platforms in fog.** Each World 1 level has a
`Scenery` node (`scripts/level/scenery.gd`) that builds a gorge at dawn around it when
the level loads: every block you stand on gets a rock spire down to a river far
below, layered cliffs with pines and two waterfalls line both sides, two rings of
mountains sit on the horizon, and a ruined clock tower stands at the end of the valley,
straight ahead. It's the ruin left by the opening cutscene: a slumped roof, smoke,
cracks zigzagging down its stones, and a cracked face whose two bent hands are stuck,
twitching once a second like a clock that can't move on (they twitch backwards while
you rewind). It reads the level's own
`Geometry` blocks, so moving a platform in the editor moves its spire too. Some rules
keep it out of the game's way:
- it has **no collision**: it's only for looking at;
- above the kill height a spire is **never wider than its block**, so nothing looks like
  a ledge you could land on (below the kill height it may flare out: you'd be dead);
- the cliffs stay at least `CLIFF_GAP` (12 m) sideways from anything you can stand on,
  more than twice your longest jump, so they read as background;
- it casts and receives **no shadows**, so the path keeps the light.

Everything that doesn't move is merged into one mesh with `SurfaceTool`, one colour
per vertex, so the whole landscape costs a couple of draw calls. Each triangle gets its
own normal (flat shading) for a faceted, papercraft look. The mountains and the tower
are unlit and ignore the fog: flat layers, paler the further away they are. The levels
1-5 in `tools/levelgen.py` call `L.scenery(seed)`; change the seed for a different
landscape.

The platforms match: `Scenery._restyle` swaps the level's materials for
`shaders/stone.gdshader`. Grey blocks become mossy flagstones on top and laid stone
blocks on the sides. The flagstones are 1 m squares, so the joints still make the 1 m
grid you judge jumps by. Blue lifts become blue slate with glowing joints and orange
crumbling tiles become cracked sandstone, so the colour code (blue moves, orange
breaks, gold ignores the rewind) is unchanged; gold things keep their gold. The other
blue things follow: a pushable box is one carved slate block with glowing edges (the
shader's `cell_size` set to the box's size, `row_split` 1, so each face is one stone),
a door is a gate of slate blocks with glowing joints, and a pressure plate is a slate
disc in a stone ring that glows when pressed (`PressurePlate.restyle` swaps its idle
and pressed looks). Lifts and
tiles measure the pattern on themselves (`local_space`), or the stones would slide
across them as they move. A crumbling tile's shake and regrow tints go through the
shader's `flash` setting (`CrumblingPlatform._tint`). The cracks fade out in the
distance, where they'd only look like a busy mesh.

**World 2 is a desert canyon at noon** (`theme = "desert"` on the same `Scenery`, set
by `L.scenery(n, theme="desert")` for levels 6-10). Same building blocks, different
choices: the rock comes in stripes `BAND` (3 m) high, always in the same order going
up, and every rock chunk ends exactly on a stripe line (`_chunk_height`), so the
stripes run level across every spire and both canyon walls, as if the canyon were cut
through one stack of rock. Mesa tops step up and down a stripe at a time. Below are
sand dunes instead of a river, sand pours off the rim (the water shader, matte and
sand-coloured) onto cones of sand, cacti and dry shrubs grow on top, flat-topped
buttes line the horizon, and **the Sundial Sentinel's arena stands at the end of the
canyon, closer in every level**: `landmark_distance` (metres from the exit to the
arena's rim) is 150 in 2-1, then 105, 65, 35 and 14 in 2-5, where it's right behind
the exit. It's a model of the real arena (`Scenery._arena`), made to the same
measurements as `SundialSentinel` (dial, rim of 48 blocks, 12 gold plates, column,
bands, cap and glowing eye) on a pillar of the canyon's striped rock, at the height
of the exit, so in 2-B you recognise where you've been heading. Its shadow sweeps
round the dial, and runs backwards while you rewind, like World 1's clock. The canyon
widens around it, and buttes in its direction move behind it so the horizon never
hides it. It has no collision, so it's never closer than 12 m (`CLIFF_GAP`): never
near enough to look like a jump. The platforms become pale sandstone paving with sand blown into
the joints, the blue things turquoise glazed tiles, the orange tiles cracked
terracotta. In 2-B the Sentinel builds the real dial, so its level tells the scenery
how much room the arena takes (`extra_area`), and there's no model.

**Worlds 3 to 6 get their own places too**, each with `L.scenery(n, theme=...)` in
`tools/levelgen.py`. They reuse the same steps (something under each block, walls on
both sides at least `CLIFF_GAP` away, something on the walls, a floor, a far horizon,
drifting lights) with different choices for each:
- **Midnight** (`"night"`): spires of six-sided basalt columns over a still dark lake,
  cliffs with dark pines and clusters of glowing crystals, violet mountains, a sky of
  stars and a big moon (the mountains under it stay low so they don't hide it), and
  fireflies. The paving is blue-grey slate with frost in the joints.
- **Clockwork** (`"machine"`): iron pillars with brass collars standing in a river of
  molten metal, walls of iron plates with brass seams, pipes and chimneys on top, and
  **gears set into the walls that turn with the world's time**: they stop while you're
  dead and spin backwards while you rewind, like World 1's clock. A giant pair of
  meshing gears turns ahead, over a skyline of factories and smoking chimneys. The
  paving is rusty iron plates and brass. Molten metal glows by itself (a new
  `emission_strength` setting in `shaders/water.gdshader`).
- **Skyward** (`"sky"`): no walls and no ground. Every block sits on a small floating
  island of earth and rock that ends in a point, bigger islands with trees float on
  both sides (still `CLIFF_GAP` away), with waterfalls pouring off them into a sea of
  cloud just below the kill height. Cloud banks and far islands make the horizon. The
  paving is pale limestone with grass between the slabs.
- **Eclipse** (`"eclipse"`): twisted obsidian spires, some with a glowing pink rift
  down one face, over a dark sea; black cliffs bristling with glass shards and glowing
  crystals; jagged peaks; and ahead, the eclipse: a black moon in front of a bright
  corona with streamers, circling slightly off centre so the bright rim shifts round
  (backwards while you rewind). Embers drift up. The paving is ash-dusted dark stone.

Things that seem to glow (crystals, rifts) go into a separate mesh drawn **unshaded**:
they show their full colour whatever the light, which at night reads as glowing. The
blue things (lifts, boxes, doors, plates) and orange crumbling tiles keep World 1's
looks in these worlds, so the colour code stays the same everywhere; a theme in
`LOOKS` only lists what it changes. The bottom of the world is always kept at least
14 m below the level's kill height, so even 3-2 Free Fall, where you drop a long way, has room under it.

The boss level (1-B) has the gorge too. Since every World 1 level walks towards the
clock tower, the fight happens inside its ruin: with `open_air` on, `Regulator` builds
only the back wall, the pillars and the beams the pendulum hangs from (no side walls,
windows or ceiling), so the gorge shows all around. Its `Scenery` has
`distant_tower = false`, since you're standing in it.

## The opening cutscene

The first time you press **Play** (nothing played yet), a cutscene of about a minute
tells how the world broke (see `LORE.md`), then starts 1-1. **Esc** or **Enter** skips
it. It's saved as seen (`GameState.intro_seen`), so it plays only once; clearing the
save brings it back.

1. **Inside the Great Clock**: the back of its glowing face, a wall of gears and a
   Keeper at a crank. The narrator says what the clock is for.
2. **One day**: "lately, the nights had been growing longer", and someone turns the
   clock backwards, faster and faster, until the big gear snaps into pieces. The gears, the
   ticking, the shake and the red light all follow one number, `_frenzy`, going from
   0 to 1.
   - *Who* is kept secret: there's nobody in the picture, only the gear turning the
     wrong way (`ClockHall.reverse`). It was the Keeper of Dawn, the final boss (see
     LORE.md, "The break"). An earlier version painted the Keeper black, but the crest on
     its hood gave it away.
3. **Outside**: the clock tower above the World 1 gorge. Its hands spin backwards,
   faster and faster (a negative `Scenery.clock_speed`), while the sky turns dark red
   and a black sun opens behind it (`_darken`, `_build_black_sun`: World 6's own sky
   and eclipse), until the clock blows apart in a flash.
4. **Half a second of white**, while the tower is swapped for the ruin.
5. **The ruined, smoking tower**, the same one you walk towards in World 1. The
   camera glides down into the gorge and stops exactly where level 1-1's camera
   starts, so the cutscene hands over to the game with no jump.

How it's built (`scripts/ui/intro_cutscene.gd`):
- **Everything is made in code** from pieces the game already has. The gears are a real
  `GearTrain` (the bosses' meshing gears). The outside is a real `Scenery` gorge with
  `tower_intact` on, then off. To match 1-1 exactly, `_show_outside()` loads level
  1-1, copies its `Geometry`, its sun, its sky and its `Scenery` settings (same `seed`,
  so the same cliffs, trees and tower), then frees the level. `_level_start_view()`
  works out where 1-1's camera will be from the player's position and facing.
  The ruin itself (cracks via `Scenery._crack()`, twitching hands, smoke) lives in
  `Scenery`, so the cutscene and World 1 can't drift apart.
- **The timeline is one function, `_run()`, that reads like a script**: show this,
  say that, wait. Movements that happen meanwhile (the camera gliding, things
  speeding up) are Tweens started just before a wait. Skipping sets `_done`, and
  `_run()` stops at its next wait.
- **The narration is subtitles in the bottom letterbox bar**, since the game has no
  voice or audio files. The snap and the blast are two new synthesised sounds in
  `Sfx` (`snap`, `boom`).

To change the words or the timing, edit the `_say(...)` lines in `_run()`.

### The Keeper's model

The Keeper in both cutscenes is `assets/characters/Keeper_rigged.glb`: one skinned
mesh on a skeleton (see "The rigged Keeper" below). It started as
`assets/characters/Keeper.glb`, modelled to the reference sheet in `reference/` (front, side and back views in metres,
with Tick for scale). It's made **by code**: `tools/build_keeper.gd` builds every part
from simple shapes (8-sided cones and cylinders, low-poly spheres, outlines pushed out
into slabs) and saves the result as a glTF file, so it also opens in Blender. Rebuild it
after changing the script:
```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tools/build_keeper.gd
```
- **Flat shading:** every triangle gets its own corners and the normal of its own face
  (`_flat_st`), which gives the faceted look of the rest of the game.
- **Parts with pivots**, so code can move them: `ArmL`/`ArmR` (shoulders), `ForearmL`/`R`
  (the inner forearm slides to make the arm longer), `HandL`/`R`, `Head`, `ChestGear`
  and `Pendulum`.
- `tests/keeper_shots.tscn` photographs the Keeper from the front, side and back (like
  the sheet), from three quarters next to Tick, and at the crank in the hall
  (`keeper_crank_*` and close on the hands, `keeper_hands_*`, at four points of the turn).

#### The rigged Keeper

`Keeper_rigged.glb` has a skeleton: Hips, Spine, Chest, Neck, Head, the two arms
(shoulder, upper arm, lower arm, hand, three two-joint fingers), `ChestGear`,
`Pendulum` and four skirt panels. It also has an `Idle` animation (breathing, a head
turn, the skirt), which the hall plays on a loop. Three things move it, in this order
every frame (`ClockHall._build_keeper`):
1. **The animation** (`AnimationPlayer`, "Idle"), faster as the frenzy rises.
2. **`KeeperRig`** (`scripts/ui/keeper_rig.gd`), a `SkeletonModifier3D`: it spins the
   `ChestGear` bone about its own axle, swings the `Pendulum` bone, and bends the
   `Chest` forward. The further the crank handle is, the more it leans in.
3. **A `TwoBoneIK3D`** (inverse kinematics): for each arm we give it the upper arm, lower
   arm and hand bones, a *target* (where the wrist must be) and a *pole* (a point out to
   the side, which says where the elbow points). It works out the two arm rotations so
   the wrist lands on the target.
4. **`KeeperGrip`** (`scripts/ui/keeper_grip.gd`): the IK only places the wrist, and the
   hand would keep pointing wherever the forearm points (straight into the bar). So this
   last modifier turns each hand so its palm faces the bar, and bends the finger joints
   so each finger follows a circle round the bar.

The grip is decided first, the wrist after (`ClockHall._reach`). It's an overhand grip
that stays the same relative to the Keeper all the way round: palms down on top of the
bar, fingers pointing inwards and curling down over it (the bar rolls inside the hands,
like a real crank handle). The knuckles must sit `HOLD_RADIUS` above the bar's centre, so
the wrist target is that far above the bar, and a palm's length back. The finger bends
come from circle geometry: a straight segment of length L between two points of a circle
of radius R spans `2 asin(L / 2R)` of it (`_finger_curls`). `KeeperGrip` also rolls each
forearm about its own length to line up with its hand, so the skinned wrist never wrings.

**Keeping the arms smooth.** The IK can't stretch an arm: if a target is further than the
arm is long (1.56 m), the arm just points straight at it, and when the target comes back
in reach the elbow snaps to a bend. So the Keeper's distance (z = -3.3), the handle's
circle (`CRANK_ARM`, 0.4 m) and the grip points were chosen together so the wrists always
stay 0.8 to 1.43 m from the shoulders, and the body's sideways sway is kept small for the
same reason. Two tools show the motion frame by frame:
- `tests/keeper_arm_log.tscn` prints, for every frame of a turn, each elbow's bend, each
  wrist's bend and roll, how far each wrist is from its target, and how much each bone
  turned since the last frame (a jump shows as a big number). Add `-- fast` for the frenzy.
  ```
  Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/keeper_arm_log.tscn --fixed-fps 30 --quit-after 240
  ```
- `tests/keeper_frames.tscn` films it with Godot's Movie Maker (one PNG per frame), from
  the side, from behind or close on the hands:
  ```
  Godot_v4.7.2-stable_win64_console.exe --path . res://tests/keeper_frames.tscn --write-movie frames/f.png --fixed-fps 30 --quit-after 240 -- side
  ```

Why modifiers and not `set_bone_pose_rotation()` from `_process`? The animation writes
the same bones every frame, and whichever writes last would win. Godot runs skeleton
modifiers *after* the animation, in their order under the `Skeleton3D`, and throws their
changes away afterwards, so they always win and never pile up frame after frame. When
the gear snaps, `ClockHall.snap()` fades the IK's and the grip's `influence` to 0: the
Keeper lets go, and its arms and hands go back to the Idle pose.

`tests/intro_test.tscn` checks that both hands stay on the handle while it turns, and
that no finger joint or fingertip goes into the bar. It
reads the bones on the skeleton's `skeleton_updated` signal, because that's the only
moment the modifiers' pose can be read: after it, Godot puts the animated pose back.

## Tick's story (the second cutscene)

Right after the opening (played or skipped), level 1-1 starts with Tick's own story,
about a minute long, and it ends by handing you the controls without any cut. Esc or
Enter skips it. It doesn't come back when you restart or replay 1-1.

1. **The gorge**: Tick lies in pieces on the first stones, faintly ticking.
2. **A memory** (the opening's hall, faded): the Keeper of Dawn built Tick to look
   after the Great Clock. He had no time of his own, only the key on his back: we see
   the Keeper wind it, at its workbench (`ClockHall.tend`).
3. **The day it broke**: the lamps go out, and a cloaked figure turns the clock
   backwards (Tick never saw who; it's a stand-in, `ClockHall.stranger`). Tick runs to stop it; the big gear snaps, and a splinter of
   the clock's spring flies into his chest. White.
4. **Back in the gorge**: his chest glass sputters orange, then glows blue (the
   splinter: three seconds of time), and his pieces fly back together, the way they
   do when you rewind after dying.
5. **The goal**: low behind Tick, looking up at the ruined tower: the Keepers have
   sealed their hours in gold, and the Keeper of Dawn was never seen again; someone
   has to mend the clock and find out who broke it.
6. **The hand-over**: the camera glides into the player's camera while the letterbox
   bars slide away; the HUD, the timer (from 0:00) and the rewind switch on, and the
   level's first hint appears.

How it's built (`scripts/ui/tick_story.gd`, on top of `LevelCutscene`, below):
- **It runs inside the real level, with the real Tick.** That's what makes the
  hand-over seamless: no scene change, just a camera that ends where the player's
  camera already is. `IntroCutscene._finish()` sets `GameState.tick_story_pending`,
  and `Level._ready()` adds a `TickStory` node when it sees it (and clears it).
- **Tick's pieces** are his real death pieces: `TickAnimator.scatter()` lays them out
  (always the same way, so the camera never misses them), and `TickAnimator.reassemble(time)` flies them back slowly (1.4 s instead of
  the rewind's 0.3 s).
- **The glow is the real rewind meter.** The story sets `TimeManager.meter` to 0 (chest
  dark), then tweens it to full: the chest's glass and clock hands follow it by
  themselves, through the low-meter orange to the normal blue.
- **The memory** is a `ClockHall` (the same class as the opening's hall) built 3000 m
  above the level, where the gorge can't show. While it's on screen the level's sun is
  off and the story camera uses the hall's own Environment, with the colour turned
  down (`adjustment_saturation`) so it reads as a memory. Little Tick there is a
  `MapTick` (the world map's lighter Tick) with his own, dark copy of the glow material.

## Cutscenes inside levels (`LevelCutscene`)

Tick's story, every boss's introduction and every arrival in a new world play
inside their level and share one base class, `scripts/ui/level_cutscene.gd`. A
cutscene only tells its story; the base does the rest:
- **Holding the game still:** `Player.locked` makes Tick ignore the keys and the mouse
  (he still stands and animates); the HUD layers are hidden, `GameState.timer_running`
  is off, and `TimeManager.enabled` is off (no rewind, no recording). `_finish()`
  puts it all back, which is also exactly what skipping (Esc or Enter) does.
- **Walking Tick:** `Player.auto_walk` lets a cutscene walk the real player while he's
  locked. It goes through the normal movement code, so he accelerates, turns and
  animates exactly as when you play.
- **Helpers:** `_say` (a subtitle, awaited), `_wait`, `_fade`, `_dolly` (an eased camera
  move), `_look` and `_hand_over` (the glide into the player's camera).
- **Three methods to override:** `_setup()` builds what the story needs, `_run()` is
  the timeline, `_cleanup()` puts the level back as the game expects it.
- **Skipping safely:** `_say` and `_wait` return false once the cutscene is skipped, so
  every step is written `if not await _say(...): return`. Without that, the rest of
  the timeline would keep running after `_finish()` had already handed over.
- **Which level plays which:** a level entry in `GameState.LEVELS` can have a
  `"story"` (the cutscene's script). `Level._ready()` adds it on a fresh start if
  `GameState.stories_seen` doesn't have it yet; it's remembered (and saved) when it
  ends or is skipped. Clearing the save plays them again. Tests set
  `GameState.play_stories = false` so levels start straight away.

### The Regulator's introduction (World 1's boss)
About 45 seconds. Tick walks into the ruined tower; the clock face; the whole
pendulum; the gold bob sweeping past; a plate and the gears up to the clock; then
back behind Tick as the fight begins. It says what the Regulator is (the Great
Clock's pendulum), why Tick must stop it (it beats out dawn forever, so the morning
can't come), and the fight's three rules (gold ignores the rewind, the gears run to
the plates, jam them).
- **`Regulator.calm`:** while the cutscene plays, the pendulum swings gently and a
  little higher, so it breaks no tiles and hurts no one. `wake()` swings it up to its
  fight swing (still harmless) in the last shot, and the fight starts the moment you
  get the controls: the cutscene replaces the usual 2-second calm start.

### The Night Warden's introduction (World 3's boss)
About 45 seconds: Tick comes into the courtyard; the Warden, close, from below; the
beam sweeping the flagstones from high above; a pillar and its long shadow; a sunset
crystal glowing on its stand; then back behind Tick as the lantern turns his way. It
says who the Warden is (the Keeper of the Night, who keeps everyone asleep so nobody
sees the last night, and who sent the patrols) and shows what the fight is made of (its
light, the pillars' shadows, the sunset).
- **`NightWarden.calm`:** while it plays the beam turns slowly and sees nobody.

### Arriving at High Noon (2-1)
About 40 seconds, and it answers "why am I suddenly in a desert?":
1. Looking up from the sand, the sky is still First Light's. The sky, fog and sun
   blend into High Noon's while the sun climbs overhead (the same colours the world
   map blends between). Then it stops, with one heavy tick.
2. An hour gate (the exit ring) opens where Tick starts, and he steps out of it.
3. A wide view down the canyon, then a telephoto zoom (the camera's `fov` narrowed)
   onto the Sundial Sentinel's arena, 150 m past the exit (`Scenery.landmark_position`).
- The level's own Environment and sun are put back exactly at the end: the cutscene
  works on a copy of the Environment, and saves the sun's transform, colour and energy.

### Every boss has an introduction, every world an arrival
The story between two worlds has two halves: the boss's **introduction** (the first
time its level starts: what it is, what it wants, and what the fight is made of), and
the **arrival** at the next world (the first time its first level starts: what the
boss's defeat changed, and how Tick got here). The fake ending is the "arrival" at the
Keeper of Dawn. The introductions don't explain the controls: the level's hint does,
right after.

- **The Keeper of Dawn's introduction** (`keeper_intro.gd`) is the only one where the
  boss speaks. It says *why* it broke the clock before you fight it, so you wind the
  keys knowing what it means.

- **The other boss introductions** (`sentinel_intro.gd`, `foreman_intro.gd`,
  `stormcaller_intro.gd`, `echo_intro.gd`) follow the Regulator's: about 40 seconds,
  Tick walks in, a few slow shots of the arena with narration, then back behind him
  as the fight starts. Each boss has a **`calm`** switch for it (the Sentinel's sun
  stays at noon, the Foreman's hammer rests, the Stormcaller only circles, the Echo
  doesn't count Tick's steps yet), switched off as you get the controls.
- **The Echo's** shows a stand-in (an `EchoGhost`, the same model) rising out of the
  floor and sinking back: the real Echo only appears once Tick moves.
- **The arrivals at Worlds 3 to 6** (`midnight_arrival.gd` ... `eclipse_arrival.gd`)
  only hold their lines and the world they come from; `world_arrival.gd` stages them
  all the same way, like chapters of one story: under the sky, which blends from the
  last world's into this one's; Tick stepping out of an hour gate; up over the new
  land; then a zoom towards the world's landmark in the sky (the moon, the gears, the
  eclipse), pointing at what's waiting at the end of the world. Clockwork and Eclipse
  also have a **clue** about who broke the clock (`_show_clue`): the crank, then a
  shadow standing at it.
### The memories, and watching cutscenes again
Partway through each world, one level opens with a **memory** (about 15 seconds): Tick
and the Keeper of Dawn, before the clock broke. Each is a small script that overrides
`MemoryScene._remember()`; the hall, the fades and the way back to the level are shared.

The title screen's **Cutscenes** page (`CutsceneList`, shown once you've seen one)
lists the cutscenes you've seen, in story order. Choosing one calls
`GameState.replay(id)`: it plays in its own level or scene, as the first time. Every
cutscene asks `GameState.end_replay()` when it ends; that says "yes, go back to the
page" if it was being watched again. `tests/replay_test.tscn` checks each kind.

The defeats of the Regulator and the Sentinel are filmed with **`BossShot`**
(`scripts/bosses/boss_shot.gd`): it puts Tick somewhere safe, holds the rewind and the
timer, moves the camera, and gives everything back.

After a boss, the **map** grows the bridge to the next island (`MapWorld.play_bridge`):
its stones wait below the clouds and rise one by one, before the padlock opens.

**After the true ending's credits** comes one more short scene (`EndingScene._one_more`).
A press of Esc during the credits jumps to it; another one leaves.

- **`tests/cutscene_shots.tscn`** takes screenshots of any of them (needs a window):
  `-- <folder> [en|fr] [level index ...]`.

## The music

Each world has its own track, each boss plays its world's tune faster and harder, and
the title, the credits and the memories have theirs. There are no audio files: every
track is written as notes in `MusicMaker.TRACKS` (`scripts/audio/music_maker.gd`, whose
top explains how to read them), and built when the game runs.
- **Tick's tune:** nearly every track opens on the same three rising notes (1 3 5), for his
  three seconds. In several, the next bar plays them backwards, like a rewind.
- **The Keeper's lullaby** is what the memories play, on a music box. The last fight is
  the same tune in minor, and once the Keeper lets go, the music box comes back.
- **The Echo's** tune has a second voice one bar late, walking in the first one's steps.
- **`Sfx.wanted_music()`** works out the track from what's on screen. A cutscene can choose
  its own with `Sfx.play_music(self, "memory")`.
- Making a track takes a second or two, so it's done on another thread, and the old music
  goes on until the new one is ready.
- `tests/music_test.tscn` checks the notes (no bar starts on a wrong note), the loudness,
  the loops and which track plays where. Give it a folder (`-- C:/some/folder`) and it
  saves every track there as a `.wav`.

## Medals and hidden shards

**Medals** (`scripts/level/medals.gd`): each level has a bronze, silver and gold time,
shown on the "Level complete" screen and on the map. A medal is worked out from the best
time and never saved, so changing a number in `GOLD_TIMES` changes everyone's medals at
once. The gold times come from each level's length and waits, not from real runs: they
need tuning once people have played.

**Shards** (`scripts/objects/time_shard.gd`): every level but the bosses' hides one shard
of the lost day, 30 in all. Each floats where Tick can leap to but never come back from.
The shard is gold, and gold ignores the rewind, so the way to get one is to jump into the
void, catch it, and rewind: you go back, and it comes with you.
- **It's yours once you stand on solid ground** (0.2 s), and it's saved at once, even if
  you don't finish the level. Die with it, and it's back in its place.
- **Finding them:** a diamond under the clock says the level has one (filled once it's
  yours), and it chimes softly when Tick is within 11 m. Some are beside the path, some
  over a spring, one is behind the tower of 2-3, and three are under the floor.
- **All 30 found:** the key on Tick's back glows gold.
- **Placing one:** `L.shard(position, leap_from)` in `tools/levelgen.py`. `leap_from` is
  the ground to leap from, which only the test uses.
- `tests/shard_test.tscn` plays all 30 with real key presses: leap, catch, steer back and
  fall anyway, rewind, land. It takes level numbers (`-- 1 2 3`), to run it in parts.

## The level editor

It opens once the whole game is beaten: every level finished, bosses included
(`GameState.game_beaten()`). Until then, the title screen shows it greyed out. The
**Level editor** page (`scripts/editor/level_list.gd`) lists your levels with Edit,
Play and Delete (press Delete twice; Undo, or Ctrl+Z, brings back the last one
while you're on the page), plus **New level**.

**Level files.** **Export** saves a level as a `.rwlevel` file in
`Documents\Rewind Runner\Levels` and shows it in the file explorer; **Import level**
(or I) opens Windows' "Open" window to bring one or more back in, each as a new level.
Use them to move levels to another computer, or to hand a level over to be made part
of the game. A `.rwlevel` is plain JSON (open it in Notepad):
`{"game": "Rewind Runner", "format": 1, "level": {...}}`, where `level` is what the
editor saves (`CustomLevels`, top of the file) without this computer's own details
(its id, cleared or not, online or not). Importing checks the file like a download
(`CustomLevels.sanitize`), but keeps a level that has no exit yet. To turn one into a
story level:

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/level_from_file.tscn -- "My level.rwlevel" res://levels/level_38.tscn
```

It builds the scene the same way the editor plays it. Adding it to `GameState.LEVELS`
(its world, place in the order and description) and writing its hint is still done
by hand.

The editor (`scenes/menus/level_editor.tscn`, `scripts/editor/level_editor.gd`):

| Key | What it does |
|---|---|
| Left button | place the chosen thing; for blocks, press on one corner, drag, let go |
| Right button | click: erase what's under the mouse (or X); hold and drag: look around |
| Left button + mouse wheel | while drawing a block: each notch makes it 1 m taller (up) or deeper (down), up to 40 m. It's one block, so one undo removes it. Esc lets go of it |
| WASD | move (hold Space: faster) |
| Shift / Caps Lock | down / up |
| Mouse wheel | move the work plane (the see-through grid) up or down by half a metre |
| G | put the work plane on top of the block under the mouse, to build on it |
| Tab | the next tab: Place → Edit → Custom objects |
| 1 to 0 | pick from the palette (blocks, stone, walls, crumbling tiles, movers, gold lifts, blinking blocks, conveyors, boxes, spikes, springs, sweepers, patrols, checkpoints, the start, the exit) |
| R | turn what you place (movers and patrols travel that way, conveyors run that way); movers can also go up and down, like a lift |
| H | block height: 1, 2, 4 or 8 m |
| Ctrl+Z | undo (deletes too; also the Undo button at the top). It goes by the letter on the key, so it works on AZERTY keyboards |
| T | test the level; quitting it comes back to the editor |
| F | fly back to the start |
| Esc | back to the list |

**Changing the keys.** The **Keys** button at the top opens a page
(`scripts/editor/editor_keys_page.gd`) with every key above that can be changed: flying,
Turn, Block height, Height of block, Erase, Next tab, Back to the start and Test. Click a
key, then press the new one. Giving something a key that's already used swaps the two.
Esc, Ctrl+Z, Ctrl+D, Delete, 1 to 0, the arrows and PgUp / PgDn are fixed. They're input
actions (`Settings.EDITOR_KEYS`), saved apart from the game's keys in `settings.cfg`, so
Shift can go down in the editor and rewind in the game.

**The Edit tab** changes what's already there. Click something to select it (it gets
a gold box); the panel on the left shows where it is and its settings.

| Key | What it does |
|---|---|
| Left button | select; hold and drag to move it (blocks by whole metres, the rest by half metres) |
| Arrow keys | move it along the grid, "up" being away from the camera |
| Hold + mouse wheel | while holding it with the left button, each notch lifts or lowers it half a metre; let go and it stays there |
| PgUp / PgDn | move it up / down half a metre |
| R | turn it (a block swaps its width and depth) |
| Ctrl+D | copy it (the copy appears beside it, selected) |
| X or Delete | delete it |
| Esc | let go of it |

**Selecting several.** Press the left button on empty space and drag a box: everything
whose middle is inside it is selected (each gets a gold box, and the panel says how
many). Ctrl while dragging adds to what's already selected; Ctrl+click adds or takes
out one piece. Then:
- drag any of them to move them all (by whole metres if there's a block among them, so
  blocks stay on the grid), with the wheel lifting them while held;
- the arrow keys, PgUp / PgDn, Ctrl+D (copies them all, beside them) and X work on the
  whole group;
- R turns the whole group a quarter around its middle, each thing's facing turning
  with it.

In code (`level_editor.gd`, "selecting several"), the group is kept as the pieces'
entries themselves, not their numbers in the lists, since numbers change when
something is deleted. In a room, the entries are found again by their ids after
others' changes.

**Custom objects** (the third tab) are groups you keep, to place again in any level:
a staircase, a jump section, a little house. Select the pieces in the Edit tab, press
**Save as custom object** in the panel, and it appears in the Custom objects tab with
a picture. There, pick one: a see-through copy follows the mouse; click to place it, R
to turn it first, the wheel and G for the height (its bottom stands on the work plane).
Right-click erases, as in Place. Below the pictures: its name (type to rename it) and
Delete (press twice; what you already placed stays).

They're saved once for the computer, not in a level: `user://custom_objects.json`
(`CustomObjects`, `scripts/editor/custom_objects.gd`). Each is a little level of its
own (blocks and things, like a level's) whose positions are relative to its
**anchor**: the middle of its bottom, rounded to whole metres. Placing adds where the
anchor goes to every position. Whole metres matter: blocks sit on the metre grid, and
moving them by whole metres, or turning them a quarter around a whole-metre point,
keeps them on it. The start and the exit are never part of one (a level has only one
of each). The file is read through the same checks as a level from the internet
(`CustomLevels.clean_block` / `clean_item`), so a broken or hand-edited file can't make
the editor build something it shouldn't.

The panel has number boxes for its settings: a block's width, depth, height and look;
a mover's distance, trip time, head start (where in its trip it starts) and size; a
blinking block's on and off times; a crumbling tile's fall and come-back times; a
conveyor's speed and length; a sweeper's arm length, speed, starting angle and a tick
box for an arm on both sides; a spring's launch power; a patrol's distance and speed, and whether it **chases you**
when it sees you (on by default; off makes it an old-style patrol that only walks).
What can be set, with each one's range and default, is one table:
`CustomLevels.SETTINGS`. Only what you change is saved, in the item's `"set"`, so a
level made before still loads.

How it works:
- **A level is a small Dictionary saved as JSON** in `user://levels/` (`CustomLevels`,
  `scripts/editor/custom_levels.gd`): its name, its world (sky, light, landscape),
  its blocks (centre, size, material) and its things (type, spot, facing). It's saved
  after every change, so nothing is lost.
- **Playing it builds a real level** (`CustomLevels.build`): the same nodes as the
  game's levels (Level, WorldEnvironment, Sun, Geometry, Objects, Player, Scenery),
  using the game's own objects. `play()` saves that as a scene file
  (`user://custom_level.tscn`) and starts it. A file matters because restarting and
  respawning at a checkpoint reload the current scene from its file.
- **Where "Quit to menu" goes:** `GameState.custom_return` says whether to go back
  into the editor (the button then reads "Back to editor") or to the list. Custom
  levels save no best times.
- **What you see in the editor** are the game's real objects with their processing
  switched off, so they hold still. The view is rebuilt after each change.
- **The palette's pictures** are the real objects too, each drawn once into its own
  little `SubViewport` (a separate screen rendered to a texture, with an empty world of
  its own, a light and an orthographic camera framed on the object), then frozen.
- **Picking what to erase** tests the mouse ray against each block's and thing's box
  (`AABB.intersects_ray`) and takes the nearest hit.
- **Dragging** slides the thing on a flat plane at its own floor height (the mouse ray
  meets that plane), so it keeps its height however the camera is turned. A whole drag
  is one Ctrl+Z.
- Not in the editor yet: doors and plates (a door has to be linked to its plates) and
  hints.

## Community levels (online)

Players can upload their levels and play everyone else's. **Community levels** on the
title screen lists the newest uploads (open to everyone, even before the game is
beaten), with Play and Report. **Upload** is on each row of your own levels.
Setting up the online part is described in **`FIREBASE_SETUP.md`**: a free Firebase
project, about 10 minutes. Until then the online pages say they aren't set up.

- **Accounts:** email and password, plus a name others see (`AccountPage`). A new
  account must open the link in its confirmation email before it can upload.
- **Uploading** needs a level you've **finished in exactly that version**. Finishing
  a test run stores a fingerprint of the level (`CustomLevels.fingerprint`: a code
  made from every block, thing and setting). Any change makes a new fingerprint, so
  the level must be finished again; renaming doesn't count. The uploader's time goes
  up with it.
- **At most 3 uploads in any hour** per account.
- **Where it's enforced:** the security rules (`firebase/firestore.rules`) run on
  Google's servers: confirmed accounts only, your own name only, 3 an hour, only the
  uploader can remove a level. The game also checks first, so it can give a clear
  message. The one thing the server can't check is that a level is possible; that's
  the game's check, so the Report button is the backstop.
- **Downloaded levels are never trusted:** `CustomLevels.sanitize` keeps only what
  the editor itself could make (known objects and materials, settings within their
  ranges, one start and one exit, at most 2000 pieces) before anything is built.
- **How it talks to Firebase:** `Online` (an autoload, `scripts/online/online.gd`)
  uses Firebase's plain web APIs with `HTTPRequest`, so no plugin is needed.
  Signing in gives an ID token (proof of who you are, valid for an hour), which goes
  with every request, and a refresh token, kept in `user://online_session.cfg`, that
  gets a new ID token. An upload is a single "commit": the level and the new entry
  in your upload record, written together or not at all.

### Terms, privacy and deleting an account

The **Privacy Policy** and **Terms of Use** are pages on the game's website
(`docs/privacy.html`, `docs/terms.html`; their addresses are in `OnlineConfig`).
- **Creating an account** needs two ticked boxes: the minimum age (15, or 13 with
  parental consent), and agreeing with both pages, which open in the browser from
  the links. The game records which version was accepted, and when, in
  `consents/{account}` (`Online.record_consent`).
- **When the policies change:** change the date at the top of both pages and
  `OnlineConfig.POLICY_VERSION`. Everyone who accepted an older version is asked
  again on the Account page, and uploading and rooms wait until they accept.
- **Delete my account** (Account page; the password is asked again) removes the
  account, its uploaded levels, its reports and its records (`Online.delete_account`).
  The upload record can only go once the last upload is over an hour old, so
  deleting can't reset the 3-an-hour limit.

### Building together

**Clean-up (no paid plan needed):** closing a room deletes it and all its changes
(`BuildRoom.clean_up`). Each game also remembers the rooms its account was in
(`online_rooms.cfg`) and, when it starts, deletes rooms it hosted but no longer has
open, and any room nobody has used for a day (`Online.clean_rooms`). The rules allow
deleting a room only for its host, or for anyone once its `expires` has passed.

**Build together** (on the Level editor page, or B) lets up to 4 players edit one level
at the same time. The host picks one of their levels and gets a 6-character **room
code** to send to friends; they type it in. Everyone is in the normal editor, with a
panel on the right showing the code and who's in (each player has a colour). What
someone else changes flashes in their colour, with their name. Everyone keeps a copy:
the host's own level is edited in place, and guests get it in their list as it was
when they left. The host can remove players and **Close room**; Esc or Leave room
leaves (it asks once).

- **How the levels stay the same (`BuildRoom`, `scripts/online/room.gd`):** every
  piece (each block and thing, plus "meta" for the name and world) has an id, its
  `pid`. A change is stored in Firestore as "piece X is now ...", carrying the whole
  piece, never "move it 1 m left". Firestore stamps each change with its own clock.
  For each piece, the change with the latest stamp wins, on every screen, whatever
  order changes arrive in ("last writer wins"). So two people moving the same block
  at once both end up seeing the same one of the two moves. One result to know: if
  someone moves a block just after someone else deleted it, the move wins and the
  block comes back.
- **Fetching:** each player asks for new changes every 1.5 s (4 s when nobody has
  changed anything for 30 s). There's no live connection, which keeps it on
  Firebase's free plan. Your own changes show at once and go out in small batches.
- **Joining late:** the host saves a snapshot of the whole level in the room every
  30 seconds (if it changed). Someone joining starts from it, then fetches the
  changes made since.
- **Undo** in a room only takes back your own changes (the room keeps its own undo
  list, of what each piece was before you changed it).
- **Testing** in a room plays a copy of the level, since others keep changing it.
  The clear counts if the level is still exactly that version when you come back.
- **Pieces from others are checked** like downloaded levels (`CustomLevels.clean_block`
  and `clean_item`). Anything the editor couldn't make is ignored.
- **The rules** (`rooms` in `firebase/firestore.rules`): rooms can't be listed, so you
  need the code; only members read a room or its changes; you can only add yourself,
  under your own name, up to 4; only the host saves snapshots, removes players or
  closes the room; each change is signed with your own account and the server's time.

## The levels

There are 6 worlds of 5 levels, each with a boss as its 6th level. Each world has its own sky and light, set by the
`world=` argument in `tools/levelgen.py`. The list of levels and worlds lives in
`GameState.LEVELS` / `WORLDS`. Save data refers to levels by their position in that
list, so add new levels at the end.

**The exit** (`scripts/objects/goal_portal.gd`) is an hour gate on a round base.
- **The base is solid.** Its collision is a convex copy of the base mesh
  (`Mesh.create_convex_shape()`); the base's sides slope at 45 degrees, so Tick walks
  up onto it. The collision is switched off while the portal is hidden, since the
  bosses keep their exit hidden in the arena until they're beaten.
- **Leaving plays a short animation** (`GoalPortal.EXIT_TIME`, 1.2 s). The timer
  stops the moment you touch the ring, so the show never costs you time. Then Tick's
  movement is switched off (`set_physics_process(false)`), so tweens can move him
  freely: he's drawn to the middle, lifted and spun as the ring spins up, and
  vanishes into it in a flash. The "Level complete" screen comes up half a second
  later.

**Between levels, always the map.** A level never leads straight into the next one:
the "Level complete" screen has **Back to the map** (and Retry), nothing else
(`GameState.goto_map`). The map opens on the level you just played. If that run opened
a new level, `GameState.just_unlocked` says which, and the map plays its unlock once
(`WorldMap._play_unlock`, `MapWorld.play_unlock`): the map is built with that level
still locked, then the path to it lights up tile by tile, the padlock shakes and pops
off spinning, and the pad flashes pale with a ring of light. After a boss the new level
is across a bridge, so the camera glides over to watch and comes back. Then Tick walks
there by himself, ready for Enter. Nothing can be pressed meanwhile but Esc (it lasts
under 3 s). For the same reason the levels no longer show the next and previous levels
past their ends: you reach them by the map.

The level select is a world map. Tick walks from spot to spot with the arrow keys
(or WASD), or to a spot you click. Walking past the last level of an island crosses a
bridge of stepping stones to the next one. **Q / E** (or a click on a world tab) jump
straight to a world, **Enter** (or a click on Tick's spot) plays. Locked spots carry a
padlock and block the path. The panel at the bottom left shows the level under Tick.

**World 1, First Light** (blue dusk): learning the basics.

1. **First Steps**: movement, jumping, camera switching, the landing marker, a climb to a high ledge, two moving platforms. Designed in the game's own level editor.
2. **Second Chance**: a long jump, spikes, a moving platform. Rewind undoes falls and deaths.
3. **Crumble**: crumbling platforms. Wait on one for a moving platform; if it breaks, rewind to rebuild it.
4. **Out of Time**: two drop-down puzzles. Push the **gold box** onto a plate, then rewind back up: the box stays and the door opens. Then a **gold door** that rewinding can't close.
5. **Paradox**: enemies behind pillars (easier in third person), tiny pillars (easier in first person), mover + crumble, and a gold-box pit with spikes and an enemy.
6. **Boss: The Regulator** (`level_31`): a square arena of orange tiles under a giant
   clock. A gold pendulum hanging 31 m up skims the floor in the middle of each swing,
   smashing tiles (they grow back after 4 s) and killing you on contact. Its swing plane
   slowly turns; a red line on the floor shows where it will pass. The clock is driven by
   a machine of about 60 gears: a big crown gear behind the clock face drives three
   trains that run down the wall, along beds on the floor and round the wide rim, one
   to each plate. Push a box onto one of the three plates on the grey pedestals: the
   gear bites it for half a second, then **spits it out**, flinging it about 4.5 m back
   into the arena (`PushableBox.launch`: it flies with no friction until it lands).
   Now **rewind**: the box flies back onto the plate, but the gear is gold and keeps
   turning forwards, so the box hits its teeth the wrong way and jams it. The jam runs
   back up its train (each gear stops, jolts and
   turns red), and the stopped gear at the top **grinds** against the still-turning
   crown: it shakes, throws a stream of sparks with a flickering glow and scrapes for as
   long as the crown turns (one hit, shown on the bar at the top). The pendulum speeds up. After three, the defeat plays: the machine runs down and
   ticks backwards, the hands spin back, the pendulum loses its swing and is reeled up,
   the floor rebuilds in a ripple from the centre, and the exit rises out of the floor
   in a flash. It all happens inside a closed clock-tower hall (`Regulator._build_hall`):
   walls just beyond the bob's reach (about 22.9 m), tall windows, lamps, a ceiling
   beam the pendulum hangs from, the door you came in by, and four pillars holding the
   arena up out of a deep shaft. The hall casts no shadows on purpose: the sun is
   outside, so its walls would otherwise darken the whole arena.
   You can't climb onto the rim to dodge the fight: a waist-high railing marks it, and
   an invisible box above it sits on physics layer 5, `player_barrier`. The player
   collides with that layer (its collision mask is 21 = 1 + 4 + 16), but the camera
   (mask 5) and the boxes don't, so the camera never bumps into thin air.
   `tests/boss_shots.tscn` photographs the hall, the machine, a jam, the grinding and
   the defeat. Boss music plays
   during the fight (`boss0` in `MusicMaker`, switched by `Sfx._update_music` whenever a node
   in the "boss" group is alive). On the map the boss is the big red-rimmed spot
   behind 1-5, labelled BOSS.

**World 2, High Noon** (bright and warm): timing.

6. **Rush Hour**: sideways ferries (one out of step with the others), two lifts, a long ride.
7. **Regrowth**: orange tiles that grow back after a few seconds; stepping stones over a spiked floor.
8. **Noon Spire**: a climb up a spiral of steps, a lift, a **gold lift** that rewinding can't bring down, crumbling tiles at the top.
9. **Relay**: doors that need two plates. Room 1: two boxes. Room 2: one box, and you are the second weight.
10. **Sundial**: ferries, a guard, a lift, regrowing tiles, a long ride and a guard at the goal.
**2-B. Boss: The Sundial Sentinel** (`level_32`): you fight on the face of a giant
   sundial. The Sentinel is its gnomon, a 16 m stone column with three gold bands (its
   health) and a gold eye on top that always faces the sun. The fight starts at noon;
   the sun comes down to 30 degrees and starts going round the sky, so the column's
   shadow sweeps round the dial like a clock hand. Every few seconds the sun
   **charges** (a rising hum, harsher and warmer light, the eye blazes) and **flares**:
   everything outside the column's shadow burns. One of the 12 hour plates on the 4 m
   rim glows gold under a beam of light. Ride one of the four lifts up, and be standing
   on that plate when the shadow points at it: "Now rewind!". **Rewind** there: the sun
   goes back with you and the shadow slides back over the plate the wrong way. Dragging
   its sun backwards is what cracks the Sentinel: one hit, a band goes dark, and the sun
   turns faster and flares more often. Each hit shakes the camera and the whole arena,
   and glowing cracks run up the column and across the dial towards that plate.
   The first two hits also **throw you off the
   rim**, back down onto the dial, so you can't just stay up there walking round with
   the shadow: each plate means a lift ride again, while the sun moves on. Tick lands
   on his hands, shakes his head, gets up winding his key, dusts off his chest and
   legs, and straightens up. The fight waits for him (the sun slows to a stop, no
   flares), then **the next phase** starts with a new plate.
   - **The get-up move** is a list of key poses in `TickAnimator.RECOVER_KEYS` (each
     part's rotation, the dip and the squash at a given time). `_recover_pose` blends
     between the two keys around the current time with `smoothstep`, and adds a few
     wiggles on top (the head shake, the brushing and patting hands). It's recorded in
     the rewind snapshots, so rewinding plays it backwards like everything else.
   - `Player.knock_back(vel, time, recover = true)` starts it on landing and takes the
     controls away for its 3.2 s; the player then emits `recovered`. The Sentinel
     waits for that signal (`_intermission_until_up`), or 6 s at most in case it never
     comes (if you rewind to before the throw). After three hits **the sun sets**: it sinks to
   the horizon and the light and sky turn orange, while the column cracks all over,
   shaking harder with each crack, glows white-hot, and **breaks into pieces** that
   tumble onto the dial and crumble away. The lifts glide to a stop (`MovingPlatform.speed_scale`
   is tweened to 0), and the exit rises out of the dial.
   - **Shaking:** `Player.shake_camera(strength, time)` moves the camera's
     `h_offset` / `v_offset` (they slide the picture without moving the camera node,
     so the spring arm and the rewind are untouched). The arena shakes by moving the
     boss node itself, the parent of everything it built (`SundialSentinel.quake`).
     Both fade with the *square* of a "trauma" value that drops from 1 to 0, so the
     shake dies out smoothly.
   - **Cracks branch.** `_grow` draws a crack on a flat 2D sheet: it walks forward in
     short jagged steps, leaning back towards its main direction, and now and then
     splits off a thinner, shorter branch that is grown the same way (recursion, up to
     2 or 3 levels deep). `_lay_cracks` then lays the sheet onto a surface, wrapped
     round the column or flat on the floor, as thin dark slabs with an orange glow,
     each shown when the crack reaches it (it runs at 9 m/s), tapering at the tips.
   - **The pieces** are `RigidBody3D` chunks (rings of blocks, layer by layer, plus the
     cap and the eye): Godot's physics makes them fall and tumble. They sit on physics
     layer 6, `debris`, and only collide with the world, so they never block Tick or
     the exit. Each shrinks away after 2.5 to 3.5 s.
   - **The shadow is a real shadow.** The boss turns the level's `DirectionalLight3D`
     (the sky's sun disc follows it), and Godot's shadow map draws the column's shadow.
     The game's own test is geometry (`SundialSentinel.in_shadow`): the column is a
     plain cylinder, so its shadow is a strip as wide as the column, pointing away from
     the sun, that only covers what is lower than `height - distance * tan(sun angle)`.
     `sentinel_test` checks the two agree by casting rays towards the sun.
   - **Only the column casts a shadow on the dial.** With a low sun, the rim and the
     lifts would throw shadows that look safe but aren't, so they're set not to cast any.
   - **Rewind:** the sun rewinds with you, so the shadow slides back to where it was.
     A `Rewindable` child records only the sun's angle and height (`record_transform`
     off, via `_rewind_capture` / `_rewind_apply`). Hits are never undone and the
     flares keep their rhythm, and after the defeat the sunset can't be rewound.
     Rewinding right after being thrown puts you back up on the rim (the throw is
     yours to undo, the hit isn't): a shortcut that costs rewind meter.
   - **The throw** uses `Player.knock_back(velocity, time)`: it sets your velocity and,
     until you land (at most `time` seconds), turns off steering and jumping, so you
     can't fight your way back onto the rim in mid-air. You land about 7 m from the
     centre. Strength: `THROW_SPEED` and `THROW_UP` in `sundial_sentinel.gd`.
   - The rim can't be jumped onto (a jump reaches 2.2 m), and an invisible wall on layer
     5 stops you falling off its outer edge. `tests/sentinel_shots.tscn` photographs
     noon, the dial from above, a charge, a flare and the sunset.

**World 3, Midnight** (dark violet, moonlight): the hard one.

11. **Night Watch**: a corridor crossed by three patrols, then a plaza of pillars and guards.
12. **Free Fall**: a descent, ledge by ledge, with crumbling tiles and a ferry on the way down.
13. **Golden Gate**: three pit puzzles. The last gold door needs a gold box on one plate and you on the other.
14. **Spike Garden**: weave between spike strips, then ride platforms over a floor of spikes.
15. **Last Second**: crumbling steps, guards, a lift, a **gold ferry**, a gold-door pit and a spike strip.
**3-B. Boss: The Night Warden** (`level_33`, `scripts/bosses/night_warden.gd`): a round
   walled courtyard with six stone pillars. The Warden stands in the middle, a tall
   hooded figure whose head is a lantern of moonlight; its beam (a `SpotLight3D` with
   shadows, plus a faint see-through cone) sweeps round like a lighthouse. In the beam a
   **spotted** meter fills (the beam turns red, Tick glows red) and after about half a
   second you're caught; out of it the meter drains. The pillars cast real shadows in
   the beam to hide in, and right under the lantern is dark. One of three **sunset
   crystals** glows at the edge: walk into it and carry it to the Warden's feet, but
   while you carry it you shine, so the pillars don't hide you. At its feet the Warden
   **swallows** the light, in a half-second shot (`_play_swallow`): the camera cuts to
   a low view up the Warden, Tick is `locked` like in a cutscene, and the crystal rises
   off his head, spinning and shrinking, into the lantern. The lantern and its beam then
   turn sunset orange and turn faster. The 3 s window only starts after the shot.
   **Rewind** to before it swallowed and the light is torn back out (the Warden is gold,
   so it can't go back in time with you to keep it): one hit. Wait more than 3 s (a full
   rewind) and the light is spent, back in its crystal on the stand: go round again. Phase 2: the
   beam is faster and turns back now and then. Phase 3: a second beam on the far side.
   After three crystals the lantern burns gold and goes out, the Warden sinks into the
   ground, the night lifts a little and the exit rises.
   - **Seen or not** (`in_beam`): the angle between "lantern to Tick" and the beam's
     middle line, then a ray from the lantern to Tick (`intersect_ray`, world layer
     only): a pillar in the way means its shadow. The shadow you see is drawn by the
     same light, so the two agree. Tick's chest and feet are both checked.
   - **Rewind:** the beam's angle and the carried crystal rewind with you (rewinding to
     before you picked it up puts it back on its stand); hits are never undone.

### New mechanics (worlds 4-6)

| Object | What it does | And when you rewind |
|---|---|---|
| **Conveyor** (`conveyor.tscn`) | Carries you and boxes the way its arrows point | It keeps rolling; you go back. Its arrows scroll backwards while you rewind |
| **Sweeper** (`spinner.tscn`) | A red bar turning round a hub at knee height. Jump it | Turns back with you. The **gold** one keeps turning |
| **Spring pad** (`bounce_pad.tscn`) | Throws you about 5 m up (`launch_speed` 16) | Nothing to rewind: your own position and speed are |
| **Phase block** (`phase_block.tscn`) | Solid for `on_time`, gone for `off_time`, flickers before it goes | A vanished block comes back. **Gold** blocks keep their rhythm |
| **Clock switch** (`timed_switch.tscn`) | Holds its doors open for `duration` s after you step off | The countdown winds back too, so the race stays fair. With a gold door, it's a puzzle |

How they work, for learning: the conveyor uses a Godot feature: a `StaticBody3D`'s
`constant_linear_velocity` doesn't move the belt, but anything standing on it gets that
velocity added by `move_and_slide()`. That is why a belt must **be** the floor where it
lies, not sit on top of one (`floor_around()` in the generator cuts the hole). The sweeper
and phase block are, like the moving platform, a pure function of one time value `t`, so
rewinding only stores `t`. The clock switch is a `PressurePlate` subclass, so doors
accept it in their `plates` list without any change.

**World 4, Clockwork** (copper evening): conveyors and sweepers.

16. **Conveyor**: a belt with you, one pushing sideways, one against you, a fast one before a gap.
17. **Sweepers**: single and double bars on a wide floor, a fast one on a bridge, three in a row.
18. **Assembly Line**: belts deliver boxes to plates; in room 2 you are the second weight.
19. **Gearbox**: a sweeper riding a belt, a belt against you with a sweeper on it, two sideways belts.
20. **Overtime**: a **gold sweeper**, a box-on-a-belt door, a gold sweeper on a fast belt.

**4-B. Boss: The Foreman** (`level_34`, `scripts/bosses/foreman.gd`): a foundry floor
   over molten metal, with a rail all round. The Foreman, a hulking iron smith with a
   furnace for a chest, holds a giant **gold hammer** over an anvil. A crate drops from a
   chute onto a belt that runs *away* from the anvil: push it up the belt, against it.
   The hammer has a rhythm: it rests, winds up (the anvil's rim glows red), **slams**,
   stays down 1.6 s, then lifts. Tick on the anvil is crushed; a crate is squashed
   flat. When the hammer lifts, the flat crate is gold, it slides away, and a new one
   comes down the chute. But **rewind while the hammer is down**: the crate grows back
   (how flat it is, `PushableBox.squash`, is in its rewind snapshot), the gold hammer
   can't go back with it, and the crate springs up inside the shut press: one hit.
   Each hit makes the slams quicker and the belt faster and starts a **gold sweeper**
   (two in the last phase). Gold doesn't rewind, so after a rewind the sweepers are
   not where they were. After three hits the hammer and the sweepers shatter, and the
   Foreman **falls over**: it sways back, throws up its arms and topples flat on its
   face over its own anvil. The whole foundry shakes, and the exit rises.
   - **The fall** (`_play_fall`) is a shot of its own, from the side, with Tick `locked`.
     The body and arms are hung on a pivot at its toes, and that pivot is tipped over.
     At the camera cut Tick is moved out of the landing spot if he stands there, and
     rewinding is off until the shot ends and then starts with an empty history:
     otherwise you could rewind to a place that is now inside the Foreman.
   - **The hit check** (`_check_sprung`) runs only while rewinding, and only while the
     hammer is down on the crate it crushed (`_crushed`) and that crate is back above
     60 % of its height.
   - **Belt speed** (`PHASES`): 0.8, 1.0 then 1.3 m/s. Tick pushes boxes at 3.2 m/s and
     the belt takes its speed off that, so a belt of 2.5 m/s already can't be beaten.
   - **Lost crates** (`_replace_stuck`): a crate you can't get behind any more (against a
     rail, or past the anvil) breaks up after 2 s and a new one comes.
   - **`foreman_test` plays the whole fight** with key presses only (`_play_fight`), so a
     change that makes it unwinnable fails the test.
   - **Squashing** (`PushableBox.squash`) scales the mesh and the collision box down
     towards the floor, so the crate stays standing on the same spot.

**World 5, Skyward** (high, bright morning): springs and phase blocks.

21. **Spring Step**: bounce up cliffs, over a wall, and onto a pad between spikes.
22. **Blink**: a line of blocks, two out-of-step lanes, a blinking staircase.
23. **Updraft**: bounce onto a block in the air, twice, then a blinking bridge and a last spring.
24. **Flicker Bridge**: **gold** blocks that don't wait, mixed with teal ones you can rewind.
25. **Cloudbreak**: the highest climb, everything from this world.

**5-B. Boss: The Stormcaller** (`level_35`, `scripts/bosses/stormcaller.gd`): a bare floor
   in the sky. The Stormcaller, a storm cloud with a gold mask, circles it with the shards
   of the day it has gathered. A shard floats high above the floor, with springs and
   blinking blocks leading up to it, while **lightning** strikes the floor where Tick
   stands (a red ring shows where, about a second ahead; it never strikes high up).
   Touch the shard and the Stormcaller dives in, snatches it and **hurls Tick off the
   sky**, then stays there for 2.4 s. **Rewind**: Tick flies back along his own path,
   which a trail of blue lights shows, and that path goes through the Stormcaller. It's
   gold, so it can't go back out of the way: one hit. Too slow, and it leaves with the
   shard, which comes back a few seconds later. Each hit gives a longer climb and more
   lightning; the last climb has a **gold** blinking block. After three hits it lets the
   shards go, its clouds turn white, its mask falls, and it drifts apart.
   - **The weapon is Tick himself.** The other bosses are beaten by rewinding a box or a
     light. Here nothing needs to be aimed: the dive happens where Tick was, so his way
     back always passes through it. `_check_rammed` only measures the distance.
   - **The times fit the 3 s history**: the dive and the hold together last 2.95 s, so the
     moment Tick touched the shard can always be reached. Touching a shard also fills the
     rewind meter, and the hold's clock stops while you rewind.
   - **Falling to his death is fine**: death freezes everything, boss included, so there's
     time to rewind from there too.
   - **`_calm_wind`**: letting go of the rewind gives Tick back the speed he had at that
     moment. Right at the hit, that's the speed of being thrown, and he'd fly off again
     after doing everything right. So he gets a small hop onto the block instead.
   - **The climbs** (`CLIMBS`) are data: springs, blocks, stones and the shard's place for
     each phase. `stormcaller_test` climbs all three with key presses only, so a climb
     that can't be done fails the test.

**World 6, Eclipse** (dark crimson): clock switches, then everything.

26. **Countdown**: three clock-switch doors, the last switch up on a step.
27. **Race the Clock**: a fast belt and a spring to beat a switch; a second switch past blinking blocks.
28. **Totality**: sweepers and phase blocks, gold ones at the end.
29. **Penumbra**: the switch is in a pit: press it, rewind up, the **gold door** stays open.
30. **Zero Hour**: belt + sweeper, spring, mixed blocks, a switch, a sideways belt, a gold sweeper.

**6-B. Boss: The Echo** (`level_36`, `scripts/bosses/echo.gd`): a bare floor under the
   black sun. The Echo is a black copy of Tick that **walks exactly where he walked,
   3 seconds later**, jumps included; pink dots show where it's about to go. Touching it
   kills. The gold **switch** makes a beam of daylight fall on the white **ring** a moment
   later: stand on the ring, run to the switch, and the Echo steps onto the ring as the
   light falls. Three phases: one ring; a gold **sweeper** between the ring and the
   switch; then **two Echoes**, 3 and 5 seconds behind, and two rings, where the light only
   counts if it catches both. Each hit slides the moon further off the sun. At the end the
   Echo kneels, the sun comes out, and it turns white and goes up into the morning.
   - **Rewinding feeds it.** A rewind still saves Tick, but the seconds he undid stay as a
     pink **shade** that paces up and down that path for 12 s and kills too (the light burns
     it). At most three at a time.
   - **How it follows** (`_follow`): every physics frame, Tick's place, direction and pose
     are kept in a list (`EchoGhost.moment_of`), and the Echo shows the one from 180 frames
     ago. The list also goes on during a rewind, so later the Echo walks backwards where he
     was dragged back. It copies the pose too: it has no animation of its own.
   - **No unfair deaths:** it only wakes once Tick has moved, can't hurt in its first
     second, and after a rewind it can't hurt until it has been clear of him
     (`EchoGhost.make_harmless`).
   - **The switch's delay** (`fuse` in `PHASES`) goes with how far the ring is: the Echo is
     on the ring at the right time if Tick was there (3 - fuse) seconds before he stepped
     on the switch. So a longer run needs a shorter delay.
   - **`echo_test` plays the whole fight** with key presses only and without rewinding.
   - **Then the fake ending** (`scripts/ui/ending.gd`): the first time you finish the Echo,
     there's no "Level complete" screen. Dawn, "The End", the credits... which jam, tick
     backwards and roll back up, while the sky goes back to the eclipse. On top of the
     Great Clock, far away, the Keeper of Dawn appears in gold, and a beam lifts Tick up
     to it: World 7.

**World 7: The Great Clock** is a secret world with a single level. The map and the
level counts hide it until it opens (`GameState.visible_worlds`), so the fake ending
isn't spoiled.

**7-B. Final boss: The Keeper of Dawn** (`level_37`, `scripts/bosses/keeper.gd`): the
   top of the Great Clock, a clock face lying in the sky before dawn. The Keeper, who
   built Tick and broke the clock to stop the last night, stands on the hub in its gold.
   Tick never hits it: he **winds the clock forward**. Stand on the glowing key's plate
   and the key winds (3 to 4.4 s). The Keeper's **hands** sweep the face backwards; one
   that touches Tick **drags him back 2 seconds** (a forced rewind,
   `TimeManager.pull_back`), and the key unwinds with him. Jump over them. Three keys:
   one hand; a faster hand and a short one; then the short hand turns the other way and
   the Keeper sends **waves** of backward time across the face. Each key wound makes the
   hands jump an hour forward and the sky a little lighter. At the end the hands stop,
   the Keeper's gold fades, the hands tick forward, and the sun comes up.
   - **The keys follow the rewind** (they have a `Rewindable`), so your own rewind
     unwinds them too. A wound key stops recording: it can't be undone.
   - **`pull_back(frames)`** plays the rewind exactly like holding the key (same
     `is_rewinding`, same signals, same `_step_back`), so the screen effect, the sound
     and every object follow it for free. It costs no meter.
   - **The true ending** follows the first time you finish it. It opens on the clock
     top where the fight ended: `ending.gd` copies the level's set and builds the real
     `KeeperOfDawn` on it, at rest (with no player in the scene its fight never
     starts). Its hands tick forward once a second, all the way through the credits.
     First a montage (`clock_restarts.gd`) shows the world starting again: the big gear
     comes back together, and the Regulator, the Foreman, the Sentinel and the Warden,
     no longer gold, go back to work. Each shot is the real boss level, loaded without
     its player and with the boss `calm`; only one is shown at a time. Then the Keeper
     talks to Tick, gives him back the splinter in his chest, and they walk to the edge
     together. "The End" comes up there, and the credits roll beside them to the end.
   - **Skipping the fake ending** takes two presses: the first jumps to the moment the
     credits jam (so nobody skips the twist by accident), the second to the fight.
   - **`dawn_test` plays the whole fight** with key presses only, and checks the forced
     rewind, the keys, both endings and the hidden world.

## Tests

Run from a terminal in the project folder:
```
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/rewind_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/flow_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/levels_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/map_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/mechanics_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/boss_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/sentinel_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/warden_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/foreman_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/stormcaller_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/echo_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/dawn_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/pad_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/patrol_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/intro_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/story_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/replay_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/music_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/shard_test.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/editor_test.tscn
```

`tests/online_test.tscn` tests the community levels against the **Firebase emulators**:
a local copy of Firebase with the same security rules, using a made-up project, with
no account and nothing sent to the internet. It runs from the `firebase` folder:
```
firebase emulators:exec --only auth,firestore --project demo-rewind "<Godot console exe> --headless --path .. res://tests/online_test.tscn"
```
`tests/room_test.tscn` tests building together the same way: six pretend players, each
with their own account (a copy of the `Online` script), changing the level at the same
moment, Undo, joining late, removing a player, closing the room, and everything the
rules must refuse.
`tests/online_shots.tscn` and `tests/room_shots.tscn` take screenshots of the online
pages the same way (`-- <folder>`).
To screenshot every menu (needs a window, so no `--headless`):
```
Godot_v4.7.2-stable_win64_console.exe --path . res://tests/ui_screens.tscn -- C:/some/folder
```
`tests/tick_shots.tscn` works the same way and screenshots Tick in every
animation state (idle, run, jump, fall, low meter, rewind, death, first person), and
`tests/level_overview.tscn` photographs every level from above, from the side (inside
the gorge), from behind the exit looking on, and from the start (add a first and last level index after the folder to
shoot only some), and
`tests/map_shots.tscn` photographs each island, a walk, a bridge and the hop, and
`tests/intro_shots.tscn` photographs the opening cutscene at a dozen moments (add
`story` after the folder to photograph Tick's story instead), and
`tests/story_shots.tscn` plays a level cutscene for Movie Maker to record (exact timing
whatever the machine is doing):
`--path . res://tests/story_shots.tscn --write-movie C:/some/folder/f.png --fixed-fps 4 --quit-after 200 -- 30`
(30 = the Regulator's introduction, 5 = the arrival at High Noon).
`tests/editor_shots.tscn` records the title screen, the level list, the editor and a
test run the same way (`--fixed-fps 2 --quit-after 23`), and `tests/exit_shots.tscn`
records the exit animation.

**Debug save editor:** on the title screen press **F3** (only in debug builds, i.e. when
you run the game from the editor; exported release builds don't have it). It lists
every level with *Open*, *Done* and *Best time* (type `72.4` or `1:12.40`, empty =
not completed), a counter for how many levels are unlocked, and Unlock all /
Complete all / Unlock cutscenes / Reset. **Unlock cutscenes** puts every cutscene on the
title screen's Cutscenes page. It marks them as seen, so they no longer play by
themselves during the levels (Reset brings that back). Changes are saved at once (`scripts/ui/debug_menu.gd`).

**Debug fly mode:** in a level press **F4** (debug builds only) to fly and pass through
walls. WASD flies where the camera looks, up or down included; Space goes up, Ctrl goes
down, and the mouse wheel changes speed (2 to 80 m/s, 12 to start). Nothing can kill
you: spikes, enemies, bosses and falling are all ignored. Press F4 again to land.
It stays on across respawns and restarts until you turn it off.
How it works (`Player.flying` in `scripts/player/player.gd`): a CharacterBody3D only
collides with what its collision **mask** lists, while Areas notice it through its
collision **layer**. Fly mode empties the mask and keeps the layer, so you go through
walls but checkpoints, hints, plates and the exit portal still notice you. A run you
flew in doesn't count: finishing it saves no best time and unlocks nothing (the
level-complete screen says "Not saved"). Rewind still works and drags you back
along the path you flew.

To start over, **Settings > Save data > Clear save** (press twice) deletes
`user://save.cfg`: best times, unlocked levels, and the "intro seen" flag, so the
opening cutscene plays again on the next Play. Settings and key bindings are
kept (they live in `user://settings.cfg`; use Reset to defaults for those).

Tests never write to your save file (`GameState.save_enabled` is turned off).

`rewind_test` checks that player/box/crumble rewind, gold objects don't, the camera
isn't rewound, and death can be undone. `flow_test` measures the jump
(about 5.4 m long, 2.2 m high), level completion and checkpoint respawn. `levels_test`
loads every level and checks the start, the checkpoints and the goal of each, and that
World 1's and World 2's landscapes are there (boss levels too, each with the right
theme), have no collision, its lifts,
tiles, boxes, doors and plates wear its stone, World 2's arena model gets closer
every level, and the tower's clock runs back in a rewind.
`mechanics_test` checks each new object in its level: belts carry you and deliver
boxes to plates, sweepers kill and rewind (gold ones don't), springs reach about 5 m,
phase blocks vanish and come back on rewind, clock switches open a door for a while.
`boss_test` fights The Regulator (it also checks the gear train is built and each
plate jams its branch): the pendulum smashes tiles and kills, rewinding
doesn't turn it back, a box on a plate is spat out (and rewinding before the spit
does nothing), rewinding it back in is a hit that survives a further rewind, and three hits
rebuild the floor, open the exit and bring the world's own music back. `sentinel_test` fights
The Sundial Sentinel: the shadow check agrees with rays to the sun, a flare kills you in
the sun but not in the shadow, rewinding turns the sun back with you, the rim is out of
jumping reach but a lift gets you up, standing on a lit plate in the shadow only asks
you to rewind and the rewind is the hit (the throw waits until you let go), a hit shakes the camera and the arena and cracks it, the first two hits throw you back onto the dial
(even holding a key against it), Tick gets up with no control while the fight waits and
the next phase starts once he's up, the column breaks into chunks that then crumble away, and three hits set the sun and open the exit.
`warden_test` fights The Night Warden: Tick starts hidden, a spot in the beam is seen but
not behind a pillar (unless he carries a crystal), standing in the beam gets him caught
and a rewind undoes it, picking up a crystal (and rewinding to before it), a crystal at its feet swallowed and
torn back out by a rewind (or seeping back to its stand if you wait), three hits with the beam speeding up and then splitting in two, the exit opening, its
introduction, and the editor staying open for players who had opened it.
`pad_test` plays with a pretend controller: every action has its buttons, the keys on
screen follow the device in use, and in a level the left stick walks, A jumps, the right
stick turns the camera and RT rewinds. `levels_test` beats
each boss from code before trying its exit.
`map_test` walks Tick on the world map: locked spots block, bridges cross worlds,
Q / E jump, the arrow keys follow the path, Enter starts the level. Then it
finishes that level: the end screen only offers the map, which opens on that level
with the next one still padlocked, unlocks it (no walking off meanwhile) and walks
Tick there.

## Known bugs and limitations

- **The Regulator is not play-tested by hand.** The test checks every rule, but not
  how hard it is to steer a box past the pendulum. Easy knobs: `PHASES` (swing size,
  speed and turn rate per phase) and `START_DELAY` in `scripts/bosses/regulator.gd`,
  and the tiles' `respawn_time` in `level_31()` of the generator. On the map, the
  boss spot (`MapWorld.BOSS_SPOT`) is free of decorations on islands 1 and 2: when the
  next bosses are added, move the props at the back right of islands 3-6.
- **The Sundial Sentinel is not play-tested by hand either.** Knobs: `PHASES` (sun
  speed, seconds between flares, charge time), `SUN_HEIGHT` (lower = longer shadow)
  and `LEAD_TIME` (how far ahead of the shadow the lit plate is) in
  `scripts/bosses/sundial_sentinel.gd`, and the lifts' `period` in `level_32()`.

- **The Night Warden is not play-tested by hand either.** Knobs, in
  `scripts/bosses/night_warden.gd`: `PHASES` (beam speed, turning back, one or two
  beams), `SEEN_TIME` (how long in the beam before you're caught), `BEAM_ANGLE` (how
  wide the beam is) and `PILLAR_H` (taller pillars = longer shadows).
- **Controllers are tested with pretend input only** (`pad_test`), not a real pad.

- **Levels 16-30 are new and not play-tested by hand.** Every jump was sized against
  the measured reach (5.4 m long, 2.2 m high; a spring adds about 4.9 m of height), all
  checkpoints are safe and every goal works, but the timing of sweepers, blinking
  blocks and clock switches is untested. The tightest spots: the first clock switch
  in **Race the Clock** (you need the fast belt), and the blinking blocks before
  each clock-switch door.
- **The landscapes are checked by screenshots only** (start, side, overview and end of
  each level), not by walking every level. Worlds 3-6's sky things (the moon, the
  eclipse, the big gears) sit about 330 m away: the player camera only sees 400 m, so
  don't push them further. If a cliff ever feels too close, raise
  `CLIFF_GAP` in `scripts/level/scenery.gd`. The closed hall is still there for the
  Regulator: untick `open_air` on its node to get it back.
- Re-running `tools/levelgen.py` rewrites **every** level, 1 to 32. If you edit a level
  in the editor, don't run the generator again (or remove that level from its list).

- **World map:** clicking a spot is checked by eye only (the test drives the map from
  code). On the High Noon island the bright sky makes the grey captions at the top
  right a little faint. Decorations are placed by hand, so if you move a pad in
  `MapWorld.PADS`, check it doesn't land on a lamp or a crate.

- **Levels 6-15 are new and not play-tested by hand.** They load, every checkpoint
  is safe and every goal works, and every jump is kept well inside the player's
  reach, but their difficulty is untested.
- **Not fully play-tested by hand.** Every scene loads and runs without errors, the
  tests pass, and I checked screenshots. But nobody has played all five levels
  start to finish, so some jumps or puzzles may be harder (or easier) than intended.
  The tightest spots are the level 3 "wait for the moving platform" tile, the level 4
  first drop puzzle (you need about 2 of your 3 seconds) and the enemy in the
  level 5 pit.
- If you rewind into the spot where a **gold box** now sits, the player can overlap
  it and get pushed out sideways.
- **Doors** don't crush or kill. A door closing on you can push you around or trap you
  (press R to go back to the last checkpoint).
- **Patrols chase you when they see you** (`scripts/objects/enemy.gd`). Walking
  their line, they look ahead: Tick within 8 m, roughly at their height, inside a cone
  65 degrees each side of where they face, with nothing solid in between (a ray from
  their eyes to his chest). Closer than 2.2 m they notice him from any side. Then a
  "!" pops up, and after a short pause they run at him at 4.6 m/s (Tick runs at 7, so
  you can get away). They never step into a wall or off a ledge (two short rays: one
  ahead, one down). After 2 s without seeing him, or 12 m from where they left their
  route, a "?" shows and they walk back and carry on. It's a small *state machine*:
  `PATROL`, `ALERT`, `CHASE`, `RETURN`, one at a time. The state and timers are in the
  rewind snapshots, so a chase plays backwards. `patrol_test` checks all of it in a
  small arena.
- **Sneaking** (hold C, or LT on a controller; `Player.sneaking`): Tick crouches and walks
  at half speed, and patrols only notice him within 2.4 m in front and 1.2 m from the side
  or behind (touching one is 1.05 m). Jumping gives him away, and once a patrol is after
  him, sneaking doesn't help: he has to get out of sight. C and not Ctrl, because sneaking
  and then rewinding would press Ctrl + Shift, which switches the keyboard layout in
  Windows. `patrol_test` sneaks through 3-1's corridor with key presses only.
- **Hints can name a key**: `{sneak}` in a hint's text is replaced by the key that action
  has when the hint shows (`GameUI._show_hint`), so it's right after rebinding and on a
  controller. Any action in `Settings.DEFAULT_KEYS` works.
- Level 3 crumbling challenges are mostly about timing (rewind = retry). There is no
  "use the same crumbling platform twice" puzzle.
- In first person you see only Tick's right arm (a copy attached to the camera)
  and its shadow. The arm is drawn in the world, so it can poke into a wall you stand against.
- The takeoff squash starts on the first frame in the air, not before: delaying the
  jump for an anticipation pose would make the controls feel late.
- The landing marker is a `Decal`, which needs the Forward+ or Mobile renderer
  (the default). It won't show with the Compatibility renderer.
- **R** sends you back to the last checkpoint (or the start, if you haven't reached one) and
  the timer keeps running. **U** restarts the whole level and resets the timer.
- The level editor needs a mouse and keyboard. Everything else also works with a
  gamepad.
- UI fonts come from Windows (Bahnschrift, Segoe UI). On other systems Godot falls
  back to similar fonts, so the menus can look slightly different.
- Rewind is frame-based (180 physics frames). This is fine because physics always
  runs at a fixed 60 Hz, even if rendering is slower.
