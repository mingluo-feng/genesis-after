// 按地区取材质色板，同类地块也可以分别改色。
uniform sampler2D land_field : filter_linear, repeat_disable;
uniform sampler2D material_rows : filter_nearest, repeat_disable;
uniform bool has_materials = false;
uniform bool bound_height = false;

vec3 paint_land(sampler2D heights, vec2 uv, vec2 pixel, vec4 tile, int id, vec4 flags) {
	bool grid_ink = flags.g>.5;
	bool canopy_on = flags.b>.5;
	bool soft = flags.a>.5;
	vec4 edge = texelFetch(material_rows,ivec2(id,9),0);
	vec4 snow_ink = texelFetch(material_rows,ivec2(id,10),0);
	float frost = edge.a;
	float imprint = snow_ink.a;
	vec3 palette[10];
	for (int i=0;i<10;i++) { palette[i]=texelFetch(material_rows,ivec2(id,i+1),0).rgb; }
	vec2 p=uv/pixel;
	vec3 limits=texelFetch(material_rows,ivec2(id,11),0).rgb;
	bool flat_ground=limits.g>.5;
	vec4 raw=texture(heights,uv);
	if (limits.r>.5) {raw=texelFetch(heights,ivec2(floor(p)),0);}
	if (bound_height) {raw.r=texelFetch(heights,ivec2(floor(p)),0).r;}
	if (flat_ground) {raw.r=128./255.;}
	float h=(raw.r*255.-128.)/126.;
	float fields = noise2(p*.14);
	float leaves = noise2(p*.45);
	float speckle = noise2(p*1.37);
	float patchiness = .46*fields+.32*leaves+.22*speckle-.5;
	if (limits.b>.5) {patchiness=0.;fields=.5;leaves=.5;speckle=.5;}
	float hills = smoothstep(.17,.55,h);
	vec2 offset = (vec2(fields,noise2(p*.17+5.))-.5)*6.2+vec2(leaves-.5,speckle-.5)*1.8;
	if(grid_ink) {offset*=.12;}
	vec4 local=limits.r>.5 ? raw : texture(heights,uv+offset*pixel);
	float cover = canopy_on ? mix(raw.g,local.g,.74)+.64*patchiness : 0.;
	float forest = smoothstep(.26,.59,cover)*(1.-smoothstep(.328,.51,h+patchiness*.19));
	float vigor = mix(raw.b,local.b,.39)+.64*patchiness;
	float valley = clamp(mix(local.a,raw.a,soft ? 0. : .26),0.,1.);
	vec3 dry=mix(palette[2],palette[4],valley);
	vec3 green=mix(palette[3],palette[5],valley);
	vec3 meadow=mix(dry,green,smoothstep(.05,.78,vigor));
	meadow=mix(meadow,soft ? vec3(.31,.46,.125) : palette[8],smoothstep(.09,.54,cover)*.78);
	meadow *= 1.+.32*patchiness+.16*(noise2(p*.047)-.5)+.14*(speckle-.5);
	vec3 woods=mix(palette[0],palette[1],smoothstep(.32,.97,cover));
	if (forest > 0.) {
		vec2 grove = vec2(p.x-.51*p.y,p.y+.51*p.x)+1.36*vec2(fields,leaves);
		float crown = .47*canopy(grove*.91)+.53*canopy(grove.yx*.384+speckle*.36);
		woods *= .95+.77*crown+.79*patchiness+.32*(speckle-.5);
		woods += (soft ? vec3(.192,.142,.034) : palette[0]*.42)*max(0.,crown+leaves-.58);
	}
	vec2 warp = vec2(fields-.5,noise2(p*.171+53.)-.5);
	vec2 detail_uv = uv+pixel*(2.65*warp+vec2(leaves-.5,speckle-.5)*.83)*hills;
	float height = (flat_ground || bound_height) ? raw.r : texture(heights,detail_uv).r;
	h = (height*255.-128.)/126.;

	float slope=0.;
	float cast=0.;
	float a=height;
	float b=height;
	if (lighting && !bound_height && !flat_ground) {
		vec2 ray = pixel*sun_dir;
		a = texture(heights,detail_uv-ray*.52).r;
		b = texture(heights,detail_uv+ray*.52).r;
		float local_slope = (b-a)*2.;
		float ahead = texture(heights,detail_uv-ray*2.5).r;
		float behind = texture(heights,detail_uv+ray*2.5).r;
		float broad = texture(heights,detail_uv+ray*5.).r-texture(heights,detail_uv-ray*5.).r;
		slope = local_slope*2.8 + (behind-ahead)*.67 + broad*.29;
		float shadow = max(ahead-height-.062,texture(heights,detail_uv-ray*6.).r-height-.138);
		shadow = max(shadow,texture(heights,detail_uv-ray*4.).r-height-.095);
		shadow = max(shadow,texture(heights,detail_uv-ray*8.5).r-height-.19);
		shadow = max(shadow,texture(heights,detail_uv-ray*11.).r-height-.235);
		cast = smoothstep(-.012,.135,shadow);
	}
	float rockiness = 0.;
	float snow = 0.;
	vec3 stone=palette[6];
	float flecks = 1.+.31*(speckle-.5)+.14*(leaves-.5);
	if (hills > 0.) {
		vec2 q = p + vec2(leaves,fields)*.82;
		float ridge = flutes(q,h);
		float peak = h*.754+.48*(ridge-.44)+.24*patchiness+.146*(noise2(p*.053)-.5);
		rockiness = smoothstep(.269,.426,peak+.036*hills);
		stone = mix(palette[6]*.8,soft ? vec3(.53,.48,.38) : mix(palette[7],palette[6],.16),ridge);
		stone = mix(stone,palette[7],smoothstep(.43,.91,peak)*.65);
		if(!bound_height) snow = smoothstep(frost,frost+(soft ? .19 : .185),peak+.10*(speckle-.5))*rockiness;
		stone *= flecks;
		if(lighting && !bound_height && !flat_ground) {
			float bevel = flutes(q+sun_dir*.38,2.*b-1.)-flutes(q-sun_dir*.38,2.*a-1.);
			slope += hills*(2.09*bevel+.53*(ridge-.46));
		}
	}
	vec3 surface = mix(meadow,woods,forest);
	surface = mix(surface,stone,rockiness);
	surface = mix(surface,palette[9]*flecks,snow);
	surface=mix(surface,surface*(.48+tile.rgb*1.12),imprint*step(.001,tile.a));
	if(grid_ink) {
		// 材质的方格纹样在地图坐标上平铺。金属接缝的起伏随实际地势减弱。
		vec2 cell=p/vec2(9.,8.);
		vec2 a=fract(cell);
		vec2 s=min(a,1.-a)*vec2(9.,8.);
		float border=min(s.x,s.y);
		float rim=1.-smoothstep(.04,.36,border);
		float emboss=1.-smoothstep(.0,.26,abs(border-.39));
		float channel=1.-smoothstep(.025,.168,abs(border-1.03));
		float pattern=grain(floor(cell));
		float pin=1.-smoothstep(.10,.43,length(s-vec2(1.04)));
		float face=1.-smoothstep(.21,.46,h);
		vec3 metal=surface*(.70+.4*pattern-.57*rim+.30*emboss);
		metal+=mix(texelFetch(material_rows,ivec2(id,12),0).rgb,texelFetch(material_rows,ivec2(id,13),0).rgb,valley)*(pin*.58+channel*.25*step(.38,pattern));
		surface=mix(surface,metal,face*.88);
	}
	vec3 color=surface;
	if (lighting && !bound_height && !flat_ground) {
		float sun = clamp(slope*.97,-.82,.69)*(.63+.38*hills);
		color = surface*(1.+sun*vec3(1.02,.95,.74));
		color += vec3(.119,.094,.051)*max(0.,sun)+vec3(.025,.042,.063)*max(0.,-sun);
		color = mix(color,color*vec3(.51,.61,.79)+vec3(.009,.026,.051),min(1.,cast));
	}
	// 高光柔和过渡到雪白，受光坡面保留岩石纹理。
	color = min(color,vec3(.82))+.19*(1.-exp(-max(color-.82,vec3(0.))*5.));
	color = mix(color,soft ? ink_sand : mix(palette[2],palette[9],.55),coast_power*.68*(1.-smoothstep(.0,.024+.017*fields,h)));
	return color;
}


