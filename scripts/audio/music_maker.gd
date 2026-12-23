class_name MusicMaker
## Every piece of music in the game, written as notes and turned into sound by
## code (no audio files, like the sound effects in Sfx, which plays these).
##
## How a track is written (see TRACKS):
##   - `root` is the home note (a MIDI number: 60 is the middle C of a piano,
##     +1 is one key up, +12 the same note an octave higher).
##   - `mode` picks 7 notes out of the 12, counted from the root (see MODES).
##     It gives a track its colour: major is bright, minor is sad, and so on.
##   - Notes are DEGREES of that scale: 1 is the root, 3 the third note, 8 the
##     root an octave up, 0 the note just under 1. So one tune can be moved into
##     another world just by changing its root and mode, and it can never hit a
##     note outside the scale.
##   - `chords` is one chord per bar: "4" plays degrees 4, 6 and 8 together.
##   - `lead` is the tune: bars split by "|", one entry per eighth note. A
##     number starts a note, "-" holds it, "." is silence.
##   - `arp` and `bass` are one-bar patterns inside the current chord: 1, 3, 5
##     are its three notes, 8 its first one an octave up.
##   - `drums` is one line per drum, "x" for a hit, "o" for a soft one.
##
## Tick's tune: nearly every track opens on 1 3 5: three steps up, for his
## three seconds. In the first ones the next bar brings it back down, 5 3 1:
## the same notes backwards, like a rewind.
##
## How it becomes sound: an instrument is a handful of pure tones added up
## (INSTRUMENTS). Each note is worked out once, kept, and added into the track
## wherever it's played. A note that rings past the end carries on at the
## beginning, so every track loops without a gap.

const RATE := 22050
## Every track is brought to the same loudness (the average level, 0..1).
const LOUDNESS := 0.13

const MODES := {
	"major": [0, 2, 4, 5, 7, 9, 11],
	"minor": [0, 2, 3, 5, 7, 8, 10],
	"harmonic": [0, 2, 3, 5, 7, 8, 11],     # minor, with a tense 7th note
	"dorian": [0, 2, 3, 5, 7, 9, 10],       # minor, but busy rather than sad
	"lydian": [0, 2, 4, 6, 7, 9, 11],       # major with a raised 4th: weightless
	"desert": [0, 1, 4, 5, 7, 8, 10],       # "Phrygian dominant": hot and dry
}

## partials: [how many times the note's pitch, how loud, how fast it dies away].
## ring: a struck sound that fades by itself in this many seconds.
## Without a ring, the note lasts as long as it's written, with an attack (time
## to come in) and a release (time to go).
const INSTRUMENTS := {
	"musicbox": {"ring": 1.6, "partials": [[1.0, 1.0, 3.0], [4.0, 0.3, 9.0], [6.3, 0.1, 16.0]]},
	"bell": {"ring": 3.0, "partials": [[1.0, 1.0, 1.6], [2.01, 0.4, 2.2], [2.76, 0.2, 4.0], [5.4, 0.08, 8.0]]},
	"guitar": {"ring": 1.5, "partials": [[1.0, 1.0, 2.6], [2.0, 0.6, 3.6], [3.0, 0.4, 5.0],
			[4.0, 0.25, 7.0], [5.0, 0.15, 9.0], [6.0, 0.1, 12.0]]},
	"marimba": {"ring": 0.8, "partials": [[1.0, 1.0, 6.0], [4.0, 0.3, 18.0], [10.0, 0.05, 40.0]]},
	"flute": {"attack": 0.07, "release": 0.18, "partials": [[1.0, 0.8, 0.3], [1.004, 0.35, 0.3],
			[2.0, 0.22, 0.3], [3.0, 0.07, 0.3]]},
	"pad": {"attack": 0.7, "release": 0.9, "partials": [[1.0, 0.6, 0.0], [1.004, 0.6, 0.0],
			[2.0, 0.2, 0.0], [2.005, 0.15, 0.0], [3.0, 0.07, 0.0]]},
	"bass": {"attack": 0.01, "release": 0.12, "partials": [[1.0, 1.0, 1.2], [2.0, 0.5, 2.0], [3.0, 0.2, 4.0]]},
	# For the fights: harder, with more high tones.
	"drive": {"attack": 0.004, "release": 0.05, "partials": [[1.0, 1.0, 4.0], [2.0, 0.6, 4.0], [3.0, 0.4, 5.0],
			[4.0, 0.3, 6.0], [5.0, 0.22, 7.0], [6.0, 0.16, 8.0], [7.0, 0.12, 9.0]]},
	"horn": {"attack": 0.02, "release": 0.12, "partials": [[1.0, 0.9, 0.8], [1.005, 0.4, 0.8], [2.0, 0.4, 1.0],
			[3.0, 0.32, 1.2], [4.0, 0.12, 2.0], [5.0, 0.14, 2.0]]},
}

