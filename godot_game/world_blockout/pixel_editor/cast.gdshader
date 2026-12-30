shader_type canvas_item;
render_mode unshaded;
uniform bool enabled = false;
uniform vec4 sun;
uniform vec2 axis;
varying float strength;
varying float penumbra;
void vertex() {
	strength = COLOR.a;
	penumbra = 0.;
	if (COLOR.b>.8) {
		vec2 offset = (COLOR.rg-.5)*256.;
		if (enabled) {
			vec2 across = vec2(axis.y,-axis.x);
			vec2 original = vec2(.87,-.05)*offset.x-vec2(.46,.29)*offset.y;
			VERTEX += across*offset.x*.83-sun.xy*offset.y-original;
			strength *= sun.z*min(1.,length(sun.xy)*7.);
			penumbra = sun.w*clamp(-offset.y*.05,0.,1.);
		}
	} else if (enabled) {
		strength *= clamp(sun.z,.18,1.);
	}
}
void fragment() {
	float alpha = texture(TEXTURE,UV).a;
	if (penumbra>.03) {
		vec2 d = TEXTURE_PIXEL_SIZE*(1.+penumbra*2.);
		float blur = texture(TEXTURE,UV+d).a+texture(TEXTURE,UV-d).a;
		d.y = -d.y;
		blur += texture(TEXTURE,UV+d).a+texture(TEXTURE,UV-d).a;
		alpha = mix(alpha,blur*.25,penumbra*.81);
	}
	COLOR = vec4(.065,.115,.13,alpha*strength);
}
