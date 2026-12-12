shader_type canvas_item;

// Render the two alternative surfaces over the same shoreline and depth.
uniform sampler2D ripples : filter_nearest, repeat_enable;
uniform sampler2D flow_map : filter_nearest, repeat_disable;
uniform sampler2D reflections : filter_nearest, repeat_disable;
uniform int prototype = 0;
uniform float flow_time = 0.0;
uniform int quality = 2;
uniform bool river = true;
uniform float lantern = 0.0;
uniform float dusk = 0.0;
uniform vec2 ripple_origin = vec2(0.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.989, 78.233))) * 43758.55);
}

void fragment() {
	vec4 field = texture(flow_map, UV);
	vec2 p = floor(UV / TEXTURE_PIXEL_SIZE);
	vec2 flow = (field.rg - vec2(128.0 / 255.0)) * 2.0;
	float t = flow_time;
	float crest;
	if (prototype == 0) {
		// Short, staggered animation cels drift in world-space strips.
		vec2 q = p - flow * mod(floor(t * 8.0), 24.0);
		vec2 tile = floor(q / vec2(29.0, 10.0));
		vec2 cell = mod(q, vec2(29.0, 10.0));
		float seed = grain(tile);
		float line = 1.0 - smoothstep(0.3, 1.3, abs(cell.y - 7.0 * seed));
		crest = line * smoothstep(3.0, 6.0, cell.x) * (1.0 - smoothstep(10.0 + seed * 14.0, 27.0, cell.x));
		crest *= 0.44 * max(0.0, sin(t * 2.7 + seed * 6.28));
	} else {
		// Analytic caustic ridges with no repeating texture.
		vec2 q = p - flow * mod(t, 5.0) * 8.0;
		float bend = q.y * 0.22 + 1.5 * sin(q.x * 0.08 - t * 0.7);
		float a = sin(q.x * 0.15 + bend);
		float b = sin(q.x * 0.26 - bend * 0.77 + t);
		float c = sin(q.y * 0.30 + q.x * 0.05 - t * 0.51);
		crest = smoothstep(1.58, 2.38, a + b + c) * 0.50;
	}
	if (!river) {
		float d = length((p - ripple_origin) * vec2(1.0, 1.6));
		crest *= 0.24;
		crest += (1.0 - smoothstep(0.55, 1.4, abs(d - 20.0 * fract(t * 0.37)))) * 0.25;
	}
	vec3 ink = mix(vec3(0.51, 0.75, 0.66), vec3(0.79, 0.88, 0.85), field.b);
	vec4 bed = texture(TEXTURE, UV);
	COLOR = tint * vec4(mix(bed.rgb, ink, field.a * crest), bed.a);
}