// 厚度映射到透明度和色带。覆盖只读材质选区。
uniform sampler2D cover_field : filter_linear, repeat_disable;
uniform bool has_cover = false;
vec3 cover_color(vec2 uv,vec2 p,int id) {
	vec3 coat_palette[4];
	for(int i=0;i<4;i++) {coat_palette[i]=texelFetch(material_rows,ivec2(id,i+1),0).rgb;}
	vec4 ramp=texelFetch(material_rows,ivec2(id,5),0);
	vec4 data=texture(cover_field,uv);
	float depth=data.r;
	vec2 warp=vec2(noise2(p*.042),noise2(p*.063+15.));
	vec2 q=p+12.*warp+2.3*noise2(p*.27);
	vec2 lines=vec2(q.x-.5*q.y,q.y+.38*q.x);
	float wide=noise2(lines*vec2(.18,.66));
	float fine=noise2(lines*vec2(.38,1.52)+wide);
	float variation=.43*warp.x+.35*wide+.22*fine;
	vec3 floor_ink=coat_palette[0]*(.82+.25*variation+.19*data.g+.18*data.b+.09*(noise2(q*.96)-.5));
	depth*=.94+.38*(variation-.5);
	float opacity=smoothstep(0.,ramp.w,depth);
	vec3 dye=mix(coat_palette[2],coat_palette[3],smoothstep(ramp.x,ramp.z,depth));
	dye=mix(coat_palette[1],dye,smoothstep(ramp.x,ramp.y,depth));
	vec3 result=mix(floor_ink,dye,opacity);
	float light=smoothstep(.56,.91,wide*.56+fine*.44);
	light+=.26*smoothstep(.55,.81,noise2(lines*vec2(.57,1.8)+.8*fine));
	vec4 glint=texelFetch(material_rows,ivec2(id,6),0);
	vec4 froth=texelFetch(material_rows,ivec2(id,7),0);
	float line_depth=texelFetch(material_rows,ivec2(id,8),0).r;
	result+=glint.rgb*glint.a*((wide-.5)*.3+(fine-.5)*.18+light*(.18+warp.y*.49));
	float foam=(1.-smoothstep(.15,1.24,abs(depth-line_depth+1.6*(fine-.5))))*smoothstep(.33,.78,variation);
	result+=froth.rgb*froth.a*foam;
	return result;
}
