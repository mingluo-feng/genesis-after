// 两张图共用地图坐标。只对晶面着色，缩放、回看不重排碎片。
vec3 shard_seed(vec2 tile) {
	vec3 h = fract(tile.xyx * vec3(.1031,.1030,.0973));
	h += dot(h,h.yxz+33.33);
	return fract((h.xxy+h.yzz)*h.zyx);
}

// 在相邻晶柱间取最靠前的切面。返回深度、明度和斜断面的反光。
vec3 shards(vec2 p) {
	vec2 cell = floor(p);
	vec2 uv = fract(p);
	vec3 best = vec3(-1.,0.,0.);
	for (int j=-1; j<=1; j++) {
		for (int i=-1; i<=1; i++) {
			vec2 k = vec2(float(i),float(j));
			vec3 n = shard_seed(cell+k);
			vec2 q = uv-k-.18-n.xy*.64;
			q.x += (n.z-.5)*q.y*.94;
			q *= vec2(1.12+n.x*.73,1.24-n.y*.46);
			float ridge = q.x-.13*q.y;
			float side = abs(ridge)+.12*q.y;
			float tip = max(-q.y+.32*q.x,1.48*q.y-.22*q.x);
			float depth = 1.-max(side,tip)-.48*min(side,tip);
			if (depth>best.x) {
				float face = step(0.,ridge);
				float cap = step(q.y+.62*abs(ridge)+.32*q.x,-.35+.41*n.y);
				float light = .005+.04*n.z+face*(.045+.27*n.x*n.x);
				float bevel = (1.-smoothstep(.0,.031,abs(ridge)))*step(.68,n.z);
				float gleam = cap*mix(1.-face,face,step(.5,n.z));
				best = vec3(depth,light*(1.-.7*cap)+.18*bevel,gleam*(.09+.64*n.y*n.y));
			}
		}
	}
	return best;
}

// 大片晶柱共享生长中心，低密度时只露出几簇，不把单个晶柱缩成点。
float cluster_field(vec2 p) {
	vec2 k = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(shard_seed(k).x,shard_seed(k+vec2(1.,0.)).x,f.x),
		mix(shard_seed(k+vec2(0.,1.)).x,shard_seed(k+1.).x,f.x),f.y);
}

vec4 obsidian(vec2 p, float density, vec3 tint, float glow, float border) {
	vec3 large = shards(vec2(p.x*.16+p.y*.028,p.y*.091));
	vec3 small = shards(vec2(p.x*.39-p.y*.11,p.y*.22)+31.4);
	vec3 cut = small.x>large.x+.16 ? small : large;
	float growth = sqrt(density);
	float patchiness = cluster_field(p*.096+3.7)-.5;
	float mass = mix(large.x,cut.x,.45)+patchiness*(1.-growth);
	float coverage = smoothstep(.41,.5,mass+.65*growth-.65*border);
	vec3 stone = vec3(.008,.008,.013)+cut.y*(vec3(.84)+.55*tint);
	stone += vec3(.94,.96,1.)*cut.z*(.8+.2*glow);
	stone *= smoothstep(-.05,.35,cut.x);
	return vec4(stone,coverage);
}
