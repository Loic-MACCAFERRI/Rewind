class_name Scenery
extends Node3D
## The landscape around a level, in one of six themes (`theme`), one per world:
##
## "gorge", World 1 ("First Light"): a misty gorge at dawn.
##   - every block you can stand on sits on a rock spire rising out of a river
##   - layered cliffs run along both sides, with pine forests and waterfalls
##   - two rows of mountains on the horizon, and a ruined clock tower at the end
##     of the valley whose hands turn backwards while you rewind
##   - the level's own platforms are restyled to match (see _restyle): mossy
##     flagstones, blue slate lifts with glowing joints, cracked sandstone tiles
##
## "desert", World 2 ("High Noon"): a sandstone canyon at midday.
##   - spires and canyon walls of striped rock (the stripes are level all along
##     the canyon, like real rock layers), rising out of sand dunes
##   - cacti and dry shrubs on top, sand pouring off the rim instead of water
##   - flat-topped buttes on the horizon, and the Sundial Sentinel's arena at the
##     end of the canyon, closer in every level (`landmark_distance`): far away in
##     2-1, right in front of you at the end of 2-5. Its shadow sweeps round
##     the dial, backwards while you rewind
##   - pale sandstone paving with sand in the joints, turquoise glazed tiles for
##     the blue things, cracked terracotta for the crumbling ones
##
## "night", World 3 ("Midnight"): a basalt valley under the moon.
##   - spires of six-sided basalt columns over a still, dark lake
##   - cliffs topped with dark pines and clusters of glowing crystals
##   - violet mountains, a big moon and a sky full of stars; fireflies
##
## "machine", World 4 ("Clockwork"): inside a giant machine at dusk.
##   - iron pillars with brass collars, standing in a river of molten metal
##   - walls of iron plates with huge gears set into them, turning with the
##     world's time (backwards while you rewind); pipes and chimneys on top
##   - a skyline of factories and smokestacks, and a giant pair of gears ahead
##
## "sky", World 5 ("Skyward"): floating islands above the clouds.
##   - every block sits on a small floating island of earth and rock
##   - no walls: bigger islands with trees float on both sides, waterfalls
##     pouring off them into the sea of cloud below
##   - banks of cloud and far-off islands on the horizon
##
## "eclipse", World 6 ("Eclipse"): obsidian under a blacked-out sun.
##   - twisted obsidian spires with glowing pink rifts, over a dark sea
##   - black cliffs bristling with glassy shards and glowing crystals
##   - jagged peaks, and the eclipse ahead: a black moon slowly sliding across
##     the sun's corona, back again while you rewind; embers rising
##
## Everything is built here, in code, when the level loads (no models or
## textures), from the level's own blocks: move a platform in the editor and
## its spire moves with it. Put this node LAST in the level, after Geometry and
## Objects, so it can read them.
##
## Design rules, so the scenery never gets in the way of the game:
##   - Nothing here has collision. It is only something to look at.
##   - Above the kill height a spire is never wider than the block on top of it,
##     so nothing can be mistaken for a ledge you could land on.
##   - The cliffs stay at least CLIFF_GAP metres away (sideways) from anything
##     you can stand on: far beyond a jump, so they read as "background".
##   - The scenery casts no shadows (the path keeps the dawn light) and gets
##     none (see _material).
##
## Performance: everything that doesn't move is merged into one mesh (a few
## draw calls for the whole landscape), with one colour per vertex instead of
## lots of materials. Faces are flat-shaded for a low-poly, papercraft look.

@export_enum("gorge", "desert", "night", "machine", "sky", "eclipse") var theme := "gorge"   ## which landscape (see above)
@export var seed := 1                ## same seed = same landscape every time
## Height of the river (or sand, lake, molten metal, clouds) at the bottom.
## Always kept at least 14 m below the level's kill height (see _ready).
@export var river_y := -34.0
## The landmark at the end of the valley (the clock tower, or the Sentinel's
## arena). Off in the boss levels: there you're in it.
@export var distant_tower := true
## Desert only: how far beyond the exit the Sentinel's arena stands (metres from
## the exit to the near edge of its rim). Each World 2 level sets it smaller, so
## the arena comes closer level by level. Keep it at least CLIFF_GAP: the model
## has no collision, so it must never look close enough to jump onto.
@export var landmark_distance := 150.0
## Extra room to keep clear, for an arena the level doesn't build out of blocks
## (the Sundial Sentinel builds its own): the cliffs stay CLIFF_GAP beyond it.
@export var extra_area := AABB()
## The clock tower whole, before the Great Clock broke (only the opening
## cutscene shows it like that; in the game it's a ruin).
@export var tower_intact := false

## How fast the landmark's clock runs: 1 = the world's time. The opening
## cutscene winds it up until the tower blows apart.
var clock_speed := 1.0
## Where the clock tower stands (its foot), once built: for the cutscene's camera.
var tower_position := Vector3.INF
## Where the Sundial Sentinel's arena model stands (the middle of its dial),
## in the desert: for the cutscene's camera. INF elsewhere.
var landmark_position := Vector3.INF

## The neighbouring levels, shown past each end (see _previews): how far
## beyond this level's ends they begin, and how much of them is shown. The gap
## is wider than CLIFF_GAP, so it never looks close enough to jump to.
const PREVIEW_GAP := 14.0
const PREVIEW_LENGTH := 22.0

## Closest a cliff face gets, sideways, to anything you can stand on. Your
## longest jump is about 5.4 m, so 12 m is clearly out of reach.
const CLIFF_GAP := 12.0

# Palette: cool dawn stone and dark pines, so the warm "first light" accents
# (the clock face, the floating motes) stand out.
const ROCK := [Color(0.30, 0.33, 0.42), Color(0.27, 0.30, 0.39), Color(0.34, 0.36, 0.45), Color(0.24, 0.27, 0.36)]
const SUNLIT_ROCK := Color(0.5, 0.47, 0.55)    # rock high up, where the first light hits it
const GRASS := Color(0.2, 0.31, 0.3)
const PINE := [Color(0.13, 0.24, 0.25), Color(0.16, 0.28, 0.28), Color(0.11, 0.21, 0.23)]
const BARK := Color(0.26, 0.21, 0.23)
const SNOW := Color(0.6, 0.6, 0.72)
const FAR_RIDGE := Color(0.36, 0.41, 0.58)    # only a bit darker than the sky's horizon
const NEAR_RIDGE := Color(0.29, 0.33, 0.49)
const TOWER := Color(0.21, 0.24, 0.37)
const DAWN := Color(1.0, 0.8, 0.52)           # warm light: the clock face, the motes

# Desert palette. The rock comes in stripes, BAND metres high, always in this
# order going up, so every spire and wall shows the same layers at the same
# heights (that's what makes it read as one canyon cut through rock).
const BAND := 3.0
const STRIPES := [Color(0.74, 0.46, 0.33), Color(0.85, 0.66, 0.48), Color(0.68, 0.4, 0.3),
		Color(0.9, 0.77, 0.6), Color(0.78, 0.53, 0.38), Color(0.63, 0.37, 0.28)]
const SAND := Color(0.88, 0.73, 0.53)
const SAND_DARK := Color(0.8, 0.62, 0.44)
const CACTUS := Color(0.4, 0.53, 0.37)
const SHRUB := Color(0.55, 0.53, 0.34)
const FAR_BUTTE := Color(0.82, 0.74, 0.66)    # just warmer than the noon sky's horizon
const NEAR_BUTTE := Color(0.74, 0.58, 0.48)
const GOLD := Color(1.0, 0.82, 0.42)
# The Sentinel's arena, measured like the real one (SundialSentinel's
# DIAL_R, RIM_OUT, RIM_TOP, PLATE_R, COLUMN_R, SHAFT_H, COLUMN_H, BAND_HEIGHTS),
# so in 2-B you recognise the place you've been walking towards.
const ARENA_STONE := [Color(0.8, 0.72, 0.58), Color(0.74, 0.66, 0.53)]
const ARENA_DIAL := Color(0.86, 0.8, 0.68)
const ARENA_PLATE := Color(0.85, 0.68, 0.32)
const COLUMN_STONE := Color(0.78, 0.7, 0.56)

# Midnight: cold basalt, moonlit from above; the crystals and fireflies are the
# only bright things (they're drawn unshaded, so they seem to glow).
const NIGHT_ROCK := [Color(0.2, 0.2, 0.31), Color(0.17, 0.17, 0.27), Color(0.23, 0.22, 0.34), Color(0.15, 0.15, 0.24)]
const MOONLIT_ROCK := Color(0.42, 0.44, 0.62)
const NIGHT_GRASS := Color(0.13, 0.16, 0.25)
const NIGHT_PINE := [Color(0.08, 0.1, 0.18), Color(0.1, 0.12, 0.2), Color(0.07, 0.09, 0.16)]
const NIGHT_BARK := Color(0.14, 0.11, 0.16)
const CRYSTAL := [Color(0.62, 0.5, 1.0), Color(0.45, 0.7, 1.0), Color(0.8, 0.6, 1.0)]
const NIGHT_FAR := Color(0.12, 0.09, 0.23)       # a little darker than the violet horizon
const NIGHT_NEAR := Color(0.1, 0.075, 0.2)
const MOON := Color(0.93, 0.92, 1.0)
const FIREFLY := Color(0.8, 1.0, 0.55)

# Clockwork: dark iron, brass and copper, lit orange from below by molten metal.
const IRON := [Color(0.3, 0.27, 0.26), Color(0.26, 0.24, 0.24), Color(0.34, 0.3, 0.28), Color(0.23, 0.21, 0.21)]
const BRASS := Color(0.72, 0.55, 0.3)
const COPPER := Color(0.66, 0.4, 0.27)
const FACTORY_FAR := Color(0.45, 0.27, 0.19)
const FACTORY_NEAR := Color(0.3, 0.18, 0.14)
const SPARK := Color(1.0, 0.7, 0.35)

# Skyward: pale rock and bright meadows over white cloud.
const SKY_ROCK := [Color(0.56, 0.6, 0.63), Color(0.5, 0.55, 0.6), Color(0.61, 0.64, 0.66)]
const EARTH := Color(0.5, 0.38, 0.28)
const MEADOW := Color(0.45, 0.66, 0.38)
const LEAVES := [Color(0.35, 0.58, 0.34), Color(0.42, 0.64, 0.36), Color(0.3, 0.52, 0.32)]
const CLOUD := Color(0.97, 0.98, 1.0)
const CLOUD_SHADE := Color(0.84, 0.9, 0.94)
const BANK_FAR := Color(0.92, 0.97, 0.96)        # a little brighter than the pale horizon
const BANK_NEAR := Color(0.98, 1.0, 1.0)
const FAR_ISLAND := Color(0.62, 0.76, 0.8)

# Eclipse: near-black obsidian, with glowing pink rifts.
const OBSIDIAN := [Color(0.12, 0.08, 0.11), Color(0.15, 0.09, 0.13), Color(0.1, 0.07, 0.1), Color(0.17, 0.1, 0.14)]
const EMBER_ROCK := Color(0.42, 0.13, 0.19)     # rock high up, lit red by the corona
const ASH := Color(0.22, 0.17, 0.2)
const RIFT := [Color(1.0, 0.35, 0.6), Color(1.0, 0.5, 0.7), Color(0.9, 0.3, 0.8)]
const ECLIPSE_FAR := Color(0.28, 0.05, 0.1)
const ECLIPSE_NEAR := Color(0.16, 0.03, 0.07)
const EMBER := Color(1.0, 0.45, 0.6)

