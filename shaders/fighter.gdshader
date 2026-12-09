shader_type canvas_item;
// Illustrated fighter shading: warm rim light from the overhead ring lamps (alpha falloff above each texel),
// hit flash, sweat sheen (lifts the highlights), pain flush (warms the mid-tones). Cheap: 2 texture taps.
uniform float flash = 0.0;
uniform vec3 rim_col = vec3(1.0, 0.86, 0.62);
uniform float rim = 0.32;
uniform float wet = 0.0;
uniform float flush = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float up = texture(TEXTURE, UV - vec2(0.0, TEXTURE_PIXEL_SIZE.y * 5.0)).a;
	float edge = clamp(c.a - up, 0.0, 1.0);
	float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	c.rgb += rim_col * edge * rim * (0.4 + lum);
	c.rgb += wet * pow(lum, 3.0) * 0.45;
	c.rgb = mix(c.rgb, c.rgb * vec3(1.08, 0.94, 0.9), flush * smoothstep(0.2, 0.7, lum));
	c.rgb = mix(c.rgb, vec3(1.0, 0.97, 0.9), flash * 0.5);
	COLOR = c;
}
