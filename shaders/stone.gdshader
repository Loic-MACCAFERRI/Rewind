// Cut stone for World 1's platforms (applied by scripts/level/scenery.gd).
//
//   - Tops are paved with 1 m flagstones: the joints still make a 1 m grid,
//     so judging a jump works exactly as with the plain grid material.
//   - Sides are laid blocks: rows 0.5 m high, every other row shifted half a block.
//   - Each stone gets its own shade, a bit of grain, and darker bevelled edges.
//   - Options: moss on the tops, cracks all over (crumbling tiles), glowing
//     joints (moving platforms), and a flash colour scripts can fade in.
//
// Static platforms are measured in world space (the stones line up across
// neighbouring blocks). Things that move use `local_space`, or the pattern
// would slide across them as they go.
shader_type spatial;

uniform vec3 stone : source_color = vec3(0.46, 0.46, 0.52);
uniform vec3 joint : source_color = vec3(0.22, 0.23, 0.29);
uniform float variation = 0.12;          // how different one stone is from the next
uniform vec3 moss : source_color = vec3(0.3, 0.42, 0.34);
uniform float moss_amount = 0.0;         // 0 = none
uniform float cracks = 0.0;              // 0 = none, 1 = cracked all over
uniform vec3 glow : source_color = vec3(0.25, 0.6, 1.0);
uniform float glow_energy = 0.0;         // > 0: the joints glow in this colour
uniform bool local_space = false;
uniform vec3 cell_offset = vec3(0.0);    // in local space: half the box size, so stones start at a corner
uniform float cell_size = 1.0;           // a stone's width in metres (a box uses its own size: one stone a face)
uniform float row_split = 0.5;           // side rows are this much of cell_size high (1 = one row, no shift)
uniform float self_glow = 0.0;           // > 0: the whole surface glows in `glow` (a pressed plate)
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);   // rgb = colour, a = how much (0..1)
uniform float roughness_value = 0.9;

varying vec3 p;
varying vec3 nrm;

void vertex() {
	if (local_space) {
		p = VERTEX + cell_offset;
		nrm = NORMAL;
	} else {
		p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	}
}

float hash(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
}

// Smooth random values between grid points (value noise), 0..1.
float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

// Crack lines: the borders of a Voronoi pattern (random cells). Returns how far
// we are from the nearest border; small = on a crack.
float crack_distance(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + hash2(i + g) - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return sqrt(d2) - sqrt(d1);
}

void fragment() {
	vec3 n = abs(nrm);
	bool top = n.y > n.x && n.y > n.z;
	vec2 q;        // position on this face, in metres
	vec2 cell;     // which stone we're on
	vec2 edge;     // distance to that stone's edges, in metres
	float cs = cell_size;
	if (top) {
		q = p.xz;
		vec2 g = q / cs;
		cell = floor(g);
		vec2 f = fract(g);
		edge = min(f, 1.0 - f) * cs;
	} else {
		q = n.x > n.z ? p.zy : p.xy;
		float rh = cs * row_split;                 // row height
		float row = floor(q.y / rh);
		float shift = row_split < 1.0 ? mod(row, 2.0) * 0.5 : 0.0;   // every other row shifted half a block
		float x = q.x / cs + shift;
		cell = vec2(floor(x), row) + vec2(17.0, 0.0);
		float fx = fract(x);
		float fy = fract(q.y / rh);
		edge = vec2(min(fx, 1.0 - fx) * cs, min(fy, 1.0 - fy) * rh);
	}
	float d = min(edge.x, edge.y);
	float aa = fwidth(d) * 1.5;
	float on_joint = 1.0 - smoothstep(0.02, 0.02 + aa, d);
	float bevel = 1.0 - smoothstep(0.03, 0.13, d);

	vec3 col = stone * (1.0 + (hash(cell) - 0.5) * 2.0 * variation);
	col *= 0.9 + 0.2 * (noise(q * 5.0) * 0.6 + noise(q * 19.0) * 0.4);
	col *= 1.0 - 0.2 * bevel;

	if (top && moss_amount > 0.0) {
		// Moss gathers in patches, and creeps out of the joints.
		float m = noise(q * 0.6 + 4.0) + (1.0 - smoothstep(0.0, 0.18, d)) * 0.35;
		col = mix(col, moss * (0.85 + 0.3 * noise(q * 9.0)), smoothstep(0.5, 0.8, m) * moss_amount);
	}

	float crack = 0.0;
	if (cracks > 0.0) {
		float c = crack_distance(q * 1.5 + hash(cell) * 9.0);
		float w = fwidth(c);
		// Fade the cracks out in the distance, where they'd only make a busy mesh.
		crack = (1.0 - smoothstep(0.025, 0.025 + w * 1.5, c)) * cracks * (1.0 - smoothstep(0.04, 0.12, w));
		col = mix(col, joint * 0.7, crack);
	}

	col = mix(col, joint, on_joint);
	col *= 1.0 - 0.18 * (1.0 - n.y);             // sides a bit darker than tops, like the grid
	col = mix(col, flash.rgb, flash.a);
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	EMISSION = glow * (glow_energy * on_joint + self_glow);
}