const STONE_SHADER := preload("res://shaders/stone.gdshader")
const MAT_INTERACTIVE := preload("res://materials/interactive.tres")
## The looks of the level's own blocks, by the material they had: what each
## colour means is kept (blue moves, orange crumbles), only the material is the
## gorge's. Keys are shader settings of shaders/stone.gdshader.
const LOOKS := {"gorge": {
	"ground.tres": {"stone": Color(0.46, 0.46, 0.52), "joint": Color(0.3, 0.3, 0.36), "moss_amount": 0.6},
	"ground_alt.tres": {"stone": Color(0.56, 0.51, 0.55), "joint": Color(0.36, 0.32, 0.37), "moss_amount": 0.4},
	"wall.tres": {"stone": Color(0.34, 0.36, 0.44), "joint": Color(0.17, 0.18, 0.24), "moss_amount": 0.2},
	# Blue slate whose joints glow blue: still "the blue ones move".
	"mover": {"stone": Color(0.28, 0.45, 0.72), "joint": Color(0.1, 0.25, 0.5), "variation": 0.08,
			"glow": Color(0.3, 0.65, 1.0), "glow_energy": 2.2, "roughness_value": 0.6},
	# Pushable boxes: one carved slate block, its edges glowing. Doors: a gate
	# of slate blocks with glowing joints. Plates: a slate disc in a stone ring,
	# that lights up when pressed.
	"box": {"stone": Color(0.28, 0.45, 0.72), "joint": Color(0.1, 0.25, 0.5), "variation": 0.0,
			"glow": Color(0.3, 0.65, 1.0), "glow_energy": 2.2, "roughness_value": 0.6, "row_split": 1.0},
	"door": {"stone": Color(0.26, 0.42, 0.68), "joint": Color(0.1, 0.25, 0.5), "variation": 0.1,
			"glow": Color(0.3, 0.65, 1.0), "glow_energy": 1.8, "roughness_value": 0.6},
	"plate": {"stone": Color(0.28, 0.45, 0.72), "joint": Color(0.1, 0.25, 0.5), "variation": 0.0,
			"glow": Color(0.3, 0.65, 1.0), "roughness_value": 0.6, "cell_size": 4.0},
	"plate_lit": {"stone": Color(0.45, 0.7, 1.0), "joint": Color(0.1, 0.25, 0.5), "variation": 0.0,
			"glow": Color(0.3, 0.65, 1.0), "self_glow": 0.9, "roughness_value": 0.5, "cell_size": 4.0},
	"plate_ring": {"stone": Color(0.5, 0.47, 0.52), "joint": Color(0.3, 0.28, 0.33), "cell_size": 4.0},
	# Orange sandstone, cracked all over: it looks ready to give way.
	"crumble": {"stone": Color(0.76, 0.47, 0.28), "joint": Color(0.38, 0.2, 0.12), "variation": 0.1,
			"cracks": 1.0},
}, "desert": {
	# Pale sandstone paving; the "moss" setting here is sand blown into the joints.
	"ground.tres": {"stone": Color(0.82, 0.72, 0.57), "joint": Color(0.6, 0.49, 0.37),
			"moss": Color(0.92, 0.8, 0.6), "moss_amount": 0.55},
	"ground_alt.tres": {"stone": Color(0.85, 0.67, 0.58), "joint": Color(0.6, 0.45, 0.38),
			"moss": Color(0.92, 0.8, 0.6), "moss_amount": 0.4},
	"wall.tres": {"stone": Color(0.66, 0.47, 0.37), "joint": Color(0.42, 0.28, 0.21),
			"moss": Color(0.9, 0.76, 0.56), "moss_amount": 0.3},
	# Turquoise glazed tiles, shiny, with glowing joints: still blue = it moves.
	"mover": {"stone": Color(0.2, 0.52, 0.74), "joint": Color(0.06, 0.24, 0.4), "variation": 0.08,
			"glow": Color(0.3, 0.8, 1.0), "glow_energy": 2.0, "roughness_value": 0.3},
	"box": {"stone": Color(0.2, 0.52, 0.74), "joint": Color(0.06, 0.24, 0.4), "variation": 0.0,
			"glow": Color(0.3, 0.8, 1.0), "glow_energy": 2.0, "roughness_value": 0.3, "row_split": 1.0},
	"door": {"stone": Color(0.18, 0.48, 0.7), "joint": Color(0.06, 0.24, 0.4), "variation": 0.1,
			"glow": Color(0.3, 0.8, 1.0), "glow_energy": 1.6, "roughness_value": 0.3},
	"plate": {"stone": Color(0.2, 0.52, 0.74), "joint": Color(0.06, 0.24, 0.4), "variation": 0.0,
			"glow": Color(0.3, 0.8, 1.0), "roughness_value": 0.3, "cell_size": 4.0},
	"plate_lit": {"stone": Color(0.45, 0.82, 1.0), "joint": Color(0.06, 0.24, 0.4), "variation": 0.0,
			"glow": Color(0.3, 0.8, 1.0), "self_glow": 0.9, "roughness_value": 0.3, "cell_size": 4.0},
	"plate_ring": {"stone": Color(0.78, 0.64, 0.5), "joint": Color(0.55, 0.43, 0.32), "cell_size": 4.0},
	# Sun-baked terracotta, cracked all over: still orange = it gives way.
	"crumble": {"stone": Color(0.84, 0.43, 0.23), "joint": Color(0.42, 0.18, 0.1), "variation": 0.1,
			"cracks": 1.0},
},
# The other worlds only change the stone. The blue (moving) things and orange
# (crumbling) ones keep World 1's looks unless listed (see _restyle).
"night": {
	# Blue-grey slate, silvered with frost (the "moss" setting) in the moonlight.
	"ground.tres": {"stone": Color(0.38, 0.4, 0.52), "joint": Color(0.2, 0.21, 0.3),
			"moss": Color(0.6, 0.66, 0.82), "moss_amount": 0.45},
	"ground_alt.tres": {"stone": Color(0.44, 0.4, 0.54), "joint": Color(0.24, 0.21, 0.3),
			"moss": Color(0.6, 0.66, 0.82), "moss_amount": 0.3},
	"wall.tres": {"stone": Color(0.24, 0.25, 0.36), "joint": Color(0.12, 0.12, 0.2),
			"moss": Color(0.6, 0.66, 0.82), "moss_amount": 0.15},
	"plate_ring": {"stone": Color(0.4, 0.4, 0.5), "joint": Color(0.24, 0.24, 0.32), "cell_size": 4.0},
}, "machine": {
	# Riveted iron plates, rusting (the "moss" is rust), and polished brass.
	"ground.tres": {"stone": Color(0.45, 0.42, 0.4), "joint": Color(0.2, 0.18, 0.17),
			"moss": Color(0.55, 0.3, 0.17), "moss_amount": 0.45, "roughness_value": 0.6},
	"ground_alt.tres": {"stone": Color(0.66, 0.52, 0.32), "joint": Color(0.35, 0.25, 0.14),
			"moss": Color(0.55, 0.3, 0.17), "moss_amount": 0.2, "roughness_value": 0.45},
	"wall.tres": {"stone": Color(0.3, 0.28, 0.27), "joint": Color(0.14, 0.13, 0.13), "roughness_value": 0.6},
	"crumble": {"stone": Color(0.78, 0.42, 0.2), "joint": Color(0.36, 0.17, 0.08), "variation": 0.1,
			"cracks": 1.0},
	"plate_ring": {"stone": Color(0.62, 0.5, 0.32), "joint": Color(0.35, 0.25, 0.14), "cell_size": 4.0},
}, "sky": {
	# Bright limestone with grass growing between the slabs.
	"ground.tres": {"stone": Color(0.82, 0.82, 0.78), "joint": Color(0.6, 0.6, 0.56),
			"moss": Color(0.46, 0.68, 0.36), "moss_amount": 0.65},
	"ground_alt.tres": {"stone": Color(0.88, 0.84, 0.76), "joint": Color(0.64, 0.6, 0.52),
			"moss": Color(0.46, 0.68, 0.36), "moss_amount": 0.4},
	"wall.tres": {"stone": Color(0.66, 0.68, 0.68), "joint": Color(0.46, 0.48, 0.5),
			"moss": Color(0.46, 0.68, 0.36), "moss_amount": 0.3},
	"crumble": {"stone": Color(0.86, 0.5, 0.3), "joint": Color(0.45, 0.22, 0.12), "variation": 0.1,
			"cracks": 1.0},
	"plate_ring": {"stone": Color(0.8, 0.8, 0.76), "joint": Color(0.6, 0.6, 0.56), "cell_size": 4.0},
}, "eclipse": {
	# Dark volcanic stone dusted with ash.
	"ground.tres": {"stone": Color(0.34, 0.29, 0.33), "joint": Color(0.13, 0.09, 0.12),
			"moss": Color(0.5, 0.46, 0.5), "moss_amount": 0.3},
	"ground_alt.tres": {"stone": Color(0.42, 0.27, 0.3), "joint": Color(0.18, 0.09, 0.11),
			"moss": Color(0.5, 0.46, 0.5), "moss_amount": 0.2},
	"wall.tres": {"stone": Color(0.2, 0.16, 0.19), "joint": Color(0.08, 0.05, 0.07)},
	"plate_ring": {"stone": Color(0.36, 0.3, 0.34), "joint": Color(0.16, 0.12, 0.15), "cell_size": 4.0},
}}

var _rnd := RandomNumberGenerator.new()
var _prims := {}            # shape name -> [vertices, indices], built once
var _kill_y := -20.0
var _spinners: Array = []  # [node, seconds per lap]: the clock hands, the sun's rays
var _clock := 0.0           # seconds shown by the landmark's clock (or sun)
var _landmark := Vector3.INF   # where the Sentinel's arena model stands (desert), if any
var _glow: SurfaceTool        # things that seem to shine (crystals, rifts): drawn unshaded
var _glow_used := false
var _sky_dir := Vector3.ZERO  # where the moon (or the eclipse) hangs: mountains stay low there


func _ready() -> void:
	_rnd.seed = seed
	var level := get_parent()
	if level.get("kill_y") != null:
		_kill_y = level.kill_y
	# The bottom of the world must lie well below where you die (3-2, Free Fall,
	# goes a long way down). Above the clouds they sit closer, to be seen.
	river_y = minf(river_y, _kill_y - 14.0)
	if theme == "sky":
		river_y = _kill_y - 10.0
	_previews(level)                      # before reading the blocks: the canyon makes room for them
	var blocks := _blocks(level)
	var area := _bounds(blocks, level)
	if area.size == Vector3.ZERO:
		return                               # nothing to build around
	_restyle(level)
	_glow = _surface()

	# Near landscape: lit by the sun, faded by the fog like the level.
	var land := _surface()
	_spires(land, blocks)
	# The canyon runs on to the arena and around it (so it widens if needed).
	var canyon := area
	if theme == "desert" and distant_tower:
		var arena := _arena(land, level, area)
		canyon = area.merge(arena)
	# Walls on both sides (or, above the clouds, islands). `faces` says where
	# their edges are, for the waterfalls and the gears.
	var faces := _sky_islands(land, area) if theme == "sky" else _cliffs(land, canyon)
	match theme:
		"desert":
			_dunes(land, area)
		"sky":
			_cloud_puffs(land, area)
		"machine":
			pass                             # nothing pokes out of molten metal
		_:
			_boulders(land, area)
	_add("Land", land, _material(false))
	if _glow_used:
		_add("Glow", _glow, _glow_material())

	# The horizon: flat colours with no fog, layered like paper cut-outs.
	var far := _surface()
	_horizon(far, area)
	_add("Horizon", far, _material(true))

	_floor(area)
	if theme != "eclipse":
		_waterfalls(faces, area)
	if theme == "machine":
		_gears(faces, area)
	_motes(area)


func _process(delta: float) -> void:
	# The landmark keeps the world's time: it stops while you're dead and
	# runs backwards, fast, while you rewind.
	var speed := 1.0
	if TimeManager.is_rewinding:
		speed = -8.0
	elif TimeManager.is_frozen:
		speed = 0.0
	_clock += delta * speed * clock_speed
	# Seen from the front, clockwise is a negative turn around Z.
	for sp: Array in _spinners:
		var kind: String = sp[2] if sp.size() > 2 else ""
		if kind == "twitch":
			# A broken hand: stuck at its angle, it jerks a little every second
			# (the clock still trying to tick) and sags back.
			(sp[0] as Node3D).rotation.z = sp[3] - sp[4] * exp(-fposmod(_clock, 1.0) * 7.0)
			continue
		var turn := -_clock * TAU / float(sp[1])
		if kind == "y":
			(sp[0] as Node3D).rotation.y = turn       # lying flat (the arena's shadow)
		else:
			(sp[0] as Node3D).rotation.z = turn


# --- Reading the level ------------------------------------------------------

## The blocks you can stand on, as boxes in world space.
func _blocks(level: Node) -> Array[AABB]:
	var out: Array[AABB] = []
	var geo := level.get_node_or_null("Geometry")
	if geo == null:
		return out
	for n in geo.get_children():
		if not n is CSGBox3D or String(n.name).begins_with("Decor"):
			continue
		var box := n as CSGBox3D
		# Thin metal beams are bridges: they hang between two rocks, no spire.
		if box.material and box.material.resource_path.get_file() == "metal.tres":
			continue
		out.append(AABB(box.global_position - box.size / 2.0, box.size))
	return out


