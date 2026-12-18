extends RefCounted
## 人口试算。输入和输出都是可存成 JSON 的快照，国别数字只在查询时汇总。

const Composition = preload("composition.gd")
const Settlement = preload("settlement.gd")
const Refuge = preload("refuge.gd")
const Mobility = preload("mobility.gd")
const Nutrition = preload("nutrition.gd")
# Godot 从 JSON 读取的数值可能是双精度浮点数。
const MAX_EXACT = 9007199254740991


static func _whole(n) -> bool:
	return (n is int or n is float) and n >= 0 and n <= MAX_EXACT and n == int(n)


static func _text(value) -> bool:
	return (value is String or value is StringName) and value != "" and str(value) == str(value).strip_edges()


static func _sorted(table: Dictionary) -> Array:
	var ids = table.keys()
	ids.sort()
	return ids


static func _problem(state: Dictionary, founding: bool) -> String:
	if not _whole(state.get("year")) or not _whole(state.get("population_seq", 0)):
		return "年份或人口事件序号无效"
	if not _whole(state.get("people_per_point", 1)) or state.get("people_per_point", 1) < 1:
		return "people_per_point 应为正整数，地块人数按实际人数填写"
	for field in ["countries", "species", "tiles"]:
		if not state.get(field) is Dictionary:
			return "缺少字典 " + field
		for id in state[field]:
			var row = state[field][id]
			if not _text(id) or not row is Dictionary:
				return field + " 编号或条目无效"
			if field != "tiles" and not _text(row.get("name")):
				return id + " 缺少名称"
	for id in state.countries:
		var country = state.countries[id]
		if country.has("required_primary") and not state.species.has(country.required_primary):
			return id + " 要求的主体族未登记"
		if not country.get("city_state", false) is bool or not country.get("standby", false) is bool:
			return id + " 城邦标记无效"
		if country.get("standby", false) and (founding or not country.get("city_state", false) or country.has("fallen_year")):
			return id + " 预备城邦状态无效"
		if founding:
			var stats = country.get("stats")
			if country.has("fallen_year") or country.has("pop") or country.has("population") \
					or (stats is Dictionary and stats.has("pop")):
				return id + " 建国时不能指定灭亡年份或国家人口余额"
		if country.has("fallen_year") and not _whole(country.fallen_year):
			return id + " 灭亡年份无效"
	var total := 0
	for id in state.tiles:
		var tile = state.tiles[id]
		var owner = tile.get("owner")
		if owner != null and owner != "":
			if not state.countries.has(owner) or state.countries[owner].has("fallen_year") or state.countries[owner].get("standby", false):
				return "tiles.%s.owner 引用了未知或已灭亡的国家 %s" % [id, owner]
		if tile.has("refuge_city"):
			var city = state.countries.get(tile.refuge_city)
			if not city is Dictionary or not city.get("city_state", false):
				return id + " 安置城邦必须预先登记"
		if tile.has("vacated_by") and (owner or tile.has("displaced") or not state.countries.has(tile.vacated_by)):
			return id + " 无主地原属国无效"
		if tile.has("displaced"):
			var info = tile.displaced
			if owner or not info is Dictionary or not state.countries.has(info.get("origin")) \
					or not state.countries[info.origin].has("fallen_year") or not _text(info.get("source_id")) \
					or not _whole(info.get("since")) or not _whole(info.get("attempted", 0)):
				return id + " 流民来源无效"
		if not tile.get("people") is Dictionary or not tile.get("near", []) is Array:
			return id + " 人口或邻接表无效"
		if tile.has("deep_allowed"):
			if not tile.deep_allowed is Dictionary: return id+" 深海适应表无效"
			for sid in tile.deep_allowed:
				if not state.species.has(sid) or not tile.deep_allowed[sid] is bool or not tile.deep_allowed[sid]:
					return id+" 深海适应种族无效"
		for other in tile.get("near", []):
			if not _text(other):
				return id + " 邻接编号无效"
		for group in tile.people:
			var count = tile.people[group]
			if not state.species.has(group) or not _whole(count):
				return "tiles.%s.people.%s 未登记种族或人数无效" % [id, group]
			if count > MAX_EXACT - total:
				return "总人口超出可精确保存范围"
			total += int(count)
		var issue = Composition.tile_problem(tile, "tiles." + id)
		if issue != "":
			return issue
	return ""


