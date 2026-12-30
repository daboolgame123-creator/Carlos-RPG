shader_type canvas_item;
render_mode unshaded;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 origin;
uniform float span;
uniform bool contours;
varying vec2 world;

void vertex() {
	world = VERTEX;
}

float height(vec2 p) {
	return texture(heights,(p-origin+8.0)/span).r*255.0-128.0;
}

float grain(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

// A broken seam runs between adjacent stones. The two planes catch different light.
vec3 stone(vec2 p, float face, float dust) {
	vec2 q = p*vec2(.034,.054);
	vec2 k = floor(q);
	vec2 f = fract(q);
	float nearest = 4.0;
	float next = 4.0;
	vec2 plane = vec2(0.);
	float hue = 0.0;
	for (int y=-1; y<=1; y++) {
		for (int x=-1; x<=1; x++) {
			vec2 n = vec2(float(x),float(y));
			float r = grain(k+n);
			vec2 d = f-n-.12-.76*vec2(r,grain(k+n+107.0));
			float dist = dot(d,d);
			if (dist<nearest) {
				next = nearest;
				nearest = dist;
				plane = d;
				hue = r;
			} else {
				next = min(next,dist);
			}
		}
	}
	float seam = next-nearest;
	float light = dot(plane,vec2(-.62,-.8));
	float facet = floor(4.0*(light+dust*.09))*.037;
	vec3 rock = mix(vec3(.32,.30,.255),vec3(.57,.52,.42),hue*.6+face*.4);
	rock += facet+dust*.065;
	if (seam < .15+dust*.06) {
		rock += light>0.0 ? .075 : -.078;
	}
	if (seam < .04+dust*.024) {
		rock *= .62;
	}
	return rock;
}

void fragment() {
	vec2 p = floor(world)+.5;
	float dust = grain(p)-.5;
	float chip = grain(floor(p/3.0))-.5;
	float lump = grain(floor(p/9.0))-.5;
	vec2 w = p+vec2(chip*2.0+dust,lump*2.0+chip+dust);
	float h = height(p);
	vec2 dx = vec2(9.0,0.0);
	vec2 grad = vec2(height(w+dx)-height(w-dx),height(w+dx.yx)-height(w-dx.yx))/18.;
	float grade = length(grad);
	float light = dot(grad,vec2(.56,.83));
	float occlusion = max((height(p-vec2(10.,14.))-h)*.024,(height(p-vec2(21.,30.))-h)*.012);
	float tone = clamp(light*.51-occlusion+h*.0012,-.58,.35);
	vec4 result = vec4(tone>0.0 ? vec3(.99,.90,.52) : vec3(.095,.106,.08),abs(tone));
	float edge = grade+chip*.14+lump*.17+dust*.085;
	if (edge>.48) {
		vec2 normal = grad/max(.01,grade);
		float rim = (height(w+normal*20.)+height(w-normal*20.)-2.*height(w))*.045;
		vec3 rock = stone(w+vec2(lump*2.,h*.19+chip),.5+.5*light/grade,dust);
		rock += clamp(light*.075-rim*.12,-.14,.145);
		if (rim<-.22 && edge<.93+chip*.35) {
			rock = mix(vec3(.26,.285,.125),vec3(.64,.65,.295),clamp(-rim+chip+dust*.42,0.,1.));
		}
		// Foreshorten the sun-facing back slope with an irregular grassy lip.
		float back = smoothstep(.22,.95,normal.y);
		float weight = smoothstep(.48,.78,edge)*(1.-back*smoothstep(-.42,.58,-rim+chip*.5)*.92);
		result = mix(result,vec4(rock,1.),weight);
	}
	if (contours) {
		vec2 cell = floor((p-origin)/16.)*16.+8.;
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