# ------------------------------------------------------------- the tunes

const TUNE_TITLE := "1 3 5 - - - 4 -|4 - - - 5 3 1 -|2 - - - 4 - 2 -|2 - - - . . . ." \
		+ "|1 3 5 - - - 8 -|8 - - - 6 - 5 -|4 - 6 - 5 - 4 -|3 - - - . . . ." \
		+ "|8 - - - 6 - 8 -|7 - - - 5 - 3 -|6 - - - 4 - 6 -|5 - - - . . . ." \
		+ "|6 - - - 5 - 3 -|4 - - - 5 3 1 -|2 - - - 0 - 2 -|1 - - - . . . ."
const TUNE_DAWN := "1 3 5 - - - 4 -|2 - - - 5 3 1 -|3 - - - 1 - 3 -|4 - - - - - . ." \
		+ "|1 3 5 - - - 8 -|7 - - - 5 - 4 -|6 - - - 5 - 4 -|4 - - - . . . ." \
		+ "|8 - - - 6 - 5 -|6 - - - 4 - 6 -|5 - - - 3 - 1 -|2 - - - . . . ." \
		+ "|3 - 1 - 3 - 6 -|6 - - - 5 - 4 -|5 - - - 4 - 2 -|2 - - - . . . ."
const TUNE_NOON := "1 3 5 - - - 4 3|5 - - - 4 3 1 -|2 - - - 4 - 2 -|1 - - - . . . ." \
		+ "|1 3 5 - - - 6 5|6 - - - 4 - 6 -|4 - 6 5 4 - 2 -|1 - - - . . . ." \
		+ "|8 - - - 6 - 4 -|5 - - - 3 - 5 -|6 - 5 4 6 - 8 -|5 - - - . . . ." \
		+ "|7 - - - 9 - 7 -|6 - - - 4 - 2 -|2 - 4 - 2 - 2 -|1 - - - . . . ."
## (Three beats to the bar: a slow waltz.)
const TUNE_NIGHT := "1 3 5 - - -|3 - - - 1 -|3 - - - 5 -|4 - - - - -" \
		+ "|1 3 5 - - -|6 - - - 4 -|5 - - - 4 2|2 - - - - -" \
		+ "|8 - - - 6 -|7 - - - 5 -|6 - - - 4 -|5 - - - - -" \
		+ "|6 - - - 3 -|4 - - - 6 -|5 - - - 2 -|1 - - - - -"
const TUNE_WORKS := "1 3 5 - - - 4 -|5 - - - 5 3 1 -|4 - - - 6 - 4 -|1 - - - . . . ." \
		+ "|1 3 5 - - - 4 -|5 - - - 5 3 1 -|2 - - - 4 - 2 -|7 - - - . . . ." \
		+ "|7 - - - 5 - 3 -|5 - - - 3 - 5 -|6 - - - 4 - 6 -|8 - - - - - . ." \
		+ "|8 - 5 - 3 - 5 -|4 - - - 2 - 4 -|5 3 1 - - - . .|. . . . . . . ."
