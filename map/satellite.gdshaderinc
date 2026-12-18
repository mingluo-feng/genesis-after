// 所有细节使用地理采样坐标，平移、缩放和回放时跟随地形。

// 两级弯曲的波纹。近岸由离岸距离主导，深水只保留低对比度的涌浪。
vec3 ocean(vec2 p, float h, float shore, vec4 ink) {
	vec2 current = vec2(noise2(p*.042),noise2(p*.063+15.));
	vec2 q = p + 12.*current + 2.3*noise2(p*.27);
	vec2 swell = vec2(q.x-.5*q.y,q.y+.38*q.x);
	float waves = noise2(swell*vec2(.18,.66));
	float chop = noise2(swell*vec2(.38,1.52)+waves);
	float glint = smoothstep(.56,.91,waves*.56+chop*.44);
	glint += .26*smoothstep(.55,.81,noise2(swell*vec2(.57,1.8)+.8*chop));
	float reef = .43*current.x+.35*waves+.22*chop;
	float shelf = shore*(.34+reef) + max(0.,-h)*25.;
	vec3 water = mix(ink_deep,mix(ink_deep,ink_shallow,.34),1.-smoothstep(2.,38.,shelf));
	water = mix(water,ink_shallow,1.-smoothstep(.1,10.+9.*(current.y-.5),shelf));
	water = mix(water,ink.rgb*(.58+.52*(1.-smoothstep(0.,34.,shelf))),ink.a);
	vec3 sparkle = ink_sparkle*sparkle_power*((waves-.5)*.3+(chop-.5)*.18+glint*(.18+current.y*.49));
	float foam = 1.-smoothstep(.15,.95,abs(shore-1.75+1.05*(chop-.5)));
	foam *= smoothstep(.39,.75,reef);
	return mix(water+sparkle,ink_foam,foam*foam_power);
}

const vec2 sun_dir = vec2(.642788,.766044);

// 同一树冠的西北面受光，东南侧落入相邻树冠的阴影。
float canopy(vec2 p) {
	vec2 cell = round(p);
	vec2 local = p-cell;
	float best = -1.;
	float light = 0.;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 corner = vec2(float(i),float(j));
			float r = grain(cell+corner);
			vec2 delta = local-corner-.94*(vec2(r,grain(cell+corner+23.))-.5);
			float height = .5+.31*r-dot(delta,delta);
			if (best < height) {
				best = height;
				light = .42*r;
				if (lighting) {light -= dot(delta,sun_dir);}
			}
		}
	}
	return (light-.2)*.57 + (best-.38)*1.08;
}

// 山体轮廓受原始高程约束，细沟顺着坡向延伸。在两侧采样同一表面求明暗。
float flutes(vec2 p, float h) {
	vec2 q = p*.123;
	q += vec2(noise2(q),noise2(q+29.))*.59;
	q += 1.32*h*vec2(.44,1.);
	float spine = 1.-abs(2.*noise2(q)-1.);
	vec2 gully = vec2(q.x-q.y*.73,q.y+q.x*.73)*1.75;
	float ledge = 1.-abs(noise2(gully+spine*.31)*2.-1.);
	float cracks = 1.-abs(2.*noise2(gully*2.21+.31*ledge)-1.);
	float strata_detail = abs(2.*noise2(vec2(p.x*.95-p.y*.47,p.y*.36+h*2.)+.28*cracks)-1.);
	return .48*spine*spine+.28*ledge*ledge+.17*cracks+.07*strata_detail;
}

