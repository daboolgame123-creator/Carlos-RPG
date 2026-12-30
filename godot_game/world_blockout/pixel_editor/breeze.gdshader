shader_type canvas_item;
render_mode unshaded;
#include "res://presentation/art02_wind.gdshaderinc"
uniform vec2 wind;
void vertex() {
	vec2 point = (MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
	// Mesh vertices store crown displacement in red. Individual play sprites
	// use their local contact point, and only vegetation gets this material.
	float reach = COLOR.r<.998 ? COLOR.r*5. : clamp(-VERTEX.y*.057,0.,5.);
	VERTEX += wind*gust(point)*reach;
	COLOR.rgb = vec3(1.);
}
