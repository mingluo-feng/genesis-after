uniform sampler2D fluid_table : filter_nearest, repeat_disable;
uniform sampler2D basins : filter_linear, repeat_disable;
uniform sampler2D region_ids : filter_nearest, repeat_disable;
uniform vec3 ink_channel = vec3(.13333,.49804,.54118);
uniform vec3 ink_rim = vec3(.68,.89,.85);
uniform vec3 ink_core = vec3(.61,.82,.93);
uniform vec3 ink_ripple = vec3(.17,.21,.18);
uniform vec3 ink_bank = vec3(.86,.79,.55);
uniform float ripple_power = 1.;
uniform float bank_power = 1.;
uniform float pool_opacity = 1.;

float fluid_level(vec2 uv) {
	int id = int(round(texture(region_ids,uv).r*255.));
	return texelFetch(fluid_table,ivec2(id,0),0).r;
}

// 相邻地区的留水量在地图坐标下插值，避免岸线沿着地区编号的像素边界切开。
vec2 basin_profile(vec2 p, float depth) {
	vec2 pixel = 1./vec2(textureSize(basins,0));
	vec2 uv = p*pixel;
	vec2 r = pixel*5.;
	float surround = texture(basins,uv+r).r+texture(basins,uv-r).r
		+texture(basins,uv+vec2(r.x,-r.y)).r+texture(basins,uv+vec2(-r.x,r.y)).r;
	vec2 grid = (p+vec2(.66*sin(p.y*1.16),.59*sin(p.x*1.24)))/3.;
	vec2 t = smoothstep(vec2(0.),vec2(1.),fract(grid));
	vec2 origin = floor(grid)*3.*pixel;
	float a = mix(fluid_level(origin),fluid_level(origin+vec2(3.*pixel.x,0.)),t.x);
	float b = mix(fluid_level(origin+vec2(0.,3.*pixel.y)),fluid_level(origin+3.*pixel),t.x);
	float amount = mix(a,b,t.y);
	float level = max(0.,depth-.25*surround)*.56 - .068*(1.-amount) - .013;
	return vec2(level,amount);
}

float basin_fill(float level, float amount) {
	return smoothstep(-.003,.004,level)*smoothstep(.025,.38,amount);
}

// 归一化距离 0 为中心，1 为岸线。样地和地图共用色阶和岸边笔触。
vec4 channel_ink(float across, float aa, vec2 p, vec3 rim, vec3 core, float glow) {
	float d = abs(across);
	float ripple = sin(p.y*8.6+sin(p.x*3.2)+across*2.)*sin(p.x*5.3+p.y*2.);
	float bend = sin(p.x*1.17+p.y*.73)+.6*sin(p.y*1.83-p.x*.45);
	d += .05*ripple+.11*bend+.036*sin(p.y*4.4+p.x*3.6);
	float fill = 1.-smoothstep(1.-aa,1.+aa,d);
	float shoal = smoothstep(.24,1.08,d+.18*sin(p.y*.73+p.x*.57)*across);
	vec3 ink = mix(core,rim,.09+.77*shoal+.1*ripple+.06*bend);
	ink += ink_ripple*ripple_power*smoothstep(.58,.97,ripple)*shoal;
	ink += glow*(.4*rim+.6*core);
	vec3 bank = mix(core*.43,ink_bank,.38+.36*step(0.,across)+.21*ripple+.20*bend);
	float edge = (1.-smoothstep(1.02,1.78+aa*.15,d))*.77;
	bank += rim*glow;
	return vec4(mix(bank,ink,fill),fill+bank_power*edge*(1.-fill));
}
