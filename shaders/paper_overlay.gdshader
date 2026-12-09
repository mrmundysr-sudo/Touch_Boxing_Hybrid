shader_type canvas_item;
render_mode blend_mul;
// Final multiply pass over the whole frame: paper tooth + soft vignette, like a scanned pencil drawing.
uniform float vignette = 0.22;
float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1,0)), f.x), mix(h21(i + vec2(0,1)), h21(i + vec2(1,1)), f.x), f.y);
}
void fragment(){
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	float v = smoothstep(0.30, 0.78, length(c * vec2(1.0, 1.1)));
	float fiber = vn(FRAGCOORD.xy * 0.55) * 0.6 + vn(FRAGCOORD.xy * 0.13) * 0.4;
	float tooth = (fiber - 0.5) * 0.085;
	float k = 1.0 - v * vignette + tooth;
	COLOR = vec4(vec3(k * 0.995, k * 0.985, k * 0.965), 1.0);
}
