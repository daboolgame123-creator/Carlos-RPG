shader_type canvas_item;
#include "res://presentation/art02_wind.gdshaderinc"

varying vec2 local_point;
varying vec4 tint;
varying float broad_wind;
varying float detail_wind;
uniform vec4 fade_area;
uniform vec4 subject0;
uniform vec4 subject1;
uniform vec4 subject2;
uniform vec4 subject3;
uniform vec3 wind_shape = vec3(28.0, 67.0, 1.45);
float subject_mask(vec4 subject) {
	vec2 radii = vec2(max(subject.w, 1.0), max(subject.w * 1.35, 1.0));
	float d = length((local_point - subject.xy) / radii);
	return subject.z * (1.0 - smoothstep(0.45, 1.0, d));
}
void vertex() {
	local_point = VERTEX;
	tint = COLOR;
	broad_wind = gust(MODEL_MATRIX[3].xy);
	float phase = dot(MODEL_MATRIX[3].xy, vec2(0.029, 0.034));
	detail_wind = sin(art02_breeze.x * 2.27 + phase);
}
void fragment() {
	float movement = 0.0;
	if (art02_breeze.y > 0.0) {
		float tip = smoothstep(wind_shape.x, wind_shape.y, -local_point.y);
		float breeze = broad_wind * wind_shape.z * (art02_breeze.y > 1.0 ? 1.0 : 0.64);
		if (art02_breeze.y > 1.0) {
			breeze += detail_wind * 0.32 * sin(local_point.y * 0.18 + local_point.x * 0.11);
		}
		movement = round(breeze * tip);
	}
	vec2 source = UV - vec2(movement * TEXTURE_PIXEL_SIZE.x, 0.0);
	vec4 texel = texture(TEXTURE, source);
	if (local_point.x >= fade_area.x && local_point.x < fade_area.z &&
		local_point.y >= fade_area.y && local_point.y < fade_area.w) {
		float weight = max(max(subject_mask(subject0), subject_mask(subject1)),
			max(subject_mask(subject2), subject_mask(subject3)));
		texel.a *= 1.0 - 0.70 * clamp(weight, 0.0, 1.0);
	}
	COLOR = tint * texel;
}
