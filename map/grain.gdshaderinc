float grain(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	h += dot(h, h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 d = fract(p);
	d = d*d*(3.-2.*d);
	return mix(mix(grain(cell),grain(cell+vec2(1.,0.)),d.x),
	           mix(grain(cell+vec2(0.,1.)),grain(cell+1.),d.x),d.y);
}

float rock(vec2 p) {
	float n = noise2(p*.72);
	float ridge = 1.-abs(2.*noise2(p*.23+n*.47)-1.);
	return ridge*ridge*.64+n*.24+noise2(p*1.83)*.12;
}
