shader_type canvas_item;
render_mode unshaded;
uniform sampler2D ripples : filter_nearest, repeat_enable;
uniform vec4 tint : source_color;
uniform vec2 size;
uniform vec2 dir;
varying vec2 coord;
void vertex() {
	coord = vec2(dot(VERTEX,vec2(dir.y,-dir.x)),dot(VERTEX,dir))/size+vec2(.5,0.);
}
uniform float foam;
uniform float spray;
uniform float speed;
uniform float opacity;
float hash(vec2 p) {
	vec3 k = fract(p.xyx*vec3(.1031,.103,.0973));
	k += dot(k,k.yzx+33.33);
	return fract((k.x+k.y)*k.z);
}
void fragment() {
	vec2 p = floor(coord*size);
	float t = TIME*speed;
	float x = p.x;
	float y = p.y;
	float foot = size.y-22.;
	float lane = hash(vec2(floor(x/3.),7.));
	float streak = hash(vec2(x,floor((y-t*(60.+lane*65.))/15.)));
	float crest = texture(ripples,vec2(x*.023,(y-t*66.)*.012)).r;
	float a = smoothstep(0.,7.,y)*(1.-smoothstep(foot,foot+9.,y));
	float spread = abs(coord.x-.5)*2.;
	a *= 1.-smoothstep(.81,.99,spread+lane*.11);
	float light = .17+lane*.41+streak*.25+crest*.52;
	light += .32*(1.-smoothstep(0.,6.,abs(y-10.)));
	vec3 rgb = mix(tint.rgb*.68,vec3(.82,.99,.96),light);
	float grain = hash(p);
	float pulse = sin(t*5.+x*.24)+sin(t*3.-x*.41);
	float splash = (1.-smoothstep(3.,16.,abs(y-foot-pulse*2.)-grain*5.))*foam;
	splash *= 1.-smoothstep(.75,1.,spread);
	float phase = fract(t*1.67+hash(vec2(x,1.)));
	float mist = step(abs(y-foot+phase*(1.-phase)*92.),1.3)*step(.69,hash(vec2(x,2.)))*spray;
	float white = clamp(splash*(.68+grain)+mist,0.,1.);
	COLOR = vec4(mix(rgb,vec3(.92,1.,.96),white),max(a,white)*opacity);
}
