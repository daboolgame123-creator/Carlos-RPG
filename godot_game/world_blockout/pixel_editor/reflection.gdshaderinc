uniform vec4 sunlight;
uniform float rainfall;
uniform float storm_time;

float ring(vec2 p,float seconds) {
	vec2 cell = floor(p);
	vec2 seed = fract(sin(mod(cell,71.)*mat2(vec2(7.13,27.31),vec2(11.71,6.17)))*318.9);
	float age = fract(seconds*1.52+seed.y);
	vec2 v = fract(p)-.28-.44*seed;
	v.y *= 1.55;
	float rim = 1.-smoothstep(.012,.042,abs(length(v)-(.028+.22*age)));
	return rim*(1.-age)*step(seed.x,rainfall*.73);
}

vec3 reflections(vec3 ink, vec2 p, float motion, float wave, float glint) {
	if (sunlight.z>.001) {
		float column = sin(p.x*.017+p.y*.003*sunlight.x+sunlight.x*3.2+wave*.11);
		float lane = smoothstep(-.18,.97,column);
		float ripple = sin(p.y*.57+p.x*.045+motion*5.+wave*.8+TIME*speed);
		float flecks = smoothstep(.70,1.11,ripple*.65+glint*.84+motion*.75);
		vec3 light = mix(vec3(.79,.92,1.),vec3(1.,.72,.19),sunlight.y);
		ink += light*(.135*lane+flecks*(.24+1.14*lane))*sunlight.z*(.66+.72*sunlight.y);
	}
	if (rainfall>.001) {
		float rings = ring(p/34.,storm_time)+ring((p+12.)/27.,storm_time*.93)*.72;
		ink += vec3(.53,.76,.84)*rings*min(1.,rainfall*3.);
	}
	return ink;
}