static func _tally(state: Dictionary) -> Dictionary:
	var world = {"total":0, "people":{}, "unowned":0, "displaced":0}
	var tiles = {}
	var countries = {}
	var species = {}
	for group in _sorted(state.species):
		species[group] = {"total":0, "countries":{}, "tiles":{}, "unowned":0, "displaced":0, "mix":{}}
	for id in _sorted(state.countries):
		countries[id] = {"total":0, "people":{}, "tiles":[]}
	for place in _sorted(state.tiles):
		var tile = state.tiles[place]
		var local = {"owner":tile.get("owner"), "total":0, "groups":{}}
		if tile.has("displaced"):
			local.displaced = tile.displaced.duplicate()
		tiles[place] = local
		var row = countries.get(tile.get("owner"))
		if row != null:
			row.tiles.append(place)
		for group in _sorted(tile.people):
			var n = int(tile.people[group])
			if n == 0:
				continue
			local.groups[group] = {"count":n, "mix":Composition.composition(tile, group)}
			local.total += n
			var distribution = species[group]
			distribution.total += n
			distribution.tiles[place] = n
			for key in local.groups[group].mix:
				distribution.mix[key] = distribution.mix.get(key, 0) + local.groups[group].mix[key]
			world.total += n
			world.people[group] = world.people.get(group, 0) + n
			if row == null:
				if tile.has("displaced"):
					world.displaced += n
					distribution.displaced += n
				distribution.unowned += n
				world.unowned += n
				continue
			distribution.countries[tile.owner] = distribution.countries.get(tile.owner, 0) + n
			row.total += n
			row.people[group] = row.people.get(group, 0) + n
	return {"world":world, "countries":countries, "tiles":tiles, "species":species}


## 仅查询一次快照，索引完全由地块派生。返回值不持有输入字典。
static func census(state: Dictionary) -> Dictionary:
	var error = _problem(state, false)
	if error != "":
		return {"ok":false, "error":error}
	var result = _tally(state)
	result.ok = true
	result.error = ""
	return result


static func _reject(state: Dictionary, error: String) -> Dictionary:
	return {"ok":false, "error":error, "state":state.duplicate(true), "events":[], "reports":{}}


static func _record(state, events, kind, countries, places, data) -> void:
	state.population_seq = int(state.get("population_seq", 0)) + 1
	events.append({"id":"population/%d/%d" % [state.year, state.population_seq],
		"kind":kind, "year":int(state.year), "countries":countries, "tiles":places, "data":data})


static func _flows() -> Dictionary:
	return {"births":0, "deaths":0, "arrivals":0, "departures":0, "gained":0, "released":0}


static func _finish(state, events, before, after) -> Dictionary:
	var reports = {}
	var global_flows = {"births":0, "deaths":0}
	for id in after.countries:
		var country = state.countries[id]
		var start = before.countries[id]
		var end = after.countries[id]
		reports[id] = {"name":country.name, "pen":country.get("pen", ""), "event_ids":[],
			"before":start, "after":end, "delta":end.total - start.total, "flows":_flows()}
	for event in events:
		var data = event.data
		if event.kind in ["birth", "death"]:
			var key = "births" if event.kind == "birth" else "deaths"
			global_flows[key] += data.count
			if not event.countries.is_empty():
				reports[event.countries[0]].flows[key] += data.count
		elif event.kind == "migration" and event.countries.size() == 2:
			if data.from_country != "":
				reports[data.from_country].flows.departures += data.count
			reports[data.to_country].flows.arrivals += data.count
		elif event.kind == "fall":
			reports[event.countries[0]].flows.released += data.population
		elif event.kind == "ownership":
			if data.from_country != "":
				reports[data.from_country].flows.released += data.count
			if data.to_country != "":
				reports[data.to_country].flows.gained += data.count
		for id in event.countries:
			reports[id].event_ids.append(event.id)
	return {"ok":true, "error":"", "state":state, "events":events, "reports":reports,
		"tiles":{"before":before.tiles, "after":after.tiles},
		"species":{"before":before.species, "after":after.species},
		"world":{"before":before.world, "after":after.world, "flows":global_flows}}


