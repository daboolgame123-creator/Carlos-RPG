shader_type canvas_item;

// Flow data is linear RG direction/speed, B depth, A wetted coverage.
// Composite the water and its painted bed in one canvas pass.
uniform sampler2D flow_map : filter_nearest, repeat_disable;
uniform sampler2D ripples : filter_nearest, repeat_enable;
uniform sampler2D reflections : filter_nearest, repeat_disable;
uniform sampler2D legacy_river : filter_nearest, repeat_disable;
uniform float flow_time = 0.0;
uniform int quality = 2;
uniform bool river = true;
uniform bool authored_reflections = false;
uniform bool legacy_edges = false;
uniform bool overlay_only = false;
uniform float lantern = 0.0;
uniform float dusk = 0.0;
uniform float point_scale = 1.0;
uniform vec2 ripple_origin = vec2(0.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// Two staggered resets keep a finite upstream displacement while the
// texture fades continuously across each reset.
float advect(vec2 coord, vec2 heading, float phase, bool secondary) {
	float a = fract(phase);
	float b = fract(phase + 0.5);
	float weight = abs(a * 2.0 - 1.0);
	vec2 first = texture(ripples, coord - heading * a).rg;
	vec2 second = texture(ripples, coord - heading * b).rg;
	vec2 strokes = mix(first, second, weight);
	return secondary ? strokes.g : strokes.r;
}

float expanding_ring(vec2 point, float phase, float radius) {
	float t = fract(phase);
	float distance = length(point * vec2(1.0, 1.65));
	float crest = 1.0 - smoothstep(0.45, 1.55, abs(distance - mix(3.0, radius, t)));
	return crest * smoothstep(0.0, 0.21, t) * (1.0 - smoothstep(0.28, 1.0, t));
}

vec4 water(vec4 field, vec2 point, vec2 uv, vec2 texel) {
	vec2 flow = (field.rg - vec2(128.0 / 255.0)) * 2.0;
	float wet = field.a;
	float depth = field.b;
	float t = flow_time;
	vec3 hue = mix(vec3(0.56, 0.76, 0.67), vec3(0.64, 0.84, 0.84), depth);
	hue = mix(hue, vec3(0.94, 0.72, 0.47), dusk * 0.38);
	float crest;
	vec4 mirror = vec4(0.0);
	if (river) {
		vec2 drift = flow * vec2(24.0, 29.0);
		float phase = t * 0.37 + 0.11 * sin(point.x * 0.072 + point.y * 0.033);
		crest = advect(point / vec2(160.0, 128.0), drift / vec2(160.0, 128.0), phase, false);
		if (quality > 0) {
			crest += advect((point + vec2(73.0, 29.0)) / vec2(222.0, 164.0),
				drift / vec2(222.0, 164.0), t * 0.25 + 0.19, true) * 0.64;
			if (legacy_edges || authored_reflections) {
				vec2 ripple = vec2(sin(point.y * 0.34 - t * 4.4) * 1.4, 0.0);
				mirror = texture(reflections, uv + ripple * texel);
				if (quality > 1) {
					mirror = mix(mirror, texture(reflections, uv + (ripple + vec2(2.0, -1.0)) * texel), 0.29);
				}
			}
		}
	} else {
		float first = expanding_ring(point - ripple_origin, t * 0.29 + 0.17, 18.0);
		float second = expanding_ring(point - ripple_origin - vec2(37.0, 9.0), t * 0.23 + 0.68, 13.0);
		crest = (first + second * 0.62) * 0.48;
		if (quality > 0) {
			crest += advect(point / vec2(205.0, 129.0), vec2(0.026, 0.012), t * 0.16, true) * 0.18;
		}
	}
	float foam = mirror.a * (0.36 + 0.50 * sin(point.x * 1.1 - point.y * 0.64 + t * 3.9));
	float glow = mirror.b * lantern * (0.25 + 0.75 * max(0.0, sin(point.y * 0.88 + t * 1.58)));
	vec3 ink = hue;
	float highlight = (crest * mix(0.40, 0.76, depth) + max(0.0, foam) * 0.65) * wet;
	// Premultiply the individual contributions for a single canvas blend.
	vec3 color = ink * highlight;
	float tree = mirror.r * wet * 0.32;
	float bridge = mirror.g * wet * 0.64;
	float lamp = glow * wet * 0.84;
	color += vec3(0.08, 0.22, 0.21) * tree + vec3(0.18, 0.29, 0.31) * bridge;
	color += vec3(0.93, 0.68, 0.37) * lamp;
	float alpha = highlight + bridge + tree + lamp;
	return vec4(color / max(alpha, 0.001), clamp(alpha, 0.0, 1.0));
}

void fragment() {
	vec4 bed = overlay_only ? vec4(0.0) : texture(TEXTURE, UV);
	vec4 field = texture(flow_map, UV);
	vec2 point = floor(UV / TEXTURE_PIXEL_SIZE);
	if (field.a > 0.005) {
		vec4 surface = water(field, point * point_scale, UV, TEXTURE_PIXEL_SIZE);
		float alpha = surface.a + bed.a * (1.0 - surface.a);
		bed.rgb = (surface.rgb * surface.a + bed.rgb * bed.a * (1.0 - surface.a)) / max(alpha, 0.001);
		bed.a = alpha;
	}
	if (legacy_edges) {
		float end_distance = min(point.y, (1.0 / TEXTURE_PIXEL_SIZE.y) - 1.0 - point.y);
		if (end_distance < 76.0) {
			// The original edge pixels already meet the adjacent basin.
			vec2 banks = point.y < 288.0
				? vec2(26.0, 124.0) + end_distance * vec2(0.54, 0.51)
				: vec2(122.0, 223.0) - (end_distance + 1.0) * vec2(0.52, 0.61);
			float across_bank = max(banks.x - point.x, point.x - banks.y);
			float coverage = 1.0 - smoothstep(3.0, 13.0, across_bank);
			float blend = coverage * (1.0 - smoothstep(0.0, 76.0, end_distance));
			vec2 legacy_uv = (point + vec2(631.5, 0.5)) / vec2(1536.0, 576.0);
			vec3 old = texture(legacy_river, legacy_uv).rgb;
			float alpha = mix(bed.a, 1.0, blend);
			bed.rgb = mix(bed.rgb * bed.a, old, blend) / max(alpha, 0.001);
			bed.a = alpha;
		}
	}
	COLOR = tint * bed;
}

