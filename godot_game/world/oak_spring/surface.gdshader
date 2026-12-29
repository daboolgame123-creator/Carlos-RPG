shader_type canvas_item;
render_mode unshaded;

uniform int surface_kind = 0;
uniform vec4 ambient : source_color = vec4(1.0);
uniform sampler2D meadow : source_color, filter_nearest, repeat_enable;
uniform sampler2D road : source_color, filter_nearest, repeat_enable;
uniform sampler2D water : source_color, filter_nearest, repeat_enable;
varying vec2 ground_point;

void vertex() {
	ground_point = UV;
}

void fragment() {
	// The mesh stays in authored coordinates. Only sampling uses the pixel lattice.
	vec2 p = floor(ground_point * 0.5);
	vec3 tint;
	if (surface_kind == 0) {
		tint = texture(meadow, p / vec2(textureSize(meadow, 0))).rgb;
		tint *= 0.82 + floor(COLOR.g * 9.0) * 0.035;
	} else if (surface_kind == 2) {
		p.y += floor(TIME * 2.0);
		tint = texture(water, p / vec2(textureSize(water, 0))).rgb * vec3(0.92, 0.99, 0.96);
	} else {
		vec3 detail = texture(road, p / vec2(textureSize(road, 0))).rgb;
		tint = COLOR.rgb * (0.76 + detail * 0.48);
	}
	COLOR = vec4(tint * ambient.rgb, 1.0);
}