## 可复用定义与本局地图分开。只启用地图上出现的国家，保留已注册但未定居的种族。
static func create_from_packs(layout: Dictionary, packs: Array, allow_empty=false) -> Dictionary:
	if not layout.get("tiles") is Dictionary or layout.has("countries") or layout.has("species"):
		return _reject(layout, "请在地图中提供 tiles，将国家和种族定义放在内容包中")
	var catalog = {"countries":{}, "species":{}, "origins":{}}
	var draft = layout.duplicate(true)
	for i in packs.size():
		var pack = packs[i]
		if not pack is Dictionary or not catalog.keys().any(func(field): return pack.has(field)):
			return _reject(layout, "packs[%d] 缺少国家、种族或起源" % i)
		if pack.has("people_per_point"):
			if not _whole(pack.people_per_point) or pack.people_per_point < 1:
				return _reject(layout, "packs[%d].people_per_point 应为正整数" % i)
			if not _whole(draft.get("people_per_point", 1)) \
					or draft.get("people_per_point", pack.people_per_point) != pack.people_per_point:
				return _reject(layout, "packs[%d].people_per_point 与本局人口单位冲突" % i)
			draft.people_per_point = int(pack.people_per_point)
		for field in catalog:
			var entries = pack.get(field, {})
			if not entries is Dictionary:
				return _reject(layout, "packs[%d].%s 应为字典" % [i, field])
			for id in entries:
				if not _text(id) or not entries[id] is Dictionary \
						or not _text(entries[id].get("name")):
					return _reject(layout, "packs[%d].%s 的编号或名称无效" % [i, field])
				if catalog[field].has(id):
					return _reject(layout, "packs[%d].%s 编号重复 %s" % [i, field, id])
				catalog[field][id] = entries[id]
	draft.species = catalog.species
	draft.countries = {}
	for place in draft.tiles:
		var tile = draft.tiles[place]
		if not tile is Dictionary:
			return _reject(layout, "地块条目无效 " + str(place))
		if tile.has("origin"):
			var origin = catalog.origins.get(tile.origin)
			if origin == null or not origin.get("people") is Dictionary:
				return _reject(layout, "地块 %s 的起源未登记或缺少人口" % place)
			for field in ["people", "mix", "food"]:
				if origin.has(field):
					if tile.has(field):
						return _reject(layout, "地块 %s 与起源重复指定 %s" % [place, field])
					tile[field] = origin[field]
		# 地图可省略空地归属，合并后的快照统一提供 owner 与 people。
		if not tile.has("owner"):
			tile.owner = ""
		if not tile.owner and not tile.has("people"):
			tile.people = {}
		for id in [tile.get("owner"), tile.get("refuge_city")]:
			if not catalog.countries.has(id) or draft.countries.has(id):
				continue
			var country = catalog.countries[id].duplicate(true)
			draft.countries[id] = country
	var result = create(draft,allow_empty)
	if not result.ok:
		return _reject(layout, result.error)
	return result


## 以地块上的指定人数建立初始快照。建国记录直接引用初始分布，不把它记为新增人口。
static func create(draft: Dictionary, allow_empty=false) -> Dictionary:
	var problem = _problem(draft, true)
	if problem != "":
		return _reject(draft, problem)
	if (draft.countries.is_empty() and not allow_empty) or draft.has("population_seq"):
		return _reject(draft, "请提供未建国的开局草案和至少一个国家")
	var state = draft.duplicate(true)
	var totals = _tally(state)
	var events = []
	var reserved = {}
	for tile in state.tiles.values():
		if tile.has("refuge_city"):
			reserved[tile.refuge_city] = true
	for id in totals.countries:
		var row = totals.countries[id]
		if row.tiles.is_empty() and reserved.has(id):
			state.countries[id].standby = true
			continue
		if row.total == 0:
			return _reject(draft, id + " 必须在本国地块安置初始居民")
		var distribution = {}
		var composition = {}
		for place in row.tiles:
			distribution[place] = state.tiles[place].people.duplicate(true)
			if state.tiles[place].has("mix"):
				composition[place] = state.tiles[place].mix.duplicate(true)
		var data = {"settlements":distribution}
		for place in row.tiles:
			var tile = state.tiles[place]
			if tile.has("origin"):
				data.get_or_add("origins", {})[place] = tile.origin
		if not composition.is_empty():
			data.mix = composition
		_record(state, events, "founding", [id], row.tiles.duplicate(),
			data)
	if events.is_empty() and not (allow_empty and draft.countries.is_empty()):
		return _reject(draft, "至少需要一个实际建国的国家")
	return _finish(state, events, totals, totals.duplicate(true))