## The neighbouring levels, seen from this one: the next level's start past
## our exit, and the previous level's end behind our start (turn the camera
## round at the start of 1-2 and you see where 1-1 ended, its exit ring and
## all). Each is the first or last PREVIEW_LENGTH metres of that level's
## platforms, PREVIEW_GAP beyond our own end, lined up with us: the next
## level's start at our exit's height and on its line, the previous level's
## exit at our start's.
##
## They're copies of the other level's Geometry blocks, added to our own
## Geometry before the landscape is built, so everything treats them like
## ours: the theme's stone (_restyle), rock spires under them (_spires) and a
## canyon long enough to hold them. They have no collision: you never reach
## them (you leave through the exit, and the gap is wider than any jump).
##
## Only inside a world, and not for bosses: the last level of a world already
## shows the boss's lair in the distance (the clock tower, the Sentinel's
## arena), and the next world is a different piece of the broken day, reached
## through the hour gate (see NoonArrival).
func _previews(level: Node) -> void:
	var here := -1
	for i in GameState.LEVELS.size():
		if GameState.LEVELS[i].path == level.scene_file_path:
			here = i
	if here < 0 or GameState.is_boss(here):
		return
	var geo := level.get_node_or_null("Geometry") as Node3D
	var goals := level.find_children("*", "GoalPortal", true, false)
	var spawn := level.get_node_or_null("Player") as Node3D
	var ours := _blocks(level)
	if geo == null or goals.is_empty() or spawn == null or ours.is_empty():
		return
	var front := INF                      # our far end (levels run towards -Z)...
	var back := -INF                      # ...and our near end, behind the start
	for b in ours:
		front = minf(front, b.position.z)
		back = maxf(back, b.end.z)
	var exit := (goals[0] as Node3D).global_position
	var start := spawn.global_position

	var next := GameState.next_of(here)
	if _neighbour(here, next):
		var them := _read_level(next)
		if not them.is_empty():
			# Their first metres: from their start on. Their near end goes
			# PREVIEW_GAP beyond our far end.
			var kept := _cut(them.boxes, them.start.z - PREVIEW_LENGTH, INF)
			var near := -INF
			for k in kept:
				near = maxf(near, (k[1] as AABB).end.z)
			var shift := Vector3(exit.x - them.start.x, exit.y - them.start.y, front - PREVIEW_GAP - near)
			_place(geo, kept, shift, "PreviewNext")

	var prev := GameState.prev_of(here)
	if _neighbour(here, prev):
		var them := _read_level(prev)
		if not them.is_empty() and them.exit != Vector3.INF:
			# Their last metres, up to their far end. That end goes PREVIEW_GAP
			# behind our near end, with their exit lined up with our start.
			var far := INF
			for k in them.boxes:
				far = minf(far, (k[1] as AABB).position.z)
			var kept := _cut(them.boxes, -INF, far + PREVIEW_LENGTH)
			var shift := Vector3(start.x - them.exit.x, start.y - them.exit.y, back + PREVIEW_GAP - far)
			_place(geo, kept, shift, "PreviewPrev")
			_ring(them.exit + shift)


## true if `other` is a level we show from `here`: same world, no boss.
func _neighbour(here: int, other: int) -> bool:
	return other >= 0 and not GameState.is_boss(other) \
			and GameState.world_of(other) == GameState.world_of(here)


## What we need of another level, read without adding it to the tree (none
## of its scripts' _ready run, so no landscape is built): its blocks
## ([name, AABB, material], in its own coordinates), where Tick starts and
## where its exit is. {} if it can't be read.
func _read_level(index: int) -> Dictionary:
	var other: Node = (load(GameState.LEVELS[index].path) as PackedScene).instantiate()
	var their_geo := other.get_node_or_null("Geometry") as Node3D
	var spawn := other.get_node_or_null("Player") as Node3D
	if their_geo == null or spawn == null:
		other.free()
		return {}
	var boxes: Array = []
	for n in their_geo.get_children():
		var box := n as CSGBox3D
		if box == null or String(box.name).begins_with("Decor") or not box.basis.is_equal_approx(Basis()):
			continue
		boxes.append([box.name, AABB(their_geo.position + box.position - box.size / 2.0, box.size), box.material])
	var exit := Vector3.INF
	var goals := other.find_children("*", "GoalPortal", true, false)
	if not goals.is_empty():
		# Not in the tree: add up the positions of the goal and its parents.
		var p := goals[0] as Node3D
		exit = Vector3.ZERO
		while p != null and p != other:
			exit = p.transform * exit
			p = p.get_parent() as Node3D
	var out := {"boxes": boxes, "start": spawn.position, "exit": exit}
	other.free()
	return out


## The boxes between z_min and z_max, a long walkway cut at the limit.
func _cut(boxes: Array, z_min: float, z_max: float) -> Array:
	var out: Array = []
	for k in boxes:
		var b: AABB = k[1]
		if b.end.z <= z_min or b.position.z >= z_max:
			continue
		var lo := maxf(b.position.z, z_min)
		var hi := minf(b.end.z, z_max)
		b.position.z = lo
		b.size.z = hi - lo
		out.append([k[0], b, k[2]])
	return out


## Add copies of `kept`, moved by `shift`, to our Geometry (no collision).
func _place(geo: Node3D, kept: Array, shift: Vector3, prefix: String) -> void:
	for k in kept:
		var b: AABB = k[1]
		var copy := CSGBox3D.new()
		copy.name = prefix + String(k[0])
		copy.size = b.size
		copy.position = b.get_center() + shift - geo.position
		copy.material = k[2]
		copy.use_collision = false
		geo.add_child(copy)


## The previous level's exit ring, behind the start: the real exit's model
## with its script taken off (so it can't finish anything), still spinning.
func _ring(at: Vector3) -> void:
	# Only the exit's LOOK: its base, ring and light are moved onto a plain
	# Node3D and the rest is thrown away. The exit itself is an Area3D (a
	# collision object), which has no business out here in the scenery.
	var exit: Node3D = preload("res://scenes/objects/goal_portal.tscn").instantiate()
	var gate := Node3D.new()
	gate.name = "PreviousExit"
	for part in ["Base", "Ring", "Light"]:
		var n := exit.get_node(part)
		exit.remove_child(n)
		n.owner = null                 # it belonged to the exit's scene; not any more
		gate.add_child(n)
	exit.free()
	add_child(gate)
	gate.global_position = at
	_spinners.append([gate.get_node("Ring"), -5.0, "y"])   # GoalPortal.SPIN: a lap in about 5 s


## One box around the whole playable area (blocks, plus moving things).
func _bounds(blocks: Array[AABB], level: Node) -> AABB:
	var area := AABB()
	if extra_area.size != Vector3.ZERO:
		area = extra_area
	elif not blocks.is_empty():
		area = blocks[0]
	for b in blocks:
		area = area.merge(b)
	if area.size == Vector3.ZERO:
		return area
	var objects := level.get_node_or_null("Objects")
	if objects:
		for o in objects.get_children():
			if o is Node3D:
				area = area.expand((o as Node3D).global_position)
	return area


# --- The level's own blocks ---------------------------------------------------

## Give the platforms the theme's materials. Only the look changes: sizes and
## collisions stay, and gold (time-immune) things stay gold, as everywhere.
func _restyle(level: Node) -> void:
	# A theme lists only what it changes; the rest is World 1's.
	var looks: Dictionary = (LOOKS["gorge"] as Dictionary).merged(LOOKS[theme], true)
	var made := {}                       # one shared material per static look
	var geo := level.get_node_or_null("Geometry")
	if geo:
		for n in geo.get_children():
			var box := n as CSGBox3D
			if box == null or box.material == null:
				continue
			var key := box.material.resource_path.get_file()
			if looks.has(key):
				if not made.has(key):
					made[key] = _stone(looks[key])
				box.material = made[key]
	# Moving things get their own copy, measured on the object itself (local
	# space) so the stones ride along instead of sliding across it.
	for m: MovingPlatform in level.find_children("*", "MovingPlatform", true, false):
		var mesh := m.get_node("Mesh") as MeshInstance3D
		if mesh.material_override == MAT_INTERACTIVE:    # not the gold ones
			mesh.material_override = _stone(looks["mover"], m.size)
	for c: CrumblingPlatform in level.find_children("*", "CrumblingPlatform", true, false):
		c.restyle(_stone(looks["crumble"], c.size))
	# Boxes and doors move too. A box is one stone per face: cell_size = its size.
	for b: PushableBox in level.find_children("*", "PushableBox", true, false):
		var mesh := b.get_node("Mesh") as MeshInstance3D
		if mesh.material_override == MAT_INTERACTIVE:
			var look := _stone(looks["box"], Vector3.ONE * b.size)
			look.set_shader_parameter("cell_size", b.size)
			mesh.material_override = look
	for d: Door in level.find_children("*", "Door", true, false):
		var mesh := d.get_node("Mesh") as MeshInstance3D
		if mesh.material_override == MAT_INTERACTIVE:
			mesh.material_override = _stone(looks["door"], d.size)
	# Plates don't move: one shared set. The disc is smaller than one 4 m
	# "stone", so it shows no joints, just the slate.
	var plate_looks := [_stone(looks["plate"], Vector3.ONE * 4.0), _stone(looks["plate_lit"], Vector3.ONE * 4.0),
			_stone(looks["plate_ring"], Vector3.ONE * 4.0)]
	for p: PressurePlate in level.find_children("*", "PressurePlate", true, false):
		p.restyle(plate_looks[0], plate_looks[1], plate_looks[2])


## A stone material from a look. With `size`, it's for a moving object: the
## pattern is measured from the object's corner.
func _stone(look: Dictionary, size := Vector3.ZERO) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = STONE_SHADER
	for k: String in look:
		m.set_shader_parameter(k, look[k])
	if size != Vector3.ZERO:
		m.set_shader_parameter("local_space", true)
		m.set_shader_parameter("cell_offset", size / 2.0)
	return m


# --- Near landscape ---------------------------------------------------------

## Something under each block, holding it up: a rock spire (most worlds), an
## iron pillar (Clockwork) or a small floating island (Skyward).
func _spires(st: SurfaceTool, blocks: Array[AABB]) -> void:
	for a in blocks:
		match theme:
			"sky":
				_island(st, a)
			"machine":
				_girder(st, a)
			_:
				_stack(st, a)


## A rock spire from the block's underside down to the river: a stack of
## slightly offset chunks in alternating stone colours, narrower as it goes down
## (eroded), flaring into a rubble foot far below the kill height. At night the
## chunks are six-sided (basalt columns); in the eclipse they're twisted a
## little, and some have a glowing rift running down a face.
func _stack(st: SurfaceTool, a: AABB) -> void:
	var top := a.position.y                 # the block's underside
	var mid := a.get_center()
	var shade := _rnd.randi() % _rocks().size()
	var y := top
	var kind := "hex" if theme == "night" else "box"
	while y > river_y - 2.0:
		var h := _chunk_height(y, false)
		var t := clampf((top - y) / maxf(top - river_y, 1.0), 0.0, 1.0)
		var w := lerpf(0.94, 0.62, smoothstep(0.0, 0.45, t))
		var limit := 1.0                     # never wider than the block...
		if y < _kill_y - 2.0:                # ...except where you'd be dead already
			w = lerpf(w, 1.5, smoothstep(_kill_y - 2.0, river_y, y))
			limit = 1.6
		var size := Vector3(a.size.x * w * _rnd.randf_range(0.93, 1.0), h,
				a.size.z * w * _rnd.randf_range(0.93, 1.0))
		# Slide the chunk sideways, but only as far as the limit allows.
		if y == top:
			# The first chunk is the block's own footprint (a hair smaller, so
			# the faces don't flicker against each other): it hides the block's
			# dark underside, which otherwise shows as a band from below.
			size = Vector3(a.size.x * 0.99, h, a.size.z * 0.99)
		var room := Vector3(a.size.x * limit - size.x, 0.0, a.size.z * limit - size.z) / 2.0
		var at := Vector3(mid.x + _rnd.randf_range(-room.x, room.x), y - h / 2.0,
				mid.z + _rnd.randf_range(-room.z, room.z))
		shade = (shade + 1 + _rnd.randi() % 2) % _rocks().size()
		var turn := Basis()
		if theme == "eclipse" and y != top:
			# A small twist: less on long blocks, so the corners stay inside.
			size *= 0.85
			var ratio := minf(a.size.x, a.size.z) / maxf(a.size.x, a.size.z)
			turn = Basis(Vector3.UP, deg_to_rad(_rnd.randf_range(-9.0, 9.0) * ratio))
			if _rnd.randf() < 0.35:
				_rift(turn, size, at)
		var chunk := kind if y != top else "box"     # the first chunk is square, like the block
		_put(st, chunk, Transform3D(turn * Basis.from_scale(size), at), _rock(y - h / 2.0, shade))
		# Overlap a little: no cracks of sky between chunks. (Not in the
		# desert: there each chunk is exactly one stripe.)
		y -= h if theme == "desert" else h * 0.92


