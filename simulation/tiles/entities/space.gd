extends RefCounted
## 固定地图像素是空间单位。底图只读，位置排序和共边路径只在建局时计算。
const Geo = preload("res://map/geography.gd")
var regions = {}
var paths = {}
var parents = PackedInt32Array()


static func path_key(a,b):
	return a.uri_encode()+"/"+b.uri_encode()


func _init(map):
	var names = {}
	for t in map.index:
		if map.land[t] == "水域": continue
		var id = map.index[t]
		var c = map.regions[id].center
		names[id] = t
		regions[t] = {"center":int(c.y)*Geo.W+int(c.x),"area":0,"ground":[],"site":[],"neighbors":[]}
	var queue = PackedInt32Array()
	parents.resize(Geo.SIZE)
	parents.fill(-1)
	for t in regions:
		var p = regions[t].center
		assert(map.ids[p] == map.index[t])
		parents[p] = p
		queue.append(p)
	for p in Geo.SIZE:
		var id = map.ids[p]
		if not names.has(id): continue
		var region = regions[names[id]]
		region.area += 1
		var slope = 0.0
		var wet = map.flow[p]
		for step in Geo.CARDINAL:
			slope = maxf(slope,absf(map.elevation[p]-map.elevation[p+step]))
			wet = maxi(wet,map.flow[p+step])
		# 河道保留过水空间。面积分母仍计入河道。
		if map.flow[p] >= Geo.RIVER_FLOW: continue
		var dist = Geo.point(p).distance_to(Geo.point(region.center))
		var rank = roundi(dist*6+slope*550+map.elevation[p]*50-minf(16,sqrt(wet))*2)
		region.ground.append(rank*Geo.SIZE+p)
		region.site.append(roundi(dist*10+slope*30)*Geo.SIZE+p)
	for region in regions.values():
		for key in ["ground","site"]:
			var points = region[key]
			points.sort()
			region[key] = PackedInt32Array(points.map(func(x):return posmod(x,Geo.SIZE)))
	# 沿本区像素广搜到真实共边，不会隔海相连。
	var head = 0
	while head < queue.size():
		var p = queue[head]
		head += 1
		var a = names[map.ids[p]]
		for step in Geo.CARDINAL:
			var q = p+step
			if not names.has(map.ids[q]): continue
			var b = names[map.ids[q]]
			if a == b:
				if parents[q] == -1:
					parents[q] = p
					queue.append(q)
			elif parents[q] >= 0 and b in map.routes.get(a,map.near[a]) and b not in regions[a].neighbors:
				var line = _trace(p)
				line.reverse()
				line.append_array(_trace(q))
				regions[a].neighbors.append(b)
				regions[b].neighbors.append(a)
				# 任一端先抵达共边都要连通，输出始终从编号较小的一侧开始。
				if a > b: line.reverse()
				paths[path_key(a,b) if a < b else path_key(b,a)] = line
	for region in regions.values(): region.neighbors.sort()


func _trace(p):
	var lane = PackedInt32Array([p])
	while parents[p] != p:
		p = parents[p]
		lane.append(p)
	return lane


# 每像素最多有一类地表和一个建筑占用。建筑可声明保留下方用地，例如林中树屋。
static func occupied(items,defs):
	var slots = {"base":{},"built":{}}
	for key in items:
		var d = defs[key]
		var layer = slots.base if d.kind in ["land","nature"] else slots.built
		for p in items[key].cells:
			assert(not layer.has(p))
			layer[p] = key
	return slots


static func site_cells(region,slots,d):
	var cells = PackedInt32Array()
	for p in region.site:
		if slots.built.has(p): continue
		var use = slots.base.get(p,"")
		if use and use not in d.get("overlap",[]): continue
		cells.append(p)
		if cells.size() == int(d.get("size",1)): return cells
	return PackedInt32Array()


static func allocate(region,slots,defs,d,previous,target):
	var cells = PackedInt32Array()
	if target <= 0: return cells
	# 旧址优先。只有新增面积才继续搜索，缩减时先退最后扩出的部分。
	for pool in [previous,region.ground]:
		for p in pool:
			if slots.base.has(p): continue
			var building = slots.built.get(p,"")
			if building and d.id not in defs[building].get("overlap",[]): continue
			slots.base[p] = d.id
			cells.append(p)
			if cells.size() == target: return cells
	return cells


static func area(region,items,defs):
	var slots = occupied(items,defs)
	var shared = 0
	for p in slots.built:
		if slots.base.has(p):
			shared += 1
			assert(slots.base[p] in defs[slots.built[p]].get("overlap",[]))
	var used = slots.base.size()+slots.built.size()-shared
	assert(used <= region.area)
	return {"total":region.area,"cover":slots.base.size(),"built":slots.built.size(),
		"shared":shared,"remaining":region.area-used}