static func _move(state, events, order) -> String:
	if not order is Dictionary or not _whole(order.get("count")) or order.count == 0:
		return "迁移人数须为正整数"
	var src = order.get("from")
	var dst = order.get("to")
	var group = order.get("species")
	if not state.tiles.has(src) or not state.tiles.has(dst) or src == dst:
		return "迁移地块不存在或相同"
	if not state.species.has(group):
		return "种族未登记"
	var a = state.tiles[src]
	var b = state.tiles[dst]
	if dst not in a.get("near", []) or src not in b.get("near", []):
		return "迁移地块不相邻"
	if not a.get("owner") or not b.get("owner"):
		return "迁移两端须有归属"
	var count = int(order.count)
	var available = int(a.people.get(group, 0))
	var settled = int(b.people.get(group, 0))
	if count > available:
		return "来源地该族人数不足"
	var countries = [a.owner]
	if a.owner != b.owner:
		countries.append(b.owner)
	var data = {
		"from":src, "to":dst, "species":group, "count":count,
		"from_country":a.owner, "to_country":b.owner,
		"from_before":available, "from_after":available - count,
		"to_before":settled, "to_after":settled + count}
	var issue = Composition.transfer(a, b, order, data)
	if issue != "":
		return issue
	Nutrition.transfer(a,b,group,count,available,settled)
	a.people[group] = available - count
	b.people[group] = settled + count
	_record(state, events, "migration", countries, [src, dst], data)
	return ""


## 易主只变更地块归属，原居民原地保留。from 用于核实指令依赖的归属。
static func _ownership(state, events, order, tile, data) -> String:
	var prior = tile.get("owner") if tile.get("owner") != null else ""
	var target = order.get("to")
	if order.get("from") != prior or not target is String or target == prior:
		return "原归属不符、缺少新归属或未发生易主"
	if target != "" and (not state.countries.has(target) or state.countries[target].has("fallen_year") \
			or state.countries[target].get("standby", false)):
		return "接收国未登记或已灭亡"
	var countries = []
	for id in [prior, target]:
		if id != "":
			countries.append(id)
	data.merge({"from_country":prior, "to_country":target, "people":tile.people.duplicate(),
		"count":0})
	for group in _sorted(tile.people):
		if tile.people[group] == 0:
			continue
		data.count += int(tile.people[group])
	tile.owner = target
	if target != "":
		tile.erase("displaced")
		tile.erase("vacated_by")
	elif data.count > 0:
		tile.vacated_by = prior
	_record(state, events, "ownership", countries, [order.tile], data)
	return ""


## 只应用已决定的数量，出生率、死亡原因及疆域决策均由外部模块给出。
static func _change(state, events, order, total: int) -> String:
	if not order is Dictionary or not state.tiles.has(order.get("tile")):
		return "地块不存在"
	var tile = state.tiles[order.tile]
	var data = {}
	for key in ["source_id", "reason"]:
		if order.has(key):
			if not _text(order[key]):
				return key + " 应为非空文字"
			data[key] = order[key]
	if order.get("kind") == "ownership":
		return _ownership(state, events, order, tile, data)
	if order.get("kind") not in ["birth", "death"] or not state.species.has(order.get("species")):
		return "变动类型或种族无效"
	if not _whole(order.get("count")) or order.count == 0:
		return "人数须为正整数"
	var born = order.kind == "birth"
	var n = int(order.count)
	var prior = int(tile.people.get(order.species, 0))
	if born and n > MAX_EXACT - total:
		return "总人口超出可精确保存范围"
	if not born and n > prior:
		return "死亡人数超过地块该族人数"
	var issue = Composition.transfer(null if born else tile, tile if born else null, order, data)
	if issue != "":
		return issue
	var current = prior + n if born else prior - n
	tile.people[order.species] = current
	if current == 0: tile.get("nutrition",{}).erase(order.species)
	data.merge({"species":order.species, "count":n, "before":prior, "after":current})
	var owners = [tile.owner] if tile.get("owner") else []
	_record(state, events, order.kind, owners, [order.tile], data)
	return ""


