shader_type canvas_item;
// Presentation only. Pixel-snapped UV sway; trunk/collisions never move.
uniform float phase = 0.0;
void fragment() {
	vec2 uv=UV;
	uv.x+=floor(sin(TIME*1.4+UV.y*5.0+phase)*1.2)*(1.0-UV.y)*TEXTURE_PIXEL_SIZE.x;
	COLOR=texture(TEXTURE,uv)*COLOR;
}