## A glowing crack down one face of a (turned) chunk of obsidian.
func _rift(turn: Basis, size: Vector3, at: Vector3) -> void:
	var side := 1.0 if _rnd.randf() < 0.5 else -1.0
	var local := Vector3(side * (size.x / 2.0 + 0.02), 0.0, _rnd.randf_range(-0.3, 0.3) * size.z)
	var strip := Vector3(0.05, size.y * _rnd.randf_range(0.5, 0.9), _rnd.randf_range(0.12, 0.3))
	_put(_glow, "box", Transform3D(turn * Basis.from_scale(strip), at + turn * local), RIFT[_rnd.randi() % RIFT.size()])
	_glow_used = true


## Clockwork: an iron pillar under the block, with a brass collar every few
## metres and a cap plate the size of the block (hiding its underside).
func _girder(st: SurfaceTool, a: AABB) -> void:
	var top := a.position.y
	var mid := a.get_center()
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(a.size.x * 0.99, 0.6, a.size.z * 0.99)), Vector3(mid.x, top - 0.3, mid.z)), IRON[1])
	var w := Vector2(a.size.x, a.size.z) * 0.55
	var y := top - 0.6
	var bottom := river_y - 1.0
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(w.x, y - bottom, w.y)), Vector3(mid.x, (y + bottom) / 2.0, mid.z)), _vary(IRON[0], 0.03))
	# Collars, and lower down (where you'd be dead already) wider feet.
	while y > bottom + 2.0:
		y -= _rnd.randf_range(3.5, 5.0)
		var k := 0.75 if y > _kill_y - 2.0 else 1.2
		_put(st, "box", Transform3D(Basis.from_scale(Vector3(a.size.x * k, 0.35, a.size.z * k)), Vector3(mid.x, y, mid.z)), _vary(BRASS, 0.05))


## Skyward: a floating island under the block. A slab of earth the size of the
## block, then rock narrowing to a point a few metres down (nothing reaches the
## clouds: it all floats).
func _island(st: SurfaceTool, a: AABB) -> void:
	var top := a.position.y
	var mid := a.get_center()
	var deep := clampf(minf(a.size.x, a.size.z) * 1.2 + 3.0, 4.0, 16.0)
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(a.size.x * 0.99, 1.0, a.size.z * 0.99)), Vector3(mid.x, top - 0.5, mid.z)), _vary(EARTH, 0.04))
	var y := top - 1.0
	var steps := 4
	var h := (deep - 1.0) * 0.7 / steps
	for k in steps:
		var w := lerpf(0.88, 0.3, float(k + 1) / steps)
		var size := Vector3(a.size.x * w * _rnd.randf_range(0.9, 1.0), h * 1.08, a.size.z * w * _rnd.randf_range(0.9, 1.0))
		var room := Vector3(a.size.x - size.x, 0.0, a.size.z - size.z) * 0.2
		var at := Vector3(mid.x + _rnd.randf_range(-room.x, room.x), y - h / 2.0, mid.z + _rnd.randf_range(-room.z, room.z))
		_put(st, "box", Transform3D(Basis.from_scale(size), at), _vary(SKY_ROCK[k % SKY_ROCK.size()]))
		y -= h
	# The tip: an upside-down cone (a turn of 180° about X flips it).
	var tip := (deep - 1.0) * 0.3
	_put(st, "peak", Transform3D(Basis(Vector3.RIGHT, PI) * Basis.from_scale(Vector3(a.size.x * 0.3, tip, a.size.z * 0.3)),
			Vector3(mid.x, y - tip / 2.0, mid.z)), _vary(SKY_ROCK[0]))


## The gorge walls: one column of rock layers every 5-7 m along the level, on
## each side, their faces and heights wobbling with a couple of sine waves so
## the walls curve and rise like real cliffs. Returns, per side (-1 = left,
## 1 = right), each column's face x, its top and its z (for the waterfalls).
func _cliffs(st: SurfaceTool, area: AABB) -> Dictionary:
	var faces := {-1: [], 1: []}
	var phase := {-1: _rnd.randf() * TAU, 1: _rnd.randf() * TAU}
	var z := area.end.z + 40.0                      # starts behind you...
	while z > area.position.z - 80.0:              # ...and runs on past the exit
		var step := _rnd.randf_range(5.0, 7.0)
		var zc := z - step / 2.0
		for s: int in [-1, 1]:
			var edge: float = (area.end.x if s > 0 else area.position.x) + s * CLIFF_GAP
			var p: float = phase[s]
			var wobble := 2.5 + 2.0 * sin(zc * 0.07 + p) + 1.2 * sin(zc * 0.19 + p * 2.3)
			var face := edge + s * maxf(wobble, 0.0)
			var top := 8.0 + 5.0 * sin(zc * 0.05 + p * 1.7) + 2.5 * sin(zc * 0.13 + p) + _rnd.randf_range(0.0, 2.0)
			if theme == "desert":
				# Mesas: flatter tops, stepping up and down a stripe at a time.
				top = roundf((7.0 + 4.0 * sin(zc * 0.04 + p * 1.7) + 2.0 * sin(zc * 0.11 + p)) / BAND) * BAND
			faces[s].append(Vector3(face, top, zc))
			_cliff_column(st, s, face, top, zc, step * 1.12)
		z -= step
	return faces


func _cliff_column(st: SurfaceTool, s: int, face: float, top: float, zc: float, depth: float) -> void:
	var y := river_y - 4.0
	var shade := _rnd.randi() % _rocks().size()
	# Machine walls are built, not grown: square, no ledges sticking out.
	var built := theme == "machine"
	while y < top - 0.01:
		var h := minf(_chunk_height(y, true), top - y)
		# Each layer sticks out or sits back a little: ledges and overhangs.
		var inner := face + s * (_rnd.randf_range(0.0, 0.3) if built else _rnd.randf_range(-0.8, 1.4))
		if y < _kill_y - 2.0:
			# Far down the gorge narrows (no one can get there alive).
			inner -= s * 5.0 * smoothstep(_kill_y - 2.0, river_y, y)
		# A layer is a 40 m long slab reaching back into the hill, turned a few
		# degrees so the layers don't line up like bricks. It turns around its
		# inner end, so the face stays where we put it.
		var size := Vector3(40.0, h, depth * _rnd.randf_range(0.95, 1.1))
		var turn := Basis(Vector3.UP, deg_to_rad(0.0 if built else _rnd.randf_range(-4.0, 4.0)))
		var at := Vector3(inner, y + h / 2.0, zc + _rnd.randf_range(-0.4, 0.4)) + turn * Vector3(s * 20.0, 0, 0)
		shade = (shade + 1 + _rnd.randi() % 2) % _rocks().size()
		var col := _rock(y + h / 2.0, shade)
		# Higher up, the rock catches the light: dawn, moonlight, or the red
		# glow of the corona.
		var lit := clampf((y - _kill_y) / 30.0, 0.0, 1.0)
		match theme:
			"gorge":
				col = col.lerp(SUNLIT_ROCK, lit * 0.45)
			"night":
				col = col.lerp(MOONLIT_ROCK, lit * 0.35)
			"eclipse":
				col = col.lerp(EMBER_ROCK, lit * 0.3)
			"machine":
				if _rnd.randf() < 0.2:
					col = _vary(COPPER, 0.06).darkened(0.3)    # the odd copper panel
		_put(st, "box", Transform3D(turn * Basis.from_scale(size), at), col)   # turn after stretching: no skew
		y += h
		if built and y < top - 0.5:
			# A brass seam between plates, standing out a hand's width.
			_put(st, "box", Transform3D(Basis.from_scale(Vector3(40.0, 0.25, depth)), Vector3(face + s * 19.9, y, zc)), _vary(BRASS, 0.05).darkened(0.25))
	match theme:
		"night":
			_night_top(st, s, face, top, zc, depth)
			return
		"machine":
			_machine_top(st, s, face, top, zc, depth)
			return
		"eclipse":
			_eclipse_top(st, s, face, top, zc, depth)
			return
	if theme == "desert":
		# Sand on top, then the odd cactus, dry shrub or rock.
		_put(st, "box", Transform3D(Basis.from_scale(Vector3(38.0, 0.4, depth)),
				Vector3(face + s * 19.4, top + 0.15, zc)), _vary(SAND, 0.04))
		for i in _rnd.randi_range(1, 3):
			var at := Vector3(face + s * _rnd.randf_range(1.5, 30.0), top + 0.3,
					zc + _rnd.randf_range(-depth / 2.0, depth / 2.0))
			var pick := _rnd.randf()
			if pick < 0.45:
				_cactus(st, at, _rnd.randf_range(0.8, 1.4))
			elif pick < 0.8:
				var sz := _rnd.randf_range(0.8, 1.6)
				_put(st, "rock", Transform3D(Basis.from_scale(Vector3(1.3, 0.7, 1.3) * sz), at + Vector3(0, 0.25 * sz, 0)), _vary(SHRUB, 0.08))
			else:
				var sz := _rnd.randf_range(0.8, 2.0)
				_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(1.4, 0.8, 1.0) * sz), at), _rock(top - 1.0, 0))
		return
	# Grass on top, then a few pines.
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(38.0, 0.5, depth)),
			Vector3(face + s * 19.4, top + 0.2, zc)), _vary(GRASS, 0.04))
	for i in _rnd.randi_range(2, 5):
		var at := Vector3(face + s * _rnd.randf_range(1.5, 30.0), top + 0.4,
				zc + _rnd.randf_range(-depth / 2.0, depth / 2.0))
		_pine(st, at, _rnd.randf_range(0.8, 1.6))


## A low-poly pine: a trunk and three stacked cones, each a bit smaller.
func _pine(st: SurfaceTool, at: Vector3, s: float) -> void:
	var night := theme == "night"
	var greens: Array = NIGHT_PINE if night else PINE
	var green := _vary(greens[_rnd.randi() % greens.size()], 0.03)
	_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(0.35, 1.6, 0.35) * s), at + Vector3(0, 0.8 * s, 0)), NIGHT_BARK if night else BARK)
	var yaw := _rnd.randf() * TAU
	for k in 3:
		var r := (1.6 - k * 0.42) * s
		var h := (2.6 - k * 0.45) * s
		var y := (1.2 + k * 1.35) * s
		_put(st, "cone", Transform3D(Basis(Vector3.UP, yaw + k).scaled(Vector3(r * 2.0, h, r * 2.0)),
				at + Vector3(0, y + h / 2.0, 0)), green.lightened(k * 0.05))


## Midnight's cliff tops: dark grass, pines, stubs of basalt columns, and now
## and then a cluster of glowing crystals.
func _night_top(st: SurfaceTool, s: int, face: float, top: float, zc: float, depth: float) -> void:
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(38.0, 0.5, depth)),
			Vector3(face + s * 19.4, top + 0.2, zc)), _vary(NIGHT_GRASS, 0.04))
	for i in _rnd.randi_range(1, 4):
		_pine(st, _on_top(s, face, top + 0.4, zc, depth), _rnd.randf_range(0.8, 1.5))
	for i in _rnd.randi_range(0, 2):
		var h := _rnd.randf_range(1.0, 3.5)
		var at := _on_top(s, face, top, zc, depth)
		_put(st, "hex", Transform3D(Basis.from_scale(Vector3(1.6, h, 1.6)), at + Vector3(0, h / 2.0, 0)), _rock(top, _rnd.randi() % 4).lerp(MOONLIT_ROCK, 0.3))
	if _rnd.randf() < 0.45:
		_crystals(_on_top(s, face, top + 0.3, zc, depth, 1.0, 8.0), _rnd.randf_range(0.8, 1.6), CRYSTAL)


## Clockwork's wall tops: an iron deck with pipes running along it, and now and
## then a chimney.
func _machine_top(st: SurfaceTool, s: int, face: float, top: float, zc: float, depth: float) -> void:
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(38.0, 0.5, depth)),
			Vector3(face + s * 19.4, top + 0.25, zc)), _vary(IRON[3], 0.04))
	# Pipes along the wall, lying on their side (a quarter turn about X).
	var along := Basis(Vector3.RIGHT, PI / 2.0)
	for k in 2:
		var r := 0.5 + k * 0.35
		var x := face + s * (1.5 + k * 3.0)
		_put(st, "trunk", Transform3D(along * Basis.from_scale(Vector3(r * 2.0, depth * 1.02, r * 2.0)), Vector3(x, top + 0.5 + r, zc)),
				COPPER if k == 0 else _vary(IRON[2], 0.03))
	if _rnd.randf() < 0.25:
		var h := _rnd.randf_range(7.0, 14.0)
		var at := _on_top(s, face, top, zc, depth, 8.0, 30.0)
		_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(2.4, h, 2.4)), at + Vector3(0, h / 2.0, 0)), _vary(IRON[0], 0.04))
		_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(2.9, 0.6, 2.9)), at + Vector3(0, h - 0.6, 0)), BRASS)


