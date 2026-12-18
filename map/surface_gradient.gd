extends RefCounted
## 只计算陆地材质的覆盖率。来源是本世界选中的地块类型或区间材质色，不采样合成后的屏幕。
const F = preload("res://map/potential.gd")
const CURVES = {"linear":"线性","smooth":"平滑","patch":"自然斑块"}
const DEFAULT = {"types":[],"colors":[],"curve":"patch","radius":10,"amount":.48,"scale":9.,
	"fade":false,"low":45.,"high":70.}

static func valid(g):
	if not F.exact(g,DEFAULT.keys()) or not g.curve is String or not CURVES.has(g.curve): return false
	for key in ["types","colors"]:
		if not g[key] is Array or g[key].size()>256: return false
		var seen = {}
		for v in g[key]:
			if not v is String or not v or v.length()>128 or seen.has(v): return false
			if key=="colors" and not F.color(v): return false
			seen[v] = true
	return g.fade is bool and F.number(g.low) and F.number(g.high) and F.number(g.radius,"radius",{"radius":[1,64]}) and F.number(g.amount,"amount",{"amount":[0,1]}) and F.number(g.scale,"scale",{"scale":[1,100]})

static func sources(biomes,g):
	var result = {}
	var colors = {}
	for c in g.colors: colors[c.to_lower()] = true
	for k in biomes.get("types",{}):
		var tile = biomes.types[k]
		var b = tile.get("drawing",{}).get("band",{})
		if k in g.types or colors.has(b.get("base","").to_lower()) or colors.has(b.get("tint","").to_lower()):
			result[k] = true
	return result

# 两侧的边缘像素离边界各半格。只从同画布的陆地向内推进，海峡和空洞不传播。
static func build(f,width,pixels,rows,g,seed_key,prior):
	f.w = width
	f.ids = PackedInt32Array(Array(pixels))
	var n:int = pixels.size()
	var z:PackedInt32Array = f.domains
	var v:PackedFloat64Array = f.surface
	z.resize(n)
	v.resize(n)
	var hit = PackedByteArray()
	hit.resize(n)
	var queue = PackedInt32Array()
	for p in n:
		var row = rows.get(pixels[p])
		if not row or not row.land: continue
		z[p] = row.zone
		hit[p] = int(row.hit)
		var west = p%width>0 and z[p-1]==z[p] and hit[p-1]!=hit[p]
		var north = p>=width and z[p-width]==z[p] and hit[p-width]!=hit[p]
		if not west and not north: continue
		queue.append(p)
		v[p] = .5
		if west and not v[p-1]:
			queue.append(p-1)
			v[p-1] = .5
		if north and not v[p-width]:
			queue.append(p-width)
			v[p-width] = .5
	var offsets = PackedInt32Array([-1,1,-width,width])
	var cursor = 0
	var radius:float = g.radius
	var reach:float = radius*(1.+2.*g.amount if g.curve=="patch" else 1.)
	while cursor<queue.size():
		var p = queue[cursor]
		cursor+=1
		if v[p]>=reach: continue
		for q in offsets:
			var i = p+q
			if i<0 or i>=n or v[i] or z[i]!=z[p] or absi(i%width-p%width)>1: continue
			v[i] = v[p]+1.
			queue.append(i)
	var noise = FastNoiseLite.new()
	noise.seed = (str(seed_key)+"/surface").hash()
	noise.frequency = 1./g.scale
	noise.fractal_octaves = 4
	for p in n:
		if not z[p]: continue
		var t = 1. if hit[p] else 0.
		if v[p] and v[p]<reach:
			t = .5+(t-.5)*v[p]/radius
			if g.curve=="patch": t+=g.amount*noise.get_noise_2d(p%width,p/width)
			t = clampf(t,0.,1.) if g.curve=="linear" else smoothstep(0.,1.,t)
		if g.fade and prior and prior.domains[p]:
			t *= 1.-F.ratio(g.low,g.high,prior.surface[p])
		v[p] = t