## 整个地块失去归属时，其上仍在的人口直接转为流民，避免建立第二份人数余额。
static func _fall(state, events, id, row, cause) -> void:
	state.countries[id].fallen_year = int(state.year)
	var places = row.tiles.duplicate()
	for place in _sorted(state.tiles):
		var tile = state.tiles[place]
		if not tile.get("owner") and tile.get("vacated_by") == id:
			tile.erase("vacated_by")
			places.append(place)
	places.sort()
	_record(state, events, "fall", [id], places, cause)
	var ref = events.back().id
	for place in places:
		var tile = state.tiles[place]
		tile.owner = ""
		if tile.people.values().any(func(n): return n > 0):
			tile.displaced = {"origin":id, "since":int(state.year), "source_id":ref}


static func _resettle(state, events, place: String) -> String:
	var tile = state.tiles[place]
	var info = tile.displaced
	var left = 0
	for group in _sorted(tile.people):
		var count = int(tile.people[group])
		if count == 0:
			continue
		var path = Refuge.route(state, place, group)
		if path.is_empty():
			left += count
			continue
		var dest = path.back()
		var target = state.tiles[dest]
		var prior = int(target.people.get(group, 0))
		var data = {"reason":"refuge", "source_id":info.source_id, "origin_country":info.origin,
			"from":place, "to":dest, "path":path, "species":group, "count":count,
			"from_country":"", "to_country":target.owner, "from_before":count, "from_after":0,
			"to_before":prior, "to_after":prior + count}
		var transfer = {"species":group,"count":count}
		var issue = Composition.transfer(tile, target, transfer, data)
		if issue != "":
			return issue
		Nutrition.transfer(tile,target,group,count,count,prior)
		tile.people[group] = 0
		target.people[group] = prior + count
		_record(state, events, "migration", [info.origin, target.owner], [place, dest], data)
	if left == 0:
		tile.erase("displaced")
		return ""
	info.attempted = int(state.year)
	# 第一轮无人接收时留在原地。次年仍无去向，才可启用地图事先指定的城邦。
	var city = tile.get("refuge_city", "")
	if state.year > info.since and city != "" and state.countries[city].get("standby", false):
		var active = state.countries[city].duplicate()
		active.erase("standby")
		if Refuge.failure(active, {"total":left,"people":tile.people}).is_empty():
			state.countries[city].erase("standby")
			var result = _ownership(state, events, {"tile":place,"from":"","to":city}, tile,
				{"reason":"refuge_city", "source_id":info.source_id, "origin_country":info.origin})
			return result
	_record(state, events, "refuge_wait", [info.origin], [place],
		{"source_id":info.source_id, "count":left, "people":tile.people.duplicate()})
	return ""


## 每轮先同时判定所有国家，再找接收地。接收流民也可能导致接收国失去主体族。
static func _close_year(state, events, totals, custom=Callable()) -> String:
	if not custom is Callable: return "存续判定无效"
	# 一次年度快照只结算一次属性，安置流民不重复执行年度规律。
	var failures = custom.call(state,totals) if custom.is_valid() else {}
	while true:
		var fell = false
		for id in totals.countries:
			var row = totals.countries[id]
			var reason = failures.get(id,{}) if custom.is_valid() else Refuge.failure(state.countries[id], row)
			if not reason.is_empty():
				failures.erase(id)
				_fall(state, events, id, row, reason)
				fell = true
		var moved = false
		for place in _sorted(state.tiles):
			var info = state.tiles[place].get("displaced")
			if info == null or info.get("attempted", -1) == state.year:
				continue
			var issue = _resettle(state, events, place)
			if issue != "":
				return issue
			moved = true
		if not moved and not fell:
			return ""
		totals = _tally(state)
	return ""


## 使用结算前快照和地块模块的结算结果，按原始依据更新分组，核对后再执行迁移。
static func after_tiles(state: Dictionary, settlement: Dictionary, options: Dictionary = {}) -> Dictionary:
	var error = _problem(state, false)
	if error != "":
		return _reject(state, error)
	var prepared = Settlement.prepare(state, settlement)
	if not prepared.ok:
		return _reject(state, prepared.error)
	if options.has("changes"):
		return _reject(state, "地块结算已提供变动明细，其他变动请另批调用 run")
	var result = _run(prepared.state, options.merged({"changes":prepared.changes}), prepared.balances)
	if not result.ok:
		return _reject(state, result.error)
	return result


