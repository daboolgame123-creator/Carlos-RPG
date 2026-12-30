shader_type canvas_item;
render_mode unshaded;

uniform sampler2D meadow : source_color, repeat_enable, filter_nearest;
uniform sampler2D grass : source_color, repeat_enable, filter_nearest;
uniform sampler2D soil : source_color, repeat_enable, filter_nearest;
uniform sampler2D lane : source_color, repeat_enable, filter_nearest;
uniform sampler2D bank : source_color, repeat_enable, filter_nearest;
uniform sampler2D shallows : source_color, repeat_enable, filter_nearest;
uniform sampler2D deep : source_color, repeat_enable, filter_nearest;

uniform vec4 bounds;
uniform vec4 edges;
uniform vec4 corners;
uniform int kind;
uniform int count;
uniform vec2 controls[32];
uniform float radius;
uniform float strength;
uniform float softness;
varying vec2 position_on_surface;

void vertex() {
	position_on_surface = VERTEX;
}

// A world-aligned integer grid keeps the grain still when zooming or panning.
float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float distance_to_path(vec2 p) {
	vec2 delta = p - controls[0];
	float nearest = dot(delta, delta);
	for (int i = 1; i < count; i++) {
		vec2 section = controls[i] - controls[i - 1];
		vec2 from_start = p - controls[i - 1];
		float t = clamp(dot(from_start, section) / max(dot(section, section), 0.0001), 0.0, 1.0);
		delta = from_start - t * section;
		nearest = min(nearest, dot(delta, delta));
	}
	return sqrt(nearest);
}

vec3 turf(vec2 p, vec2 uv, float tuft) {
	float patch_mix = sin(p.x * 0.021 + sin(p.y * 0.032))
			+ sin(p.y * 0.027 - p.x * 0.011) + 0.6 * sin((p.x + p.y) * 0.043);
	float density = smoothstep(-1.4, 1.4, patch_mix + tuft * 0.84);
	vec3 field = texture(meadow, uv).rgb;
	vec3 blade = texture(grass, uv.yx + vec2(0.37, 0.13)).rgb;
	return mix(field, blade, density) * mix(vec3(0.99, 1.03, 0.98), vec3(0.85, 0.97, 1.02), density);
}

// Chipped stones with a thin dark foot and a light upper face. The pebble
// and bedrock brushes share one palette but use different cluster sizes.
vec3 mineral(vec2 p, vec2 uv, bool slab) {
	vec2 cell = slab ? vec2(17.0, 11.0) : vec2(6.0, 4.0);
	vec2 broken = p + vec2(1.7 * sin(p.y*0.44), 1.9 * sin(p.x*0.32)) + (grain(p)-0.5) * 1.8;
	vec2 grid = (broken + vec2(floor(broken.y / cell.y) * 3.0, 0.0)) / cell;
	float seed = grain(floor(grid));
	vec2 local = abs(fract(grid) - 0.5);
	float rim = max(max(local.x, local.y), (local.x + local.y) * 0.61);
	vec3 earth = texture(bank, uv).rgb;
	float tone = (earth.g - 0.4) * 0.6 + (seed - 0.5) * 0.16;
	vec3 stone = (slab ? vec3(0.48, 0.47, 0.42) : vec3(0.63, 0.57, 0.46)) + tone;
	stone += 0.09 * (1.0 - step(0.24, fract(grid.y))) - 0.08 * step(0.75, fract(grid.y));
	float edge = (slab ? 0.42 : 0.34) + seed * 0.08 + grain(p) * 0.07;
	return mix(earth * 0.91, stone, (1.0 - step(edge, rim)) * step(slab ? 0.04 : 0.25, seed));
}

vec3 boards(vec2 p) {
	vec2 delta = p - controls[0];
	vec2 direction = controls[1];
	float along = floor(dot(delta, direction));
	float across = floor(dot(delta, vec2(-direction.y, direction.x)));
	float line = mod(along, 14.0);
	float index = floor(along / 14.0);
	float grain_line = grain(vec2(along, floor(across / 25.0)));
	vec3 timber = vec3(0.65, 0.46, 0.28) * (0.82 + 0.21 * grain(vec2(index)) + 0.12 * grain_line);
	timber += 0.085 * (1.0 - step(1.0, line)) - 0.23 * step(12.0, line);
	float side = radius - abs(across);
	if (side < 8.0) {
		timber = vec3(0.41, 0.27, 0.18) * (0.82 + 0.15 * grain_line + 0.48 * step(5.0, side));
	} else if (abs(side - 12.0) < 1.4 && abs(line - 6.0) < 1.2) {
		timber *= 0.52;
	}
	return timber;
}

void fragment() {
	vec2 p = floor(position_on_surface) + 0.5;
	vec2 uv = p / 256.0;
	float fleck = grain(p) - 0.5;
	float tuft = grain(floor(p / 4.0)) - 0.5;
	float roughness = 2.6 * tuft + 1.2 * fleck + 2.0 * sin(p.y * 0.17 + sin(p.x * 0.09));
	vec3 ink = vec3(1.0);
	float coverage = 1.0;
	if (kind == -1) {
		ink = turf(p, uv, tuft);
	} else if (kind == 8) {
		ink = texture(deep, uv).rgb;
	} else if (kind == 9) {
		ink = boards(p);
	} else {
		float depth = radius - distance_to_path(p);
		if (kind == 7) {
			float edge = depth + roughness * 0.65;
			coverage = smoothstep(-21.0, -4.0, edge);
			vec3 shore = texture(bank, uv).rgb;
			vec3 water = mix(texture(shallows, uv).rgb, texture(deep, uv).rgb,
				smoothstep(2.0, min(48.0, radius), edge + 3.5 * tuft));
			float crest = (1.0 - smoothstep(0.3, 2.7, abs(edge - 2.8))) * (0.5 + tuft);
			ink = mix(shore, water + vec3(0.24, 0.34, 0.31) * crest, smoothstep(-2.0, 2.0, edge));
		} else {
			float feather = max(1.0, softness * radius);
			float fringe = roughness * min(radius * 0.08, 1.0) * min(feather * 0.1, 1.0);
			coverage = strength * smoothstep(0.0, feather, depth + fringe);
			if (kind == 0) {
				ink = texture(grass, uv).rgb * vec3(0.81, 0.97, 0.96);
			} else if (kind == 1 || kind == 6) {
				float wear = sin(p.x * 0.057 + p.y * 0.031) * 0.15 + 0.38 + 0.26 * tuft;
				ink = mix(texture(lane, uv).rgb, texture(soil, uv.yx).rgb, wear);
			} else if (kind == 2 || kind == 3) {
				ink = mineral(p, uv, kind == 3);
			} else if (kind == 4) {
				ink = texture(bank, uv).rgb;
			} else {
				ink = turf(p, uv, tuft);
			}
		}
	}
	vec4 d = vec4(p - bounds.xy, bounds.zw - p);
	vec4 near_edge = d + edges;
	vec4 near_corner = max(d, d.yzwx) + corners;
	vec4 dist = min(near_edge, near_corner);
	float margin = min(min(dist.x,dist.z),min(dist.y,dist.w));
	coverage *= smoothstep(0.0,24.0,margin + clamp(margin*0.15,0.0,1.0)*roughness);
	COLOR = vec4(ink, coverage) * COLOR;
}
