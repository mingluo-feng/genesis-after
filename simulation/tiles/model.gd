extends RefCounted
## 一次调用结算一个年份的地方经济。年份、疆界、迁移和史书由调用方管理。

const Transport = preload("transport.gd")
const Relief = preload("relief.gd")
const Land = preload("land.gd")
const Development = preload("development.gd")
const Modifiers = preload("modifiers.gd")
const Nutrition = preload("../populations/nutrition.gd")
const PORT_VERSION = 1
const ECONOMY_FIELDS = ["food", "materials", "harvest", "land_state"]
const TOTALS = [
	"food_before", "harvest", "need", "shortage_before", "sent", "received", "loss",
	"consumed", "shortage", "food_after", "food_delta", "pop_before", "births",
	"natural_deaths", "famine_deaths", "deaths", "pop_after", "pop_delta", "food_hops", "transit",
	"materials_before", "materials_used", "materials_after"
]
const RATES = ["loss_percent", "birth_percent", "death_percent", "famine_percent", "distance_percent"]
const POLICIES = ["proportional", "severity"]


static func _ids(table: Dictionary) -> Array:
	var ids = table.keys()
	ids.sort()
	return ids


static func _whole(n) -> bool:
	return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(n) and n >= 0 and n == int(n)


static func _problem(state: Dictionary, options: Dictionary) -> String:
	if not _whole(state.get("reserve_years",0)):
		return "储备年数无效"
	if not _whole(state.get("year")) or not state.get("tiles") is Dictionary or not state.get("countries") is Dictionary:
		return "需要年份、地块表和国家表"
	for cid in state.countries:
		if not cid is String or cid == "":
			return "国家编号须为非空字符串"
	for key in RATES:
		var n = options.get(key, 0)
		if not _whole(n) or n > 100:
			return "%s 须为 0 到 100 的整数" % key
	var hops = options.get("max_hops", 1)
	if not _whole(hops) or hops < 1:
		return "max_hops 须为正整数"
	var allocation = options.get("allocation_by_country", {})
	if not allocation is Dictionary or options.get("allocation", "proportional") not in POLICIES:
		return "无效的调粮策略"
	for cid in allocation:
		if not state.countries.has(cid) or allocation[cid] not in POLICIES:
			return "未知国家或调粮策略无效"
	var policies = options.get("transport_by_country", {})
	if not options.get("transport", true) is bool or not policies is Dictionary:
		return "调运开关或国策表无效"
	for cid in policies:
		if not policies[cid] is bool or not state.countries.has(cid):
			return "未知国家或调运开关无效"
	var issue = Land.effects_problem(options.get("effects_by_group", {}))
	if issue != "":
		return issue
	var work = options.get("work_by_terrain", {})
	if not work is Dictionary:
		return "需要按地形设置群体劳动效率"
	for terrain in work:
		if not terrain is String or not work[terrain] is Dictionary:
			return "地形或群体效率表无效"
		for group in work[terrain]:
			if not group is String or not _whole(work[terrain][group]):
				return "群体劳动效率须为非负整数百分比"
	var priorities = options.get("priority_by_country", {})
	if not priorities is Dictionary:
		return "需要国家建设方针表"
	for cid in priorities:
		if not state.countries.has(cid) or priorities[cid] not in ["farm","road"]:
			return "未知国家或建设方针"
	var projects = options.get("projects", {})
	var weather = options.get("weather_percent",{})
	if not weather is Dictionary: return "气候收成系数须按地块指定"
	for t in weather:
		if not state.tiles.has(t) or not _whole(weather[t]) or weather[t] > 100:
			return "气候收成系数须为已知地区的 0 至 100 整数"
	var construction = options.get("construction_cost",{})
	if not construction is Dictionary: return "地区施工增幅无效"
	for t in construction:
		if not state.tiles.has(t) or not _whole(construction[t]) or construction[t]>50: return "地区施工增幅须为 0 至 50 的整数"
	var facilities = options.get("facility_orders",{})
	if not facilities is Dictionary: return "设施施工表无效"
	for t in facilities:
		if not state.tiles.has(t) or not facilities[t] is Dictionary: return "设施地块无效"
		for id in facilities[t]:
			var order = facilities[t][id]
			if not order is Dictionary or not _whole(order.get("workers")) or not _whole(order.get("materials")):
				return "设施施工人数或材料无效"
	var extra_food = options.get("industry_food",{})
	if not extra_food is Dictionary: return "产业供粮必须按地块指定"
	for id in extra_food:
		if not state.tiles.has(id) or not _whole(extra_food[id]): return "产业供粮地块或数量无效"
	var reserved = options.get("reserved_workers", {})
	if not reserved is Dictionary:
		return "预留用工必须按地块指定"
	for id in reserved:
		if not state.tiles.has(id) or not _whole(reserved[id]):
			return "预留用工地块或人数无效"
	if not projects is Dictionary:
		return "需要按地块指定工程"
	for id in projects:
		if not state.tiles.has(id):
			return "工程对应的地块不存在"
	for id in state.tiles:
		var tile = state.tiles[id]
		if not id is String or not tile is Dictionary or not tile.get("people") is Dictionary or not tile.get("near") is Array:
			return "需要字符串地块编号、人口表和邻接表"
		var owner = tile.get("owner")
		if owner != null and (not owner is String or (owner != "" and not state.countries.has(owner))):
			return "%s 归属不明" % id
		if tile.has("land_template") and not tile.has("land"):
			return "地块 %s 需要先调用 create 展开模板" % id
		if tile.has("land"):
			issue = Land.problem(tile.land)
			if issue != "":
				return "地块 %s 的 %s" % [id, issue]
		if not _whole(tile.get("food")) or (not tile.has("land") and not _whole(tile.get("harvest"))):
			return "%s 库存和收获须为非负整数" % id
		for group in tile.people:
			if not group is String or not _whole(tile.people[group]):
				return "%s 种族编号或人数无效" % id
		var available = _sum(tile.people) - int(reserved.get(id,0))
		if available < 0:
			return "%s 预留用工超过当地人口" % id
		issue = Development.problem(tile, projects.get(id, {}), available)
		if issue != "":
			return "地块 %s 的%s" % [id, issue]
		for other in tile.near:
			if not state.tiles.has(other):
				return "%s 邻接的地块不存在" % id
	return Modifiers.problem(state, options.get("modifiers", {}))