const TUNE_SKY := "1 3 5 - - - 4 -|6 - - - 4 - 2 -|3 - - - 5 - 8 -|9 - - - - - . ." \
		+ "|8 - - - 6 - 5 -|6 - - - 4 - 2 -|5 - 3 - 1 - 3 -|5 - - - - - . ." \
		+ "|7 - - - 5 - 7 -|8 - - - 6 - 8 -|9 - - - 8 - 6 -|6 - - - . . . ." \
		+ "|7 - 5 - 3 - 5 -|6 - - - 3 - 1 -|2 - - - 4 - 6 -|5 - - - - - . ."
const TUNE_ECLIPSE := "1 3 5 - - - 4 -|5 - - - 5 3 1 -|6 - - - 3 - 1 -|2 - - - . . . ." \
		+ "|1 3 5 - - - 8 -|6 - - - 4 - 6 -|5 - - - 7 - 5 -|7 - - - . . . ." \
		+ "|8 - - - 6 - 8 -|10 - - - 8 - 6 -|8 - - - 6 - 4 -|4 - - - . . . ." \
		+ "|3 - - - 1 - 3 -|2 - - - 0 - 2 -|1 - - - - - . .|. . . . . . . ."
## The Keeper's lullaby: what it hummed while it wound Tick's key. The memories
## play it on a music box. The last fight plays the same notes, in minor.
const TUNE_LULLABY := "1 3 5 - - -|4 - - 6 - 4|2 - - 4 - 2|3 - - - - -" \
		+ "|1 3 5 - - -|8 - - 6 - 5|6 - - 4 - 6|5 - - - - -" \
		+ "|8 - - 5 - 6|6 - - 4 - 1|5 - - 3 - 1|2 - - - - -" \
		+ "|1 3 5 - - -|4 - - 6 - 4|2 - - 0 - 2|1 - - - - -"

const CHORDS_TITLE := [1, 4, 7, 5, 1, 6, 4, 1, 6, 3, 4, 1, 6, 4, 5, 1]
const CHORDS_DAWN := [1, 5, 6, 4, 1, 5, 4, 4, 6, 4, 1, 5, 6, 4, 5, 5]
const CHORDS_NOON := [1, 1, 2, 1, 1, 4, 2, 1, 4, 1, 4, 1, 7, 2, 2, 1]
const CHORDS_NIGHT := [1, 6, 3, 7, 1, 4, 5, 5, 6, 3, 4, 1, 6, 4, 5, 1]
const CHORDS_WORKS := [1, 1, 4, 4, 1, 1, 7, 7, 3, 3, 4, 4, 1, 7, 1, 1]
const CHORDS_SKY := [1, 2, 1, 2, 6, 2, 1, 1, 3, 6, 2, 2, 3, 6, 2, 1]
const CHORDS_ECLIPSE := [1, 1, 6, 5, 1, 4, 5, 5, 6, 6, 4, 4, 6, 5, 1, 1]
const CHORDS_LULLABY := [1, 4, 5, 1, 1, 6, 4, 5, 6, 4, 1, 5, 1, 4, 5, 1]

# ------------------------------------------------------------- the tracks

