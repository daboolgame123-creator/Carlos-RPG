shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_map : filter_linear, repeat_enable;
uniform vec2 center;
uniform vec2 span;
uniform vec4 direct : source_color;
uniform vec4 ambient : source_color;
uniform vec4 grade;
uniform vec4 weather;
uniform vec3 phase;
uniform vec2 travel;
uniform vec2 bearing;
uniform float seconds;
uniform int count;
uniform vec4 lamps[16];
uniform vec3 hues[16];

float flakes(vec2 p, float scale, float density, bool snow) {
	vec2 cell = floor(p/scale);
	vec3 r = texture(noise_map,(cell+.5)/256.).rgb;
	vec2 offset = fract(p/scale)-.2-.6*r.xy;
	float side = dot(offset,vec2(bearing.y,-bearing.x));
	float along = dot(offset,bearing);
	if (snow) {
		side += sin(seconds*1.8+r.y*21.)*.105;
		return step(r.z,density)*step(max(abs(side),abs(along)),(.85+r.x*1.2)/scale);
	}
	return step(r.z,density)*step(abs(side),.68/scale)*step(abs(along),.12+.16*r.y);
}

void fragment() {
	vec3 base = texture(scene,SCREEN_UV).rgb;
	vec2 p = floor((UV-.5)*span+center);
	vec2 screen = floor(UV*vec2(960.,620.));
	vec3 clouds = texture(noise_map,(p-travel*80.)/46000.).rgb;
	float shade = smoothstep(.24,.78,clouds.r*.72+clouds.g*.28);
	float gray = dot(base,vec3(.28,.57,.15));
	vec3 surface = mix(vec3(gray),base,grade.z);
	surface = (surface-.36)*grade.y+.36;
	float snow = weather.z;
	float rain = weather.y;
	float cloud = weather.x;
	float mist = weather.w;
	vec3 key = direct.rgb * (1.+grade.w*vec3(.4,.035,-.4));
	key *= 1.-cloud*(.18+shade*.27);
	key = mix(key,key.bgr*vec3(.76,.91,1.),rain*.34);
	float highlight = smoothstep(.22,.88,gray);
	vec3 ink = surface * (key*(.76+highlight*.15)+ambient.rgb*(.22-.08*highlight)*(1.-phase.x*.54))*grade.x;
	ink += ambient.rgb*(.021+.023*phase.x);
	ink += vec3(.19,.072,.015)*phase.y*highlight+vec3(.095,.038,.049)*phase.z;
	ink = mix(ink,ink.bgr,cloud*.11);
	ink = mix(ink,vec3(.73,.83,.93)*(.49+gray*.65),snow*smoothstep(.25,.71,gray)*.68);
	if (mist>.001) {
		float fog = texture(noise_map,(p-travel*48.)/vec2(40000.,11500.)).b;
		fog = .24+fog*.42+shade*.17;
		vec3 hue = mix(vec3(.78,.825,.79),vec3(.23,.29,.46),phase.x);
		ink = mix(ink,hue+vec3(.15,.02,-.05)*phase.z,fog*mist);
	}
	for (int i=0;i<16;i++) {
		if (i>=count) { break; }
		vec4 lamp = lamps[i];
		vec2 v = (p-lamp.xy)/lamp.z;
		float a = max(0.,1.-dot(v,v));
		float glow = a*a*lamp.w*(.14+.61*phase.x+.22*phase.y+.1*cloud);
		ink += hues[i]*glow*(.11+base*.72+pow(a,12.)*.23);
	}
	if (rain>.001) {
		float drops = flakes(screen-travel*382.,25.,rain,false);
		drops += flakes(screen*1.34-travel*324.,28.,rain,false)*.58;
		ink += vec3(.29,.39,.47)*drops*min(1.,rain*3.);
	}
	if (snow>.001) {
		float dots = flakes(screen-travel*47.,31.,snow,true);
		dots += flakes(screen*1.56-travel*55.,29.,snow,true)*.7;
		ink = mix(ink,vec3(.96,.99,1.),min(.94,dots*min(1.,snow*3.)));
	}
	COLOR = vec4(ink,1.);
}