## Eclipse's cliff tops: ash, sharp obsidian shards leaning every way, and
## glowing crystals.
func _eclipse_top(st: SurfaceTool, s: int, face: float, top: float, zc: float, depth: float) -> void:
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(38.0, 0.5, depth)),
			Vector3(face + s * 19.4, top + 0.2, zc)), _vary(ASH, 0.05))
	for i in _rnd.randi_range(1, 3):
		var h := _rnd.randf_range(2.0, 7.0)
		var lean := Basis(Vector3(_rnd.randf_range(-1, 1), 0, _rnd.randf_range(-1, 1)).normalized(), deg_to_rad(_rnd.randf_range(0.0, 25.0)))
		var at := _on_top(s, face, top, zc, depth)
		_put(st, "pyramid", Transform3D(lean * Basis.from_scale(Vector3(h * 0.35, h, h * 0.35)), at + lean * Vector3(0, h / 2.0, 0)),
				_vary(OBSIDIAN[_rnd.randi() % OBSIDIAN.size()], 0.1))
	if _rnd.randf() < 0.35:
		_crystals(_on_top(s, face, top + 0.3, zc, depth, 1.0, 8.0), _rnd.randf_range(0.8, 1.5), RIFT)


## A random spot on a wall top: `near` to `far` metres back from the face.
func _on_top(s: int, face: float, y: float, zc: float, depth: float, near := 1.5, far := 30.0) -> Vector3:
	return Vector3(face + s * _rnd.randf_range(near, far), y, zc + _rnd.randf_range(-depth / 2.0, depth / 2.0))


## A cluster of 3-6 glowing crystals leaning out from one spot.
func _crystals(at: Vector3, s: float, colours: Array) -> void:
	for i in _rnd.randi_range(3, 6):
		var h := _rnd.randf_range(1.2, 3.2) * s
		var lean := Basis(Vector3(_rnd.randf_range(-1, 1), 0, _rnd.randf_range(-1, 1)).normalized(), deg_to_rad(_rnd.randf_range(0.0, 35.0)))
		_put(_glow, "peak", Transform3D(lean * Basis.from_scale(Vector3(0.5, h, 0.5) * Vector3(s, 1, s)), at + lean * Vector3(0, h / 2.0, 0)),
				colours[_rnd.randi() % colours.size()])
	_glow_used = true


## A cactus: a ribbed column with one or two arms that bend up.
func _cactus(st: SurfaceTool, at: Vector3, s: float) -> void:
	var green := _vary(CACTUS, 0.06)
	var tall := _rnd.randf_range(3.0, 4.5) * s
	_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(0.7, tall, 0.7) * Vector3(s, 1, s)), at + Vector3(0, tall / 2.0, 0)), green)
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
	var first := _rnd.randi() % 4
	for k in _rnd.randi_range(1, 2):
		var d: Vector3 = dirs[(first + k * 2) % 4]     # a second arm goes the other way
		var y := tall * _rnd.randf_range(0.35, 0.6)
		# The stub sticks out sideways: turn the column's up axis onto `d`
		# (a quarter turn around the axis at right angles to both).
		var sideways := Basis(Vector3.UP.cross(d).normalized(), PI / 2.0)
		_put(st, "trunk", Transform3D(sideways * Basis.from_scale(Vector3(0.45, 0.8, 0.45) * s), at + Vector3(0, y, 0) + d * 0.65 * s), green)
		var up := _rnd.randf_range(1.0, 1.6) * s
		_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(0.45 * s, up, 0.45 * s)), at + Vector3(0, y + up / 2.0 - 0.15 * s, 0) + d * 1.0 * s), green)


## Big boulders in the river, between the spires.
func _boulders(st: SurfaceTool, area: AABB) -> void:
	for i in 50:
		var s := _rnd.randf_range(2.0, 6.0)
		var at := Vector3(_rnd.randf_range(area.position.x - 6.0, area.end.x + 6.0), river_y + s * 0.1,
				_rnd.randf_range(area.position.z - 60.0, area.end.z + 30.0))
		var rocks := _rocks()
		_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.6, s)), at),
				_vary(rocks[_rnd.randi() % rocks.size()]).darkened(0.15))


## Sand dunes on the canyon floor: big flattened mounds in two shades of sand.
func _dunes(st: SurfaceTool, area: AABB) -> void:
	for i in 70:
		var w := _rnd.randf_range(8.0, 22.0)
		var at := Vector3(_rnd.randf_range(area.position.x - 20.0, area.end.x + 20.0), river_y,
				_rnd.randf_range(area.position.z - 80.0, area.end.z + 40.0))
		_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(w, _rnd.randf_range(2.0, 4.5), w * 0.6)), at),
				_vary(SAND if _rnd.randf() < 0.6 else SAND_DARK, 0.03))


## The flat sand under the dunes (the desert's "river").
func _sand_floor(area: AABB) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(area.size.x + 2.0 * CLIFF_GAP + 40.0, area.size.z + 160.0)
	var mi := MeshInstance3D.new()
	mi.name = "Sand"
	mi.mesh = plane
	mi.position = Vector3(area.get_center().x, river_y, (area.position.z - 80.0 + area.end.z + 40.0) / 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_color = SAND_DARK
	m.roughness = 1.0
	m.disable_receive_shadows = true
	mi.material_override = m
	add_child(mi)


## What lies at the bottom of the world, under everything.
func _floor(area: AABB) -> void:
	match theme:
		"desert":
			_sand_floor(area)
		"sky":
			# The sea of cloud: a white plane, with the puffs (see _cloud_puffs) on it.
			var m := StandardMaterial3D.new()
			m.albedo_color = CLOUD_SHADE
			m.roughness = 1.0
			m.disable_receive_shadows = true
			_river(area, m, 400.0)
		"night":
			# A still lake: dark, with pale moonlit ripples, barely moving.
			_river(area, _water_look(Vector2(0.0, 0.02), 0.25, Color(0.05, 0.06, 0.14), Color(0.42, 0.45, 0.7)))
		"machine":
			# Molten metal: it glows (lights itself), so it reads even in the gloom.
			_river(area, _water_look(Vector2(0.0, 0.06), 0.6, Color(0.55, 0.16, 0.04), Color(1.0, 0.62, 0.25), 1.6))
		"eclipse":
			# A dark sea with crimson glints.
			_river(area, _water_look(Vector2(0.0, 0.03), 0.3, Color(0.06, 0.02, 0.05), Color(0.5, 0.12, 0.25)))
		_:
			_river(area, _water_look(Vector2(0.0, 0.05), 0.3))


## A water material (see shaders/water.gdshader). Colours left out keep the
## shader's blue; `glow` > 0 makes it light itself (molten metal).
func _water_look(flow: Vector2, streaks: float, deep := Color(-1, 0, 0), foam := Color(-1, 0, 0), glow := 0.0) -> ShaderMaterial:
	var m := _water(Vector2.ONE, flow, streaks)
	if deep.r >= 0.0:
		m.set_shader_parameter("deep", deep)
		m.set_shader_parameter("foam", foam)
	m.set_shader_parameter("emission_strength", glow)
	return m


## A flat plane at river_y under the whole level, wearing `mat`. `extra` widens
## it (the clouds must reach the horizon: there are no walls above them).
func _river(area: AABB, mat: Material, extra := 0.0) -> void:
	var c := area.get_center()
	var plane := PlaneMesh.new()
	plane.size = Vector2(area.size.x + 2.0 * CLIFF_GAP + 20.0 + extra, area.size.z + 140.0 + extra)
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = plane
	mi.position = Vector3(c.x, river_y, (area.position.z - 80.0 + area.end.z + 40.0) / 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mat is ShaderMaterial:
		# One ripple pattern every 14 m.
		(mat as ShaderMaterial).set_shader_parameter("tiling", Vector2(plane.size.x / 14.0, plane.size.y / 14.0))
	mi.material_override = mat
	add_child(mi)


## Waterfalls pouring off the cliff tops beside the path, one per side (three
## per side above the clouds, off the islands). In the desert they're
## sandfalls, each landing on a cone of sand; in Clockwork, molten metal.
func _waterfalls(faces: Dictionary, area: AABB) -> void:
	var desert := theme == "desert"
	var piles := _surface()
	var count := 3 if theme == "sky" else 1
	for s: int in [-1, 1]:
		var beside: Array = []
		for f: Vector3 in faces[s]:
			if f.z < area.end.z - 10.0 and f.z > area.position.z + 10.0:
				beside.append(f)
		for n in count:
			if beside.is_empty():
				break
			var f: Vector3 = beside[_rnd.randi() % beside.size()]
			beside.erase(f)                      # not twice in the same place
			var h := f.y - river_y
			var quad := QuadMesh.new()
			var wide := _rnd.randf_range(2.6, 3.6)
			if desert:
				wide = _rnd.randf_range(1.2, 2.2)
			elif theme == "sky":
				wide = _rnd.randf_range(1.4, 2.4)
			quad.size = Vector2(wide, h)
			var mi := MeshInstance3D.new()
			mi.name = "Waterfall"
			mi.mesh = quad
			# Just in front of the cliff face: some rock layers poke through the
			# water, which looks like it's pouring over ledges. The quad faces +Z,
			# so turn it a quarter to face the gorge.
			mi.position = Vector3(f.x + s * 0.1, river_y + h / 2.0, f.z)
			mi.rotation.y = -s * PI / 2.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# On a quad V goes down the picture, so a negative flow slides it down.
			var look: ShaderMaterial
			match theme:
				"desert":
					look = _water_look(Vector2(0.0, -0.7), 0.6, SAND_DARK, Color(0.97, 0.88, 0.7))
					look.set_shader_parameter("roughness_value", 1.0)
					look.set_shader_parameter("specular_value", 0.0)
					_put(piles, "peak", Transform3D(Basis.from_scale(Vector3(9.0, 5.0, 9.0)), Vector3(f.x, river_y + 2.5, f.z)), SAND)
				"night":
					look = _water_look(Vector2(0.0, -1.1), 0.7, Color(0.12, 0.14, 0.3), Color(0.55, 0.6, 0.9))
				"machine":
					look = _water_look(Vector2(0.0, -0.9), 0.6, Color(0.6, 0.2, 0.05), Color(1.0, 0.7, 0.3), 1.8)
				"sky":
					# Pale and bright against the pale sky, or it reads as a grey pole.
					look = _water_look(Vector2(0.0, -1.3), 0.9, Color(0.62, 0.82, 0.95), Color(1.0, 1.0, 1.0), 0.25)
				_:
					look = _water_look(Vector2(0.0, -1.3), 0.85)
			look.set_shader_parameter("tiling", Vector2(1.0, h / (5.0 if desert else 6.0)))
			mi.material_override = look
			add_child(mi)
	if desert:
		_add("SandPiles", piles, _material(false))


## Little lights drifting around the path: dust in the first light, sand on
## the breeze, fireflies, sparks, pollen or embers.
func _motes(area: AABB) -> void:
	var p := CPUParticles3D.new()
	p.name = "Motes"
	p.amount = 160
	p.lifetime = 9.0
	p.preprocess = 9.0                       # already floating when the level starts
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(area.size.x / 2.0 + 6.0, 5.0, area.size.z / 2.0 + 6.0)
	p.position = Vector3(area.get_center().x, area.end.y + 3.0, area.get_center().z)
	p.spread = 180.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.gravity = Vector3(0, 0.02, 0)
	var colour := DAWN
	var size := 0.07
	match theme:
		"desert":
			# Grains of sand blown along by a steady breeze.
			p.direction = Vector3(1.0, 0.0, 0.3)
			p.spread = 20.0
			p.initial_velocity_min = 0.8
			p.initial_velocity_max = 1.6
			p.gravity = Vector3(0, -0.02, 0)
			colour = Color(0.98, 0.9, 0.72)
		"night":
			# Fireflies: fewer, bigger, wandering slowly.
			p.amount = 90
			p.lifetime = 6.0
			p.initial_velocity_min = 0.3
			p.initial_velocity_max = 0.7
			colour = FIREFLY
			size = 0.12
		"machine":
			# Sparks rising off the molten metal.
			p.amount = 140
			p.lifetime = 5.0
			p.position.y = area.position.y - 2.0
			p.direction = Vector3.UP
			p.spread = 25.0
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 3.0
			p.gravity = Vector3(0, 0.1, 0)
			colour = SPARK
			size = 0.06
		"sky":
			colour = Color(1.0, 1.0, 0.94)       # pollen and seeds
		"eclipse":
			# Embers rising, slowly.
			p.direction = Vector3.UP
			p.spread = 30.0
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 1.0
			colour = EMBER
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var fade := Gradient.new()               # fade in, glow, fade out
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color(1, 1, 1, 1))
	fade.add_point(0.7, Color(1, 1, 1, 1))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = colour
	quad.material = m
	p.mesh = quad
	add_child(p)


# --- The horizon ------------------------------------------------------------

## The far distance, per world.
func _horizon(st: SurfaceTool, area: AABB) -> void:
	var c := area.get_center()
	match theme:
		"gorge":
			_ridges(st, c, FAR_RIDGE, NEAR_RIDGE, true)
			if distant_tower:
				_tower(st, area)
		"desert":
			_buttes(st, c)
		"night":
			_sky_dir = Vector3(-0.35, 0.38, -1.0).normalized()    # ahead, to the left
			_ridges(st, c, NIGHT_FAR, NIGHT_NEAR, false)
			_stars(st, c)
			_moon(st, c)
		"machine":
			_skyline(st, c)
			_big_gears(area)
		"sky":
			_cloud_banks(st, c)
		"eclipse":
			_sky_dir = Vector3(0.3, 0.36, -1.0).normalized()      # ahead, to the right
			_ridges(st, c, ECLIPSE_FAR, ECLIPSE_NEAR, false, true)
			_eclipse(st, c)


## Two rings of mountains around the level. With flat colours and no lighting
## they read like layers of cut paper. `snow` caps the tallest far ones;
## `sharp` makes them thin and jagged (the eclipse).
func _ridges(st: SurfaceTool, c: Vector3, far_col: Color, near_col: Color, snow: bool, sharp := false) -> void:
	for layer in 2:
		var radius := 290.0 if layer == 0 else 230.0
		var col := far_col if layer == 0 else near_col
		var n := 48 if sharp else 34
		for i in n:
			var ang := TAU * (i + _rnd.randf_range(-0.3, 0.3)) / n
			var r := radius + _rnd.randf_range(-20.0, 20.0)
			var h := _rnd.randf_range(45.0, 110.0) * (1.25 if layer == 0 else 1.0)
			var w := _rnd.randf_range(70.0, 120.0)
			if sharp:
				w *= 0.4
				h *= 1.2
			# Keep the moon (or the eclipse) clear: mountains under it stay low.
			if _sky_dir != Vector3.ZERO and absf(angle_difference(ang, atan2(_sky_dir.z, _sky_dir.x))) < deg_to_rad(22.0):
				h *= 0.45
			var yaw := _rnd.randf() * TAU
			var base := Vector3(c.x + cos(ang) * r, -40.0, c.z + sin(ang) * r)
			_put(st, "pyramid" if sharp else "peak", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(w, h, w)), base + Vector3(0, h / 2.0, 0)), col)
			if snow and layer == 0 and h > 95.0:
				# A snow cap: the top quarter of the same cone, slightly larger so it
				# sits in front of the rock.
				var k := 0.26
				_put(st, "peak", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(w * k * 1.04, h * k, w * k * 1.04)),
						base + Vector3(0, h - h * k / 2.0 + 0.3, 0)), SNOW)


