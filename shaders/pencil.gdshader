shader_type canvas_item;
// Procedural graphite + coloured-pencil illustration.
// Vertex COLOR packing:  r = tone (0 paper .. 1 dark)   g = hatch angle seed
//                        b < 0.5 : legacy red-pencil mix (b / 0.49)
//                        b >= 0.5: watercolour wash, palette index floor((b - 0.5) * 32)  (see Pencil.W_*)
//                        a = 1 opaque paper base, <1 ink-only overlay (alpha)
// UV.x >= 50 marks "part space" fills; anything else is passed through untouched (strokes, UI).
uniform vec3 graphite = vec3(0.12, 0.12, 0.14);
uniform vec3 tint = vec3(0.70, 0.16, 0.14);
uniform vec3 paper = vec3(0.945, 0.915, 0.86);
uniform float boil = 0.0;

// Wash palette: the colour fully-lit paper takes on. Index 0 = bare paper.
const vec3 PAL[16] = vec3[16](
	vec3(1.00, 1.00, 1.00),   // 0  none
	vec3(0.98, 0.80, 0.66),   // 1  skin (Kid)
	vec3(0.80, 0.58, 0.44),   // 2  skin (Bruno)
	vec3(0.40, 0.58, 0.90),   // 3  royal blue (Kid trunks)
	vec3(0.82, 0.24, 0.22),   // 4  crimson (Bruno trunks)
	vec3(0.92, 0.26, 0.20),   // 5  red glove leather
	vec3(0.42, 0.34, 0.40),   // 6  black/oxblood glove leather
	vec3(0.84, 0.88, 0.93),   // 7  ring canvas
	vec3(0.88, 0.28, 0.24),   // 8  rope red
	vec3(0.36, 0.50, 0.86),   // 9  rope blue
	vec3(1.00, 0.99, 0.97),   // 10 rope white
	vec3(0.95, 0.78, 0.42),   // 11 gold
	vec3(0.34, 0.34, 0.50),   // 12 arena night
	vec3(0.66, 0.54, 0.52),   // 13 crowd (warm, desaturated)
	vec3(0.50, 0.42, 0.38),   // 14 hair
	vec3(0.66, 0.68, 0.74)    // 15 metal / post
);

varying vec2 puv;
varying vec4 pcol;

float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1,0)), f.x), mix(h21(i + vec2(0,1)), h21(i + vec2(1,1)), f.x), f.y);
}
// one hatch layer: returns ink coverage 0..1
float layer(vec2 p, float ang, float spacing, float tone, float gate, float seed){
	float ca = cos(ang), sa = sin(ang);
	vec2 d = vec2(ca, sa); vec2 n = vec2(-sa, ca);
	float s = dot(p, n) / spacing;
	s += (vn(p * 0.03 + seed) - 0.5) * 0.45;
	float id = floor(s);
	float f = fract(s);
	float r = h21(vec2(id, seed));
	// lines appear progressively as tone passes their personal threshold
	float on = smoothstep(gate + r * 0.22, gate + r * 0.22 + 0.14, tone);
	// stroke starts / ends along its length, with a pressure taper toward each end
	float t = dot(p, d) / 70.0 + r * 9.0;
	float sv = vn(vec2(t, id * 3.7 + seed));
	float seg = smoothstep(0.08, 0.34, sv);
	float press = 0.55 + 0.45 * smoothstep(0.08, 0.6, sv);
	float w = (0.08 + 0.06 * tone) * press;
	float cl = 1.0 - smoothstep(w * 0.5, w * 0.5 + 0.16, abs(f - 0.5));
	return cl * on * seg * (0.6 + 0.4 * press);
}
void vertex(){
	puv = UV;
	pcol = COLOR;
}
void fragment(){
	if (puv.x >= 50.0) {
	vec2 p = (puv - vec2(100.0, 0.0)) * 100.0; // part-space px
	float tone = clamp(pcol.r, 0.0, 1.0);
	float ang = 0.72 + (pcol.g - 0.5) * 0.34;   // one consistent key direction; parts differ only slightly
	float seed = floor(pcol.g * 977.0) * 0.37 + boil * 0.013;
	// slow boil: wobble coordinates a touch each boil step
	p += vec2(sin(boil * 1.7 + p.y * 0.03), cos(boil * 1.3 + p.x * 0.03)) * 0.7;
	// decode wash / legacy tint
	float washed = step(0.5, pcol.b);
	int idx = int(clamp(floor((pcol.b - 0.5) * 32.0), 0.0, 15.0));
	vec3 wc = washed > 0.5 ? PAL[idx] : vec3(1.0);
	float red = washed > 0.5 ? 0.0 : clamp(pcol.b / 0.49, 0.0, 1.0);
	// hatching: lit planes stay clean, strokes gather in the half-tones and cross in the core shadow
	float ink = 0.0;
	ink = max(ink, layer(p, ang, 4.4, tone, 0.24, seed));
	ink = max(ink, layer(p, ang + 1.0, 4.1, tone, 0.50, seed + 3.1));
	ink = max(ink, layer(p, ang - 0.62, 3.9, tone, 0.70, seed + 7.7));
	ink = max(ink, layer(p, ang + 1.75, 3.7, tone, 0.88, seed + 11.3));
	float grain = vn(p * 0.9 + boil * 0.31);
	float grain2 = vn(p * 0.21 + seed);
	if (pcol.a > 0.99) {
		// smooth graphite / watercolour modelling under the strokes (stumped tone)
		vec3 lit = paper * wc;
		vec3 shadow_hue = mix(vec3(0.50, 0.50, 0.62), wc * wc, 0.55 * washed);
		vec3 deep = lit * shadow_hue;
		float sm = smoothstep(0.02, 1.0, tone);
		vec3 base = mix(lit, deep, clamp(sm * 0.95, 0.0, 1.0));
		base = mix(base, base * 0.35, smoothstep(0.78, 1.0, tone));         // deepest shadows go near-black
		base *= 1.0 - (grain2 - 0.5) * 0.06 - (grain - 0.5) * 0.04 * tone;   // pigment granulation
		base = mix(base, base * mix(vec3(1.0), tint, 0.6), red * 0.6);
		vec3 ink_col = mix(graphite, deep * 0.42, 0.40 * washed);
		ink_col = mix(ink_col, tint * 0.8, red);
		float ink_a = clamp(ink * (0.42 + 0.50 * tone), 0.0, 1.0);
		COLOR = vec4(mix(base, ink_col, ink_a), 1.0);
	} else {
		// overlay: soft wash + strokes, alpha-blended
		float smudge = tone * 0.22 * (0.65 + 0.7 * grain);
		vec3 ink_col = mix(graphite, tint, red);
		float a = clamp(ink * 0.85 + smudge * 0.8, 0.0, 1.0) * pcol.a;
		COLOR = vec4(ink_col, a);
	}
	}
}
