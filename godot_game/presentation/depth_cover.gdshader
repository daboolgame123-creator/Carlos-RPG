shader_type canvas_item;
// Preserve the native texture/color exactly; modify alpha only in the
// authored upper cover region. The visual never changes physics or Z.
varying vec2 local_point;
uniform vec4 fade_area;
uniform vec4 subject0;
uniform vec4 subject1;
uniform vec4 subject2;
uniform vec4 subject3;
float subject_mask(vec4 subject) {
	vec2 radii = vec2(max(subject.w, 1.0), max(subject.w * 1.35, 1.0));
	float d = length((local_point - subject.xy) / radii);
	return subject.z * (1.0 - smoothstep(0.45, 1.0, d));
}
void vertex() {
	local_point = VERTEX;
}
void fragment() {
	if (local_point.x >= fade_area.x && local_point.x < fade_area.z &&
		local_point.y >= fade_area.y && local_point.y < fade_area.w) {
		float weight = max(max(subject_mask(subject0), subject_mask(subject1)),
			max(subject_mask(subject2), subject_mask(subject3)));
		COLOR.a *= 1.0 - 0.70 * clamp(weight, 0.0, 1.0);
	}
}
