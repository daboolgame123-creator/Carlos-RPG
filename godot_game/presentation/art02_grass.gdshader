shader_type canvas_item;
#include "res://presentation/art02_wind.gdshaderinc"

void vertex() {
	// All mesh rows at and below the roots are fixed, including the shadow.
	float tip = clamp(-VERTEX.y / 16.0, 0.0, 1.0);
	if (art02_breeze.y > 0.0 && tip > 0.0) {
		vec2 anchor = MODEL_MATRIX[3].xy;
		float wind = (art02_breeze.y > 1.0 ? 2.7 : 1.55) * gust(anchor);
		if (art02_breeze.y > 1.0) {
			vec2 separation = anchor - art02_breeze.zw;
			float touch = 1.0 - smoothstep(4.0, 32.0, length(separation));
			wind += clamp(separation.x * 0.24, -2.5, 2.5) * touch;
		}
		VERTEX.x += wind * tip * tip;
	}
}
