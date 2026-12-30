shader_type canvas_item;
render_mode unshaded;
// Heights and the collision overlay are read-only inputs supplied by TerrainView.
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 origin;
uniform float span;
uniform vec4 sun = vec4(.46,.29,1.,-1.);
uniform float step_size;
uniform bool contours;
uniform vec4 shale : source_color;
uniform vec4 sandstone : source_color;
uniform vec4 turf : source_color;
uniform sampler2D detail : filter_linear, repeat_enable;
varying vec2 world;

void vertex() {
	world = VERTEX;
}

float height(vec2 p) {
	return texture(heights,(p-origin+step_size*.5)/span).r*255.0-128.0;
}

vec3 noise_at(vec2 p) {
	return texture(detail,p/256.).rgb-.5;
}

// Tilted beds cut by occasional vertical fractures. The cut varies in scale
// across the rock mass, without outlining individual blocks.
vec3 outcrop(vec2 p, float h, vec3 mass, vec3 flakes, float grain, float light, float rim) {
	vec2 q = p + mass.xy*23. + flakes.xy*4.;
	float bed = q.y*.046+q.x*.009+h*.017+mass.z*.8;
	float face = q.x*.021-q.y*.006+mass.y*.4;
	vec3 chips = noise_at(vec2(q.x*.062,bed*2.7));
	float cut = fract(bed+chips.x*.28);
	float split = fract(face+chips.z*.065);
	float shelf = smoothstep(-.2,.29,chips.y+mass.y*.68);
	float joint = smoothstep(.01,.31,mass.x+flakes.z*.6);
	float plane = mass.x*.76+chips.y*.58+flakes.z*.15+(split-.5)*.24;
	float value = .66+floor(plane*5.)/5.+light*.32-clamp(rim,-1.,1.)*.28;
	vec3 rock = mix(shale.rgb,sandstone.rgb,clamp(value,0.,1.));
	rock += flakes.y*.068 + grain*.094 + chips.z*.04;
	rock += (cut < .145 ? .128 : cut > .91 ? -.12 : -.024)*shelf;
	rock += (split < .035 ? -.145 : split < .086 ? -.065 : split > .94 ? .07 : 0.)*joint;
	return rock;
}

void fragment() {
	vec2 p = floor(world)+.5;
	vec3 speck = noise_at(p+.5);
	vec3 flakes = noise_at(p/4.);
	vec3 mass = noise_at(p*vec2(.024,.036));
	vec2 w = p + mass.xy*9. + flakes.xy*3. + speck.xy;
	float h = height(p);
	vec2 dx = vec2(10.,0.);
	vec2 grad = vec2(height(w+dx)-height(w-dx),height(w+dx.yx)-height(w-dx.yx))/20.;
	float grade = length(grad);
	vec2 cast = sun.xy/max(.001,length(sun.xy));
	float light = dot(grad,sun.w<0. ? vec2(.56,.83) : cast);
	float reach = min(43.,length(sun.xy)*50.);
	float near_drop = height(p-(sun.w<0. ? vec2(10.,14.) : cast*reach*.43))-h;
	float far_drop = height(p-(sun.w<0. ? vec2(24.,34.) : cast*reach))-h;
	float occlusion = max(near_drop*.015,far_drop*.009);
	if (sun.w>.01) {
		vec2 blur = vec2(cast.y,-cast.x)*sun.w*9.;
		float side = height(p-cast*reach+blur)+height(p-cast*reach-blur)-2.*h;
		occlusion = mix(occlusion,side*.0045,sun.w*.74);
	}
	occlusion *= sun.z;
	// Broad illumination changes along the ramp. Preserve painted trail detail.
	float ramp = smoothstep(.04,.23,grade)*(1.-smoothstep(.42,.69,grade));
	float tone = clamp(light*.52-occlusion+h*.0014+ramp*clamp((h-32.)*.004,-.1,.15),-.64,.36);
	vec4 result = vec4(tone>0.0 ? vec3(.99,.90,.52) : vec3(.095,.106,.08),abs(tone));
	float edge = grade+flakes.z*.15+mass.y*.18+speck.x*.08;
	if (edge>.41) {
		vec2 normal = grad/max(.01,grade);
		float up = height(w+normal*24.);
		float down = height(w-normal*24.);
		float drop = max(0.,up-down);
		float rim = (up+down-2.*height(w))*.044;
		float exposure = smoothstep(24.,77.,drop);
		float back = smoothstep(.14,.93,normal.y);
		float rockiness = edge + exposure*.27 - back*.13;
		float weight = smoothstep(.48,.81,rockiness);
		weight *= 1.-back*smoothstep(-.76,.44,-rim+flakes.x*.52)*.93;
		float fringe = -rim+mass.z*.7+flakes.x*.54+speck.z*.31;
		float grass = smoothstep(.09,.52,fringe+back*.28)*smoothstep(.08,.46,-rim+.12);
		vec3 rock = outcrop(p,h,mass,flakes,speck.x,light/grade,rim);
		rock -= exposure*.038+clamp(rim,0.,1.)*.115;
		vec3 moss = turf.rgb + .034 + flakes.y*.25+speck.r*.11+mass.x*.10;
		rock = mix(rock,moss,grass*.88);
		weight *= 1.-smoothstep(.34,.9,fringe+back*.26)*.85;
		// Alpha-composite rock over the slope instead of erasing its shadow.
		float alpha = weight+result.a*(1.-weight);
		result = vec4(mix(result.rgb,rock,weight/max(alpha,.001)),alpha);
	}
	if (contours) {
		vec2 cell = (floor((p-origin)/step_size)+.5)*step_size;
		bool wall = texture(heights,cell/span).g>.5;
		if (wall || abs(h)>.4 || grade>.05) {
			float band = floor(h/12.);
			vec3 tint = mix(vec3(.12,.52,.68),vec3(1.,.82,.32),clamp(.35+band*.07,0.,1.));
			if (wall) { tint = vec3(.94,.26,.12); }
			if (abs(h)>1. && mod(h+6.,12.) < min(grade*1.7,2.)) { tint = vec3(1.); }
			result = vec4(tint,.62);
		}
	}
	COLOR = result;
}
