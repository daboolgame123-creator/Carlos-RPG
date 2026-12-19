shader_type canvas_item;

uniform sampler2D meadow : source_color, repeat_enable, filter_nearest;
uniform sampler2D sward : source_color, repeat_enable, filter_nearest;
uniform sampler2D forest : source_color, repeat_enable, filter_nearest;
uniform vec2 center;
varying vec2 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 pixel = (floor(point) + 0.5) / 256.0;
	float wave = sin(point.y * 0.048) * 28.0 + sin(point.y * 0.017) * 43.0;
	float east = point.x - center.x + wave;
	float grove = smoothstep(-120.0, 36.0, east);
	float woods = smoothstep(230.0, 360.0, east);
	vec3 ink = mix(texture(meadow,pixel).rgb, texture(sward,pixel).rgb, grove);
	COLOR *= vec4(mix(ink, texture(forest,pixel).rgb, woods), 1.0);
}