static func _report() -> Dictionary:
	var row = {"event_ids":[], "famine_ids":[]}
	for field in TOTALS:
		row[field] = 0
	return row


static func _record(result: Dictionary, kind: String, ids: Array, data: Dictionary) -> String:
	var owner = result.tiles[ids[0]].owner
	var year = int(result.state.year)
	var ref = "tiles/%d/%d" % [year, result.events.size() + 1]
	result.events.append({"id":ref, "year":year, "kind":kind, "tiles":ids,
		"countries":[] if owner == "" else [owner], "data":data.duplicate(true)})
	var reports = [result.world, result.unowned if owner == "" else result.countries[owner]]
	for id in ids:
		reports.append(result.tiles[id])
	for report in reports:
		report.event_ids.append(ref)
		if kind == "famine":
			report.famine_ids.append(ref)
	return ref


static func _sum(people: Dictionary) -> int:
	var total = 0
	for count in people.values():
		total += int(count)
	return total


static func _counts(people: Dictionary) -> Dictionary:
	# JSON 读回可能把 4 变成 4.0，事件证据统一使用整数人数。
	var result = {}
	for group in people:
		result[group] = int(people[group])
	return result


static func _produce(tile: Dictionary, options: Dictionary, plan: Dictionary, mods: Dictionary, reserved: int) -> Dictionary:
	# 老样例的 harvest 是给定产量。有土地参数时，每年从年初居民重新计算，绝不叠加旧收获。
	if not tile.has("land"):
		var fixed = {"source":"fixed", "harvest":int(tile.harvest)}
		if mods.land.has("yield_percent"):
			fixed.base_harvest = fixed.harvest
			fixed.yield_percent = maxi(0, 100 + mods.land.yield_percent)
			fixed.harvest = _percent(fixed.base_harvest, fixed.yield_percent)
		return fixed
	var land = tile.land
	var rates = options.get("work_by_terrain", {}).get(land.terrain, {})
	var attributes = Land.evaluate(land, tile.people, options.get("effects_by_group", {}), mods.land)
	var groups = {}
	var labor = 0
	for id in _ids(tile.people):
		var count = int(tile.people[id])
		var rate = maxi(0, int(rates.get(id, 100)) + mods.work_percent.get(id, 0))
		if tile.has("deep_allowed") and not tile.deep_allowed.has(id): rate = 0
		groups[id] = {"people":count, "work_percent":rate, "labor":count * rate}
		labor += count * rate
	var yield_rate = attributes.yield_percent.value
	var capacity = attributes.food_capacity.value
	var soil = 100
	var available_labor = labor
	if not plan.is_empty():
		capacity += int(plan.before.cleared) * int(plan.rules.get("food_unit",1))
		soil = int(plan.before.soil)
		@warning_ignore("integer_division")
		available_labor = labor * plan.farmers / maxi(1, plan.population)
	elif reserved > 0:
		var n = _sum(tile.people)
		@warning_ignore("integer_division")
		available_labor = labor * (n - reserved) / maxi(1,n)
	@warning_ignore("integer_division")
	var potential = available_labor * yield_rate * soil / 1000000
	return {"source":"land", "terrain":land.terrain, "food_capacity":capacity,
		"land_template":tile.get("land_template", ""), "attributes":attributes,
		"yield_percent":yield_rate, "by_species":groups, "labor":labor,
		"farm_labor":available_labor, "soil":soil,
		"potential":potential, "harvest":mini(potential, capacity)}


