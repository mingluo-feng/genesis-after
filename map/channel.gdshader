shader_type canvas_item;
render_mode unshaded;
#include "fluid.gdshaderinc"

uniform bool has_basins = false;
varying vec3 rim;
varying vec3 core;
varying vec2 pos;
varying float across;
varying vec2 strength;

void vertex() {
	// 两岸共用中心点，UV 存法线。只在顶点查表，沿相邻地区平滑收放。
	int id = int(round(COLOR.r*255.));
	vec4 data = texelFetch(fluid_table,ivec2(id,0),0);
	vec4 edge = texelFetch(fluid_table,ivec2(id,1),0);
	rim = edge.rgb;
	core = texelFetch(fluid_table,ivec2(id,2),0).rgb;
	if (edge.a>.5) {
		core = ink_channel;
		rim = mix(core,ink_rim,.61);
		core *= ink_core;
	}
	strength = vec2(data.b*min(1.,data.g*6.),data.a);
	across = (COLOR.g*2.-1.)*1.94;
	float width = COLOR.b*1.25;
	VERTEX += UV*across*width*.5*data.g;
	pos = VERTEX;
	COLOR = vec4(1.);
}

void fragment() {
	float aa = clamp(.55*fwidth(across),.055,.96);
	vec4 ink = channel_ink(across,aa,pos,rim,core,strength.y);
	if (has_basins) {
		vec2 uv = pos/vec2(textureSize(basins,0));
		float depth = texture(basins,uv).r;
		if (depth>.006) {
			vec2 basin = basin_profile(pos,depth);
			int id = int(round(texture(region_ids,uv).r*255.));
			vec4 local = texelFetch(fluid_table,ivec2(id,0),0);
			if (local.r>0.) { ink.a *= 1.-basin_fill(basin.x,basin.y)*pool_opacity*local.b; }
		}
	}
	COLOR = vec4(ink.rgb,ink.a*strength.x*COLOR.a);
}
