shader_type canvas_item;
render_mode blend_mul;
// Damage art painted on paper, stored as (pixel / paper). Vertex alpha = strength: 0 leaves the skin untouched.
void fragment() {
	vec3 m = texture(TEXTURE, UV).rgb;
	COLOR = vec4(mix(vec3(1.0), m, clamp(COLOR.a, 0.0, 1.0)), 1.0);
}