@warning_ignore("integer_division")
static func _percent(base: int, rate: int) -> int:
	return base * rate / 100


# 先算全地块人数，再按最大余数分给各族。同余时按编号，避免依赖字典顺序。
static func _distribute(people: Dictionary, count: int, signum: int) -> Dictionary:
	var shares = {}
	if count == 0:
		for group in people:
			shares[group] = 0
		return shares
	var total = _sum(people)
	var remainders = {}
	var left = count
	for group in people:
		var weight = int(people[group]) * count
		@warning_ignore("integer_division")
		shares[group] = weight / total
		remainders[group] = weight % total
		left -= shares[group]
	var order = shares.keys()
	order.sort_custom(func(a, b):
		return a < b if remainders[a] == remainders[b] else remainders[a] > remainders[b])
	for i in left:
		shares[order[i]] += 1
	for group in shares:
		if shares[group] > 0:
			people[group] = int(people[group]) + signum * shares[group]
	return shares


static func _settle(result: Dictionary, id: String, rates: Dictionary):
	var tile = result.state.tiles[id]
	var row = result.tiles[id]
	var available = row.food_before + row.harvest - row.sent + row.received
	row.consumed = mini(row.need, available)
	row.shortage = row.need - row.consumed
	row.food_after = available - row.consumed
	row.food_delta = row.food_after - row.food_before
	tile.food = row.food_after
	row.materials_before = int(tile.get("materials", 0))
	row.materials_used = row.development.get("materials_used", 0)
	row.materials_after = row.materials_before - row.materials_used
	if row.materials_used > 0:
		tile.materials = row.materials_after

	var people = tile.people
	var before = _counts(people)
	# 缺粮按口粮比例折算受灾人口，避免高耗粮时减员超过现有人口。
	if row.need == row.pop_before:
		row.famine_deaths = _percent(row.shortage, rates.famine_percent)
	elif row.shortage > 0 and rates.famine_percent > 0:
		@warning_ignore("integer_division")
		row.famine_deaths = row.pop_before * row.shortage * rates.famine_percent / (100 * row.need)
	var starved = _distribute(people, row.famine_deaths, -1)
	row.natural_deaths = _percent(_sum(people), rates.death_percent)
	var died = _distribute(people, row.natural_deaths, -1)
	if row.shortage == 0:
		row.births = _percent(_sum(people), rates.birth_percent)
	var born = _distribute(people, row.births, 1)
	row.deaths = row.famine_deaths + row.natural_deaths
	row.pop_after = _sum(people)
	row.pop_delta = row.pop_after - row.pop_before
	var detail = {"owner":row.owner, "transport":row.transport, "rates":rates,
		"allocation":row.allocation, "max_hops":row.max_hops,
		"sources":row.event_ids.duplicate(), "people_before":before, "people_after":_counts(people),
		"by_species":{"births":born, "natural_deaths":died, "famine_deaths":starved}}
	Development.finish(tile, row.development, row.harvest)
	if not row.development.is_empty():
		detail.development = row.development
	var country = result.unowned if row.owner == "" else result.countries[row.owner]
	for key in TOTALS:
		country[key] += row[key]
		result.world[key] += row[key]
		detail[key] = row[key]
	var source = _record(result, "tile_settlement", [id], detail)
	if row.shortage > 0:
		_record(result, "famine", [id], {"source":source, "shortage":row.shortage,
			"famine_deaths":row.famine_deaths})


