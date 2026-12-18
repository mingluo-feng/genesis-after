// 世界本图和专题共用地块图集、条件染色与发光数据。
vec4 pigment(vec2 p, float id, float slot) {
	if (slot < 0.) { return vec4(0.); }
	if (slot >= 24.) {
		vec3 c = slot < 24.5 ? vec3(.69,.71,.35) : (slot < 25.5 ? vec3(.07,.34,.18) : vec3(.49,.44,.42));
		return vec4(c,.61);
	}
	vec4 paint = vec4(0.);
	vec4 dye = vec4(0.);
	if (use_paint) {
		paint = texture(tile_paint,vec2((id+.5)/256.,.75));
		dye = texture(tile_paint,vec2((id+.5)/256.,.25));
	}
	float period = paint.g != 0. ? abs(paint.g) : 48.;
	vec2 local = paint.g < 0. ? fract(p/period) : abs(fract(p/period)*2.-1.);
	vec2 cell = vec2(mod(slot,4.),floor(slot/4.));
	vec4 tile = texture(biome_atlas,(cell+(local*127.+.5)/128.)/vec2(4.,6.));
	if (paint.g == 0.) { return tile; }
	float luma = dot(tile.rgb,vec3(.28,.59,.13));
	vec3 color = mix(tile.rgb,dye.rgb*(.65+.7*luma),dye.a);
	if (paint.a > 0.) {
		float glow = .48+.92*noise2(p*.077)+.25*noise2(p*.25);
		color += (.065+tile.rgb*.36)*glow*paint.a;
	}
	return vec4(color,tile.a*paint.b);
}

// 在地图坐标中扰动采样中心。只混合同侧地块的预乘颜色，透明地块也占权重。
vec4 sample_tiles(vec2 uv, vec2 pixel, vec2 p, out float grove, out float water) {
	grove = 0.;
	vec4 sum = vec4(0.);
	float total = 0.;
	float center_id = texture(region_ids,uv).r;
	water = texture(biome_ids,vec2((center_id*255.+.5)/256.,.5)).b;
	vec2 warp = vec2(noise2(p*.32),noise2(p*.27+13.))-.5;
	int radius = 1;
	for (int i=-radius;i<=radius;i++) {
		for (int j=-radius;j<=radius;j++) {
			vec2 delta = vec2(float(i),float(j));
			vec2 pos = uv+pixel*2.*(delta+warp*1.5);
			float id = round(texture(region_ids,pos).r*255.);
			vec3 info = texture(biome_ids,vec2((id+.5)/256.,.5)).rgb;
			if (id<.5 || abs(water-info.b)>.5) { continue; }
			float weight = exp(-.7*dot(delta,delta));
			vec4 c = pigment(p,id,round(info.r*255.)-1.);
			total += weight;
			sum += vec4(c.rgb,1.)*(c.a*weight);
			grove += info.g*c.a*weight;
		}
	}
	if (sum.a<=0.) { return vec4(0.); }
	grove /= total;
	return vec4(sum.rgb/sum.a,sum.a/total);
}
