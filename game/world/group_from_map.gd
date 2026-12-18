extends RefCounted
## 将当前母图的分区制成分组画稿。
const Tiles = preload("world_tiles.gd")
const Plan = Tiles.Generator.Groups
const Geo = Plan.Geo

static func from_map(map):
	var ids = map.district_ids
	if ids.size()!=Geo.SIZE or map.index.is_empty() or map.index.size()>255: return {"error":"原地图缺少分区"}
	var biomes = map.frozen.biomes
	var plan = Plan.blank()
	plan.total = map.index.size()
	plan.layout = Plan.Zones.initial()
	plan.layout.zones[0].id = "main".sha256_text().left(16)
	plan.labels = []
	var drawing = {"pixels":Marshalls.raw_to_base64(ids.compress(FileAccess.COMPRESSION_DEFLATE)),"pieces":[],"links":[]}
	var rows = {}
	var distances = PackedFloat32Array()
	distances.resize(plan.total+1)
	distances.fill(INF)
	for i in range(1,plan.total+1):
		var t = map.regions[i].name
		var tile = biomes.sites[t]
		if not rows.has(tile):
			var group = Plan.group(biomes.types[tile])
			group.id = tile.sha256_text().left(16)
			group.mode = 1
			group.count = 0
			group.area_mode = 2
			group.amount = 0.0
			rows[tile] = group
			plan.rows.append(group)
		var row = rows[tile]
		row.count+=1
		plan.labels.append(t)
		drawing.pieces.append([row.id,0,0])
		for n in map.near[t]:
			var j = map.index[n]
			if j>i: drawing.links.append(i*256+j)
	for p in Geo.SIZE:
		var id = ids[p]
		if not id or id>plan.total: return {"error":"原分区存在空洞"}
		var piece = drawing.pieces[id-1]
		piece[1]+=1
		if p<Geo.W or p>=Geo.SIZE-Geo.W or p%Geo.W in [0,Geo.W-1]: continue
		var distance = map.regions[id].center.distance_squared_to(Geo.point(p))
		if distance<distances[id]:
			distances[id] = distance
			piece[2] = p
	for i in plan.total:
		var piece = drawing.pieces[i]
		if not piece[2]: return {"error":"无法定位地区中心 · "+plan.labels[i]}
		rows[biomes.sites[plan.labels[i]]].amount+=float(piece[1])*plan.area/Geo.SIZE
	drawing.signature = Plan.Drawing.signature(plan,map.key)
	plan.drawing = drawing
	var recipe = Plan.recipe(plan,biomes.types)
	var issue = Tiles.Generator.problem(recipe)
	return {"error":issue} if issue else {"recipe":recipe}


static func compare(map,test):
	if test.shape_error: return test.shape_error
	if test.district_ids!=map.district_ids or test.frozen.biomes.sites!=map.frozen.biomes.sites: return "转换后分区或地块未能通过核对"
	for t in map.index:
		if test.is_water(t)!=map.is_water(t): return "转换将改变水陆，已保留原地图 · "+t
		if test.index.get(t)!=map.index[t] or test.near[t].size()!=map.near[t].size() or not test.near[t].all(func(n):return n in map.near[t]):
			return "转换后邻接关系不符 · "+t
	return ""