## A layer is [instrument, loudness, octaves up or down, pattern]. The lead has
## no pattern (it plays `tune`), and neither has the pad (it holds each chord).
## `echo` repeats the lead: [how many eighth notes later, how loud].
const TRACKS := {
	"title": {"root": 57, "mode": "minor", "bpm": 80, "chords": CHORDS_TITLE, "tune": TUNE_TITLE,
		"lead": ["musicbox", 0.5, 1], "echo": [3, 0.35], "pad": ["pad", 0.13, 0],
		"arp": ["guitar", 0.13, 0, "1 . 5 . 8 . 5 ."], "bass": ["bass", 0.3, -1, "1 - - - 5 - - -"]},
	"credits": {"root": 62, "mode": "major", "bpm": 104, "chords": CHORDS_DAWN, "tune": TUNE_DAWN,
		"lead": ["flute", 0.4, 0], "echo": [3, 0.25], "pad": ["pad", 0.12, 0],
		"arp": ["musicbox", 0.2, 1, "1 3 5 8 5 3 5 3"], "bass": ["bass", 0.36, -2, "1 - - 1 5 - 1 -"],
		"drums": {"kick": "x . . . x . . .", "snare": ". . o . . . o .", "hat": "o o o o o o o o"}},
	# The memories, and the quiet parts of the endings.
	"memory": {"root": 62, "mode": "major", "bpm": 88, "steps": 6, "chords": CHORDS_LULLABY, "tune": TUNE_LULLABY,
		"lead": ["musicbox", 0.5, 1], "echo": [3, 0.2], "pad": ["pad", 0.07, 0],
		"arp": ["musicbox", 0.15, 0, "1 . 5 . 3 ."]},

	# --- The worlds
	# First Light: a guitar and a flute at sunrise.
	"w0": {"root": 62, "mode": "major", "bpm": 88, "chords": CHORDS_DAWN, "tune": TUNE_DAWN,
		"lead": ["flute", 0.34, 0], "echo": [3, 0.3], "pad": ["pad", 0.13, -1],
		"arp": ["guitar", 0.22, 0, "1 3 5 8 5 3 5 3"], "bass": ["bass", 0.3, -2, "1 - - - 5 - - -"]},
	# High Noon: a dry guitar and a hand drum, with long gaps.
	"w1": {"root": 64, "mode": "desert", "bpm": 98, "chords": CHORDS_NOON, "tune": TUNE_NOON,
		"lead": ["guitar", 0.5, 0], "echo": [3, 0.25], "pad": ["pad", 0.07, -1],
		"arp": ["marimba", 0.16, 0, "1 . . 5 . . 8 ."], "bass": ["bass", 0.36, -2, "1 - - 1 - - 5 -"],
		"drums": {"kick": "x . . o . . x .", "hat": ". o o . o o . o"}},
	# Midnight: bells, slowly, and almost nothing else.
	"w2": {"root": 61, "mode": "minor", "bpm": 84, "steps": 6, "chords": CHORDS_NIGHT, "tune": TUNE_NIGHT,
		"lead": ["bell", 0.4, 0], "echo": [4, 0.35], "pad": ["pad", 0.17, -1],
		"arp": ["musicbox", 0.1, 1, ". . 5 . 8 ."], "bass": ["bass", 0.26, -2, "1 - - - - -"]},
	# Clockwork: everything ticks, clanks and repeats.
	"w3": {"root": 62, "mode": "dorian", "bpm": 118, "chords": CHORDS_WORKS, "tune": TUNE_WORKS,
		"lead": ["guitar", 0.36, 0], "echo": [2, 0.2], "pad": ["pad", 0.06, -1],
		"arp": ["marimba", 0.34, 0, "1 5 3 5 8 5 3 5"], "bass": ["bass", 0.4, -2, "1 . 1 . 5 . 1 ."],
		"drums": {"kick": "x . . . x . . .", "clank": ". . . . x . . o", "tick": "x o x o x o x o"}},
	# Skyward: high, quick and light, with hardly any bass.
	"w4": {"root": 65, "mode": "lydian", "bpm": 112, "chords": CHORDS_SKY, "tune": TUNE_SKY,
		"lead": ["flute", 0.32, 0], "echo": [3, 0.35], "pad": ["pad", 0.14, 0],
		"arp": ["musicbox", 0.2, 1, "1 5 8 5 3 5 8 5"], "bass": ["bass", 0.24, -2, "1 - - - - - - -"],
		"drums": {"hat": "o . o . o . o ."}},
	# Eclipse: low, tense, with a heartbeat under it.
	"w5": {"root": 59, "mode": "harmonic", "bpm": 92, "chords": CHORDS_ECLIPSE, "tune": TUNE_ECLIPSE,
		"lead": ["bell", 0.36, 0], "echo": [3, 0.4], "pad": ["pad", 0.22, -1],
		"arp": ["marimba", 0.12, -1, "1 1 . 1 1 . 5 ."], "bass": ["bass", 0.4, -2, "1 - - - - - 1 -"],
		"drums": {"kick": "x x . . . . . .", "tick": "o . o . o . o ."}},

	# --- The fights. Each boss plays its own world's tune, faster and harder.
	"boss0": {"root": 57, "mode": "minor", "bpm": 126, "chords": CHORDS_DAWN, "tune": TUNE_DAWN,
		"lead": ["horn", 0.26, 0], "pad": ["pad", 0.08, 0], "bass": ["drive", 0.34, -2, "1 1 8 1 1 8 1 5"],
		"arp": ["marimba", 0.2, 1, "1 3 5 8 5 3 5 3"],
		"drums": {"kick": "x . . . x . . .", "snare": ". . x . . . x .", "tick": "x o x o x o x o"}},
	"boss1": {"root": 64, "mode": "desert", "bpm": 132, "chords": CHORDS_NOON, "tune": TUNE_NOON,
		"lead": ["horn", 0.24, 0], "pad": ["pad", 0.07, -1], "bass": ["drive", 0.34, -3, "1 . 1 1 8 1 5 1"],
		"arp": ["guitar", 0.2, 0, "1 5 8 5 1 5 8 5"],
		"drums": {"kick": "x . x . . x . .", "snare": ". . . . x . . o", "hat": "x o x o x o x o"}},
	"boss2": {"root": 61, "mode": "minor", "bpm": 144, "steps": 6, "chords": CHORDS_NIGHT, "tune": TUNE_NIGHT,
		"lead": ["horn", 0.24, 0], "pad": ["pad", 0.12, -1], "bass": ["drive", 0.34, -2, "1 . 5 . 8 5"],
		"arp": ["bell", 0.1, 1, "1 . 5 . 3 ."],
		"drums": {"kick": "x . . . . .", "snare": ". . x . x .", "hat": "o o o o o o"}},
	"boss3": {"root": 62, "mode": "dorian", "bpm": 138, "chords": CHORDS_WORKS, "tune": TUNE_WORKS,
		"lead": ["horn", 0.24, 0], "pad": ["pad", 0.06, -1], "bass": ["drive", 0.36, -3, "1 1 1 8 1 1 5 8"],
		"arp": ["marimba", 0.24, 0, "1 5 3 5 8 5 3 5"],
		"drums": {"kick": "x . x . x . x .", "clank": ". . x . . . x .", "tick": "x x x x x x x x"}},
	"boss4": {"root": 65, "mode": "dorian", "bpm": 146, "chords": CHORDS_SKY, "tune": TUNE_SKY,
		"lead": ["horn", 0.22, 0], "pad": ["pad", 0.12, 0], "bass": ["drive", 0.32, -3, "1 8 1 8 1 8 5 8"],
		"arp": ["musicbox", 0.2, 1, "8 5 3 1 8 5 3 1"],
		"drums": {"kick": "x . . x . . x .", "snare": ". . x . . . x .", "hat": "x x x x x x x x"}},
	# The Echo: a second lead, one bar late, always walking in the first one's steps.
	"boss5": {"root": 59, "mode": "harmonic", "bpm": 134, "chords": CHORDS_ECLIPSE, "tune": TUNE_ECLIPSE,
		"lead": ["horn", 0.24, 0], "echo": [8, 0.45], "pad": ["pad", 0.12, -1],
		"bass": ["drive", 0.36, -2, "1 1 . 1 1 . 8 5"], "arp": ["bell", 0.08, 1, "1 . . 5 . . 8 ."],
		"drums": {"kick": "x x . . x . . .", "snare": ". . . . x . . .", "tick": "o x o x o x o x"}},
	# The Keeper of Dawn: its own lullaby, turned into a fight.
	"keeper": {"root": 62, "mode": "harmonic", "bpm": 156, "steps": 6, "chords": CHORDS_LULLABY, "tune": TUNE_LULLABY,
		"lead": ["horn", 0.26, 0], "pad": ["pad", 0.12, -1], "bass": ["drive", 0.36, -3, "1 1 5 8 5 1"],
		"arp": ["musicbox", 0.24, 1, "1 3 5 8 5 3"],
		"drums": {"kick": "x . . x . .", "snare": ". . x . . x", "tick": "x o o x o o"}},
}

