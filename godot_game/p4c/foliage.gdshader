shader_type canvas_item;
// One continuous illustration. Only the outer limbs move, and the lower
// trunk samples its original texels. Occlusion changes the prop's alpha.
uniform float phase = 0.0;
uniform float sway = 0.0;
uniform vec2 span = vec2(1.0);
uniform vec2 exposure = vec2(0.0);
uniform vec2 first_actor;
uniform vec2 second_actor;
varying vec4 vertex_tint;

void vertex() {
	vertex_tint = COLOR;
}

float reveals(vec2 pixel, vec2 center) {
	return 1.0 - smoothstep(0.63, 1.18, length((pixel - center) / vec2(24.0, 33.0)));
}

void fragment() {
	float tip = 1.0 - smoothstep(0.08, 0.64, UV.y);
	float lateral = smoothstep(0.04, 0.38, abs(UV.x - 0.5));
	float branch = mix(sin(TIME * 1.7 + phase), sin(TIME * 1.7 + phase + 0.9), UV.x);
	vec2 offset = round(sway * tip * vec2(branch * (0.55 + lateral), sin(TIME * 2.3 + phase) * lateral * 0.48));
	vec2 uv = UV - offset * TEXTURE_PIXEL_SIZE;
	vec2 pixel = UV * span;
	float cover = max(exposure.x * reveals(pixel, first_actor), exposure.y * reveals(pixel, second_actor));
	vec4 tint = vertex_tint;
	tint.a *= (1.0 - cover * 0.84) * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	COLOR = texture(TEXTURE, uv) * tint;
}
