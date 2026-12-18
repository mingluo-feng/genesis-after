extends RefCounted
## 只在已有近海外侧划区。相邻必须有真实共边。0 仍保留给未开放的水面和湖泊。
const Geo = preload("geography.gd")
const Coast = preload("coastal_waters.gd")
const VERSION = "ocean-1"
const MIN_AREA = 120


static func _inside(p):
	return p>=Geo.W and p<Geo.SIZE-Geo.W and p%Geo.W not in [0,Geo.W-1]


# 由近海边界开始，只纳入有通路的外洋，封闭湖泊、岸边空隙和地图外框均不参与。
static func _basins(map,ids):
	var visited = ids.duplicate()
	var result = []
	for i in Geo.SIZE:
		if not ids[i] or map.ids[i]: continue
		for d in Geo.CARDINAL:
			var start = i+d
			if not _inside(start) or visited[start] or map.shore[start]<=Coast.WIDTH: continue
			var cells = PackedInt32Array([start])
			visited[start] = 1
			var head = 0
			while head<cells.size():
				var p = cells[head]
				head += 1
				for step in Geo.CARDINAL:
					var q = p+step
					if visited[q] or map.shore[q]<=Coast.WIDTH or not _inside(q): continue
					visited[q] = 1
					cells.append(q)
			if cells.size()>=MIN_AREA: result.append(cells)
	result.sort_custom(func(a,b):return a.size()>b.size() if a.size()!=b.size() else a[0]<b[0])
	return result


# 每个大海盆先取一个点，再按面积分配余量。均匀抽样限制选点开销。
static func _seeds(map,basins,count):
	var seeds = PackedInt32Array()
	var sizes = []
	var distances = []
	var samples = []
	for cells in basins:
		var sample = PackedInt32Array()
		for j in range(0,cells.size(),maxi(1,floori(cells.size()/2000.0))): sample.append(cells[j])
		samples.append(sample)
		var dist = PackedFloat32Array()
		dist.resize(sample.size())
		dist.fill(INF)
		distances.append(dist)
		sizes.append(0)
	for k in count:
		var chosen = -1
		var best = 0.0
		for j in basins.size():
			var score = basins[j].size()/float(sizes[j]+1)
			if score<MIN_AREA or score<=best: continue
			chosen = j
			best = score
			if not sizes[j]: break
		if chosen<0: break
		var sample = samples[chosen]
		var dist = distances[chosen]
		var next = sample[0]
		best = -INF
		for j in sample.size():
			var score = dist[j] if sizes[chosen] else -map.elevation[sample[j]]
			if score>best:
				best = score
				next = sample[j]
		seeds.append(next)
		sizes[chosen] += 1
		var point = Geo.point(next)
		for j in sample.size():
			dist[j] = minf(dist[j],point.distance_squared_to(Geo.point(sample[j])))
	return seeds


static func attach(map,reserve=0):
	var land = map.frozen.locations.size()
	var budget = mini(ceili(land/10.0),floori((255-land-reserve)/3.0))
	var ids = Coast.attach(map,budget+reserve)
	var deep = {}
	if not budget: return {"ids":ids,"deep":deep}
	var queue = _seeds(map,_basins(map,ids),budget)
	var centers = {}
	var sums = {}
	for p in queue:
		var id = map.regions.size()
		var t = map._region_name(id)+"渊"
		while map.index.has(t): t += "渊"
		map._add_region(t,p)
		map.index[t] = id
		map.land[t] = "水域"
		map.near[t] = []
		ids[p] = id
		centers[id] = Vector2.ZERO
		sums[id] = 0.0
	var head = 0
	while head<queue.size():
		var p = queue[head]
		head += 1
		var id = ids[p]
		var r = map.regions[id]
		r.area += 1
		centers[id] += Geo.point(p)
		# 沿用 5.7 的 0 至 1000 水深指数。远离陆架后，海床高程决定区内差异。
		sums[id] += clampf(450+7*(map.shore[p]-Coast.WIDTH)-700*map.elevation[p],450,1000)
		for d in Geo.CARDINAL:
			var q = p+d
			if not ids[q]:
				if not _inside(q) or map.shore[q]<=Coast.WIDTH: continue
				ids[q] = id
				queue.append(q)
			elif ids[q]!=id:
				var other = map.regions[ids[q]].name
				if other not in map.near[r.name]:
					map.near[r.name].append(other)
					map.near[other].append(r.name)
	for id in centers:
		var region = map.regions[id]
		centers[id] /= region.area
		var depth = roundi(sums[id]/region.area)
		deep[region.name] = {"depth":depth,"water_pressure":roundi(depth*.1)}
	for p in queue:
		var id = ids[p]
		var r = map.regions[id]
		var mid = centers[id]
		if mid.distance_squared_to(Geo.point(p))<mid.distance_squared_to(r.center): r.center = Geo.point(p)
	return {"ids":ids,"deep":deep}


# 深海海床与海面分开。风浪仍作用于航行，海床温度和溶氧受海深影响。
static func bottom(e,zone):
	e.deep = true
	e.depth = zone.depth
	e.water_pressure = zone.water_pressure
	e.water_heat = clampi(roundi(110+e.water_heat*.32-e.depth*.12),0,1000)
	e.dissolved = clampi(roundi(69+.08*e.waves-.036*e.depth),0,100)
	e.salt = clampi(roundi(55+.2*e.salt),0,100)


# 保持原有水域产业和技能口径。水压越大，可用栖息空间越少。
static func layout(zone,scale):
	var capacity = roundi(scale*(2.0-(zone.water_pressure-45)/100.0))
	return {"attributes":zone.duplicate(),"habitat":capacity,"food_capacity":capacity}


# 同一支船队可在海面活动，下潜定居只分配给本地能生存的种族。
# 返回出发地全体人数和可派人数，供行动的费用与实际迁居分别使用。
static func source(tiles,c,adjacent,allowed):
	var best = {"origin":"","available":0,"population":0,"groups":{}}
	for t in c.land:
		if t not in adjacent: continue
		var groups = {}
		var count = 0
		var n = 0
		for sid in tiles[t].people:
			var amount = int(tiles[t].people[sid])
			n += amount
			if amount>0 and allowed.has(sid):
				groups[sid] = amount
				count += amount
		if count>best.available or (count==best.available and n>best.population):
			best = {"origin":t,"available":count,"population":n,"groups":groups}
	return best
