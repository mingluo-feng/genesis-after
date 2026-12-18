extends RefCounted
## 一次性导入完整地图。新方案只持有基础地块、分组和可重新划分的定稿轮廓。
const Library = preload("workshop_library.gd")
const Tiles = preload("world_tiles.gd")
const Plan = Tiles.Generator.Groups
const Geo = Plan.Geo


static func needed(data):
	if not data.get("generator",{}) is Dictionary: return true
	if not data.get("map_pending",false) and not data.get("generator",{}).has("groups"): return true
	var catalog = data.get("collection",{})
	if not catalog is Dictionary or not catalog.get("map",{}) is Dictionary: return true
	if catalog.get("partition",{}) or catalog.get("generator",{}): return true
	for item in catalog.get("map",{}).values():
		if item is Dictionary and item.get("generator",{}) is Dictionary and not item.get("generator",{}).has("groups"): return true
	return false


static func convert(panel,source):
	if not needed(source): return {"data":source}
	var data = source.duplicate(true)
	var tiles = data.get_or_add("world_tiles",{})
	var catalog = data.get("collection",{})
	if not tiles is Dictionary or not catalog is Dictionary or not catalog.get("map",{}) is Dictionary: return {"error":"地图内容库无效"}
	# 独立的分区和分布方案缺少世界种子，按所属世界的种子结算一次。
	for kind in ["partition","generator"]:
		if not catalog.get(kind,{}) is Dictionary: return {"error":"地图方案格式无效"}
		for title in catalog.get(kind,{}):
			var source_plan = catalog[kind][title]
			if not source_plan is Dictionary: return {"error":"地图方案无效 · "+title}
			var item = {}
			for key in ["key","regions","hills","sea","mask","strength","view_layers","naming"]:
				if data.has(key): item[key] = data[key]
			if kind=="partition":
				if not source_plan.has_all(["partition","regions","generator"]): return {"error":"分区方案无效 · "+title}
				item.relief = {"partition":source_plan.partition}
				item.regions = source_plan.regions
				if source_plan.generator: item.generator = source_plan.generator
			else:
				item.generator = source_plan
				if item.generator.has("groups"):
					item.regions = item.generator.groups.total
					item.relief = {"partition":{"grouped":1}}
				elif item.regions not in panel.maps.regional.counts: item.regions = panel.defaults.regions
			var maps = catalog.get_or_add("map",{})
			var label = title
			var n = 1
			while maps.has(label):
				label = title.left(17)+" "+str(n)
				n+=1
			maps[label] = item
		catalog.erase(kind)
	for title in catalog.get("map",{}):
		var issue = _convert_map(panel,catalog.map[title],{})
		if issue: return {"error":"地图「"+title+"」"+issue}
	if not data.get("map_pending",false):
		var issue = _convert_map(panel,data,tiles)
		if issue: return {"error":issue}
		for pair in [["origins","origin_map"],["capitals","capital_map"]]:
			if data.has(pair[1]): data[pair[1]] = panel._spec(data,data.key)
	return {"data":JSON.parse_string(JSON.stringify(data,"",false,true))}


static func _convert_map(panel,data,tiles):
	if not data is Dictionary or not data.get("generator",{}) is Dictionary: return "地图方案格式无效"
	if data.get("generator",{}).has("groups"): return ""
	var raw = {}
	for key in Library.MAP:
		if data.has(key): raw[key] = data[key]
	var saved = JSON.parse_string(JSON.stringify(raw,"",false,true))
	var issue = Library.problem("map",saved,panel)
	if issue: return issue
	var map = panel._build_data(panel._spec(saved,saved.key),saved.get("terrain_edits",{}))
	if map.shape_error: return map.shape_error
	if not map.frozen.has("biomes"): return "无法划分原地图"
	if saved.has("generator"):
		issue = Tiles.collect(tiles,saved.generator)
		if issue: return issue
		var layout = Tiles.Generator.generate(map,saved.generator)
		if layout.has("error"): return layout.error
		map = map.with_distribution(layout,saved.get("attributes",{}))
		if map.shape_error: return map.shape_error
	var converted = from_map(map)
	if converted.has("error"): return converted.error
	var recipe = converted.recipe
	issue = Tiles.collect(tiles,recipe)
	if issue: return issue
	data.regions = recipe.groups.total
	data.generator = recipe
	data.relief = {"partition":{"grouped":1}}
	data.erase("terrain_edits")
	var test = panel._build_data(panel._spec(data,data.key))
	return preload("group_from_map.gd").compare(map,test)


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
