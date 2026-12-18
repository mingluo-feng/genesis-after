extends RefCounted
## 开局和每个轮末封存一页。未完成的行动只能写入 pending，不能提前出现在史书里。
const Production = preload("res://simulation/economy/production.gd")
var production
var world: String
var line: String
var pages = []
var entity_pages = []
var reading
var reports:
	get: return reading.pages if reading else pages
var observations:
	get: return reading.entities if reading else entity_pages
var branches = {}
var pending = {}
var serial = 0
var last_plan = {}
var discovery = {}
var identities = {}
var rules_version
var current_plans = {}
# 封页才合入证据，兼容旧手操存档的 pending 指纹。撤回后同编号可能被另一行动复用。
var expeditions = {}
const Evidence = preload("res://game/history/event_evidence.gd")


func begin(seed_key,version,races,order,world_setup):
	# 与存档读回后的 JSON 数值表示统一，世界标识不取决于字典插入顺序。
	var setup = JSON.parse_string(JSON.stringify([seed_key,version,races,order]))
	production = Production.new(world_setup.get("production",Production.defaults()))
	if production.standard and world_setup.has("production"):
		# 默认定义与原农工研等价。仅在计算标识时使用原字段布局，保留旧分支和引用。
		for p in setup[2].values(): p.industries = production.target(p.industries)
		world_setup = world_setup.duplicate()
		world_setup.erase("production")
		if world_setup.has("entity_countries"):
			world_setup.entity_countries = world_setup.entity_countries.duplicate(true)
			for row in world_setup.entity_countries:
				if row.has("template"): row.template.industries = production.target(row.template.industries)
	setup.append(preload("res://simulation/economy/world_basis.gd").for_hash(world_setup))
	world = JSON.stringify(setup).sha256_text().left(16)
	line = world
	rules_version = version
	current_plans.clear()
	expeditions.clear()
	var names = world_setup.get("regions",{}).get("place_names",{})
	reading = preload("res://game/history/place_reading.gd").new(names) if names else null
	pages.clear()
	entity_pages.clear()
	branches.clear()
	pending.clear()
	identities.clear()
	discovery.clear()
	last_plan.clear()
	serial = 0
	for cid in races:
		identities[cid] = races[cid].id
		pending[cid] = []


func fork(id):
	branches[id] = {"parent":line,"after":pages.size()-1}
	line = id


func note(cid,kind,stage,actor,data,source="",evidence={}):
	var proof = evidence.duplicate(true)
	proof.merge({"rule":stage+"."+kind,"parties":[cid],"accounts":{},"environment":{},
		"inputs":{},"decision":{},"traits":{}})
	proof.version = rules_version
	proof.schema = 1
	assert(Evidence.problem(proof.accounts) == "",Evidence.problem(proof.accounts))
	serial += 1
	var id = "%s/%d/%d" % [line,pages.size(),serial]
	expeditions.erase(id)
	var entry = {"id":id,"world":world,"branch":line,"round":pages.size(),"seq":serial,
		"country":cid,"civilization":identities[cid],"kind":kind,"stage":stage,
		"actor":actor,"source":source,"data":data.duplicate(true),"evidence":proof}
	if production and not production.standard and kind in ["founded","plan","settlement"]:
		entry.data.sectors = production.names.duplicate()
		entry.data.sector_ids = production.ids.duplicate()
		if kind=="settlement": entry.data.field_share = production.grouped(data.shares)[0]
		if proof.decision: proof.decision.sectors = entry.data.sectors
	pending[cid].append(entry)
	return id


# 扩展规则在实际执行之后、封页之前调用。拒绝不平账或无法识别的主体，不占事件编号。
func custom(cid,rule,summary,accounts,environment={},traits={},parties=[],links=[]):
	if not identities.has(cid) or not Evidence._text(rule) or not Evidence._text(summary):
		return ""
	if "〔" in summary or "〕" in summary or "←" in summary or Evidence.problem(accounts) != "":
		return ""
	if not parties is Array or not environment is Dictionary or not traits is Dictionary:
		return ""
	var actors = [cid]
	for id in parties:
		if not identities.has(id):
			return ""
		if id not in actors:
			actors.append(id)
	for fields in [environment,traits]:
		for key in fields:
			var v = fields[key]
			if not Evidence._text(key) or not (Evidence._text(v) or Evidence._number(v) or v is bool):
				return ""
	if not _valid_links(links):
		return ""
	return note(cid,"custom","extension","system",{"summary":summary},"",{
		"rule":rule,"accounts":accounts,"parties":actors,"environment":environment,"traits":traits,"links":links})


func _valid_links(links):
	if not links is Array:
		return false
	var seen = {}
	for link in links:
		if not link is Dictionary or link.size() != 3 or not link.get("id") is String:
			return false
		if link.get("type") not in ["cause","condition","association"] or not Evidence._text(link.get("reason")):
			return false
		if seen.has(link.id):
			return false
		seen[link.id] = true
		var parts = link.id.split("/")
		if parts.size() != 3 or not parts[1].is_valid_int():
			return false
		var n = int(parts[1])
		if n < 0 or n > pages.size():
			return false
		var page = pending if n == pages.size() else pages[n]
		if not page.values().any(func(items): return items.any(func(e): return e.id == link.id)):
			return false
	return true


func seal():
	expeditions.clear()
	pages.append(pending)
	if reading:
		reading.pages.append(reading.page(pending))
		if entity_pages.size()==pages.size(): reading.entities.append(reading.page(entity_pages.back()))
	pending = {}
	for cid in identities:
		pending[cid] = []
	serial = 0


func plan(c,prior,choice,actor="ai"):
	if prior != c.shares or actor == "player":
		last_plan[c.id] = note(c.id,"plan","policy",actor,{"before":prior,"after":c.shares,
			"target":c.target,"reason":c.decision},"",{"decision":choice,"environment":{"capacity":choice.capacity}})
	else:
		# 比例未变也可能重新权衡过，随当年结算封存，不新增编号。
		current_plans[c.id] = choice


func settle(c,r,proof):
	var k = c.id
	if current_plans.has(k):
		proof.decision = current_plans[k]
		current_plans.erase(k)
	if discovery.has(k):
		note(k,"effective","production","system",{"level":c.level},discovery[k])
		discovery.erase(k)
	var before = {"pop":c.pop,"food":c.food,"ore":c.ore,"research":c.research,"level":c.level}
	var after = {"pop":r.pop,"food":r.food,"ore":r.ore,"research":r.research,"level":r.level}
	var receipt = note(k,"settlement","settlement","system",{
		"before":before,"after":after,"harvest":r.harvest,"eat":r.eat,"paid":r.paid,
		"mined":r.mined,"tools":r.farm_cost,"study_cost":r.study_cost,"study":r.study,
		"overflow":r.overflow,"short":r.short,"herd":r.herd,"shares":r.shares,
		"target":r.target,"reason":r.decision,"idle":r.idle,"limits":r.limits,
		"land":c.land.size()},last_plan.get(k,""),proof)
	if r.lost:
		note(k,"famine","settlement","system",{"short":r.short,"lost":r.lost,"before":c.pop,"after":r.pop},receipt)
	if r.born:
		note(k,"growth","settlement","system",{"born":r.born,"paid":r.paid,"before":c.pop,"after":r.pop},receipt)
	if r.overflow:
		note(k,"overflow","settlement","system",{"food":r.overflow},receipt)
	if r.level > c.level:
		discovery[k] = note(k,"discovery","settlement","system",{"before":c.level,"after":r.level,
			"research":r.research,"effective_round":pages.size()+1},receipt)
	return receipt