## 一批指令按数组顺序执行。失败时整批回滚，年末检查由调用方显式触发。
static func run(state: Dictionary, options: Dictionary) -> Dictionary:
	return _run(state, options, {})


## 纯经济结算已核对后，按本年各地实际口粮单价结算生死与迁移。
static func finish_year(state: Dictionary, options: Dictionary, budgets: Dictionary) -> Dictionary:
	return _run(state, options.merged({"end_year":true},true), budgets)


static func _run(state: Dictionary, options: Dictionary, balances: Dictionary) -> Dictionary:
	var problem = _problem(state, false)
	if problem != "":
		return _reject(state, problem)
	var changes = options.get("changes", [])
	var moves = options.get("moves", [])
	var entry_filter = options.get("entry_filter",Callable())
	if not entry_filter is Callable: return _reject(state,"迁入条件无效")
	var end_year = options.get("end_year", false)
	var automatic = options.get("auto_migrate", false)
	if not automatic is bool:
		return _reject(state, "auto_migrate 应为布尔值")
	if not changes is Array or not moves is Array or not end_year is bool:
		return _reject(state, "changes 和 moves 应为数组，end_year 应为布尔值")
	if int(state.get("population_seq", 0)) > MAX_EXACT - changes.size() - moves.size() - state.countries.size():
		return _reject(state, "人口事件序号溢出")
	var next = state.duplicate(true)
	var before = _tally(next)
	var events = []
	var total = before.world.total
	for i in changes.size():
		var reason = _change(next, events, changes[i], total)
		if reason != "":
			return _reject(state, "changes[%d] %s" % [i, reason])
		var event = events.back()
		if event.kind in ["birth", "death"]:
			total += event.data.after - event.data.before
	for i in moves.size():
		var reason = _move(next, events, moves[i])
		if reason != "":
			return _reject(state, "moves[%d] %s" % [i, reason])
		var order = moves[i]
		if entry_filter.is_valid():
			var origin = next.tiles[order.from].owner
			var destination = next.tiles[order.to].owner
			if origin != destination and not entry_filter.call(order,origin,destination,false):
				return _reject(state,"目的国限制手动迁入")
		# 显式移居已抵达海床。未经筛选的迁入者逐族记入死亡，不能等到下一轮再迁走。
		var target = next.tiles[order.to]
		if target.has("deep_allowed") and not target.deep_allowed.has(order.species):
			var loss = {"tile":order.to,"species":order.species,"count":order.count,"kind":"death",
				"reason":"deep_water","source_id":events.back().id}
			reason = _change(next,events,loss,total)
			if reason: return _reject(state,reason)
			total -= order.count
	var outcomes = {}
	if automatic and next.get("auto_migration_year", -1) != next.year:
		var policy = options.get("migration_policy",Callable())
		if not policy is Callable: return _reject(state,"迁居规律无效")
		var plan = policy.call(next,balances,entry_filter) if policy.is_valid() else Mobility.plan(next, balances, entry_filter)
		if plan.error != "":
			return _reject(state, plan.error)
		outcomes = plan.outcomes
		for order in plan.orders:
			var reason = _move(next, events, order)
			if reason != "":
				return _reject(state, "自动迁移失败 " + reason)
			var data = events.back().data
			data.reason = "civil_law" if policy.is_valid() and not order.decision.refugee else ("habitat" if order.decision.has("stress_before") else "food_shortage")
			data.decision = order.decision
		next.auto_migration_year = int(next.year)
	var after = _tally(next)
	if end_year:
		var prior_size = events.size()
		var issue = _close_year(next, events, after,options.get("failure_filter",Callable()))
		if issue != "":
			return _reject(state, issue)
		var founding = options.get("founding_policy",Callable())
		if not founding is Callable: return _reject(state,"建国规律无效")
		if founding.is_valid(): founding.call(next,events)
		if events.size() != prior_size:
			after = _tally(next)
	if next.get("population_seq", 0) > MAX_EXACT:
		return _reject(state, "人口事件序号溢出")
	var result = _finish(next, events, before, after)
	if automatic:
		result.mobility = outcomes
	if after.world.total != total:
		return _reject(state, "世界人口变动与地块合计不一致")
	for id in result.reports:
		var report = result.reports[id]
		var f = report.flows
		if report.delta != f.births - f.deaths + f.arrivals - f.departures + f.gained - f.released:
			return _reject(state, id + " 人口收支与地块合计不一致")
	return result
