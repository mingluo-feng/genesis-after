extends RefCounted
## 国库工坊。相邻工坊用本国通勤人手，原料按年初实有量分配。
## 工班预留在动员之后、普通产业之前。新产品可当期交付，不回流同阶段作原料。
const VERSION = "supply-1"


static func defaults():
	return {"version":VERSION,"mode":"apply","needs":{},"recipes":{},"relations":{},"operations":{}}


static func problem(pack):
	var d = pack.decision
	if not d is Dictionary or d.get("version")!=VERSION or d.get("mode") not in ["apply","suggest","legacy"]:
		return "决策版本或模式无效"
	for key in d:
		if key not in defaults() and key not in ["countries","weights"]: return "未知决策字段 "+str(key)
	for key in ["needs","recipes","relations","operations"]:
		if not d.get(key) is Dictionary or d[key].size()>24: return "请核对决策字段 "+key
	var t = preload("../core/action_templates.gd")
	for id in d.needs:
		if not pack.stores.has(id) or not id.begins_with("custom_") or not t.whole(d.needs[id],1,10000):
			return "需求须引用自定义资源，每百人每年 1 至 10000 单位"
	for id in d.relations:
		if not t.custom_id(id,"") or id=="owner" or not t.valid_name(d.relations[id]): return "关系编号或名称无效"
	for id in d.recipes:
		var r = d.recipes[id]
		if not t.custom_id(id,"") or not r is Dictionary or r.size()!=6 or not r.has_all(["input","output","scope","workers","yield","sites"]):
			return "工坊配方字段无效"
		if not pack.stores.has(r.input) or not pack.stores.has(r.output) or r.input==r.output or not r.input.begins_with("custom_") or not r.output.begins_with("custom_"):
			return "工坊需要两种不同的自定义资源"
		if r.scope!="owner" and not d.relations.has(r.scope): return "工坊关系不存在"
		if not t.whole(r.workers,1,10000) or not t.whole(r.yield,1,10000): return "工班人数和产出须为正整数"
		if not r.sites is Array or r.sites.size()>512 or not r.sites.all(func(k):return k is String and k.length() in range(1,65)): return "工坊地点无效"
	for id in d.operations:
		var ops = d.operations[id]
		if not pack.templates.has(id) or pack.templates[id].type!="expand" or not ops is Array or not ops or ops.size()>8:
			return "请为边地行动选择成功操作"
		var prior = []
		for op in ops:
			if not op is String or op in prior: return "成功操作无效或重复"
			if op=="migrate":
				if "owner" not in prior: return "迁入前须先取得归属"
			elif op!="owner" and (not op.begins_with("right/") or not d.relations.has(op.trim_prefix("right/"))):
				return "行动引用了未知关系"
			prior.append(op)
	if d.get("weights","fixed") not in ["fixed","target"]: return "产业公式模式无效"
	if not d.get("countries",{}) is Dictionary: return "国家设置须按编号保存"
	for cid in d.get("countries",{}):
		var p = d.countries[cid]
		if not p is Dictionary or not p.get("ban",[]) is Array: return "国家指令格式无效"
		for key in p:
			if key not in ["action","ban","shares","prefer"]: return "未知国家指令"
		for id in p.get("ban",[])+[p.get("action",""),p.get("prefer","")]:
			if id!="" and not pack.templates.has(id): return "国家指令引用了不存在的行动"
	return ""


static func access(c,recipe,near):
	var sites = c.land if recipe.scope=="owner" else c.get("rights",{}).get(recipe.scope,[])
	for t in sites:
		if recipe.sites and t not in recipe.sites: continue
		# 未另指定地点时，工坊散布于首都以外的地区。
		if not recipe.sites and t==c.land.front(): continue
		if t in c.land or near.get(t,[]).any(func(n):return n in c.land): return t
	return ""


static func reserve(w,c,local,levies,b):
	var d = w.basis.decision
	var keys = d.recipes.keys()
	keys.sort()
	var used = {}
	b.supply = {"processing":{},"consumed":{},"crew":{}}
	var places = c.land.duplicate()
	places.sort()
	for id in keys:
		var r = d.recipes[id]
		var t = access(c,r,w.near)
		var title = r.input
		var units = floori(c.goods[title])-used.get(r.input,0)
		var count = mini(units,floori(b.power/float(r.workers))) if t else 0
		var workers = count*int(r.workers)
		used[r.input] = used.get(r.input,0)+count
		b.power -= workers
		b.supply.processing[id] = {"site":t,"input":r.input,"output":r.output,"available":units,
			"spent":count,"workers":workers,"made":count*int(r.yield)}
		for origin in places:
			if not workers: break
			var n = mini(workers,local[origin].people-levies.get(origin,0))
			levies[origin] = levies.get(origin,0)+n
			b.supply.crew[origin] = b.supply.crew.get(origin,0)+n
			workers -= n
		assert(workers==0)


static func deliver(model,c,b):
	b.supply.flows = {}
	for id in b.supply.processing:
		var row = b.supply.processing[id]
		b.supply.flows.get_or_add(row.input,{})["工坊用料 · "+id] = -row.spent
		b.supply.flows.get_or_add(row.output,{})["加工产出 · "+id] = row.made
		b.goods[row.input] -= row.spent
		b.goods[row.output] += row.made
	var needs = model.decision.needs
	for key in needs:
		var name = key
		var request = ceili(c.pop*needs[key]/100.0)
		var actual = mini(request,floori(b.goods[name]))
		b.goods[name] -= actual
		b.supply.flows.get_or_add(name,{})["居民实耗"] = -actual
		b.supply.consumed[key] = {"need":request,"actual":actual,"gap":request-actual,"people":c.pop}
