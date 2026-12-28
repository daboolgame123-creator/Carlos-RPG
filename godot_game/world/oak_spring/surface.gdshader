shader_type canvas_item;
render_mode unshaded;

uniform int surface_kind = 0;
uniform vec4 ambient : source_color = vec4(1.0);
varying vec2 ground_point;

float grain(vec2 point) {
	vec2 cell = floor(point);
	vec2 f = fract(point);
	vec2 s = f * f * (3.0 - 2.0 * f);
	vec4 seed = vec4(dot(mod(cell, 251.0), vec2(0.1031, 0.11369))) + vec4(0.0, 0.1031, 0.11369, 0.21679);
	vec4 n = fract(fract(seed) * (19.19 + fract(seed)) * 17.17);
	return mix(mix(n.x, n.y, s.x), mix(n.z, n.w, s.x), s.y);
}

void vertex() {
	ground_point = UV;
}

void fragment() {
	vec2 p = ground_point;
	float field = grain(p * 0.030) * 0.12 + grain(p * 0.19) * 0.09 + grain(p * 0.58) * 0.04 - 0.125;
	vec3 tint = COLOR.rgb;
	if (surface_kind == 2) {
		float current = grain(vec2(p.x * 0.082, p.y * 0.027 + TIME * 0.31));
		float ripple = sin(p.y * 0.16 + sin(p.x * 0.085) * 2.1 - TIME * 1.9);
		tint += vec3(0.07, 0.12, 0.12) * (smoothstep(0.50, 1.0, current) + max(0.0, ripple) * 0.10);
	} else {
		tint *= 1.0 + field * (surface_kind == 0 ? 2.2 : 1.25);
	}
	COLOR = vec4(tint * ambient.rgb, 1.0);
}
