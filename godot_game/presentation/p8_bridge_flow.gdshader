shader_type canvas_item;
// The baked alpha is the actual wetted channel, tapered before the banks.
varying vec2 local_point;
varying vec4 tint;
uniform float flow_time = 0.0;
void vertex() {
	local_point = VERTEX;
	tint = COLOR;
}
void fragment() {
	vec2 p = floor(local_point);
	float drift = flow_time * 5.0;
	float wave_y = p.y - drift;
	float row = floor(wave_y / 6.0);
	float seed = fract(sin(row * 1.171) * 393.3);
	float lane = mod(p.x + 83.0 * seed - p.y * (0.12 + 0.08 * seed), 28.0);
	float phase = mod(wave_y, 6.0);
	float crest = max(0.0, 1.0 - abs(phase - 3.0) * 0.72);
	float dash = smoothstep(19.0, 22.0, lane) * (1.0 - smoothstep(24.0, 28.0, lane));
	float sparse = smoothstep(0.55, 0.8, seed);
	float breath = 0.76 + 0.24 * sin(flow_time * 0.85 + seed * 6.28);
	float broad = smoothstep(0.91, 1.0, sin(p.x * 0.16 + p.y * 0.46 - flow_time * 1.8));
	float a = texture(TEXTURE, UV).a * (dash * crest * sparse * 0.26 * breath + broad * 0.035);
	COLOR = tint * vec4(0.68, 0.79, 0.75, a);
}
