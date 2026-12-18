extends RefCounted
## 第三至第五阶段共用的建局快照与逐地核账。所有分支在首次发放成长点前确定技能。
const Trial = preload("residents.gd")
const Farm = Trial.Farm
const Map = Farm.Sim.RegionWorld
var sim
var sites = []
var map
var start
var initial


func _init():
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas())).world_maps.regional
	map = Map.new()
	map.build("云海",int(cfg.sea),int(cfg.hills),int(cfg.default_count),cfg)
	start = map.natural_world().state
	sites = _path(map)
	assert(sites.size() == 3)
	print("sites ",sites)
	for i in 100:
		var weather = Map.Nature.run(start,{"ecology":true})
		assert(weather.ok)
		start = weather.state
		start.year += 1
	sim = Farm.Sim.new(false)
	sim.master = start.seed
	var ready = sim.set_world({"regions":map})
	assert(ready)
	initial = Farm._found(start,sites,map)


func opening(terrace = true):
	var state = initial.duplicate(true)
	if not terrace:
		var skills = state.species.dwarf.growth_skills
		state.species.dwarf.growth_skills = skills.filter(func(item):return item.id != "terrace")
		assert(state.species.dwarf.growth_skills.size() == skills.size()-1)
	state.experiment.vitals = true
	state.resident_ore = {}
	for cid in [Farm.WEST,Farm.EAST]:
		Trial.World.Growth.issue(state,cid)
		state.resident_ore[cid] = float(sim.rules.STARTING_STOCK.ore)
	return state


func _path(geo):
	# 只按地形与邻接选址，不根据试算结果挑地点。
	for a in geo.land:
		if geo.land[a] != "山地":
			continue
		for b in geo.near[a]:
			if geo.land[b] != "平原":
				continue
			for c in geo.near[b]:
				if geo.land[c] == "森林":
					return [a,b,c]
	return []


func audit(state,r,track_flows = false):
	var w = r.world
	assert(w.pop_before + w.births - w.deaths == w.pop_after)
	assert(r.state.year == state.year + 1 and w.received + w.loss == w.sent)
	if not track_flows:
		assert(w.sent == 0 and w.migrants == 0)
	var water = r.nature
	assert(water.before + water.rain == water.after + water.evap + water.sea)
	assert(water.eroded == water.deposit + water.sediment_sea)
	var biomass = water.biomass
	assert(biomass.opening + biomass.growth == biomass.closing + biomass.loss + biomass.taken)
	var pop = 0
	var total = 0
	var rows = {}
	var flows = {}
	for t in sites:
		flows[t] = {"birth":0,"death":0,"arrivals":0,"departures":0}
	for event in r.events:
		if event.kind in ["birth","death"]:
			flows[event.tiles[0]][event.kind] += event.data.count
		if event.kind == "migration":
			flows[event.data.from].departures += event.data.count
			flows[event.data.to].arrivals += event.data.count
	assert(flows.values().reduce(func(a,b):return a+b.arrivals,0) == w.migrants)
	for cid in r.industry:
		var plan = r.industry[cid]
		assert(is_equal_approx(state.resident_ore[cid]+plan.mined,plan.farm_cost+r.state.resident_ore[cid]))
	for t in sites:
		var e = r.tiles[t].economy
		var d = e.development
		var tile = r.state.tiles[t]
		var n = tile.nature
		var s = r.supply[t]
		var people = Trial.World.Growth._population(tile)
		assert(people == e.pop_before + flows[t].birth - flows[t].death + flows[t].arrivals - flows[t].departures)
		pop += people
		total += s.taken
		assert(s.workers + d.workers + d.farmers == e.pop_before)
		assert(s.raw_before + s.taken == s.raw_used + s.raw_after and s.made <= s.capacity)
		assert(state.tiles[t].materials + s.made == tile.materials + e.materials_used)
		assert(state.tiles[t].food + e.harvest + e.received == tile.food + e.consumed + e.sent and e.need == e.consumed + e.shortage)
		assert(d.before.road + d.road - d.road_lost == tile.land_state.road)
		assert(tile.land_state.soil == roundi(n.topsoil / (100.0 * n.area)))
		assert(not s.paused or s.workers == 0)
		rows[t] = {"start_pop":e.pop_before,"industry":s.workers,"paused":int(s.paused),"builders":d.workers,"farmers":d.farmers,
			"food_before":e.food_before,"harvest":e.harvest,"need":e.need,"consumed":e.consumed,
			"shortage":e.shortage,"food":tile.food,"births":flows[t].birth,"deaths":flows[t].death,
			"end_pop":people,"capacity":s.capacity,
			"raw_before":s.raw_before,"taken":s.taken,"raw_used":s.raw_used,"raw_after":s.raw_after,
			"stock":s.materials_before,"made":s.made,"used":e.materials_used,"materials":tile.materials,
			"care":d.care,"built":d.road,"maintained":d.keep_road,"lost":d.road_lost,
			"road":tile.land_state.road,"soil":tile.land_state.soil,"cover":n.cover,
			"rain":r.water[t].rain,"water":n.water,"source":s.settlement}
		if track_flows:
			rows[t].merge({"arrivals":flows[t].arrivals,"departures":flows[t].departures,
				"sent":e.sent,"received":e.received,"loss":e.loss,"road_before":d.before.road,
				"heat":r.water[t].heat,"potential":e.production.potential,"dwarves":tile.people.get("dwarf",0)})
	assert(pop == w.pop_after and total == biomass.taken)
	return rows