## The desert's horizon: flat-topped buttes and wide mesas, in two rings.
func _buttes(st: SurfaceTool, c: Vector3) -> void:
	for layer in 2:
		var radius := 290.0 if layer == 0 else 230.0
		var col := FAR_BUTTE if layer == 0 else NEAR_BUTTE
		for i in 30:
			var ang := TAU * (i + _rnd.randf_range(-0.3, 0.3)) / 30.0
			var r := radius + _rnd.randf_range(-20.0, 20.0)
			var h := _rnd.randf_range(50.0, 85.0) * (1.15 if layer == 0 else 1.0)
			var w := _rnd.randf_range(40.0, 150.0)
			if _landmark != Vector3.INF:
				# Nothing on the horizon may stand in front of the arena: buttes in
				# its direction move back until they're behind it.
				var to := Vector2(_landmark.x - c.x, _landmark.z - c.z)
				if absf(angle_difference(ang, to.angle())) < deg_to_rad(35.0):
					r = maxf(r, to.length() + 40.0 + w / 2.0)
			var base := Vector3(c.x + cos(ang) * r, -40.0, c.z + sin(ang) * r)
			_put(st, "butte", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(w, h, w * _rnd.randf_range(0.5, 1.0))),
					base + Vector3(0, h / 2.0, 0)), col)


## A model of the Sundial Sentinel's arena, `landmark_distance` beyond the exit,
## at the exit's height: a stone base down to the sand, the dial, the rim of
## blocks with its 12 gold hour plates, and the column with its gold bands, cap
## and glowing eye. It goes into the lit, fogged landscape mesh (not the flat
## horizon), so it looks right both far away (2-1) and close up (2-5).
## Returns the box it takes up, for the canyon to make room.
func _arena(st: SurfaceTool, level: Node, area: AABB) -> AABB:
	var exit := Vector3(area.get_center().x, area.end.y, area.position.z)
	var goals := level.find_children("*", "GoalPortal", true, false)
	if not goals.is_empty():
		exit = (goals[0] as Node3D).global_position
	var dial_r := 13.0
	var rim_out := 16.5
	var c := Vector3(exit.x, exit.y, area.position.z - landmark_distance - rim_out)
	_landmark = c
	landmark_position = c
	var y := c.y
	# Base: a round pillar of the canyon's own striped rock, from under the dial
	# down into the sand, a stripe at a time, narrowing a little towards the
	# foot, each stripe a bit wider or narrower than the next (weathered).
	var by := y - 1.0
	while by > river_y - 2.0:
		var h := _chunk_height(by, false)
		var t := clampf((y - by) / maxf(y - river_y, 1.0), 0.0, 1.0)
		var r := lerpf(17.2, 14.0, t) + _rnd.randf_range(-0.4, 0.3)
		_put(st, "disc", Transform3D(Basis.from_scale(Vector3(r * 2.0, h, r * 2.0)), Vector3(c.x, by - h / 2.0, c.z)),
				_rock(by - h / 2.0, 0))
		by -= h
	_put(st, "disc", Transform3D(Basis.from_scale(Vector3(dial_r * 2.0 + 0.4, 1.0, dial_r * 2.0 + 0.4)), c + Vector3(0, -0.5, 0)), ARENA_DIAL)
	# The rim: 48 blocks in a ring, 4 m high, a gold plate on every 4th.
	for i in 48:
		var a := TAU * i / 48.0
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := (dial_r + rim_out) / 2.0
		var block := Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(rim_out - dial_r, 4.0, TAU * mid / 48.0 + 0.05))
		_put(st, "box", Transform3D(block, c + dir * mid + Vector3(0, 2.0, 0)), ARENA_STONE[i % 2])
	for i in 12:
		var a := TAU * i / 12.0
		_put(st, "disc", Transform3D(Basis.from_scale(Vector3(2.3, 0.1, 2.3)), c + Vector3(cos(a), 0, sin(a)) * 14.75 + Vector3(0, 4.05, 0)), ARENA_PLATE)
	# The column: plinth, shaft, three gold bands and the gold cap.
	_put(st, "disc", Transform3D(Basis.from_scale(Vector3(5.4, 0.5, 5.4)), c + Vector3(0, 0.25, 0)), COLUMN_STONE)
	_put(st, "disc", Transform3D(Basis.from_scale(Vector3(4.7, 0.5, 4.7)), c + Vector3(0, 0.75, 0)), COLUMN_STONE)
	_put(st, "disc", Transform3D(Basis.from_scale(Vector3(4.0, 13.5, 4.0)), c + Vector3(0, 13.5 / 2.0, 0)), COLUMN_STONE)
	for band_y in [4.5, 8.0, 11.5]:
		_put(st, "disc", Transform3D(Basis.from_scale(Vector3(4.16, 0.5, 4.16)), c + Vector3(0, band_y, 0)), GOLD)
	_put(st, "spike", Transform3D(Basis.from_scale(Vector3(4.0, 2.5, 4.0)), c + Vector3(0, 13.5 + 1.25, 0)), GOLD)
	# The eye glows, so you can pick the arena out even from 2-1.
	var eye := MeshInstance3D.new()
	eye.name = "SentinelEye"
	var ball := SphereMesh.new()
	ball.radius = 0.75
	ball.height = 1.5
	eye.mesh = ball
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1, 0.75, 0.35)
	glow.emission_enabled = true
	glow.emission = Color(1, 0.75, 0.35)
	glow.emission_energy_multiplier = 3.0
	eye.material_override = glow
	eye.position = c + Vector3(0, 17.4, 0)
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(eye)
	# Its shadow on the dial: a dark strip from the column to the rim, swinging
	# round like a sundial's (and back while you rewind: see _process).
	var pivot := Node3D.new()
	pivot.name = "ArenaShadow"
	pivot.position = c + Vector3(0, 0.03, 0)
	add_child(pivot)
	var strip := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(dial_r - 2.0, 0.04, 4.0)
	strip.mesh = box
	strip.position.x = 2.0 + box.size.x / 2.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.5, 0.43, 0.35)
	dark.disable_receive_shadows = true
	strip.material_override = dark
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(strip)
	_spinners.append([pivot, 60.0, "y"])               # once round the dial a minute
	return AABB(c - Vector3(rim_out, 2.0, rim_out), Vector3(rim_out * 2.0, 20.0, rim_out * 2.0))


## A ruined clock tower at the far end of the valley, straight ahead of you:
## every level of World 1 walks towards it. Its face glows in the dawn light
## and its hands turn backwards when you rewind (see _process).
func _tower(st: SurfaceTool, area: AABB) -> void:
	var t := Vector3(area.get_center().x + 26.0, -40.0, area.position.z - 150.0)
	tower_position = t
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(16, 70, 16)), t + Vector3(0, 35, 0)), TOWER)
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(18, 1.5, 18)), t + Vector3(0, 70, 0)), TOWER.darkened(0.1))
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(13, 16, 13)), t + Vector3(0, 78.5, 0)), TOWER)
	_put(st, "box", Transform3D(Basis.from_scale(Vector3(15, 1.2, 15)), t + Vector3(0, 86.8, 0)), TOWER.darkened(0.1))
	# The belfry and its roof lean a little: a ruin (unless it's still whole).
	var tilt := 0.0 if tower_intact else 1.0
	var lean := Basis(Vector3(0, 0, 1), deg_to_rad(5.0 * tilt))
	_put(st, "box", Transform3D(lean.scaled(Vector3(9, 9, 9)), t + Vector3(0.6 * tilt, 92, 0)), TOWER)
	if tower_intact:
		_put(st, "pyramid", Transform3D(Basis(Vector3.UP, PI / 4.0).scaled(Vector3(15, 13, 15)), t + Vector3(0, 103, 0)),
				TOWER.darkened(0.15))
	else:
		# Blown half off when the Great Clock broke: the roof slid sideways and
		# hangs off the belfry, and broken stones stick up from the top.
		var slump := Basis(Vector3(0, 0, 1), deg_to_rad(-24.0)) * Basis(Vector3(1, 0, 0), deg_to_rad(8.0))
		_put(st, "pyramid", Transform3D(slump * Basis(Vector3.UP, PI / 4.0).scaled(Vector3(14, 12, 14)), t + Vector3(6.5, 100.5, 0)),
				TOWER.darkened(0.15))
		for k in 5:
			var h := 1.5 + (k * 7 % 5) * 0.8                  # uneven, but the same every time
			var at := Vector3(-3.5 + k * 1.7, 96.5 + h / 2.0, -2.5 + (k % 3) * 2.5)
			_put(st, "box", Transform3D(lean * Basis(Vector3.UP, k * 0.7).scaled(Vector3(1.6, h, 1.4)), t + at), TOWER.darkened(0.05))
		# Cracks running down the walls from the top, where the blast hit.
		# [start (from the tower's foot), the face's outward direction, steps]
		for c: Array in [[Vector3(-5.0, 69.0, 8.0), Vector3.BACK, 7], [Vector3(3.5, 67.0, 8.0), Vector3.BACK, 5],
				[Vector3(-1.5, 54.0, 8.0), Vector3.BACK, 4], [Vector3(8.0, 69.0, -3.0), Vector3.RIGHT, 6],
				[Vector3(8.0, 60.0, 4.0), Vector3.RIGHT, 4], [Vector3(-8.0, 68.0, 2.0), Vector3.LEFT, 6],
				[Vector3(-5.8, 86.0, 6.5), Vector3.BACK, 3], [Vector3(5.9, 85.0, 6.5), Vector3.BACK, 2]]:
			_crack(st, t + c[0], c[1], c[2], t)
		_smoke(t + Vector3(1.0, 96.0, 0.0), Color(0.28, 0.27, 0.33), 10.0)   # still smoking
	# The clock: a glowing face in a dark ring, and two hands on pivots.
	var front := t + Vector3(0, 78.5, 6.6)
	var face := Node3D.new()
	face.name = "Clock"
	face.position = front
	add_child(face)
	var flat := _material(true)
	_disc(face, 5.3, 0.0, TOWER.darkened(0.35), flat)
	_disc(face, 4.6, 0.15, DAWN, flat)
	if tower_intact:
		_spinners.append([_hand(face, 2.6, 0.55, flat), 240.0])   # hour hand: a lap every 240 s
		_spinners.append([_hand(face, 4.0, 0.35, flat), 20.0])    # minute hand: a lap every 20 s
	else:
		# Broken hands, stuck where the clock stopped: the hour hand bent at
		# twenty past four, the minute hand snapped off short at eleven. Its
		# broken tip hangs off the rim below. They still twitch (see _process).
		_spinners.append([_hand(face, 2.6, 0.55, flat), 0.0, "twitch", -2.2, 0.05])
		_spinners.append([_hand(face, 1.8, 0.35, flat), 0.0, "twitch", 0.55, 0.12])
		var tip := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.35, 2.4, 0.1)
		tip.mesh = bar
		tip.position = Vector3(1.6, -5.4, 0.45)
		tip.rotation.z = 0.4
		tip.material_override = flat
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tint(tip, TOWER.darkened(0.5))
		face.add_child(tip)
		# A crack across the face: three dark strokes in a zigzag from the rim.
		var at := Vector2(-3.9, 2.0)
		for k in 3:
			var to := at + Vector2(1.5, -1.0 if k % 2 == 0 else -0.2).normalized() * (1.6 - k * 0.3)
			var mid := (at + to) / 2.0
			var crack := MeshInstance3D.new()
			var stroke := BoxMesh.new()
			stroke.size = Vector3(at.distance_to(to) + 0.2, 0.16, 0.05)
			crack.mesh = stroke
			crack.position = Vector3(mid.x, mid.y, 0.27)
			crack.rotation.z = (to - at).angle()
			crack.material_override = flat
			crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_tint(crack, TOWER.darkened(0.5))
			face.add_child(crack)
			at = to


