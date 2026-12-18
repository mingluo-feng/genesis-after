extends RefCounted
## 从地图的像素流向压缩出跨区河段。河流和陆路邻接独立，允许河流沿对角线穿过边界。

static func initialize(map,t,site,opening):
	var values = {}
	if opening:
		values = map.parameters(t) if map.independent() else map.Types.Bases.foundation(map,t).get("values",{})
	var n = site.nature
	n.water = int(values.get("土壤水",60))*n.area
	n.pool = int(values.get("地表水",0))*n.area
	if values.has("地下水"): site.groundwater = int(values["地下水"])*n.area
	var region = map.regions[map.index[t]]
	n.cover = int(values["植被"])*10 if values.has("植被") else roundi(100 + 700.0 * region.forest / n.area)
	if values.has("cover_gain"):
		n.cover = mini(1000,n.cover+roundi(10.0*values.cover_gain*region.forest/n.area))
	if values.has("地力"): site.land_state.soil = int(values["地力"])
	n.topsoil = site.land_state.soil*100*n.area


static func attach(map, tiles, opening=true):
	var mouths = {}
	var strongest = {}
	for t in tiles:
		var r = map.regions[map.index[t]]
		var area = r.area
		var high = roundi(1000 * r.height_sum / area)
		var tile = tiles[t]
		tile.nature = {"area":area,"height":high,"coast":r.coast,
			"heat":roundi(1000 * r.temp / area),"wet":roundi(1000 * r.wet / area),
			"capacity":clampi(380 - roundi(high * 0.32),140,380),
			"water":0,"pool":0,"cover":0,"topsoil":0,
			"slope":roundi(1000 * r.fall_sum / area),"pond_limit":8 + roundi(4000 * r.depth_sum / area),
			"channels":{},"transit":{}}
		initialize(map,t,tile,opening)
		mouths[t] = []
	if map.partition_space and not map.shifts:
		# 空间分区没有隐含的跨区河道。径流直接离开本区。
		for t in tiles:
			var p = map.partition_space.anchors[map.index[t]-1]
			tiles[t].nature.channels[p] = {"to":"","next":-1,"weight":1}
		return
	for p in map.SIZE:
		var id = map.ids[p]
		if not id or map.ids[map.downstream[p]] == id:
			continue
		var t = map.regions[id].name
		if map.flow[p] >= map.RIVER_FLOW:
			mouths[t].append(p)
		if not strongest.has(t) or map.flow[p] > map.flow[strongest[t]]:
			strongest[t] = p
	for t in tiles:
		# 没有达到绘制阈值的大河时，使用实际汇水量最大的细流出口。
		if mouths[t].is_empty():
			mouths[t].append(strongest[t])
		for p in mouths[t]:
			_link(map,tiles,p)
			tiles[t].nature.channels[p].weight = map.flow[p]
	# 固定分水顺序。跨区河段即使流回同名地区，也只能进入更靠下游的像素。
	for tile in tiles.values():
		tile.nature.channels.sort()


static func _link(map,tiles,p):
	while p >= 0:
		var n = tiles[map.regions[map.ids[p]].name].nature
		if n.channels.has(p):
			break
		var q = map.downstream[p]
		var id = map.ids[q]
		if not id:
			n.channels[p] = {"to":"","next":-1,"weight":0}
			break
		while map.ids[map.downstream[q]] == id:
			q = map.downstream[q]
		n.channels[p] = {"to":map.regions[id].name,"next":q,"weight":0}
		p = q


# 选取一条能沿图上河道连续追到海的样本。中心点仅用于点选，画线直接使用像素轨迹。
static func example(map, tiles):
	var longest = []
	var pixels = []
	for t in tiles:
		for p in tiles[t].nature.channels:
			if map.flow[p] < map.RIVER_FLOW:
				continue
			var path = [t]
			var line = [p]
			var q = p
			while map.ids[q]:
				q = map.downstream[q]
				line.append(q)
				if map.ids[q]:
					var name = map.regions[map.ids[q]].name
					if name != path.back():
						if name in path:
							break
						path.append(name)
			if not map.ids[q] and path.size() > longest.size():
				longest = path
				pixels = line
	return {"route":longest,"pixels":pixels}
