shader_type canvas_item;
render_mode unshaded;
uniform sampler2D ripples : filter_nearest, repeat_enable;
uniform sampler2D bed : filter_nearest, repeat_enable;
uniform sampler2D bank_tex : filter_nearest, repeat_enable;
uniform vec4 tint : source_color;
uniform float speed;
uniform float opacity;
uniform float depth;
uniform int mode = 0;
uniform float half_width;
uniform float bank;
uniform vec3 inlet;
uniform vec3 outlet;
#include "reflection.gdshaderinc"
float junction(vec2 p,vec3 end) {
	if (end.z<1.) {return 1.;}
	return smoothstep(end.z*.33,end.z*1.14,distance(p,end.xy));
}
varying vec2 world;
void vertex() { world = VERTEX; }

// ART01's two offset samples preserve motion through the phase wrap.
float advect(vec2 p, vec2 heading, float phase) {
	float a = fract(phase);
	float b = fract(phase+.5);
	vec2 first = texture(ripples,p-heading*a).rg;
	vec2 second = texture(ripples,p-heading*b).rg;
	vec2 strokes = mix(first,second,abs(a*2.-1.));
	return strokes.x+strokes.y*.55;
}

void fragment() {
	vec2 p = floor(world);
	float t = TIME*speed;
	vec2 tangent = vec2(dFdx(UV.x),dFdy(UV.x));
	vec2 dir = mode==3 ? tangent/max(length(tangent),.00000001) : vec2(.13,.05);
	float side = abs(2.*UV.y-1.);
	float edge = (1.-side)*half_width;
	vec3 soil = texture(bank_tex,p/128.).rgb;
	float rough = dot(soil,vec3(.7))-.82;
	float wave = sin(p.x*.13+p.y*.18+t*1.8)+.6*sin(p.y*.29-p.x*.07-t);
	if (mode==1) {
		float mix_bank = smoothstep(.0,bank*.88,edge+rough*bank*.7);
		COLOR = vec4(soil*(.83+.22*side),mix_bank*.96);
	} else {
		float shore = mode==3 ? edge : (mode==2 ? abs(UV.y-.5)*44. : 100.);
		float deep = smoothstep(0.,min(38.,half_width*.8+6.),shore+rough*5.)*depth;
		vec3 floor_color = texture(bed,p/128.).rgb;
		vec3 shallows = mix(floor_color, tint.rgb,.47)+vec3(.045,.08,.05);
		vec3 ink = mix(shallows,tint.rgb*vec3(.55,.68,.82),deep);
		float motion = advect(p/vec2(146.,92.),dir*vec2(.28,.39),t*.58);
		float glint = advect((p+vec2(36.,12.))/vec2(235.,148.),dir*.23,t*.33);
		ink += vec3(.49,.68,.62)*(motion*.56+glint*.27);
		ink += vec3(.011,.022,.024)*wave;
		ink = reflections(ink,p,motion,wave,glint);
		float lip = 1.-smoothstep(0.,3.,abs(shore-2.1-wave-rough*6.));
		ink = mix(ink,vec3(.81,.92,.75),lip*(.28+.2*wave));
		float alpha = opacity*(.88+.12*deep);
		if (mode==2) {
			alpha *= 1.-smoothstep(2.,22.,shore);
			alpha *= 1.-smoothstep(.5,.55,UV.y);
		}
		if (mode==3) {alpha *= junction(p,inlet)*junction(p,outlet);}
		COLOR = vec4(ink,alpha);
	}
}
