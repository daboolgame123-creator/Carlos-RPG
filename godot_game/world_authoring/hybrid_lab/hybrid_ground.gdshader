shader_type canvas_item;

uniform sampler2D materials : source_color, filter_nearest, repeat_disable;
uniform sampler2D blend_mask : filter_linear, repeat_disable;
uniform vec2 field_origin = vec2(0.0);
varying vec2 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec3 material_at(vec2 pixel, vec2 slot) {
	vec2 texel = mod(pixel, 256.0) + slot * 256.0 + vec2(0.5);
	return texture(materials, texel / 512.0).rgb;
}

void fragment() {
	vec2 pixel = floor(world_point);
	vec3 mask = texture(blend_mask, (pixel + vec2(0.5) - field_origin) / 1024.0).rgb;
	float road = (mask.r * 255.0 - 128.0) * 0.5;
	float river = (mask.g * 255.0 - 128.0) * 0.5;
	vec3 grass = material_at(pixel, vec2(0.0));
	vec3 meadow = material_at(pixel + vec2(87.0, 49.0), vec2(1.0, 0.0));
	float field = floor(smoothstep(0.36, 0.64, mask.b) * 5.0 + 0.5) / 5.0;
	vec3 ground = mix(grass, meadow, field);
	vec3 soil = material_at(pixel, vec2(0.0, 1.0));
	ground = mix(ground, soil, floor(smoothstep(-2.0, 1.0, road) * 3.0 + 0.5) / 3.0);
	vec3 bank = soil * vec3(0.89, 0.88, 0.79);
	ground = mix(ground, bank, smoothstep(-14.0, -4.0, river));
	vec3 water = material_at(pixel - vec2(31.0, 53.0), vec2(1.0, 1.0));
	water = mix(water * vec3(1.34, 1.19, 1.10), water * 0.85, floor(smoothstep(1.0, 29.0, river) * 6.0 + 0.5) / 6.0);
	if (river >= 0.0 && river < 1.3) {
		water *= 1.15;
	}
	COLOR *= vec4(mix(ground, water, step(0.0, river)), 1.0);
}
