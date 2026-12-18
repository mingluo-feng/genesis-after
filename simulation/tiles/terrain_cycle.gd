extends RefCounted
## 年末结算地块请求，下一次天气预报、径流、迁徙及行动共用提交后的世界。
const Impacts = preload("impacts.gd")
const Terrain = preload("res://map/terrain_update.gd")
const Watershed = preload("watershed.gd")
const Climate = preload("drought.gd")
const HabitatEnv = preload("habitat/environment.gd")
var base
var bindings = {}
var names = {}
var page = {"shifts":{},"closed":{},"rain":{},"events":[]}
var templates = {}


func _init(map,laws,local):
	base = map
	var biomes = map.frozen.get("biomes",{})
	if not map.frozen.has("substrate") or not biomes: return
	for obj in laws.objects:
		if obj.kind not in ["地块","水域"] or not obj.get("scope","").begins_with("@") or not obj.get("start",true): continue
		var t = obj.scope.substr(1)
		names[t] = obj.name
		if not biomes.sites.has(t): continue
		var template = biomes.types[biomes.sites[t]]
		var rules = template.get("impacts",[])
		if laws.groups.any(func(g):return g.name=="地块·"+template.name and not g.enabled): continue
		if rules: bindings[t] = {"name":obj.name,"rules":rules}
	if bindings:
		templates = map.production_templates(local.people_per_point)


func advance(local,w):
	var s = w.surface_cycle
	var laws = s.law_system
	if laws.current.error: return
	var previous = w.geography
	page = Impacts.collect(s.state.year-1,previous,s.state.tiles,laws.current,bindings,previous.shifts,names)
	# 年末封路只改变通行图，地理共边仍可用于下一次水量交换。
	if laws.basin_neighbors:
		for t in s.state.tiles:
			if s.state.tiles[t].basin.closed: page.closed[t] = true
	# 所有条件先读期末值，最后统一增减。缺少目标字段的地区不会凭空获得该属性。
	for dest in page.changes:
		var data = laws.current.state[names[dest]]
		for key in page.changes[dest]:
			if laws.model.modes.get(key)!="存量" or key in laws.roles.values():
				page.changes[dest][key] = 0
				continue
			var before = data[key]
			data[key] = clampf(before+page.changes[dest][key],0.,Impacts.Model.MAX_VALUE)
			page.changes[dest][key] = data[key]-before
	laws.rain_delta = page.rain
	var relief = previous.shifts!=page.shifts
	if not relief and previous.closed==page.closed: return
	var map = Terrain.build(base,page.shifts,page.closed)
	w.geography = map
	w.land = map.land.duplicate()
	w.near = (map.routes if map.routes else map.near).duplicate(true)
	for t in local.tiles:
		local.tiles[t].near = w.near[t].duplicate()
		if previous.land[t]!=map.land[t] or previous.deep.get(t)!=map.deep.get(t):
			_reclassify(w,local,t)
	if relief:
		_reshape(s,map,local)
		if w.habitat: w.habitat.environment = HabitatEnv.new(map,s)
	if s.entities: s.entities.reshape(map,local,s.state)


func _reclassify(w,local,t):
	var tile = local.tiles[t]
	var map = w.geography
	var production = map.production(t,templates,local.people_per_point)
	tile.land_template = production.land_template
	tile.land = templates[tile.land_template].duplicate(true)
	tile.land.merge(production.land,true)
	tile.erase("deep_allowed")
	if map.deep.has(t):
		var profiles = w.world_setup.get("habitat",w.world_setup.get("deep_rules",{})).get("profiles",{})
		tile.deep_allowed = {}
		for sid in local.species:
			if profiles and w.Habitat.can_live_deep(profiles,sid,map.deep[t].water_pressure): tile.deep_allowed[sid] = true
	var dev = tile.land.development
	var saved = tile.land_state
	for spec in [["cleared","clear_limit","field_age","field_years"],["road","road_limit","road_age","road_years"]]:
		saved[spec[0]] = mini(saved[spec[0]],dev[spec[1]])
		saved[spec[2]] = mini(saved[spec[2]],dev[spec[3]]-1) if saved[spec[0]] else 0


func _reshape(s,map,local):
	var state = s.state
	var old = state.tiles
	var tiles = {}
	var laws = s.law_system
	for t in map.land:
		if map.land[t]=="水域": continue
		var tile = local.tiles[t]
		var place = old[t].duplicate() if old.has(t) else {"fields":0,"vacant":0,"settled":s._population(tile)>0,
			"rain":0,"actual_heat":0,"groundwater":0,"retained":0,"land_state":{"soil":tile.land_state.soil}}
		place.near = map.natural_neighbors(t)
		tiles[t] = place
	Watershed.attach(map,tiles,false)
	var arcs = []
	for t in tiles:
		var n = tiles[t].nature
		if old.has(t):
			# 地表水和土壤水是总量。改变陆地面积不复制或清空库存。
			for key in ["water","pool","topsoil","cover"]: n[key] = old[t].nature[key]
			if old[t].nature.has("trees"):
				for key in ["trees","grass"]: n[key] = old[t].nature[key]
				laws.project_cover(n)
			n.topsoil = mini(n.topsoil,10000*n.area)
			tiles[t].land_state.soil = roundi(n.topsoil/(100.*n.area))
			local.tiles[t].land_state.soil = tiles[t].land_state.soil
		else:
			n.water = 0
			n.cover = 0
			laws.areas[t] = n.area
			laws._write(tiles[t],laws._values(laws.current,t))
			if names.has(t) and laws.current.state.has(names[t]):
				var data = laws.current.state[names[t]]
				for role in ["土壤水","地表水","地下水","植被","地力"]:
					if laws.roles.has(role): data.get_or_add(laws.roles[role],0.)
			local.tiles[t].land_state.soil = tiles[t].land_state.soil
		var seen = {}
		for edge in n.channels.values():
			if not edge.to or seen.has(edge.to) or not names.has(t) or not names.has(edge.to): continue
			seen[edge.to] = true
			arcs.append({"A":names[t],"B":names[edge.to]})
	state.tiles = tiles
	laws.areas.clear()
	for t in tiles: laws.areas[t] = tiles[t].nature.area
	laws.model.replace_flows(laws.current,names.values(),arcs)
	s.climate = Climate.new(map,tiles,s.entities)
	laws.climate = s.climate
	laws.cells = map.cells
	for t in s.features.sites:
		s.features.sites[t].env = s.features.environment(map.cells[t])
	laws.oceans = HabitatEnv.sea_base(map)
	laws._sync(laws.current,state)
	# 保留当年气象和收支记录，封页上的地理输入与新河道同时更新。
	for name in laws.targets:
		if not laws.current.state.has(name) or laws.targets[name].size()!=1: continue
		var t = laws.targets[name][0]
		var readings = map.cells[t].environment.duplicate()
		var n = tiles[t].nature if tiles.has(t) else {}
		readings.merge({"高度":n.get("height",0),"面积":n.get("area",map.cells[t].area),
			"坡度":n.get("slope",0),"洼地容量":n.get("pond_limit",0),"土壤容量":n.get("capacity",0),
			"海口":int(n.get("channels",{}).values().any(func(edge):return not edge.to))})
		for field in laws.inputs:
			var key = laws.inputs[field]
			if readings.has(key): laws.current.state[name][field] = float(readings[key])
