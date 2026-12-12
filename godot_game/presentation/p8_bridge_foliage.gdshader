shader_type canvas_item;
// P5D spatial fade stays upper-cover-only. Integer UV movement carries
// the canopy in a light breeze; trunk and foot remain fixed.
varying vec2 local_point;
varying vec4 tint;
uniform vec4 fade_area;
uniform vec4 subject0;
uniform vec4 subject1;
uniform vec4 subject2;
uniform vec4 subject3;
uniform float breeze_seed = 0.0;
uniform float breeze_time = 0.0;
float subject_mask(vec4 subject) {
	vec2 radii = vec2(max(subject.w, 1.0), max(subject.w * 1.35, 1.0));
	float d = length((local_point - subject.xy) / radii);
	return subject.z * (1.0 - smoothstep(0.45, 1.0, d));
}
void vertex() {
	local_point = VERTEX;
	tint = COLOR;
}
void fragment() {
	float up = 1.0 - smoothstep(-62.0, -26.0, local_point.y);
	float movement = round(sin(breeze_time * 1.16 + breeze_seed) * up * 1.22);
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
