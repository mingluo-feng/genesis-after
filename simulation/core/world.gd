extends RefCounted
## 同一份快照整年提交。只有最后一步推进时间，不让失败的年初、调运或人口指令进入下一年。
const RELIEF_HOPS = 4
const RELIEF_DISTANCE = 3
const Founding = preload("founding.gd")
const Growth = preload("../growth/model.gd")
const Tiles = preload("../tiles/model.gd")
const Population = preload("../populations/model.gd")
const Demography = preload("../populations/demography.gd")


static func create(options: Dictionary = {}) -> Dictionary:
	return Founding.create(options)


static func _fail(state,stage,reason) -> Dictionary:
	return {"ok":false,"stage":stage,"error":reason,"state":state.duplicate(true),"events":[]}


# 默认国家方针只在五国局生效。显式 orders（包括空数组）完整替代它。
static func _orders(state: Dictionary, settings: Dictionary) -> Array:
	var orders = []
	var ids = state.tiles.keys()
	ids.sort()
	var countries = state.countries.keys()
	countries.sort()
	for cid in countries:
		var nation = state.countries[cid]
		var focus = settings.get("focus",{}).get(cid,"")
		if not focus or nation.has("fallen_year"):
			continue
		var levels = nation.duplicate()
		for pending in state.get("growth",{}).get("pending",[]):
			if pending.country == cid:
				levels[pending.stat] = pending.to
		var action = ""
		for stat in [focus,"tech","rule","culture","housing"]:
			if levels.get(stat,0) < Growth.LIMIT:
				action = stat
				break
		if action == "":
			continue
		if settings.mode == "activity" and action == "tech":
			action = "study"
		var best = ""
		var largest = 0
		for tid in ids:
			var tile = state.tiles[tid]
			if tile.get("owner") != cid:
				continue
			var n = 0
			for amount in tile.people.values():
				n += int(amount)
			if n > largest:
				best = tid
				largest = n
		if best != "":
			orders.append({"country":cid,"tile":best,"action":action})
	return orders


static func run(state: Dictionary, options: Dictionary = {}, adaptation: Dictionary = {}, entity_step := Callable(), civil=null) -> Dictionary:
	for key in options:
		if key not in ["growth","tiles","population"] or not options[key] is Dictionary:
			return _fail(state,"options","未知或无效选项 " + str(key))
	var initial = Population.census(state)
	if not initial.ok:
		return _fail(state,"opening",initial.error)
	for tile in state.tiles.values():
		if not tile.has("near"):
			return _fail(state,"opening","地块缺少邻接表")
		for other in tile.near:
			if not state.tiles.has(other):
				return _fail(state,"opening","未知邻接地块 " + str(other))
	var settings = state.get("experiment",{})
	var policy = options.get("growth",{}).duplicate(true)
	var local = options.get("tiles",{}).duplicate(true)
	var population = options.get("population",{}).duplicate(true)
	if not settings.is_empty():
		if settings.get("version") != 1 or policy.get("mode",settings.mode) != settings.mode:
			return _fail(state,"opening","不支持的实验规则或成长模式")
		policy.mode = settings.mode
		if not policy.has("orders"):
			policy.orders = _orders(state,settings)
		local.merge({"max_hops":RELIEF_HOPS,"distance_percent":RELIEF_DISTANCE,"priority_by_country":settings.priority})
		population.merge({"auto_migrate":settings.auto_migrate})
	var g = Growth.prepare(state,policy)
	if not g.ok:
		return _fail(state,"growth",g.error)
	var external = local.get("modifiers",{})
	if not external is Dictionary or local.has("reserved_workers"):
		return _fail(state,"tiles","修正表无效或重复预留用工")
	for key in external:
		if str(key).begins_with("growth/"):
			return _fail(state,"tiles","growth/ 由技能模块专用")
	local.modifiers = external.merged(g.modifiers)
	local.reserved_workers = local.get("industry_workers",{}).duplicate()
	local.erase("industry_workers")
	for tid in g.jobs:
		local.reserved_workers[tid] = local.reserved_workers.get(tid,0) + g.jobs[tid].size()
	var economy = Tiles.economy(g.state,local)
	if not economy.ok:
		return _fail(state,"tiles",economy.error)
	var verified = Population.after_tiles(g.state,economy)
	if not verified.ok:
		return _fail(state,"settlement",verified.error)
	var budgets = Demography.budgets(g,economy,external,civil)
	for t in adaptation:
		budgets[t].adaptation = adaptation[t].groups
	if settings.get("vitals",false):
		if not population.get("changes",[]) is Array:
			return _fail(state,"population","人口变化须为指令数组")
		var annual = Demography.changes(verified.state,g,economy,budgets,civil)
		if civil:
			population.failure_filter = civil.failures
			if civil.plan.design.waiting: population.founding_policy = civil.found
			if not civil.plan.legacy: population.migration_policy = civil.migration
		if entity_step.is_valid(): entity_step.call(verified.state,annual)
		population.changes = annual + population.get("changes",[])
	var p = Population.finish_year(verified.state,population,budgets)
	if not p.ok:
		return _fail(state,"population",p.error)
	var w = economy.world
	var flows = p.world.flows
	if w.food_before + w.harvest != w.food_after + w.consumed + w.loss or w.need != w.consumed + w.shortage \
			or w.materials_before != w.materials_after + w.materials_used or w.sent != w.received + w.loss \
			or w.pop_before != initial.world.total or w.pop_before + flows.births - flows.deaths != p.world.after.total:
		return _fail(state,"audit","人口、粮食或物料收支不一致")
	var totals = w.duplicate(true)
	if g.has("birth_checks"): totals.birth_checks = g.birth_checks
	totals.births = flows.births
	totals.deaths = flows.deaths
	totals.erase("natural_deaths")
	totals.erase("famine_deaths")
	totals.pop_after = p.world.after.total
	totals.pop_delta = totals.pop_after - totals.pop_before
	totals.migrants = 0
	totals.displaced = p.world.after.displaced
	var events = g.events + economy.events + verified.events + p.events
	totals.event_ids = []
	for event in events:
		totals.event_ids.append(event.id)
		if event.kind == "migration":
			totals.migrants += event.data.count
	var reports = {}
	for cid in p.reports:
		reports[cid] = {"population":p.reports[cid],"economy":economy.countries[cid],"growth":g.reports[cid]}
	var places = {}
	for tid in g.tiles:
		places[tid] = {"growth":g.tiles[tid],"economy":economy.tiles[tid],"population":p.tiles.after[tid]}
	p.state.year = int(state.year) + 1
	return {"ok":true,"state":p.state,"year":int(state.year),"events":events,"world":totals,
		"tiles":places,"countries":reports,"species":p.species.after,"mobility":p.get("mobility",{})}
