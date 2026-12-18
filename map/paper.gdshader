shader_type canvas_item;
render_mode unshaded;

uniform int real_count = 0;
uniform int real_limit = 5;
uniform sampler2D real_map : filter_nearest, repeat_disable;
uniform sampler2D real_table : filter_nearest, repeat_disable;
uniform bool use_biomes = false;
uniform bool canvas_gaps = false;
uniform bool use_paint = false;
uniform bool use_features = false;
uniform bool entity_focus = false;
uniform float texture_opacity = 1.;
uniform float feature_opacity = 1.;
uniform float field_opacity = 1.;
uniform bool has_basins = false;
uniform bool fluid_sample = false;
uniform vec4 sample_color;
uniform float vegetation_opacity = 1.;
uniform sampler2D feature_table : filter_nearest, repeat_disable;
uniform sampler2D original_ground : filter_linear, repeat_disable;
uniform sampler2D tile_paint : filter_nearest, repeat_disable;
uniform sampler2D biome_ids : filter_nearest, repeat_disable;
uniform sampler2D biome_atlas : filter_linear, repeat_disable;
uniform sampler2D colors : filter_nearest, repeat_disable;
uniform sampler2D tile_colors : filter_nearest, repeat_disable;
uniform bool show_tiles = false;
uniform bool annual_surface = false;
uniform sampler2D year_data : filter_nearest, repeat_disable;
uniform float selected = -1.0;
uniform float hovered_district = -1.0;
const vec3 ink_low = vec3(191.,171.,89.)/255.;
const vec3 ink_mid = vec3(8.,52.,32.)/255.;
const vec3 ink_high = vec3(90.,89.,85.)/255.;
const vec3 ink_snow = vec3(203.,212.,221.)/255.;
uniform bool extend_sea = true;
uniform vec3 ink_shallow = vec3(.03529,.5098,.50588);
uniform vec3 ink_deep = vec3(.00784,.14118,.19216);
uniform vec3 ink_sand = vec3(.96,.834,.55);
uniform vec3 ink_coast = vec3(.98039,.94118,.72157);
uniform vec3 ink_sparkle = vec3(.027,.12,.145);
uniform vec3 ink_foam = vec3(.38,.52,.426);
uniform vec3 ink_pool = vec3(.32,.68,.65);
uniform float coast_power = 1.;
uniform float sparkle_power = 1.;
uniform float foam_power = 1.;
uniform bool show_nations = false;
uniform bool setup_preview = false;
uniform float tint_strength : hint_range(0.0,1.0) = 0.55;
uniform vec2 ocean_margin = vec2(0.);

// 对局界面向屏幕边缘延伸海面，不拉伸底图和地区编号图。
void vertex() {
	vec2 extension = (UV*2.-1.)*(extend_sea ? ocean_margin : vec2(0.));
	VERTEX += extension/TEXTURE_PIXEL_SIZE;
	UV += extension;
}

#include "grain.gdshaderinc"
#include "fluid.gdshaderinc"
#include "tile_sample.gdshaderinc"
#include "potential.gdshaderinc"
uniform bool lighting = true;
#include "satellite.gdshaderinc"
#include "material.gdshaderinc"
#include "obsidian.gdshaderinc"
// 在相邻采样点之间估算区界。只收拢外沿的晶尖，避免放大后出现方格状断面。
float crystal_border(vec2 uv, vec2 pixel, float id) {
	vec2 delta = fract(uv/pixel)-.5;
	vec2 offset = sign(delta)*pixel;
	vec3 neighbors = vec3(texture(region_ids,uv+vec2(offset.x,0.)).r,
		texture(region_ids,uv+vec2(0.,offset.y)).r,texture(region_ids,uv+offset).r);
	vec3 other = step(vec3(.5),abs(neighbors*255.-id));
	vec2 f = abs(delta);
	return mix(other.x*f.x,mix(other.y,other.z,f.x),f.y);
}