## A crack down one face of the tower: dark strokes zigzagging downwards from
## `start`, on the face whose outward direction is `normal`. It never wanders off
## the face (the walls are 16 m wide around `centre`).
func _crack(st: SurfaceTool, start: Vector3, normal: Vector3, steps: int, centre: Vector3) -> void:
	var across := Vector3.UP.cross(normal)           # sideways along the face
	var p := start + normal * 0.06                   # just in front of the wall
	var sway := 1.0 if _rnd.randf() < 0.5 else -1.0
	for i in steps:
		var length := _rnd.randf_range(2.0, 3.6)
		var side := (p - centre).dot(across)
		if absf(side) > 6.0:
			sway = -signf(side)                      # turn back towards the middle
		elif _rnd.randf() < 0.5:
			sway = -sway                             # zig, zag
		var d := (Vector3.DOWN + across * sway * _rnd.randf_range(0.3, 0.9)).normalized()
		var q := p + d * length
		# Lie flat on the face: X along the stroke, Z out of the wall.
		var b := Basis(d, normal.cross(d), normal)
		var wide := _rnd.randf_range(0.25, 0.45) * (1.0 - 0.5 * i / float(steps))   # thinning out
		_put(st, "box", Transform3D(b * Basis.from_scale(Vector3(length + 0.3, wide, 0.12)), (p + q) / 2.0), TOWER.darkened(0.45))
		p = q


func _disc(parent: Node3D, radius: float, z: float, col: Color, mat: Material) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.2
	disc.radial_segments = 24
	var mi := MeshInstance3D.new()
	mi.mesh = disc
	mi.rotation.x = PI / 2.0                  # lying flat against the tower
	mi.position.z = z
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tint(mi, col)
	parent.add_child(mi)


## A hand: a pivot at the centre of the face, with a bar sticking up from it.
func _hand(face: Node3D, length: float, width: float, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position.z = 0.35
	face.add_child(pivot)
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, length, 0.1)
	bar.mesh = box
	bar.position.y = length / 2.0 - 0.3
	bar.material_override = mat
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tint(bar, TOWER.darkened(0.5))
	pivot.add_child(bar)
	return pivot


## Colour a whole mesh through the material, by giving that instance its own
## copy (the clock has only a few parts, so a copy each is fine).
func _tint(mi: MeshInstance3D, col: Color) -> void:
	var m := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = false
	m.albedo_color = col
	mi.material_override = m


# --- The other worlds' landmarks and skies ----------------------------------

## A basis that turns a flat disc (its axis is Y) to face `target` from `pos`:
## looking_at points -Z at the target, and a quarter turn about X first lays
## the disc's axis along Z.
func _facing(pos: Vector3, target: Vector3) -> Basis:
	return Basis.looking_at(target - pos) * Basis(Vector3.RIGHT, PI / 2.0)


## Midnight's stars: a few hundred tiny squares far away, all over the sky.
func _stars(st: SurfaceTool, c: Vector3) -> void:
	for i in 420:
		var yaw := _rnd.randf() * TAU
		# asin of an even spread spaces them evenly over the dome, not bunched at the top.
		var el := asin(_rnd.randf_range(0.12, 0.98))
		var d := Vector3(cos(el) * cos(yaw), sin(el), cos(el) * sin(yaw))
		var sz := _rnd.randf_range(0.7, 1.9)
		var col := MOON.lerp(Color(1.0, 0.88, 0.76), _rnd.randf()) * _rnd.randf_range(0.6, 1.0)
		_put(st, "box", Transform3D(Basis(d, _rnd.randf()).scaled(Vector3.ONE * sz), c + d * 370.0), col)   # inside the camera's 400 m reach


## The moon, ahead and to the left, with two rings of faint glow behind it
## and a few darker "seas" on its face.
func _moon(st: SurfaceTool, c: Vector3) -> void:
	var pos := c + _sky_dir * 330.0
	var r := 20.0
	var f := _facing(pos, c)
	var sky := Color(0.16, 0.11, 0.3)                  # the sky's horizon colour
	_put(st, "disc", Transform3D(f * Basis.from_scale(Vector3(r * 4.6, 0.2, r * 4.6)), pos + _sky_dir * 6.0), sky.lerp(MOON, 0.1))
	_put(st, "disc", Transform3D(f * Basis.from_scale(Vector3(r * 3.0, 0.2, r * 3.0)), pos + _sky_dir * 3.0), sky.lerp(MOON, 0.22))
	_put(st, "disc", Transform3D(f * Basis.from_scale(Vector3(r * 2.0, 0.2, r * 2.0)), pos), MOON)
	# The disc's own flat directions (its X and Z) say where "on its face" is.
	var u := f.x.normalized()
	var v := f.z.normalized()
	for i in 6:
		var cr := r * _rnd.randf_range(0.12, 0.3)
		var off := (u * _rnd.randf_range(-1, 1) + v * _rnd.randf_range(-1, 1)).limit_length(r - cr - 1.0)
		_put(st, "disc", Transform3D(f * Basis.from_scale(Vector3(cr * 2.0, 0.2, cr * 2.0)), pos + off - _sky_dir * 0.4), MOON.darkened(0.12))


## Clockwork's skyline: factory halls, smokestacks and cooling towers in two
## rings, a few stacks smoking.
func _skyline(st: SurfaceTool, c: Vector3) -> void:
	var smoking := 0
	for layer in 2:
		var radius := 290.0 if layer == 0 else 230.0
		var col := FACTORY_FAR if layer == 0 else FACTORY_NEAR
		for i in 40:
			var ang := TAU * (i + _rnd.randf_range(-0.3, 0.3)) / 40.0
			var r := radius + _rnd.randf_range(-20.0, 20.0)
			var base := Vector3(c.x + cos(ang) * r, -40.0, c.z + sin(ang) * r)
			var pick := _rnd.randf()
			if pick < 0.5:
				var size := Vector3(_rnd.randf_range(20.0, 60.0), _rnd.randf_range(40.0, 90.0), _rnd.randf_range(20.0, 50.0))
				_put(st, "box", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(size), base + Vector3(0, size.y / 2.0, 0)), col)
			elif pick < 0.8:
				var h := _rnd.randf_range(80.0, 130.0)
				var w := _rnd.randf_range(6.0, 11.0)
				_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(w, h, w)), base + Vector3(0, h / 2.0, 0)), col)
				if layer == 1 and smoking < 5:
					smoking += 1
					_smoke(base + Vector3(0, h, 0))
			else:
				var w := _rnd.randf_range(40.0, 60.0)
				var h := _rnd.randf_range(60.0, 80.0)
				_put(st, "butte", Transform3D(Basis.from_scale(Vector3(w, h, w)), base + Vector3(0, h / 2.0, 0)), col)


## A slow plume of smoke from a far chimney, or the ruined tower (a handful of
## big soft squares).
func _smoke(top: Vector3, colour := FACTORY_FAR.lightened(0.15), size := 14.0) -> void:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.position = top
	p.amount = 14
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(1.2, 0.3, 0.0)              # drifting off on the wind
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 0.55))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	m.albedo_color = colour
	quad.material = m
	p.mesh = quad
	add_child(p)


## Clockwork's landmark: a giant pair of gears ahead, meshing, turning with the
## world's time like World 1's clock (and backwards while you rewind).
func _big_gears(area: AABB) -> void:
	var at := Vector3(area.get_center().x - 30.0, 25.0, area.position.z - 170.0)
	var big := _gear_mesh(30.0, 3.0, FACTORY_NEAR.darkened(0.25), BRASS.darkened(0.45), true)
	big.name = "BigGear"
	big.position = at
	add_child(big)
	_spinners.append([big, 90.0])
	# The small one turns the other way, faster by the ratio of their sizes.
	var a := deg_to_rad(35.0)
	var small := _gear_mesh(17.0, 3.0, FACTORY_NEAR.darkened(0.1), BRASS.darkened(0.45), true)
	small.name = "SmallGear"
	small.position = at + Vector3(cos(a), sin(a), 0.5) * (30.0 + 17.0) * 0.94
	add_child(small)
	_spinners.append([small, -90.0 * 17.0 / 30.0])


## Gears set into Clockwork's walls, facing the path, each turning with the
## world's time; neighbours turn opposite ways.
func _gears(faces: Dictionary, area: AABB) -> void:
	var turn := 1.0
	for s: int in [-1, 1]:
		var last_z := INF
		var last_r := 0.0
		for f: Vector3 in faces[s]:
			if f.z > area.end.z + 20.0 or f.z < area.position.z - 60.0 or _rnd.randf() > 0.35:
				continue
			var r := _rnd.randf_range(3.0, 7.0)
			if absf(last_z - f.z) < r + last_r + 2.0:
				continue                         # too close to the last one
			var lo := maxf(_kill_y - 4.0, river_y + r + 2.0)
			var hi := f.y - r - 1.0
			if hi < lo:
				continue
			var g := _gear_mesh(r, 1.0, _vary(IRON[2], 0.05), BRASS, false)
			g.name = "Gear"
			# Set into the wall: its front sticks out a little from the face.
			g.position = Vector3(f.x + s * 0.3, _rnd.randf_range(lo, hi), f.z)
			# Turned to face the path; _process then spins it about its own Z.
			g.rotation.y = -s * PI / 2.0
			add_child(g)
			_spinners.append([g, r * 4.0 * turn])   # bigger gears turn slower
			turn = -turn
			last_z = f.z
			last_r = r


## A gear facing +Z: a wheel with a recessed web, three spokes, a hub, and a
## ring of teeth. Built once per gear (so it can turn on its own).
func _gear_mesh(r: float, t: float, col: Color, hub: Color, far: bool) -> MeshInstance3D:
	var st := _surface()
	var flat := Basis(Vector3.RIGHT, PI / 2.0)       # the disc's axis (Y) onto Z
	_put(st, "disc", Transform3D(flat * Basis.from_scale(Vector3(r * 1.72, t, r * 1.72)), Vector3.ZERO), col)
	_put(st, "disc", Transform3D(flat * Basis.from_scale(Vector3(r * 1.3, t + 0.1, r * 1.3)), Vector3.ZERO), col.darkened(0.3))
	for k in 3:
		_put(st, "box", Transform3D(Basis(Vector3.BACK, k * PI / 3.0) * Basis.from_scale(Vector3(r * 1.5, r * 0.16, t + 0.2)), Vector3.ZERO), col)
	_put(st, "disc", Transform3D(flat * Basis.from_scale(Vector3(r * 0.5, t + 0.5, r * 0.5)), Vector3.ZERO), hub)
	var n := maxi(10, int(r * 2.6))
	for i in n:
		var a := TAU * i / n
		# Each tooth is turned about Z so it points out from the centre.
		_put(st, "box", Transform3D(Basis(Vector3.BACK, a) * Basis.from_scale(Vector3(r * 0.22, TAU * r / n * 0.5, t)),
				Vector3(cos(a), sin(a), 0.0) * r * 0.93), col)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material(far)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Skyward has no walls: islands float on both sides instead, beyond CLIFF_GAP,
