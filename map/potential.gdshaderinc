// A 通道的整数域号隔离空洞和不同画布。未持有势能时不执行邻域插值。
vec4 field_sample(vec2 uv, int layer_index, int count, bool gradient_layer) {
	ivec2 size = textureSize(real_map,0);
	size.y /= count;
	vec2 pos = uv*vec2(size);
	ivec2 center = clamp(ivec2(pos),ivec2(0),size-1);
	ivec2 origin = ivec2(0,layer_index*size.y);
	vec4 here = texelFetch(real_map,origin+center,0);
	float zone = floor(here.a*.5);
	if (zone<.5) { return here; }
	vec2 delta = fract(pos)-.5;
	ivec2 shift = ivec2(sign(delta));
	vec4 east = texelFetch(real_map,origin+clamp(center+ivec2(shift.x,0),ivec2(0),size-1),0);
	vec4 south = texelFetch(real_map,origin+clamp(center+ivec2(0,shift.y),ivec2(0),size-1),0);
	vec4 corner = texelFetch(real_map,origin+clamp(center+shift,ivec2(0),size-1),0);
	if (floor(east.a*.5)!=zone) { east = here; corner = here; }
	if (floor(south.a*.5)!=zone) { south = here; corner = here; }
	if (floor(corner.a*.5)!=zone) { corner = here; }
	vec4 result = mix(mix(here,east,abs(delta.x)),mix(south,corner,abs(delta.x)),abs(delta.y));
	result.a -= zone*2.;
	// 非主属性的混合配比由所属地区单独确定。
	if (!gradient_layer) { result.r = here.r; }
	return result;
}

// 同一合成函数供底图和穿插在标注、关系线之间的专题使用。
void draw_field(vec2 uv, vec2 p, float id, float fiber, float strength, int layer_index, inout vec3 land, inout vec3 sea) {
	int row = layer_index*3;
	vec3 old_land = land;
	vec3 old_sea = sea;
	vec4 coat_color = texelFetch(real_table,ivec2(0,row),0);
	vec4 path_color = texelFetch(real_table,ivec2(0,row+1),0);
	vec3 blend = texelFetch(real_table,ivec2(0,row+2),0).rgb;
	bool gradient_layer = blend.z>.5;
	vec4 factors = field_sample(uv,layer_index,real_count,gradient_layer);
	// 地表渐变把覆盖率放在雪顶通道，作用于整层，零覆盖时各种混合方式均不影响底图。
	if (gradient_layer) {
		if (factors.b<=0.) { return; }
		blend.x *= factors.b;
		factors.b = 0.;
	}
	vec4 under = texelFetch(real_table,ivec2(int(id),row+0),0);
	if (under.a > 0.) {
		vec4 dye = texelFetch(real_table,ivec2(int(id),row+1),0);
		vec2 method = texelFetch(real_table,ivec2(int(id),row+2),0).rg;
		float amount = dye.a*factors.r;
		if (method.r > 3.5) {
			float slot = round(texture(biome_ids,vec2((id+.5)/256.,.5)).r*255.)-1.;
			vec4 art = pigment(p,id,slot);
			dye.rgb *= art.rgb;
			amount *= art.a;
		} else if (method.r > 2.5) {
			dye.rgb *= .76+.4*noise2(p*.58)+.18*fiber;
		} else if (method.r > 1.5) {
			dye.rgb *= .94+.09*noise2(p*1.5);
		} else if (method.r > .5) {
			dye.rgb *= .68+.65*rock(p);
		}
		vec3 material_color = mix(under.rgb,dye.rgb*mix(vec3(1.),under.rgb,method.g),amount);
		land = mix(land,material_color,under.a*strength);
		sea = mix(sea,material_color,under.a*strength);
	}
	vec3 snow = coat_color.rgb*(.96+.075*noise2(p*1.4));
	float sun = 1.+clamp(factors.g,-.72,.55);
	land = mix(mix(land,snow,factors.b)*sun,path_color.rgb,factors.a);
	sea = mix(mix(sea,snow,factors.b)*sun,path_color.rgb,factors.a);
	if (blend.y>1.5) {
		land = 1.-(1.-old_land)*(1.-land);
		sea = 1.-(1.-old_sea)*(1.-sea);
	} else if (blend.y>.5) {
		land *= old_land;
		sea *= old_sea;
	}
	land = mix(old_land,land,blend.x);
	sea = mix(old_sea,sea,blend.x);
}
