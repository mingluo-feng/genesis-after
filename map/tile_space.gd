extends RefCounted
## 按同一口径汇总全部地区，地区编号沿用单字节格式。
const Geo = preload("geography.gd")
const Deep = preload("deep_waters.gd")
const VERSION = "tiles-1"


static func _neighbors(p):
	var result = []
	for d in Geo.CARDINAL:
		if d==-1 and p%Geo.W==0 or d==1 and p%Geo.W==Geo.W-1: continue
		if p+d>=0 and p+d<Geo.SIZE: result.append(p+d)
	return result


static func _lakes(map):
	# 地图边缘连通的水面属外洋。封闭水面按面积、首像素排序。
	var seen = map.ids.duplicate()
	var lakes = []
	for start in Geo.SIZE:
		if seen[start]: continue
		var queue = PackedInt32Array([start])
		seen[start] = 1
		var head = 0
		while head<queue.size():
			var p = queue[head]
			head+=1
			for n in _neighbors(p):
				if seen[n]: continue
				seen[n] = 1
				queue.append(n)
		if start: lakes.append(queue)
	lakes.sort_custom(func(a,b):return a.size()>b.size() if a.size()!=b.size() else a[0]<b[0])
	return lakes


static func complete(map):
	var lakes = _lakes(map)
	var available = 255-map.index.size()
	var reserve = mini(lakes.size(),floori(available/3.0))
	var ocean = Deep.attach(map,reserve)
	map.deep = ocean.deep
	var ids = ocean.ids
	for i in lakes.size():
		if map.index.size()==255:
			# 编号用尽时，小湖并入共边地区，计入该地的水面占比。
			var bank = ids[lakes[i][0]-Geo.W]
			for p in lakes[i]: ids[p] = bank
			continue
		var id = map.regions.size()
		var t = map._region_name(id)+"湖"
		while map.index.has(t): t+="湖"
		map._add_region(t,lakes[i][0])
		map.index[t] = id
		map.land[t] = "水域"
		map.lakes[t] = true
		for p in lakes[i]: ids[p] = id
	# 从已划区的海面沿共边扩展到外洋空隙和图边。
	var frontier = PackedInt32Array()
	for p in Geo.SIZE:
		if ids[p]: continue
		for q in _neighbors(p):
			if ids[q] and not map.ids[q]:
				frontier.append_array([p,ids[q]])
				break
	var head = 0
	while head<frontier.size():
		var p = frontier[head]
		var id = frontier[head+1]
		head+=2
		if ids[p]: continue
		ids[p] = id
		for q in _neighbors(p):
			if not ids[q]: frontier.append_array([q,id])
	map.district_ids = ids
	_collect(map)
	map.frozen = map.frozen.merged({"waters":Deep.VERSION,"substrate":VERSION})


static func _collect(map):
	var ids = map.district_ids
	var centers = {}
	for t in map.index:
		map.near[t] = []
		centers[t] = Vector2.ZERO
		map.cells[t] = {"id":map.index[t],"area":0,"near":map.near[t],"water":0,"depth":0.0,
			"heat":0.0,"wet":0.0,"height":0.0}
	for p in Geo.SIZE:
		if not ids[p]: continue
		var t = map.regions[ids[p]].name
		var cell = map.cells[t]
		cell.area+=1
		cell.heat+=map.heat[p]
		cell.wet+=map.rain[p]
		cell.height+=maxf(0,map.elevation[p])
		centers[t]+=Geo.point(p)
		if not map.ids[p]:
			cell.water+=1
			cell.depth-=map.elevation[p]
		for d in [1,Geo.W]:
			if p+d>=Geo.SIZE or (d==1 and p%Geo.W==Geo.W-1) or not ids[p+d] or ids[p]==ids[p+d]: continue
			var n = map.regions[ids[p+d]].name
			if n not in cell.near:
				cell.near.append(n)
				map.near[n].append(t)
	for t in map.cells:
		var c = map.cells[t]
		var r = map.regions[c.id]
		centers[t]/=c.area
		if c.water==c.area:
			r.area = c.area
			r.coast = c.near.any(func(n): return map.cells[n].water<map.cells[n].area)
		var k = 100.0/c.area
		var depth = map.deep[t].depth*.1 if map.deep.has(t) else c.depth*k
		c.environment = {"海拔":c.height*k,"湿度":c.wet*k,"温度":c.heat*k,"水深":depth,
			"水面":100.0*c.water/c.area,"封闭":100 if map.lakes.has(t) else 0,
			"山地":r.mountain*k,"森林":r.forest*k,"沿海":100 if r.coast else 0,"河流":100 if r.river else 0}
	for p in Geo.SIZE:
		if map.ids[p] or not ids[p]: continue
		var r = map.regions[ids[p]]
		var mid = centers[r.name]
		if map.land[r.name]=="水域" and mid.distance_squared_to(Geo.point(p))<mid.distance_squared_to(r.center): r.center = Geo.point(p)
	for t in map.cells:
		var c = map.cells[t]
		map.cells[t] = {"id":c.id,"center":map.regions[c.id].center,"area":c.area,"near":c.near,"environment":c.environment}
