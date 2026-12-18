shader_type canvas_item;
render_mode unshaded;

// R 为区域掩膜，G 为强度。平滑只作用于图层轮廓。
uniform vec4 accent : source_color;
uniform bool dust = false;
uniform bool mineral = false;
uniform bool crystal = false;
uniform bool combined = false;
uniform float activity_opacity = 1.;

#include "obsidian.gdshaderinc"

void fragment() {
	vec2 p = TEXTURE_PIXEL_SIZE * 1.23;
	vec2 center = texture(TEXTURE, UV).rg;
	vec2 field = center * 4.0;
	field += 2.0 * (texture(TEXTURE, UV + vec2(p.x,0)).rg + texture(TEXTURE, UV - vec2(p.x,0)).rg
		+ texture(TEXTURE, UV + vec2(0,p.y)).rg + texture(TEXTURE, UV - vec2(0,p.y)).rg);
	field += texture(TEXTURE,UV+p).rg + texture(TEXTURE,UV-p).rg
		+ texture(TEXTURE,UV+vec2(-p.x,p.y)).rg + texture(TEXTURE,UV+vec2(p.x,-p.y)).rg;
	field *= 0.0625;
	float amount = field.g / max(field.r,0.001);
	float distance_px = (field.r - 0.50) / max(fwidth(field.r),0.001);
	float rim = 1.0-smoothstep(0.18,1.04,abs(distance_px));
	float shadow = 1.0-smoothstep(0.65,2.55,abs(distance_px));
	float inside = smoothstep(0.16,0.84,field.r);
	vec3 ink = vec3(0.067,0.067,0.084);
	vec3 tone = mix(ink,accent.rgb,mineral ? 0.05 : 0.38);
	float opacity = inside * (dust ? 0.22 : 0.20 + amount * 0.48);
	if (dust) {
		// 细排线标记影响范围，随地图平移，线宽随缩放自动调整。
		float stripe = dot(UV / TEXTURE_PIXEL_SIZE,vec2(0.62,0.785)) / 4.8;
		float hatch = 1.0-smoothstep(0.0,fwidth(stripe)*1.1,abs(fract(stripe)-0.5));
		tone = mix(tone,accent.rgb,hatch*0.85);
		opacity += 0.20*hatch*inside;
	}
	tone = mix(tone,ink,shadow*0.8);
	tone = mix(tone,accent.rgb,rim);
	COLOR = vec4(tone,max(opacity,max(0.45*shadow,rim*0.94)));
	if (crystal || combined) {
		COLOR = vec4(0.0);
		if (field.r > 0.0) {
			COLOR = obsidian(UV / TEXTURE_PIXEL_SIZE,amount,vec3(.28,.23,.38),0.,1.-field.r);
			COLOR.a *= smoothstep(.23,.56,field.r);
		}
	}
	if (combined) {
		// 多层晶面叠压的暗部比单层雾气更实，仍受同一个图层开关控制。
		float stone_alpha = COLOR.a*(1.-pow(1.-activity_opacity,3.));
		vec2 other = texture(TEXTURE,UV).ba;
		vec2 pos = UV / TEXTURE_PIXEL_SIZE;
		float ice = smoothstep(0.001,0.009,other.x);
		float frost = smoothstep(0.68,0.96,shard_seed(floor(pos*1.24)).x);
		float veil = ice*(0.10 + 0.12*other.x + 0.48*frost);
		veil *= 1.0-0.45*field.r;
		if (veil > 0.0) {
			COLOR.rgb = mix(COLOR.rgb,vec3(0.68,0.92,1.0),max(veil,1.0-COLOR.a));
			COLOR.a = max(COLOR.a,veil);
		}
		float band = smoothstep(0.84,0.98,sin(pos.x*0.67+pos.y+sin(pos.x*0.41)));
		float storm = smoothstep(0.02,0.32,other.y)*(0.06+0.68*band);
		if (storm > 0.0) {
			COLOR.rgb = mix(COLOR.rgb,vec3(1.0,0.70,0.40),max(storm,1.0-COLOR.a));
			COLOR.a = max(COLOR.a,storm);
		}
		COLOR.a = max(stone_alpha,COLOR.a*activity_opacity);
	}
}
