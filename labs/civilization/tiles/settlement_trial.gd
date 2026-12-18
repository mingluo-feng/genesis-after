extends RefCounted
## 第 1000 年末分支，不回写自然对照。只向已有地块、人口、成长模块提供输入。
const Sim = preload("res://simulation/core/simulation.gd")
const Nature = Sim.RegionWorld.Nature
const World = Sim.Regional.World
const Tiles = World.Tiles
const WEST = "tuomatou"
const EAST = "leviathan"


# 年度用年末水深。分季时春夏秋分别按 90 毫米封顶，丰水季不能抵消其他季的缺水。
static func _water_mod(t, tile, row = {}):
	var n = tile.nature
	var rate = tile.land.yield_percent
	var supply = minf(1.0,n.water / (90.0 * n.area))
	if row.has("seasons"):
		supply = 0.0
		for i in 3:
			supply += minf(1.0,row.seasons[i].water / (90.0 * n.area)) / 3.0
	return {"tile":t,"add":{"yield_percent":roundi(rate * supply) - rate}}


# 固定每地百人，空仓，不施工。每次从当年自然快照预览，避免收成改变后续试验条件。
static func _samples(r):
	var field = r.state.duplicate(true)
	var mods = {}
	for t in field.tiles:
		var tile = field.tiles[t]
		tile.people = {"human":field.people_per_point}
		mods["rain/"+t] = _water_mod(t,tile,r.local[t])
	var view = Tiles.preview(field, {"modifiers":mods})
	assert(view.ok, str(view.get("error","")))
	var samples = {}
	for t in field.tiles:
		var n = field.tiles[t].nature
		samples[t] = [r.local[t].rain / float(n.area),snappedf(n.water / float(n.area),0.1),
			n.cover/10.0,view.tiles[t].harvest]
	return samples


static func drought(start):
	var branches = [start, start]
	var output = []
	for i in 55:
		var line = []
		for k in 2:
			var pct = 50 if k == 1 and i < 5 else 100
			var r = Nature.run(branches[k],{"ecology":true,"rain_percent":pct})
			assert(r.ok and r.world.before + r.world.rain == r.world.after + r.world.sea + r.world.evap)
			line.append(_samples(r))
			branches[k] = r.state
			branches[k].year += 1
		for t in start.tiles:
			var normal = line[0][t][0]
			assert(line[1][t][0] == (roundi(normal/2.0) if i < 5 else normal))
		output.append(line)
	return output


static func _found(start, path, map):
	var w = Sim.new(false)
	w.master = start.seed
	if not w.set_world({"regions":map}) or not w.configure_templates([WEST,EAST]):
		push_error("地块试验未能建立两国对照")
		return {}
	var state = Sim.Regional.found(w, [path[0],path[2]], w.rules.STARTING_STOCK)
	state.year = start.year
	state.erase("growth")
	state.experiment.vitals = false
	state.experiment.auto_migrate = false
	for t in state.tiles:
		var tile = state.tiles[t]
		assert(tile.near == start.tiles[t].near and tile.land_template == start.tiles[t].land_template)
		tile.nature = start.tiles[t].nature.duplicate()
		tile.land_state = start.tiles[t].land_state.duplicate()
	var split = World.Population.run(state,{"changes":[{"kind":"ownership","tile":path[1],"from":"","to":WEST}],
		"moves":[{"from":path[0],"to":path[1],"species":"human","count":120}]})
	assert(split.ok,str(split.get("error","")))
	var stock = 120 * int(w.rules.STARTING_STOCK.foodPerPop)
	split.state.tiles[path[0]].food -= stock
	split.state.tiles[path[1]].food += stock
	return split.state


# 收获、调粮和人口流动委托给现有模块。把耕作和工程造成的净地力变化带回次年。
static func _year(state, orders, population = {}):
	var weather = Nature.run(state,{"ecology":true})
	var options = orders.duplicate(true)
	options.modifiers = {}
	for t in state.tiles:
		if state.tiles[t].owner:
			options.modifiers["rain/"+t] = _water_mod(t,weather.state.tiles[t],weather.local[t])
	var result = World.run(weather.state,{"tiles":options,"population":population,"growth":{"orders":[]}})
	assert(result.ok,str(result.get("error","")))
	for t in state.tiles:
		var tile = result.state.tiles[t]
		var prior = weather.state.tiles[t].land_state.soil
		if not state.tiles[t].owner:
			tile.land_state.soil = prior
			continue
		var n = tile.nature
		var delta = tile.land_state.soil - prior
		n.topsoil = clampi(n.topsoil + delta * 100 * n.area,0,10000 * n.area)
	assert(result.world.pop_after == 500)
	return result


