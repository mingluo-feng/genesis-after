extends RefCounted
## 地区桥接。现有地区世界保有全部事实，公共层只收到候选行。
const Rules = preload("rules.gd")
const Tiles = preload("../tiles/model.gd")
const Population = preload("../populations/model.gd")

const PLACE = ["B.人口","B.族数","B.旱损","B.涝损","B.地力"]
const GROUP = PLACE + ["B.本族"]
const PORTS = {
	"yield_percent":{"hosts":["tile","country"], "fields":PLACE, "low":-100, "high":100},
	"need_percent":{"hosts":["species","cohort"], "fields":GROUP, "low":-100, "high":100},
	"work_percent":{"hosts":["species","cohort"], "fields":GROUP, "low":-100, "high":100},
	"food_capacity":{"hosts":["country","tile"], "fields":PLACE, "low":-100000, "high":100000},
	"deny_entry":{"hosts":["country"], "fields":["A.人口","B.人口","B.迁入"], "low":1, "high":1}
}


static func cohort_id(tid,sid):
	return tid.uri_encode()+"/"+sid.uri_encode()


static func prepare(state, pack):
	var census = Population.census(state)
	if not census.ok: return census
	return compile_for({"tile":state.tiles,"country":state.countries,"species":state.species},pack)


static func compile_for(registry,pack):
	# 只登记被引用的统计位置，不构造全世界地块与种族的笛卡尔积。
	var hosts = registry.merged({"cohort":{}},true)
	if pack is Dictionary and pack.get("bindings") is Array:
		for binding in pack.bindings:
			if not binding is Dictionary or binding.get("kind") != "cohort" or not binding.get("id") is String: continue
			var pair = binding.id.split("/")
			if pair.size() != 2: continue
			var tid = pair[0].uri_decode()
			var sid = pair[1].uri_decode()
			if hosts.tile.has(tid) and hosts.species.has(sid) and binding.id == cohort_id(tid,sid):
				hosts.cohort[binding.id] = true
	return Rules.prepare(pack,PORTS,hosts)


static func _reject(state, error, requests=[]):
	return {"ok":false, "error":error, "state":state.duplicate(true), "events":[], "requests":requests}


static func _opening(state, plan):
	if not plan.ok: return plan
	if plan.unit != "年": return {"ok":false,"error":"地区试验只接收年尺度方案"}
	return Population.census(state)


static func _production_rows(state,census,include_candidates,effects):
	var rows = []
	for tid in census.tiles:
		var site = census.tiles[tid]
		var facts = {"人口":site.total,"族数":site.groups.size()}
		var tile = state.tiles[tid]
		# 仅消费地表在经济结算前给出的截面。海区和固定收成样例没有陆地损失。
		var local_effect = effects.get(tid,{})
		facts["旱损"] = local_effect.get("drought",0)
		facts["涝损"] = local_effect.get("flood",0)
		facts["地力"] = local_effect.get("soil",tile.get("land_state",{}).get("soil",0))
		for port in ["yield_percent","food_capacity"]:
			if port == "food_capacity" and not tile.has("land"): continue
			rows.append({"port":port,"host":["tile",tid],"target":[tid],"B":facts})
			if site.owner:
				rows.append({"port":port,"host":["country",site.owner],"target":[tid],"B":facts})
		var candidates = site.groups.duplicate()
		# 与 Demography.budgets 同口径。只用于迁入试算，不向空地收粮。
		if include_candidates:
			for other in tile.get("near",[]):
				if not census.tiles.has(other): continue
				for sid in census.tiles[other].groups:
					if not candidates.has(sid): candidates[sid] = {"count":1}
		for sid in candidates:
			var present = site.groups.has(sid)
			var local = facts.merged({"本族":candidates[sid].count})
			if not present:
				local["人口"] += 1
				local["族数"] += 1
			for host in [["species",sid],["cohort",cohort_id(tid,sid)]]:
				rows.append({"port":"need_percent","host":host,"target":[tid,sid],"B":local})
				if present and tile.has("land"):
					rows.append({"port":"work_percent","host":host,"target":[tid,sid],"B":local})
	return rows


static func project(state, plan, include_candidates=false, effects={}):
	var census = _opening(state,plan)
	if not census.ok: return census
	return project_sites(state,plan,census,include_candidates,effects)


static func project_sites(state,plan,census,include_candidates,effects):
	var batch = Rules.collect(plan,state.year,_production_rows(state,census,include_candidates,effects))
	if not batch.ok: return batch
	var modifiers = {}
	var estimates = []
	var requests = []
	for request in batch.requests:
		var entry = {"tile":request.target[0],"add":{request.port:request.requested}}
		if request.host[0] == "country": entry.country = request.host[1]
		if request.target.size() == 2: entry.group = request.target[1]
		modifiers["evolution/" + request.source] = entry
		if entry.has("group") and not census.tiles[entry.tile].groups.has(entry.group):
			estimates.append(request)
		else:
			requests.append(request)
	return {"ok":true,"modifiers":modifiers,"requests":requests,"estimates":estimates}


static func economy(state, plan, preview=false):
	var batch = project(state,plan)
	if not batch.ok: return _reject(state,batch.error)
	var options = {"modifiers":batch.modifiers}
	var result = Tiles.preview(state,options) if preview else Tiles.economy(state,options)
	if not result.ok: return _reject(state,result.error,batch.requests)
	result.requests = batch.requests
	return result


static func admission(census,plan,year,order,from_country=null,to_country=null):
	if not order is Dictionary or not order.has_all(["from","to","species","count"]) \
			or not census.tiles.has(order.to) or not census.tiles.has(order.from) \
			or not census.species.has(order.species) or not Rules.in_integer_range(order.count,1,Population.MAX_EXACT):
		return {"ok":false,"error":"迁移指令无效","requests":[]}
	var dest = census.tiles[order.to]
	var rows = []
	if from_country == null: from_country = census.tiles[order.from].owner
	if to_country == null: to_country = dest.owner
	if to_country and to_country != from_country:
		rows.append({"port":"deny_entry","host":["country",to_country],
			"target":[order.from,order.to,order.species], "A":{"人口":census.countries[to_country].total},
			"B":{"人口":dest.total,"迁入":int(order.count)}})
	return Rules.collect(plan,year,rows)


# 在同一阶段读取同一份人口快照。候选行的两国按当时管辖关系提供。
static func entry_filter(state,plan,denials,errors):
	if not plan.index.keys().any(func(key): return key[0]=="deny_entry"): return Callable()
	var census = Population.census(state)
	var year = state.year
	return func(order,origin,destination,automatic):
		var check = admission(census,plan,year,order,origin,destination)
		if not check.ok:
			# 附加条件失效时仍需通过原有准入、身份及生境检查。
			if not errors: errors.append(check.error)
			return true
		if not check.requests: return true
		for request in check.requests:
			var provider = plan.get("providers",{}).get([request.host,request.trait_id],"")
			if provider: request.provider = provider
		denials.append({"order":order.duplicate(true),"automatic":automatic,"actual":0,"requests":check.requests})
		return false


# 仅处理一笔显式迁移。目的国可以另加限制，不能替人口模块授予准入权。
static func move(state, plan, order):
	var census = _opening(state,plan)
	if not census.ok: return _reject(state,census.error)
	var batch = admission(census,plan,state.year,order)
	if not batch.ok: return _reject(state,batch.error)
	if batch.requests: return _reject(state,"目的国限制迁入",batch.requests)
	var result = Population.run(state,{"moves":[order]})
	result.requests = []
	return result