## 可选的建图入口。返回独立的世界快照与选项，不结算年份。
static func create(config: Dictionary) -> Dictionary:
	var prepared = Land.expand(config)
	if not prepared.ok:
		return prepared
	var error = _problem(prepared.state, prepared.options)
	if error != "":
		return {"ok":false, "error":error}
	return prepared


## 气候作用于田间能收获的粮食，再按当地储备缺口决定实际收粮。旧粮不受损。
static func weather_yield(grain,percent):
	@warning_ignore("integer_division")
	return (grain*percent+50)/100


## 年初试算与实际收获共用一条计算路径。这里不写入库存或土地。
static func _opening(state: Dictionary, options: Dictionary) -> Dictionary:
	var rows = {}
	var modifiers = options.get("modifiers", {})
	var index = Modifiers.index_by_tile(modifiers)
	var policies = options.get("transport_by_country", {})
	var allocation = options.get("allocation_by_country", {})
	var hops = int(options.get("max_hops", 1))
	var fallback = "proportional" if hops > 1 or options.get("distance_percent", 0) > 0 else "max_flow"
	var policy = options.get("allocation", fallback)
	for id in _ids(state.tiles):
		var tile = state.tiles[id]
		var row = _report()
		rows[id] = row
		row.owner = tile.owner if tile.get("owner") != null else ""
		row.transport = row.owner != "" and policies.get(row.owner, options.get("transport", true))
		row.allocation = allocation.get(row.owner, policy)
		row.max_hops = hops
		row.food_before = int(tile.food)
		row.pop_before = _sum(tile.people)
		var priority = options.get("priority_by_country", {}).get(row.owner)
		var default_project = {"priority":priority} if priority != null else {}
		var project = options.get("projects", {}).get(id, default_project)
		var reserved = int(options.get("reserved_workers",{}).get(id,0))
		row.development = Development.begin(tile, project, row.pop_before - reserved,options.get("construction_cost",{}).get(id,0))
		if reserved > 0 and not row.development.is_empty():
			row.development.population = row.pop_before
			row.development.reserved_workers = reserved
		if options.get("facility_orders",{}).has(id) and row.development:
			Development.facilities(tile,row.development,options.facility_orders[id])
		var mods = Modifiers.resolve(modifiers, index, id, tile)
		row.production = _produce(tile, options, row.development, mods, reserved)
		if options.has("weather_percent") and options.weather_percent.has(id):
			var crop = row.production
			crop.weather_percent = options.weather_percent[id]
			crop.before_weather = crop.harvest
			crop.harvest = weather_yield(crop.harvest,crop.weather_percent)
		if reserved > 0:
			row.production.reserved_workers = reserved
		if not mods.sources.is_empty():
			row.production.modifiers = mods.sources
		var extra_food = options.get("industry_food",{}).get(id,0)
		if extra_food:
			row.production.industry_food = extra_food
			row.production.harvest += extra_food
		row.need = Modifiers.demand(tile.people,mods.need_percent)
		if state.has("reserve_years") and tile.has("land"):
			# 优先满足当年消费和本地储备。库存可以继续向同国缺粮地调出。
			var target = row.need + Nutrition.reserve(tile,row.need,int(state.reserve_years))
			row.production.reserve_target = target - row.need
			row.production.harvest = mini(row.production.harvest,maxi(0,target - row.food_before))
		row.harvest = row.production.harvest
		if row.production.has("before_weather"):
			var normal = row.production.before_weather+extra_food
			if row.production.has("reserve_target"):
				normal = mini(normal,maxi(0,row.need+row.production.reserve_target-row.food_before))
			row.production.weather_loss = normal-row.harvest
		row.shortage_before = maxi(0, row.need - row.food_before - row.harvest)
	return rows