// 固定地图坐标下的纹理。覆盖率控制出现的位置，缩放和回看不改变分布。
vec3 feature_ink(vec3 base, vec2 p, vec3 ink, vec3 data, float opacity) {
	float density = data.y;
	vec2 q = p * .45;
	float v = noise2(q*.42);
	float mask;
	vec3 dye = ink;
	if (data.x < 1.5) {
		// 晶簇以不同倾角和长宽比错落，棱线只在受光面出现。
		vec2 lattice = vec2(.26*p.x+.085*p.y,.132*p.y-.031*p.x);
		vec2 cell = floor(lattice);
		vec2 uv = fract(lattice);
		float depth = -1.;
		float light = .0;
		float glint = .0;
		for (int j=-1; j<=1; j++) {
			for (int i=-1; i<=1; i++) {
				vec2 offset = vec2(float(i),float(j));
				vec2 k = cell+offset;
				vec2 s = vec2(grain(k),grain(k+17.));
				vec2 local = uv-offset-.16-.68*s;
				local.x += (s.y-.5)*local.y*1.24;
				float facet = local.x*(1.7+s.x);
				float cut = 1.-abs(facet)-max(-local.y,1.54*local.y);
				if (cut>depth) {
					depth = cut;
					float face = step(.0,facet);
					light = .14+face*(.24+.59*s.x)+.15*step(.0,-local.y);
					glint = face*step(.75,s.y)*step(local.y,-.12);
				}
			}
		}
		float coverage = smoothstep(.0,.21,depth+.94*sqrt(density)-.76-.46*v);
		mask = coverage*smoothstep(.0,.15,density);
		dye = ink*light+vec3(.75,.84,1.)*glint*(.23+.64*data.z);
	} else if (data.x < 2.5) {
		mask = smoothstep(.0,.18,density*1.2-.66*v-.34*noise2(q*2.6));
		dye *= .72+.52*grain(floor(q*3.));
	} else {
		float ridge = sin(p.y*1.6+3.*noise2(q*.48));
		dye *= .94+.22*ridge;
		mask = smoothstep(.0,.12,1.12*density-.83*v-.17*noise2(q*3.));
	}
	return mix(base,dye+ink*data.z*.7,mask*.91*opacity);
}

// 先润湿洼地边缘，再显出浅滩和深色水面。细纹只用于岸边和反光。
vec3 basin_ink(vec3 base, vec2 p, float depth, float amount, vec3 rim, vec3 core, float glow) {
	float fine = noise2(p*1.46)-.5;
	float bank = noise2(p*.59+13.)-.5;
	float level = depth + .015*bank + .006*fine;
	float damp = smoothstep(-.037,.001,level)*smoothstep(0.,.32,amount);
	vec3 soil = base*vec3(.70,.81,.74)+rim*.05;
	base = mix(base,soil,damp);
	float water = basin_fill(level,amount);
	float shallow = 1.-smoothstep(.0,.027,level);
	float reflection = noise2(p*vec2(.96,4.8)+bank);
	vec3 dye = mix(core,rim,.08+.66*shallow+.15*bank);
	dye += rim*(.14*(reflection-.5)+.19*smoothstep(.81,.96,reflection)+glow*.56);
	dye += ink_bank*bank_power*.17*(1.-smoothstep(.0,.006,level));
	return mix(base,dye,water);
}

