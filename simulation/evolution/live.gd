extends RefCounted
## 正式地区的特性接口。地块模块提供自然结果，人口和地方经济各自提交事实。
const District = preload("district.gd")
const Rules = District.Rules
const PackIO = preload("pack_io.gd")
const Residents = preload("res://simulation/populations/founding_population.gd")
const PORTS = District.PORTS


static func services():
	return {"format":Rules.FORMAT,"groups":{"耕作":true,"代谢":true,"准入":true},"traits":{
		"协作耕种":{"kind":"country","group":"耕作","rules":{
			"有人耕作":{"port":"yield_percent","when":"B.人口","amount":"8"},
			"抗旱组织":{"port":"yield_percent","when":"B.旱损","amount":"5"}}},
		"节粮习惯":{"kind":"species","group":"代谢","rules":{
			"降低需粮":{"port":"need_percent","amount":"-10"}}},
		"临时工班":{"kind":"cohort","group":"耕作","rules":{
			"晴年增效":{"port":"work_percent","when":"1 - B.涝损 - B.旱损","amount":"10"}}},
		"粮田扩容":{"kind":"tile","group":"耕作","rules":{
			"增加产粮上限":{"port":"food_capacity","when":"B.地力","amount":"20"}}},
		"小批迁入":{"kind":"country","group":"准入","rules":{
			"单批至多五人":{"port":"deny_entry","when":"B.迁入 - 5","amount":"1"}}}
	},"bindings":[]}


# 内置服务仅在建立关系后生效。
static func available(definitions):
	var stock = services()
	if not definitions: return stock
	var pack = definitions.duplicate(true)
	for id in stock.traits:
		var item = stock.traits[id]
		if pack.traits.has(id): continue
		pack.groups.get_or_add(item.group,true)
		pack.traits[id] = item
	return pack


# 以建都名单和地图为准。无领土的活动主体不凭活动范围获得地区管辖权。
static func registry(map,countries):
	var hosts = {"tile":{},"country":{},"species":{},"cohort":{}}
	if map:
		for tid in map.land: hosts.tile[tid] = str(tid)+" · "+map.land[tid]
	var species = Residents.Scenarios.basic_species()
	for sid in species: hosts.species[sid] = species[sid].name
	for cid in countries:
		var country = countries[cid]
		hosts.country[cid] = country.name
		var custom = Residents.profiles(country)
		for sid in custom: hosts.species[sid] = custom[sid].name
	return hosts


static func preset(hosts):
	var pack = services()
	pack.groups["准入"] = false
	for cid in hosts.country:
		pack.bindings.append({"kind":"country","id":cid,"trait_id":"协作耕种"})
		pack.bindings.append({"kind":"country","id":cid,"trait_id":"小批迁入"})
	if hosts.species:
		var sid = "human" if hosts.species.has("human") else hosts.species.keys().front()
		pack.bindings.append({"kind":"species","id":sid,"trait_id":"节粮习惯"})
	return pack


static func compile_for(hosts,pack):
	if not pack is Dictionary or JSON.stringify(pack).to_utf8_buffer().size() > PackIO.MAX_BYTES:
		return {"ok":false,"error":"需要不超过 512 KiB 的演化特性包"}
	var plan = District.compile_for(hosts,pack)
	if not plan.ok: return plan
	# 现有技能已有独立的结算路径。保留两库的编号，防止把同一技能再发一次。
	var catalog = Residents.Species.skill_pack.catalog
	for id in pack.traits:
		var kind = pack.traits[id].kind
		if (kind=="country" and catalog.countries.has(id)) or (kind=="species" and catalog.species.has(id)):
			return {"ok":false,"error":"该编号已由现有技能使用 · "+id}
	return plan


static func problem(hosts,pack):
	if pack is Dictionary and pack.is_empty(): return ""
	return compile_for(hosts,pack).get("error","")


