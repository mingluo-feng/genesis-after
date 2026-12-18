extends RefCounted
## 海区只占用行政区编号。陆地采样、河口、湖泊与首都间距仍使用原始地形。
const Geo = preload("res://map/geography.gd")
const VERSION = "coast-1"
const WIDTH = 14
const REACH = 40


# 从外海向内找岸线，封闭的湖泊不会进入候选。地图最外一圈始终是水。
static func _coast(map):
	var seen = map.ids.duplicate()
	var queue = PackedInt32Array([Geo.W+1])
	seen[Geo.W+1] = 1
	var coast = PackedInt32Array()
	var head = 0
	while head < queue.size():
		var p = queue[head]
		head += 1
		if map.shore[p] == 1: coast.append(p)
		for d in Geo.CARDINAL:
			var q = p+d
			if seen[q] or q < Geo.W or q >= Geo.SIZE-Geo.W or q%Geo.W in [0,Geo.W-1]: continue
			seen[q] = 1
			queue.append(q)
	return coast


# 沿海岸分散选点，随后只经海面共边扩散，海峡两岸可以共用一片海区。
static func _seeds(map, count):
	var coast = _coast(map)
	var seeds = PackedInt32Array()
	if coast.is_empty(): return seeds
	var distance = PackedFloat32Array()
	distance.resize(coast.size())
	distance.fill(INF)
	var next = coast[map.key.hash()%coast.size()]
	for i in count:
		seeds.append(next)
		var center = Geo.point(next)
		var best = 0.0
		for j in coast.size():
			distance[j] = minf(distance[j],center.distance_squared_to(Geo.point(coast[j])))
			if distance[j] > best:
				next = coast[j]
				best = distance[j]
		if best < WIDTH*WIDTH: break
	return seeds


static func attach(map,reserve=0):
	var land_count = map.frozen.locations.size()
	var queue = _seeds(map,mini(maxi(0,255-land_count-reserve),ceili(land_count/5.0)))
	var ids = map.ids.duplicate()
	var centers = {}
	for p in queue:
		var id = map.regions.size()
		var t = map._region_name(id)+"海"
		while map.index.has(t): t += "海"
		map._add_region(t,p)
		map.regions[id].coast = true
		map.index[t] = id
		map.land[t] = "水域"
		map.near[t] = []
		ids[p] = id
		centers[id] = Vector2.ZERO
	var head = 0
	for step in REACH:
		var end = queue.size()
		while head < end:
			var p = queue[head]
			head += 1
			for d in Geo.CARDINAL:
				var q = p+d
				if ids[q] or map.shore[q] > WIDTH: continue
				ids[q] = ids[p]
				queue.append(q)
	for p in queue:
		var id = ids[p]
		var r = map.regions[id]
		r.area += 1
		centers[id] += Geo.point(p)
		for d in Geo.CARDINAL:
			var n = ids[p+d]
			if not n or n == id: continue
			var other = map.regions[n].name
			if other not in map.near[r.name]:
				map.near[r.name].append(other)
				map.near[other].append(r.name)
	# 凹形海湾的平均坐标可能落在陆上，取本区内离平均坐标最近的点。
	for id in centers: centers[id] /= map.regions[id].area
	for p in queue:
		var id = ids[p]
		var r = map.regions[id]
		var mid = centers[id]
		if mid.distance_squared_to(Geo.point(p)) < mid.distance_squared_to(r.center):
			r.center = Geo.point(p)
	return ids
