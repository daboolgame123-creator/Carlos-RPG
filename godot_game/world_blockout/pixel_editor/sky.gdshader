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

uniform sampler2D coverage : filter_linear, repeat_disable;
uniform vec4 coverage_rect;
uniform float opacity = 1.;
uniform vec2 actor = vec2(-1024.);
uniform vec4 shaft;
uniform vec2 cone;
uniform vec4 beam_color : source_color;
uniform vec3 deposit;
uniform int quality;

vec3 mask_at(vec2 p) {
	return texture(coverage,(p-coverage_rect.xy)/max(coverage_rect.zw,vec2(1.))).rgb;
}

// Integrate sparse upstream samples in world space. Holes in sprite alpha
// transmit light. Relief blocks a ray only when it rises above that ray.
float transmission(vec2 p, vec3 here, vec2 axis, float jitter) {
	float visibility = 1.;
	float count_steps = quality==2 ? 8. : 4.;
	float reach = mix(118.,38.,shaft.w);
	for (int i=0;i<8;i++) {
		if (float(i)>=count_steps) {break;}
		float dist = (float(i)+.35+jitter*.38)*reach/count_steps;
		vec3 m = mask_at(p-axis*dist);
		float wall = smoothstep(.018,.076,m.b-here.b-dist*(.0011+.006*shaft.w));
		visibility *= 1.-max(wall,m.r*.83);
	}
	return visibility;
}

vec3 atmosphere(vec3 ink, vec2 p, float gray, float cloud_shadow) {
	vec3 here = mask_at(p);
	float solid = 1.-here.g;
	// Leave the moving character readable, while precipitation still passes in front.
	if (deposit.x+deposit.z>.001) {
		float radius = length((p-actor+vec2(0.,15.))/vec2(11.,18.));
		solid *= smoothstep(.86,1.31,radius);
	}
	vec3 noise = texture(noise_map,(floor(p/3.)+.5)/256.).rgb;
	if (shaft.z>.001) {
		vec2 axis = normalize(shaft.xy+vec2(0.,.32));
		float offset = dot(p,vec2(-axis.y,axis.x));
		float width = mix(13.,62.,cone.x);
		float u = (offset/width+seconds*.085)/256.;
		float grain = texture(noise_map,vec2(u, .42)).r;
		float strands = texture(noise_map,vec2(u*3.7,.72)).b;
		float beam = smoothstep(.46-cone.y*.23,.64+cone.y*.28,grain*.72+strands*.28);
		float light = transmission(p,here,axis,noise.g);
		float leaves = (1.-here.r*.74);
		// Scattered light above the crowns stays faint in closed canopy.
		float fringe = smoothstep(.29,.7,gray)*here.r;
		float slit = smoothstep(.52,.86,strands);
		float veil = (.026+beam*(.19+.24*slit))*light*leaves;
		veil += beam*(.04+.13*slit)*(.21+fringe);
		ink *= 1.-.21*(1.-light)*min(shaft.z,1.)*(1.-here.r*.62);
		ink += beam_color.rgb*veil*shaft.z*(1.-cloud_shadow*.75)*(.8+gray*.42);
	}
	if (deposit.z>.001) {
		float pool = texture(noise_map,p/vec2(10900.,4300.)).r;
		float film = smoothstep(.31,.89,pool*.7+noise.r*.22+gray*.26);
		float gleam = smoothstep(.54,.82,gray*.75+noise.g*.31)*(.55+.45*sin(seconds*2.+p.y*.43));
		ink *= 1.-deposit.z*solid*(.18+.22*film);
		ink += vec3(.56,.76,.92)*deposit.z*solid*(film*.12+gleam*.32);
	}
	if (deposit.x>.001) {
		vec3 top = mask_at(p-vec2(0.,5.));
		float cap = max(0.,here.r-top.r);
		float patch = texture(noise_map,p/vec2(7300.,4800.)).g;
		float cover = deposit.x*(.26+.74*deposit.y)+cap*.29+gray*.43-.12*here.r;
		float crust = smoothstep(.28,.55,cover-patch*.31-noise.b*.23-abs(here.b-top.b)*.87);
		float ice = (.22+gray*.93+noise.r*.08+cap*.18)*(1.-phase.x*.20);
		ink = mix(ink,vec3(.86,.94,1.)*ice,solid*crust*smoothstep(0.,.16,deposit.x)*(.64+.32*smoothstep(.22,.5,gray)));
	}
	return ink;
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
	if (quality>0) { ink = atmosphere(ink,p,gray,cloud*shade); }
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
	COLOR = vec4(mix(base,ink,opacity),1.);
}
