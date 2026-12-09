shader_type canvas_item;
// Painted arena backdrop with a living crowd. A weight mask (0 on rafters, lamps and the ring, 1 on the stands)
// gates a smooth displacement field: idle swaying heads, and a bouncing surge when the crowd erupts. The crowd
// is also pushed back in value (darker, a little desaturated) so the fighters own the contrast.
uniform sampler2D crowd_mask : filter_linear;
uniform float t = 0.0;
uniform float energy = 0.0;
uniform float darken = 0.24;
uniform float flash = 0.0;

float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1,0)), f.x), mix(h21(i + vec2(0,1)), h21(i + vec2(1,1)), f.x), f.y);
}
void fragment() {
	float m = texture(crowd_mask, UV).r;
	vec2 cell = UV * vec2(46.0, 15.0);
	float sway = vn(cell + vec2(t * 0.35, 0.0)) - 0.5;
	float bounce = abs(sin(t * (7.0 + 2.0 * h21(floor(cell))) + h21(floor(cell)) * 6.283));
	vec2 off = vec2(sway * 0.0016, sway * 0.0022 - bounce * energy * 0.0042) * m;
	vec4 c = texture(TEXTURE, UV + off);
	float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 crowd = mix(c.rgb, vec3(lum) * vec3(1.02, 0.96, 0.88), 0.18) * (1.0 - darken);
	crowd *= 1.0 + energy * 0.10 + flash * 0.25;
	c.rgb = mix(c.rgb, crowd, m);
	COLOR = c;
}