## Set to true to make a render give up quickly (the game is closing).
static var cancel := false


## Build a track: its samples, as 16-bit data for an AudioStreamWAV. Takes a
## second or so, which is why Sfx calls it on another thread: it only touches
## its own variables and the constants above.
static func render(track_name: String) -> PackedByteArray:
	return _finish(mix_track(TRACKS[track_name]))


## All the notes of a track added up, before its loudness is set.
static func mix_track(t: Dictionary) -> PackedFloat32Array:
	var steps: int = t.get("steps", 8)            # eighth notes in a bar
	var step := 60.0 / float(t.bpm) / 2.0         # seconds per eighth note
	var bars: int = t.chords.size()
	var mix := PackedFloat32Array()
	mix.resize(int(round(bars * steps * step * RATE)))
	var notes := {}                               # every note worked out so far

	# Tune (and its echo).
	var lead: Array = t.lead
	for n in tune_notes(t.tune):
		if cancel:
			return mix
		var sound := _note(notes, lead[0], pitch(t, n.degree, lead[2]), n.length * step)
		_add(mix, sound, n.at * step, lead[1])
		if t.has("echo"):
			_add(mix, sound, (n.at + t.echo[0]) * step, lead[1] * t.echo[1])

	for b in bars:
		if cancel:
			return mix
		var chord: int = t.chords[b]
		if t.has("pad"):
			for up in [0, 2, 4]:
				# Kept within one octave, so the chords glide instead of leaping.
				var degree: int = (chord + up - 1) % 7 + 1
				_add(mix, _note(notes, t.pad[0], pitch(t, degree, t.pad[2]), steps * step),
						b * steps * step, t.pad[1])
		for layer: String in ["arp", "bass"]:
			if not t.has(layer):
				continue
			var part: Array = t[layer]
			for n in tune_notes(part[3]):
				var degree: int = chord + n.degree - 1
				if layer == "bass" and chord > 4:
					degree -= 7                       # keep the bass low and close
				_add(mix, _note(notes, part[0], pitch(t, degree, part[2]), n.length * step),
						(b * steps + n.at) * step, part[1])
		for drum: String in t.get("drums", {}):
			var hits: PackedStringArray = t.drums[drum].split(" ")
			for i in hits.size():
				if hits[i] != ".":
					_add(mix, _drum(notes, drum), (b * steps + i) * step, 0.45 if hits[i] == "x" else 0.18)
	return mix