vec3 terrain(sampler2D heights, vec2 uv, vec2 pixel, float h, float wet, float temp, vec4 ink, float grove_cover) {
	vec2 p = uv/pixel;
	float fields = noise2(p*.14);
	float leaves = noise2(p*.45);
	float speckle = noise2(p*1.37);
	float patchiness = .46*fields+.32*leaves+.22*speckle-.5;
	float moisture = wet+.42*patchiness+.095*(temp-.45);
	float hills = smoothstep(.17,.55,h);
	float forest = smoothstep(.44,.635,moisture)*(1.-smoothstep(.37,.55,h+patchiness*.21));
	forest = max(forest,grove_cover*smoothstep(.14,.57,moisture+.12)*(1.-smoothstep(.35,.52,h)));
	vec3 meadow = mix(vec3(.714,.501,.276),ink_low,smoothstep(.03,.31,moisture));
	meadow = mix(meadow,vec3(.55,.613,.237),smoothstep(.205,.5,moisture));
	meadow = mix(meadow,vec3(.22,.45,.16),smoothstep(.46,.58,moisture));
	meadow = mix(meadow,ink.rgb,ink.a);
	meadow *= 1.+.29*patchiness+.14*(noise2(p*.047)-.5)+.13*(speckle-.5);
	vec3 woods = mix(vec3(.28,.418,.109),ink_mid,smoothstep(.53,.845,moisture));
	woods = mix(woods,ink.rgb*mix(1.,.48,smoothstep(.53,.845,moisture)),ink.a);
	if (forest > 0.) {
		vec2 grove = vec2(p.x-.51*p.y,p.y+.51*p.x)+1.36*vec2(fields,leaves);
		float crown = .47*canopy(grove*.91)+.53*canopy(grove.yx*.384+speckle*.36);
		woods *= .95+.77*crown+.79*patchiness+.32*(speckle-.5);
		woods += vec3(.192,.142,.034)*max(0.,crown+leaves-.58);
	}
	vec2 warp = vec2(fields-.5,noise2(p*.171+53.)-.5);
	vec2 detail_uv = uv+pixel*(2.65*warp+vec2(leaves-.5,speckle-.5)*.83)*hills;
	float height = texture(heights,detail_uv).r;
	h = (height*255.-128.)/126.;
	float a=height;
	float b=height;
	float slope=0.;
	float cast=0.;
	if (lighting) {
		vec2 ray = pixel*sun_dir;
		a = texture(heights,detail_uv-ray*.52).r;
		b = texture(heights,detail_uv+ray*.52).r;
		float local_slope = (b-a)*2.;
		float ahead = texture(heights,detail_uv-ray*2.5).r;
		float behind = texture(heights,detail_uv+ray*2.5).r;
		float broad = texture(heights,detail_uv+ray*5.).r-texture(heights,detail_uv-ray*5.).r;
		slope = local_slope*2.8 + (behind-ahead)*.67 + broad*.29;
		float shadow = max(ahead-height-.062,texture(heights,detail_uv-ray*6.).r-height-.138);
		shadow = max(shadow,texture(heights,detail_uv-ray*11.).r-height-.235);
		cast = smoothstep(.0,.093,shadow);
	}
	float rockiness = 0.;
	float snow = 0.;
	vec3 stone = ink_high;
	float flecks = 1.+.31*(speckle-.5)+.14*(leaves-.5);
	if (hills > 0.) {
		vec2 q = p + vec2(leaves,fields)*.82;
		float ridge = flutes(q,h);
		float peak = h*.754+.48*(ridge-.44)+.24*patchiness+.146*(noise2(p*.053)-.5);
		rockiness = smoothstep(.282,.44,peak+.079*abs(slope))*step(.000001,hills);
		stone = mix(vec3(.267,.25,.178),vec3(.552,.492,.362),ridge);
		stone = mix(stone,ink_high,smoothstep(.39,.77,peak));
		snow = smoothstep(.606,.804,peak+.17*(.32-temp)+.10*(speckle-.5))*rockiness;
		stone = mix(stone,ink.rgb*(.72+.5*ridge),ink.a)*flecks;
		if (lighting) {
			float bevel = flutes(q+sun_dir*.38,2.*b-1.)-flutes(q-sun_dir*.38,2.*a-1.);
			slope += hills*(2.09*bevel+.53*(ridge-.46));
		}
	}
	vec3 surface = mix(meadow,woods,forest);
	surface = mix(surface,stone,rockiness);
	surface = mix(surface,ink_snow*flecks,snow);
	float sun = clamp(slope,-.82,.80)*(.63+.38*hills);
	vec3 color = surface*(1.+sun*vec3(1.02,.95,.74));
	color += vec3(.119,.094,.051)*max(0.,sun)+vec3(.025,.042,.063)*max(0.,-sun);
	color = mix(color,color*vec3(.51,.61,.79)+vec3(.009,.026,.051),min(1.,cast));
	// 高光柔和过渡到雪白，受光坡面保留岩石纹理。
	color = min(color,vec3(.82))+.19*(1.-exp(-max(color-.82,vec3(0.))*5.));
	color = mix(color,ink_sand,coast_power*.75*(1.-smoothstep(.0,.014+.011*fields,h)));
	return color;
}
