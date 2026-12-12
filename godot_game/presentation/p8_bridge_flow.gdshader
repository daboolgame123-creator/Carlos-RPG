shader_type canvas_item;
// Alpha comes from an authoring mask inside the existing river only.
varying vec2 local_point;
varying vec4 tint;
uniform float flow_time = 0.0;
void vertex() {
	local_point = VERTEX;
	tint = COLOR;
}
void fragment() {
	vec2 p = floor(local_point);
	float row = floor((p.y - floor(flow_time * 9.0)) / 5.0);
	float phase = fract(sin(row * 1.171) * 393.3);
	float dash = step(19.0, mod(p.x + 70.0 * phase - p.y * 0.15, 24.0));
	float thin = step(4.0, mod(p.y - floor(flow_time * 9.0), 5.0));
	float sparse = step(0.6, phase);
	float a = texture(TEXTURE, UV).a * dash * thin * sparse * 0.39;
	COLOR = tint * vec4(0.68, 0.77, 0.68, a);
}