## at all heights. Returns their near edges, like _cliffs, for the waterfalls.
func _sky_islands(st: SurfaceTool, area: AABB) -> Dictionary:
	var faces := {-1: [], 1: []}
	for s: int in [-1, 1]:
		var z := area.end.z + 30.0
		while z > area.position.z - 90.0:
			var r := _rnd.randf_range(5.0, 14.0)
			var edge: float = area.end.x if s > 0 else area.position.x
			var x := edge + s * (CLIFF_GAP + r + _rnd.randf_range(0.0, 45.0))
			var y := _rnd.randf_range(area.position.y - 12.0, area.end.y + 10.0)
			_floating_island(st, Vector3(x, y, z), r)
			faces[s].append(Vector3(x - s * r * 0.97, y, z))
			z -= _rnd.randf_range(r * 2.0 + 6.0, r * 2.0 + 22.0)
	return faces


## A floating island: a round meadow on a slab of earth, a cone of rock
## hanging under it, and a few trees and rocks on top.
func _floating_island(st: SurfaceTool, c: Vector3, r: float) -> void:
	var squash := _rnd.randf_range(0.65, 1.0)          # a bit oval, along Z
	_put(st, "disc", Transform3D(Basis.from_scale(Vector3(r * 2.0, 0.8, r * 2.0 * squash)), c + Vector3(0, -0.4, 0)), _vary(MEADOW, 0.05))
	_put(st, "disc", Transform3D(Basis.from_scale(Vector3(r * 1.96, 2.0, r * 1.96 * squash)), c + Vector3(0, -1.8, 0)), _vary(EARTH, 0.05))
	var deep := r * _rnd.randf_range(1.2, 2.0)
	_put(st, "peak", Transform3D(Basis(Vector3.RIGHT, PI) * Basis.from_scale(Vector3(r * 1.9, deep, r * 1.9 * squash)),
			c + Vector3(0, -2.8 - deep / 2.0, 0)), _vary(SKY_ROCK[_rnd.randi() % SKY_ROCK.size()]))
	for i in _rnd.randi_range(1, int(r / 3.0) + 1):
		var at := c + Vector3(_rnd.randf_range(-0.6, 0.6) * r, 0.0, _rnd.randf_range(-0.6, 0.6) * r * squash)
		if _rnd.randf() < 0.75:
			_tree(st, at, _rnd.randf_range(0.8, 1.5))
		else:
			var sz := _rnd.randf_range(1.0, 2.2)
			_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(1.3, 0.8, 1.0) * sz), at), _vary(SKY_ROCK[1]))


## A round, leafy tree: a trunk and one or two balls of leaves.
func _tree(st: SurfaceTool, at: Vector3, s: float) -> void:
	_put(st, "trunk", Transform3D(Basis.from_scale(Vector3(0.4, 2.2, 0.4) * s), at + Vector3(0, 1.1 * s, 0)), BARK)
	var green := _vary(LEAVES[_rnd.randi() % LEAVES.size()], 0.04)
	_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(2.8, 2.4, 2.8) * s), at + Vector3(0, 3.0 * s, 0)), green)
	if _rnd.randf() < 0.5:
		_put(st, "rock", Transform3D(Basis.from_scale(Vector3(1.8, 1.6, 1.8) * s), at + Vector3(0.9 * s, 2.4 * s, 0.4 * s)), green.lightened(0.06))


## Puffs of cloud lying on the sea of cloud below the islands.
func _cloud_puffs(st: SurfaceTool, area: AABB) -> void:
	for i in 150:
		var w := _rnd.randf_range(10.0, 30.0)
		var at := Vector3(_rnd.randf_range(area.position.x - 90.0, area.end.x + 90.0), river_y + _rnd.randf_range(-1.0, 2.0),
				_rnd.randf_range(area.position.z - 160.0, area.end.z + 60.0))
		_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(w, w * 0.4, w * 0.7)), at),
				_vary(CLOUD if _rnd.randf() < 0.6 else CLOUD_SHADE, 0.02))


## Skyward's horizon: two rings of cloud banks, and far-off islands above them.
func _cloud_banks(st: SurfaceTool, c: Vector3) -> void:
	for layer in 2:
		var radius := 300.0 if layer == 0 else 240.0
		var col := BANK_FAR if layer == 0 else BANK_NEAR
		for i in 44:
			var ang := TAU * (i + _rnd.randf_range(-0.3, 0.3)) / 44.0
			var r := radius + _rnd.randf_range(-20.0, 20.0)
			var w := _rnd.randf_range(60.0, 140.0)
			var at := Vector3(c.x + cos(ang) * r, river_y + _rnd.randf_range(0.0, 25.0), c.z + sin(ang) * r)
			_put(st, "rock", Transform3D(Basis(Vector3.UP, _rnd.randf() * TAU).scaled(Vector3(w, w * 0.35, w * 0.6)), at), col)
	for i in 12:
		var ang := _rnd.randf() * TAU
		var at := Vector3(c.x + cos(ang) * 270.0, _rnd.randf_range(10.0, 70.0), c.z + sin(ang) * 270.0)
		var r := _rnd.randf_range(8.0, 20.0)
		_put(st, "disc", Transform3D(Basis.from_scale(Vector3(r * 2.0, 2.0, r * 2.0)), at), FAR_ISLAND)
		_put(st, "peak", Transform3D(Basis(Vector3.RIGHT, PI) * Basis.from_scale(Vector3(r * 1.9, r * 1.6, r * 1.9)),
				at + Vector3(0, -1.0 - r * 0.8, 0)), FAR_ISLAND.darkened(0.08))


## The eclipse, ahead and to the right: rings of red glow, streamers and a
## bright corona, and in front a black moon that slowly circles a little off
## centre (so the bright rim thickens on one side, then the other), and turns
## back while you rewind.
func _eclipse(st: SurfaceTool, c: Vector3) -> void:
	var pos := c + _sky_dir * 330.0
	var r := 24.0
	var f := _facing(pos, c)
	var sky := Color(0.42, 0.08, 0.14)
	for ring: Array in [[3.4, 0.1], [2.5, 0.22], [1.7, 0.45]]:   # [size, how bright], farthest first
		_put(st, "disc", Transform3D(f * Basis.from_scale(Vector3(r * ring[0] * 2.0, 0.2, r * ring[0] * 2.0)), pos + _sky_dir * ring[0] * 2.0),
				sky.lerp(Color(1.0, 0.6, 0.7), ring[1]))
	# Streamers: thin spikes pointing out from the rim, flat in the disc's plane.
	var u := f.x.normalized()
	var v := f.z.normalized()
	for i in 10:
		var a := TAU * (i + _rnd.randf_range(-0.25, 0.25)) / 10.0
		var out := u * cos(a) + v * sin(a)
		var length := r * _rnd.randf_range(0.6, 1.4)
		var b := Basis(out.cross(_sky_dir).normalized(), out, _sky_dir)   # Y along `out`
		_put(st, "pyramid", Transform3D(b * Basis.from_scale(Vector3(r * 0.22, length, 0.2)), pos + out * (r * 1.05 + length / 2.0) + _sky_dir * 1.0),
				Color(1.0, 0.65, 0.75))
	_put(st, "disc", Transform3D(f * Basis.from_scale(Vector3(r * 2.44, 0.2, r * 2.44)), pos + _sky_dir * 0.5), Color(1.0, 0.86, 0.9))
	# The moon, on a pivot that turns (see _process).
	var pivot := Node3D.new()
	pivot.name = "Eclipse"
	pivot.position = pos - _sky_dir * 1.0
	pivot.basis = Basis.looking_at(c - pos)
	add_child(pivot)
	var moon := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = 0.3
	disc.radial_segments = 40
	moon.mesh = disc
	moon.rotation.x = PI / 2.0                  # facing along the pivot's Z: at us
	moon.position.x = r * 0.1                   # a little off centre
	moon.material_override = _material(true)
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tint(moon, Color(0.03, 0.0, 0.02))
	pivot.add_child(moon)
	_spinners.append([pivot, 120.0])


# --- Building blocks --------------------------------------------------------

func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _add(node_name: String, st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## `far`: flat colour, no lighting and no fog (for the horizon).
func _material(far: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true            # the palette above is written in sRGB, like the editor's colour picker
	m.roughness = 0.95
	# Don't receive shadows either: a platform's shadow on the spire right under
	# it only shows up as a jagged dark band (the shadow map is too coarse there).
	m.disable_receive_shadows = true
	if far:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true
	return m


## Unshaded: full colour whatever the light, so in the dark these seem to glow.
## Fog still fades them with distance, like the rest of the landscape.
func _glow_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_receive_shadows = true
	return m


func _water(tiling: Vector2, flow: Vector2, streaks: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/water.gdshader")
	m.set_shader_parameter("tiling", tiling)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("streaks", streaks)
	return m


## How tall the next chunk of rock is, starting at height y and going down
## (spires) or up (walls). In the desert a chunk ends on the next stripe line,
## so every chunk is one stripe, at the same heights everywhere.
func _chunk_height(y: float, up: bool) -> float:
	if theme != "desert":
		return _rnd.randf_range(2.5, 5.5 if up else 5.0)
	var h: float
	if up:
		h = ceilf((y + 0.001) / BAND) * BAND - y
	else:
		h = y - floorf((y - 0.001) / BAND) * BAND
	return h if h > 0.4 else h + BAND


## The rock colour for a chunk centred at height y: a stripe in the desert, the
## next of the cycling stone shades in the gorge.
func _rock(y: float, shade: int) -> Color:
	if theme == "desert":
		return _vary(STRIPES[posmod(int(floorf(y / BAND)), STRIPES.size())], 0.03)
	var rocks := _rocks()
	return _vary(rocks[shade % rocks.size()])


## The theme's rock shades (not the desert: its rock comes in stripes).
func _rocks() -> Array:
	match theme:
		"night":
			return NIGHT_ROCK
		"machine":
			return IRON
		"sky":
			return SKY_ROCK
		"eclipse":
			return OBSIDIAN
	return ROCK


## A colour nudged a little lighter or darker, so neighbouring chunks differ.
func _vary(col: Color, amount := 0.05) -> Color:
	var f := _rnd.randf_range(1.0 - amount, 1.0 + amount)
	return Color(col.r * f, col.g * f, col.b * f)


## Add one shape (a unit-sized box, cone...) to the merged mesh, moved, turned
## and stretched by `xf`, in one colour. Each triangle gets its own normal
## (flat shading): that's what gives the faceted low-poly look.
func _put(st: SurfaceTool, kind: String, xf: Transform3D, col: Color) -> void:
	var shape: Array = _prim(kind)
	var v: PackedVector3Array = shape[0]
	var idx: PackedInt32Array = shape[1]
	for i in range(0, idx.size(), 3):
		var a := xf * v[idx[i]]
		var b := xf * v[idx[i + 1]]
		var c := xf * v[idx[i + 2]]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-10:
			continue
		n = n.normalized()
		# All our shapes are convex, so "outwards" is away from their centre.
		if n.dot((a + b + c) / 3.0 - xf.origin) < 0.0:
			n = -n
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


## Godot's built-in shapes, at unit size, as raw triangles (made once).
func _prim(kind: String) -> Array:
	if not _prims.has(kind):
		var m: PrimitiveMesh
		match kind:
			"box":
				m = BoxMesh.new()
			"cone":
				m = _cone(6)
			"peak":
				m = _cone(7)
			"pyramid":
				m = _cone(4)
			"hex":
				m = _cone(6, 0.5)                 # a six-sided column (basalt)
			"frustum":
				m = _cone(4, 0.36)
			"butte":
				m = _cone(7, 0.36)
			"disc":
				m = _cone(32, 0.5)                # a cylinder: top as wide as the bottom
			"spike":
				m = _cone(32, 0.0125)             # the column's cap: almost a point
			"trunk":
				var c := CylinderMesh.new()
				c.top_radius = 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				c.radial_segments = 5
				c.rings = 0
				m = c
			"rock":
				var r := SphereMesh.new()
				r.radius = 0.5
				r.height = 1.0
				r.radial_segments = 7
				r.rings = 3
				m = r
		var arrays := m.get_mesh_arrays()
		_prims[kind] = [arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX]]
	return _prims[kind]


## A cone (top 0) or, with a top radius, a cone with its tip cut off flat.
func _cone(segments: int, top := 0.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = 0.5
	c.height = 1.0
	c.radial_segments = segments
	c.rings = 0
	c.cap_top = top > 0.0
	return c