## A tune's notes: [{degree, at, length}], in eighth notes from the start.
static func tune_notes(tune: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := 0
	var held := false
	for token in tune.replace("|", " ").split(" ", false):
		if token == "-":
			if held:
				out[-1].length += 1
		elif token == ".":
			held = false
		else:
			out.append({"degree": int(token), "at": at, "length": 1})
			held = true
		at += 1
	return out


## The MIDI number of a degree of the track's scale, some octaves up or down.
static func pitch(t: Dictionary, degree: int, octaves := 0) -> int:
	var scale: Array = MODES[t.mode]
	return t.root + scale[posmod(degree - 1, 7)] + 12 * (floori((degree - 1) / 7.0) + octaves)


# ------------------------------------------------------------- the sounds

## One note of an instrument (from the ones already made, if it's there).
static func _note(notes: Dictionary, instrument: String, midi: int, length: float) -> PackedFloat32Array:
	var id := "%s %d %.3f" % [instrument, midi, length]
	if notes.has(id):
		return notes[id]
	var ins: Dictionary = INSTRUMENTS[instrument]
	var ring: float = ins.get("ring", 0.0)
	var release: float = ins.get("release", ring * 0.3)
	var attack: float = ins.get("attack", 0.002)
	var n := int((ring if ring > 0.0 else length + release) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hz := 440.0 * pow(2.0, (midi - 69) / 12.0)
	for p: Array in ins.partials:
		var f: float = hz * p[0]
		if f > RATE * 0.45:
			continue                                  # too high for this sample rate
		# A fading sine wave without calling sin() for every sample: each
		# sample comes from the last two (a "resonator"). Several times faster.
		var fade := exp(-p[2] / RATE)
		var turn := TAU * f / RATE
		var c1 := 2.0 * fade * cos(turn)
		var c2 := -fade * fade
		var y2: float = -sin(turn) * p[1] / fade
		var y1 := 0.0
		for i in n:
			out[i] += y1
			var y := c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
	# Come in and go out softly, or the note would click.
	var a := int(attack * RATE)
	for i in mini(a, n):
		out[i] *= float(i) / a
	var r := mini(int(release * RATE), n)
	for i in r:
		out[n - 1 - i] *= float(i) / r
	notes[id] = out
	return out


static func _drum(notes: Dictionary, drum: String) -> PackedFloat32Array:
	if notes.has(drum):
		return notes[drum]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(drum)                            # the same noise every time
	# [seconds, start pitch, end pitch, how much of it is noise, how fast it fades, softness]
	var d: Array = {"kick": [0.22, 130.0, 42.0, 0.0, 16.0, 1.0], "snare": [0.16, 190.0, 150.0, 0.75, 26.0, 0.5],
			"hat": [0.05, 0.0, 0.0, 1.0, 80.0, 0.9], "tick": [0.03, 2100.0, 1700.0, 0.2, 150.0, 1.0],
			"clank": [0.3, 830.0, 820.0, 0.1, 16.0, 1.0]}[drum]
	var out := PackedFloat32Array()
	out.resize(int(d[0] * RATE))
	var phase := 0.0
	var soft := 0.0
	for i in out.size():
		var at := float(i) / RATE
		phase += lerpf(d[2], d[1], exp(-at * 30.0)) / RATE
		var s := sin(TAU * phase)
		if drum == "clank":
			s = 0.5 * s + 0.4 * sin(TAU * phase * 2.63) + 0.3 * sin(TAU * phase * 4.1)
		s = lerpf(s, rng.randf_range(-1.0, 1.0), d[3])
		soft += (s - soft) * d[5]
		out[i] = soft * exp(-at * d[4]) * minf(i / 20.0, 1.0)
	notes[drum] = out
	return out


## Add a sound into the track at `at` seconds. What passes the end goes on at
## the beginning: that's what makes the loop seamless.
static func _add(mix: PackedFloat32Array, sound: PackedFloat32Array, at: float, loudness: float) -> void:
	var size := mix.size()
	var j := int(at * RATE) % size
	for s in sound:
		mix[j] += s * loudness
		j += 1
		if j == size:
			j = 0


## Bring the track to LOUDNESS and turn it into 16-bit samples. tanh() bends
## the highest peaks down gently instead of cutting them off.
static func _finish(mix: PackedFloat32Array) -> PackedByteArray:
	var power := 0.0
	for s in mix:
		power += s * s
	var gain := LOUDNESS / maxf(sqrt(power / mix.size()), 0.0001)
	var data := PackedByteArray()
	data.resize(mix.size() * 2)
	for i in mix.size():
		data.encode_s16(i * 2, int(tanh(mix[i] * gain) * 32000.0))
	return data
