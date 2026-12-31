shader_type canvas_item;
render_mode unshaded;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 origin;
uniform float span;
uniform float step_size;
varying vec2 point;
void vertex() {point = VERTEX;}
void fragment() {
	float h = texture(heights,(point-origin+step_size*.5)/span).r*255.-128.;
	COLOR = vec4(0.,0.,max(0.,h)/128.,1.);
}