static func trial(start, path, map):
	var a = path[0]
	var b = path[1]
	var state = _found(start,path,map)
	var saved = state.duplicate(true)
	var road = {"priority_by_country":{WEST:"road",EAST:"farm"},"projects":{b:{}}}
	var farm = {"priority_by_country":{WEST:"farm",EAST:"farm"},"projects":{b:{}}}
	var policy = _year(state,farm)
	var build = _year(state,road)
	var field = build.tiles[a].economy
	var home = build.state.tiles[a]
	# 满地力时没有可做的养地工程，原规则会自动转向修路。
	assert(home.land_state.road == 1)
	if field.production.soil == 100:
		assert(home.land_state == policy.state.tiles[a].land_state)
	else:
		assert(policy.state.tiles[a].land_state.road == 0)
	var report = {"year":state.year,"source":a,"destination":b,
		"farm":policy.state.tiles[a].land_state,"road":home.land_state,
		"production":field.production,"materials_used":field.materials_used}
	# 同一块地、同样劳动人数，只替换群体构成，保留实际技能包。
	var variant = state.duplicate(true)
	var people = variant.tiles[a].people
	people.human += people.dwarf
	people.dwarf = 0
	var compare = _year(variant,road)
	report.without_dwarves = compare.tiles[a].economy.production
	assert(field.production.potential > report.without_dwarves.potential)
	# 两组都把上游库存集中到邻地，上游一半人预留给工业。只切换调粮。
	var stress = state.duplicate(true)
	stress.tiles[b].food += stress.tiles[a].food
	stress.tiles[a].food = 0
	var blocked = _year(stress, {"transport":false,"industry_workers":{a:90}})
	var open = _year(stress, {"transport":true,"industry_workers":{a:90}})
	assert(open.world.received > 0 and blocked.world.shortage > open.world.shortage)
	report.relief = {"off":blocked.world.shortage,"on":open.world.shortage,
		"sent":open.world.sent,"received":open.world.received,"loss":open.world.loss}
	# 只有实际修路的地块才留下经验，实际迁移事件才把经验传给迁入地。
	var proof = build.events.filter(func(e): return e.kind == "tile_settlement" and e.tiles[0] == a)[0]
	assert(proof.data.development.road > 0)
	home.road_practice = {"origin":a,"year":proof.year,"owner":home.owner,"source":proof.id}
	var migration = _year(build.state, {"projects":{b:{}}},
		{"moves":[{"from":a,"to":b,"species":"human","count":10}]})
	var move = migration.events.filter(func(e): return e.kind == "migration")[0]
	assert(move.data.count == 10 and move.data.from == a and move.data.to == b)
	var dest = migration.state.tiles[move.data.to]
	dest.road_practice = migration.state.tiles[move.data.from].road_practice.duplicate()
	dest.road_practice.migration = move.id
	var handover = _year(migration.state, {"projects":{b:{}}},
		{"changes":[{"kind":"ownership","tile":b,"from":WEST,"to":EAST}]})
	var place = handover.state.tiles[b]
	assert(place.owner == EAST and place.road_practice.owner == WEST and place.people.human == 130)
	var plans = []
	for inherit in [false,true]:
		var job = {"priority":"road"} if inherit and place.has("road_practice") else {}
		var year = _year(handover.state, {"projects":{b:job}})
		var detail = year.tiles[b].economy
		plans.append({"road":year.state.tiles[b].land_state.road,"materials":detail.materials_used,
			"workers":detail.development.workers,"harvest":detail.harvest})
	assert(plans[1].road > plans[0].road and plans[1].materials > plans[0].materials)
	report.memory = {"proof":place.road_practice,"construction":proof,"move":move,
		"handover":handover.events.filter(func(e): return e.kind == "ownership")[0],
		"without":plans[0],"with":plans[1]}
	assert(state == saved)
	print("SETTLEMENT PASS ",report.relief," ",plans)
	return report