## 只返回调运前能确定的字段。预览不生成事件，也不预支材料。
static func preview(state: Dictionary, options: Dictionary = {}) -> Dictionary:
	var error = _problem(state, options)
	if error != "":
		return {"ok":false, "error":error, "tiles":{}}
	var view = {"ok":true, "version":PORT_VERSION, "year":state.year, "tiles":{}}
	var rows = _opening(state, options)
	for id in rows:
		var row = rows[id]
		var tile = state.tiles[id]
		view.tiles[id] = {"owner":row.owner, "near":tile.near.duplicate(), "people":_counts(tile.people),
			"food_before":row.food_before, "materials_before":int(tile.get("materials", 0)),
			"production":row.production, "development":row.development.duplicate(true),
			"harvest":row.harvest, "need":row.need, "shortage_before":row.shortage_before,
			"surplus":maxi(0, row.food_before + row.harvest - row.need)}
	return view


static func run(state: Dictionary, options: Dictionary) -> Dictionary:
	var next = state.duplicate(true)
	var error = _problem(state, options)
	if error != "":
		return {"state":next, "events":[], "error":error}
	var result = {"state":next, "events":[], "tiles":_opening(next, options), "countries":{},
		"unowned":_report(), "world":_report()}
	for cid in _ids(next.countries):
		result.countries[cid] = _report()
	var rates = {}
	for key in RATES:
		rates[key] = int(options.get(key, 0))
	var hops = int(options.get("max_hops", 1))
	var ids = result.tiles.keys()
	for id in ids:
		var row = result.tiles[id]
		if next.tiles[id].has("land"):
			next.tiles[id].harvest = row.harvest
		_record(result, "harvest", [id], {"food_before":row.food_before, "harvest":row.harvest,
			"need":row.need, "shortage_before":row.shortage_before, "production":row.production})
	var shipments = Transport.plan(next.tiles, result.tiles, rates.loss_percent)
	shipments.append_array(Relief.plan(next.tiles, result.tiles, rates, hops))
	for shipment in shipments:
		var donor = result.tiles[shipment.from]
		var route = shipment.get("path", [shipment.from, shipment.to])
		shipment.path = route
		shipment.hops = route.size() - 1
		shipment.allocation = donor.allocation
		shipment.distance_percent = rates.distance_percent
		shipment.route_percent = shipment.get("route_percent", 0)
		donor.food_hops += shipment.received * shipment.hops
		for i in range(1, shipment.hops):
			result.tiles[route[i]].transit += shipment.received
		donor.sent += shipment.sent
		donor.loss += shipment.loss
		result.tiles[shipment.to].received += shipment.received
		_record(result, "food_transfer", route, shipment)
	for id in ids:
		_settle(result, id, rates)
	return result


## 只结算地块经济。patch 是稀疏的期末值，不含人口、归属、年度或外部字段。
static func economy(state: Dictionary, options: Dictionary = {}) -> Dictionary:
	for key in ["birth_percent", "death_percent", "famine_percent"]:
		if not _whole(options.get(key, 0)) or options.get(key, 0) != 0:
			return {"ok":false, "error":"economy 不接受人口增减参数 %s" % key,
				"state":state.duplicate(true), "events":[], "patch":{}}
	var result = run(state, options)
	result.ok = not result.has("error")
	result.patch = {}
	if not result.ok:
		return result
	result.version = PORT_VERSION
	result.year = state.year
	for id in result.tiles:
		var before = state.tiles[id]
		var after = result.state.tiles[id]
		var changes = {}
		for key in ECONOMY_FIELDS:
			if not after.has(key):
				continue
			if not before.has(key) or before[key] != after[key]:
				changes[key] = after[key]
			elif typeof(before[key]) != typeof(after[key]):
				# 若 3.0 与 3 等值，保留年初的表示，使稀疏补丁可精确重建快照。
				after[key] = before[key]
		if not changes.is_empty():
			result.patch[id] = changes.duplicate(true)
	for event in result.events:
		if event.kind == "tile_settlement":
			result.tiles[event.tiles[0]].settlement_id = event.id
	return result


## 从调用方保存的一条时间线中按地块查历年结算，含当时归属和原始事件引用。
static func local_history(events: Array, tile_id: String) -> Array:
	return events.filter(func(e): return e.kind == "tile_settlement" and tile_id in e.tiles).duplicate(true)