# 每次预览和实结分别创建，绝不缓存上次的居民、国界或请求。
static func stage(state,plan,effects):
	if not plan: return {"report":{"sites":{},"error":""},"modifiers":{},"index":{}}
	var batch = District.project(state,plan,true,effects)
	var report = {"year":int(state.year),"sites":{},"refused":[],"error":""}
	if not batch.ok:
		report.error = batch.error
		return {"report":report,"modifiers":{},"index":{}}
	for r in batch.requests:
		var tid = r.target[0]
		var species = state.species[r.target[1]].name if r.target.size() == 2 else ""
		report.sites.get_or_add(tid,[]).append({"host":r.host,"trait_id":r.trait_id,
			"rule":r.rule,"port":r.port,"requested":r.requested,"group":r.group,"species":species})
		var provider = plan.get("providers",{}).get([r.host,r.trait_id],"")
		if provider: report.sites[tid].back().provider = provider
	return {"report":report,"modifiers":batch.modifiers,
		"index":District.Tiles.Modifiers.index_by_tile(batch.modifiers)}


# 国家决策只重算本国地区。无须遍历全球或为可能迁入的族群预留粮食。
static func estimate(local,state,plan,effects,supply={}):
	var census = {"tiles":{}}
	for tid in local:
		var site = local[tid]
		census.tiles[tid] = {"total":site.people,"owner":state.tiles[tid].owner,"groups":site.groups}
	var batch = District.project_sites(state,plan,census,false,effects) if plan else {"ok":true,"modifiers":{}}
	if not batch.ok: batch = {"modifiers":{}}
	batch.modifiers.merge(supply)
	batch.index = District.Tiles.Modifiers.index_by_tile(batch.modifiers)
	adjust(local,state,batch)


# 决策估算读取同一套增量。实际用工、消费、库存始终只由 Tiles.economy 提交。
static func adjust(local,state,batch):
	if not batch.get("modifiers"): return
	for tid in local:
		var tile = state.tiles[tid]
		var mods = District.Tiles.Modifiers.resolve(batch.modifiers,batch.index,tid,tile)
		var site = local[tid]
		site.extra = mods
		if mods.need_percent:
			var rates = {}
			for sid in site.groups:
				rates[sid] = int(site.groups[sid].need_pct)-100 + mods.need_percent.get(sid,0)
			site.food_need = District.Tiles.Modifiers.demand(tile.people,rates)


static func finish(batch,result,denials,errors):
	var report = batch.report
	if errors: report.error = "迁入条件无法计算，该笔沿用原准入规则 · "+errors.front()
	for denial in denials:
		var o = denial.order
		var reasons = denial.requests.map(func(r): return (r.provider+" → " if r.has("provider") else "")+r.trait_id+" · "+r.rule)
		report.refused.append({"reasons":reasons,"from":o.from,"to":o.to,
			"species":o.species,"count":int(o.count),"actual":0})
	report.receipts = {}
	for tid in report.sites:
		var row = result.tiles[tid].economy
		report.receipts[tid] = {"harvest":row.harvest,"need":row.need,"consumed":row.consumed,
			"settlement_id":row.settlement_id}
	return report


static func describe(report,tid):
	var result = PackedStringArray()
	var labels = {"yield_percent":"产出率","need_percent":"需粮","work_percent":"劳动效率","food_capacity":"产粮上限"}
	if report.get("error",""): result.append("本年特性异常 · "+report.error)
	for row in report.get("sites",{}).get(tid,[]):
		var unit = " 粮" if row.port=="food_capacity" else " 个百分点"
		var scope = row.species+" " if row.species else ""
		var prefix = row.provider+" → " if row.has("provider") else ""
		result.append(prefix+"%s · %s  %s%s %+d%s" % [row.trait_id,row.rule,scope,labels[row.port],row.requested,unit])
	var receipt = report.get("receipts",{}).get(tid,{})
	if receipt:
		result.append("全区收成 %d　需粮 %d　实耗 %d" % [receipt.harvest,receipt.need,receipt.consumed])
	for row in report.get("refused",[]):
		if row.to == tid or row.from == tid:
			result.append("%s · %s → %s · %d 人未获准迁入" % ["、".join(row.reasons),row.from,row.to,row.count])
	return result
