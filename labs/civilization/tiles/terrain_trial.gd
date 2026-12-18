extends RefCounted
## 两种运输量、两档开局物料、两种方针。除地形配置外各地使用同一套规则。

const Model = preload("res://simulation/tiles/model.gd")
const YEARS = 60


static func _start(land: Dictionary, stock: int, demand: int) -> Dictionary:
	return Model.create({"state":{"tiles":{
		"source":{"owner":"demo","near":["site"],"people":{"g":14-demand},"food":600,"harvest":20},
		"site":{"owner":"demo","near":["source","sink"],"people":{"g":6},"land":land,
			"materials":stock,"land_state":{"soil":60}},
		"sink":{"owner":"demo","near":["site"],"people":{"g":demand},"harvest":0}
	}}}).state


static func _recover(land, audit, check) -> int:
	var state = _start(land, 0, 2)
	state.tiles.source.people.g += 6
	state.tiles.site.people.g = 0
	for year in range(1, YEARS+1):
		state.year = year
		var r = audit.call(state, {"max_hops":2,"distance_percent":20})
		state = r.state
		check.call(state.tiles.site.land_state.soil == mini(100, 60 + year * land.development.rest), "terrain recovery")
		if state.tiles.site.land_state.soil == 100:
			return year
	return -1


static func _trial(land, stock, demand, priority, audit, check) -> Array:
	var state = _start(land, stock, demand)
	var options = {"max_hops":2,"distance_percent":20,"priority_by_country":{"demo":priority}}
	var harvest = 0
	var loss = 0
	var workers = 0
	var spent = 0
	var blocked = 0
	var road_years = 0
	for year in range(1,YEARS+1):
		state.year = year
		var r = audit.call(state, options)
		var row = r.tiles.site
		var dev = row.development
		check.call(dev.workers + dev.farmers == 6 and dev.jobs.size() <= 1, "one local decision")
		for job in dev.jobs.values():
			blocked += int(job.blocked == "materials")
		harvest += row.harvest
		loss += r.world.loss
		workers += dev.workers
		spent += row.materials_used
		road_years += int(dev.before.road > 0)
		check.call(r.world.shortage == 0 and r.world.food_after == 600 + harvest - loss, "national food")
		check.call(r.world.materials_after == stock - spent, "national material")
		state = JSON.parse_string(JSON.stringify(r.state))
	return [harvest,loss,600 + harvest - loss,workers,spent,stock-spent,blocked,road_years,state.tiles.site.land_state.soil]


static func _cost_checks(catalog, audit, check):
	var road = {"priority_by_country":{"demo":"road"}}
	for id in catalog:
		var land = catalog[id]
		var price = land.development.costs.road
		var s = _start(land, 24, 2)
		var paved = audit.call(s, road)
		var plan = paved.tiles.site.development
		check.call(plan.road == 1 and plan.workers == price.workers and plan.materials_used == price.materials, "terrain construction bill")
		var next = paved.state
		next.year = 2
		next.tiles.site.land_state.road_age = 2
		var maintained = audit.call(next, road)
		var repair = land.development.costs.keep_road
		var d = maintained.tiles.site.development
		check.call(d.keep_road == 1 and d.workers == repair.workers and d.materials_used == repair.materials, "terrain repairs")
		var manual = {"projects":{"site":{"road":price.workers}}}
		s.tiles.site.materials = price.materials - 1
		var short = audit.call(s, manual).tiles.site.development
		check.call(short.workers == 0 and short.materials_used == 0 and short.jobs.road.blocked == "materials", "no phantom costs")
		var alternate = audit.call(s, road).tiles.site.development
		check.call(alternate.care == 1 and alternate.road == 0 and alternate.materials_used == 1, "automatic fallback")
		s.tiles.site.materials = 0
		check.call(audit.call(s, road).tiles.site.development.farmers == 6, "no supplies")
	var sample = _start(catalog.ridge, 12, 2)
	var small = audit.call(sample, {"projects":{"site":{"road":2}}}).tiles.site.development
	check.call(small.jobs.road.blocked == "labor" and small.workers == 0 and small.materials_used == 0, "undersized crew")
	var local = {"priority_by_country":{"demo":"road"},"projects":{"site":{"priority":"farm"}}}
	check.call(audit.call(sample, local).tiles.site.development.care == 1, "local override")
	sample.tiles.site.materials = 6
	var partial = audit.call(sample, {"projects":{"site":{"road":6}}}).tiles.site
	check.call(partial.materials_after == 1 and partial.development.workers == 3 and partial.development.road == 1, "partial crews")
	for bad in [{"priority_by_country":{"demo":"bad"}},{"projects":{"site":{"priority":"road","care":1}}}]:
		check.call(Model.run(sample, bad).has("error"), "bad priority")
	sample.tiles.site.materials = -1
	check.call(Model.run(sample, road).has("error"), "invalid inventory")
	sample.tiles.site.materials = 2
	sample.tiles.site.land.development.costs.road.workers = 0
	check.call(Model.run(sample, road).has("error"), "invalid crew")


static func run(audit: Callable, check: Callable):
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/tiles/terrains.json"))
	_cost_checks(catalog, audit, check)
	print("TERRAIN terrain,recovery_years,stock,demand,priority,harvest,loss,final_food,workers,spent,remaining,blocked,road_years,soil")
	for id in catalog:
		var land = catalog[id]
		var recovery = _recover(land,audit,check)
		for stock in [24,120]:
			for demand in [2,14]:
				for priority in ["farm","road"]:
					var summary = _trial(land,stock,demand,priority,audit,check)
					print("TERRAIN %s,%d,%d,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d" %
						([id,recovery,stock,demand,priority] + summary))