void fragment() {
	if (canvas_gaps && (any(lessThan(UV,vec2(0.))) || any(greaterThanEqual(UV,vec2(1.))) || texture(region_ids,UV).r == 0.)) {
		discard;
	}
	vec2 pixel = TEXTURE_PIXEL_SIZE;
	vec2 p = UV / pixel;
	vec4 data = texture(TEXTURE,UV);
	float h = (data.r * 255. - 128.)/126.;
	float wet = data.g;
	float temp = data.b;
	float shore = data.a * 42.5;
	vec2 off = pixel * .68;
	float nearby = (texture(TEXTURE,UV+off).a+texture(TEXTURE,UV-off).a+
		texture(TEXTURE,UV+vec2(off.x,-off.y)).a+texture(TEXTURE,UV+vec2(-off.x,off.y)).a)*10.625;
	shore = mix(shore,nearby,.62);
	float outside = length(max(abs(UV-.5)-.5,vec2(0.))/pixel);
	float deep = smoothstep(0.,18.,outside);
	h = mix(h,-.6,deep);
	shore = mix(shore,40.,deep);
	float fiber = grain(floor(p*3.5))-.5;
	float fleck = grain(floor(p*1.75))-.5;
	float id = round(texture(region_ids,UV).r*255.);
	if (outside > 0.) { id = 0.; }
	vec4 yearly = vec4(.5,0.,.25,0.);
	if (annual_surface && id > .5) {
		yearly = texture(year_data,vec2((id+.5)/256.,.5));
		wet = clamp(wet+vegetation_opacity*((yearly.r*2.-1.)*.68+(yearly.b-.25)*.11),0.,1.);
	}
	vec3 land = ink_low;
	vec3 sea = ink_deep;
	float slope = 0.;
	if (lighting) { slope = texture(TEXTURE,UV+pixel*vec2(.95,1.4)).r-texture(TEXTURE,UV-pixel*vec2(.95,1.4)).r; }
	float edge = .46*(1.-smoothstep(.06,.46,abs(shore-.58)));
	float paper = .32*(fiber*.047 + fleck*.028);
	bool draw_tiles = use_biomes && id > .5 && texture_opacity > 0.;
	vec4 base_ink = vec4(0.);
	float grove = 0.;
	float tile_water = 0.;
	// 全屏延伸的海面只借用边缘色，向外渐隐，地区编号与可选范围不变。
	float fade = 12.;
	bool margin = outside>0. && outside<fade && use_biomes && texture_opacity>0.;
	if (draw_tiles || margin) {
		base_ink = sample_tiles(UV,pixel,p,grove,tile_water);
		base_ink.a *= texture_opacity;
		grove *= texture_opacity;
		if (margin) { base_ink.a *= 1.-smoothstep(0.,fade,outside); }
	}
	vec4 flags=vec4(0.);
	if (has_materials && id>.5) { flags=texelFetch(material_rows,ivec2(int(id),0),0); }
	bool surface_material=flags.r==1.;
	bool coating=flags.r==2.;
	bool covered=coating && texelFetch(cover_field,ivec2(floor(p)),0).a>.5;
	if (shore < .83) {
		if (surface_material) { land=paint_land(land_field,UV,pixel,base_ink,int(id),flags); }
		else if (covered) { land=cover_color(UV,p,int(id)); }
		else land = terrain(TEXTURE,UV,pixel,h,wet,temp,base_ink*(1.-tile_water),grove*(1.-tile_water));
		if (setup_preview) {
			land = mix(land,vec3(dot(land,vec3(.3,.6,.1))),.16)*.91;
		}
	}
	if (shore > .42) {
		float coverage=0.;
		if (has_materials && has_cover && (covered || (!coating && tile_water<.5))) {
			coverage=texture(cover_field,UV).a;
			if (coverage<.01 && !coating) {
				coverage+=texture(cover_field,UV+off).a+texture(cover_field,UV-off).a+
					texture(cover_field,UV+vec2(off.x,-off.y)).a+texture(cover_field,UV+vec2(-off.x,off.y)).a;
			}
		}
		if (coverage>.001) { sea=cover_color(UV,p,coating ? int(id) : 0); }
		else { sea=ocean(p,h,shore,base_ink*tile_water); }
		if (setup_preview) { sea = mix(ink_deep,sea,.24+.76*base_ink.a*tile_water); }
	}
	edge *= 1.+.44*fleck;
	// 主势能的坡面、覆盖和路径都由显示副本提供。域号保留无值区硬边。
	for (int layer_index=0; layer_index<5; layer_index++) {
		if (layer_index>=min(real_count,real_limit) || id<.5) { break; }
		draw_field(UV,p,id,fiber,texture_opacity,layer_index,land,sea);
	}
	if (id > .5 && annual_surface) {
		// 田界、低洼积水共用固定采样位置，不随年份或视图重新抽样。
		// 田地与积水由原生地表决定，视觉抬升不应把田地藏掉。
		float ground = use_paint ? (texture(original_ground,UV).r*255.-128.)/126. : h;
		vec2 q = mat2(vec2(.86,.51),vec2(-.51,.86))*p;
		vec2 block = q*vec2(.28,.45);
		float cell = grain(floor(block));
		float patch = .62*noise2(p*.088)+.38*cell;
		float crop = smoothstep(.0,.09,yearly.g*1.24+.19-patch)*smoothstep(0.,.055,yearly.g);
		vec2 edge_uv = abs(fract(block)-.5);
		float fence = smoothstep(.39,.50,max(edge_uv.x,edge_uv.y));
		vec3 field = mix(ink_low,vec3(.94,.74,.34),.57)+.14*(cell-.5)-fence*.13;
		land = mix(land,field,field_opacity*.87*crop*(1.-smoothstep(.30,.60,ground)));
	}
	if (annual_surface && yearly.a > 0.) {
		vec3 inland = mix(ink_pool,ink_deep,yearly.a*.85);
		land = mix(land,inland+paper,pool_opacity*(.32+.57*yearly.a));
	} else if ((has_basins || fluid_sample) && id>.5) {
		vec4 fluid = texelFetch(fluid_table,ivec2(int(id),0),0);
		vec4 edge_ink = texelFetch(fluid_table,ivec2(int(id),1),0);
		vec3 rim = edge_ink.rgb;
		vec3 core = texelFetch(fluid_table,ivec2(int(id),2),0).rgb;
		float fill = 0.;
		if (fluid.r>0.) {
			float depth = texture(basins,UV).r;
			float amount = fluid.r;
			if (depth>0.) {
				vec2 basin = fluid_sample ? vec2(depth-.068*(1.-amount)-.013,amount) : basin_profile(p,depth);
				fill = basin_fill(basin.x,basin.y);
				vec3 wet_land = basin_ink(land,p,basin.x,basin.y,rim,core,fluid.a);
				land = mix(land,wet_land,pool_opacity*fluid.b);
			}
		}
		if (fluid_sample && fluid.g>0.) {
			if (edge_ink.a>.5) {
				rim = mix(sample_color.rgb,ink_rim,.61);
				core = sample_color.rgb*ink_core;
			}
			float across = (p.y-22.-7.*sin(p.x*.13)-3.*sin(p.x*.28))/(2.4*fluid.g);
			vec4 line = channel_ink(across,.18,p,rim,core,fluid.a);
			land = mix(land,line.rgb,line.a*fluid.b*(1.-fill));
		}
	}
	if (id > .5 && show_tiles) {
		vec4 metric_color = texture(tile_colors,vec2((id+.5)/256.,.5));
		// 无记录的地区保留地形明暗，降低饱和度，与有记录的零值区分开。
		if (metric_color.a < .125) {
			float shade = dot(land,vec3(.265,.62,.115));
			land = mix(land,vec3(.67,.79,.83)*shade,.74);
			sea = mix(sea,vec3(.10,.20,.24),.35);
		}
		vec3 metric = metric_color.rgb;
		sea = mix(sea,metric,.82*metric_color.a);
		land = mix(land,metric,.88*metric_color.a) + metric_color.a*clamp(slope*.36,-.08,.08);
		if (texture(region_ids,UV+vec2(pixel.x,0.)).r != texture(region_ids,UV).r ||
			texture(region_ids,UV+vec2(0.,pixel.y)).r != texture(region_ids,UV).r) {
			land *= 1.-.13*metric_color.a;
		}
	}
	// 专题图默认不叠要素。手动开启时按指定强度画在指标色上。
	if (use_features && id > .5) {
		for (int i=0; i<4; i++) {
			vec2 at = vec2((id+.5)/256.,(float(i)*2.+.5)/8.);
			vec3 params = texture(feature_table,at).rgb;
			if (params.x < .5) { break; }
			if (params.y > .0) {
				vec4 ink = texture(feature_table,at+vec2(0.,.125));
				if (ink.a <= 0.) { continue; }
				vec2 pos = p + float(i)*19.;
				if (params.x == 4.) {
					float border = crystal_border(UV,pixel,id);
					vec4 stone = obsidian(pos,params.y,ink.rgb,params.z,border);
					float alpha = stone.a*feature_opacity*ink.a*(1.-smoothstep(.16,.5,border));
					sea = mix(sea,stone.rgb,alpha);
					land = mix(land,stone.rgb,alpha);
					continue;
				}
				sea = feature_ink(sea,pos,ink.rgb,params,feature_opacity*ink.a);
				land = feature_ink(land,pos,ink.rgb,params,feature_opacity*ink.a);
			}
		}
	}
	if (id > .5 && show_nations) {
		vec4 dye = texture(colors,vec2((id+.5)/256.,.5));
		float luma = dot(land,vec3(.265,.62,.115));
		// 疆域保留明暗起伏，雪顶仅微染国色。
		vec3 tint = mix(dye.rgb*(.42+1.02*luma),land,.79*smoothstep(.66,.96,luma));
		land = mix(land,tint,tint_strength*dye.a*(show_tiles ? .18 : 1.));
		sea = mix(sea,dye.rgb,tint_strength*dye.a*(show_tiles ? .18 : 1.));
	}
	if (!entity_focus && !show_tiles && id == selected) {
		float selection = yearly.a > 0. && pool_opacity > 0. ? .12 : .5;
		land = mix(land,vec3(1.,.788,.267),selection);
		sea = mix(sea,vec3(1.,.788,.267),.5);
	} else if (!entity_focus && !show_tiles && id == hovered_district) {
		land = mix(land,vec3(.25,1.,.82),.28);
		sea = mix(sea,vec3(.25,1.,.82),.28);
	}
	vec3 col = mix(sea,land,(1.-smoothstep(.42,.83,shore)));
	col = mix(col,ink_coast,coast_power*clamp(edge,0.,1.));
	col += paper;
	if (entity_focus && !show_tiles) {
		float light = dot(col,vec3(.26,.62,.12));
		col = mix(col,vec3(.05,.12,.16)+light*vec3(.45,.52,.56),.80);
	}
	col *= 1.0 - .15*pow(length((clamp(UV,0.,1.)-.5)*1.43),4.);
	COLOR = vec4(col,1.);
}
