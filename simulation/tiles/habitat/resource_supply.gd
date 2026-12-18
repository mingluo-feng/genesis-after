extends RefCounted
## 年度资源申请。只保留自然过程完成后的库存读数，试算只改副本，地块模块在换年时入账。
const Allocation = preload("resource_allocation.gd")
const Stocks = preload("../laws/world.gd")
const Links = preload("resource_links.gd")
var rates = {}
var abilities = {}
var sources = {}


func _init(laws,profiles,mode,links,rules={}):
	var fields = laws.model.modes
	var compiled = {}
	for source in rules:
		if rules[source] is Dictionary:
			compiled[source] = Allocation.compile_weight(rules[source].formula)
	for sid in profiles:
		if not profiles[sid].has("consumption"): continue
		rates[sid] = profiles[sid].consumption
		abilities[sid] = profiles[sid].get("absorption",{})
		for key in rates[sid]:
			if sources.has(key): continue
			var name = key
			var ratio = 1.0
			if links.has(key) and Links.field(fields,links[key].source):
				name = links[key].source
				ratio = float(links[key].ratio)
			var field = Links.field(fields,name)
			var source = field.trim_prefix(Links.PREFIX) if field else name
			var rule = "formula" if compiled.has(source) else rules.get(source,"demand")
			if not field and mode=="skip": continue
			var problem = ""
			if not field: problem = "全图缺失"
			elif laws.pending.error: problem = "地块结算失败"
			elif fields[field]!="存量" or field in laws.roles.values() or field in laws.model.resets or field=="工坊地类":
				problem = "不是可消耗库存"
			elif laws.model.discrete.has(field): problem = "不支持离散库存"
			var places = {}
			for t in laws.sources:
				var info = {"source":name,"rule":rule,"ratio":ratio,"field":field,"owner":"","stock":0.0,"issue":problem}
				if rule=="formula":
					info.formula = rules[source].formula
					info.code = compiled[source]
				places[t] = info
				if problem: continue
				for obj in laws.sources[t]:
					var values = laws.pending.state.get(obj,{})
					if not values.has(field): continue
					if info.owner:
						info.issue = "多个库存对象重叠"
						break
					info.owner = obj
					info.stock = values[field]
				if not info.owner: info.issue = "当地无库存"
			sources[key] = places


# 申请按实际持有对象与字段分组。跨区覆盖同一个对象时，也只使用一份余额。
func project(state,conditions):
	var view = conditions.duplicate()
	var after = {}
	var demand = {}
	var requests = []
	var weighted = {}
	var sites = conditions.keys()
	sites.sort()
	for t in sites:
		if view[t].has("consumption"):
			view[t] = conditions[t].duplicate()
			view[t].erase("consumption")
		if not state.tiles.has(t): continue
		var people = state.tiles[t].people
		var ids = people.keys()
		ids.sort()
		var claims = {}
		for sid in ids:
			if people[sid]<=0: continue
			var profile = sid if rates.has(sid) else "*"
			var per_hundred = rates.get(profile,{})
			var keys = per_hundred.keys()
			keys.sort()
			for key in keys:
				if not sources.has(key): continue
				var info = sources[key][t]
				var need = float(people[sid])*per_hundred[key]/100.0
				var row = {"from":info.owner,"src":info.field,"to":"","ratio":info.ratio,
					"source":info.source,"need":need,"requested":need/info.ratio,"actual":0.0,"gain":0.0,
					"before":info.stock,"left":info.stock,"issue":info.issue}
				claims.get_or_add(sid,{})[key] = row
				if info.rule!="demand":
					row.rule = info.rule
					row.absorption = abilities[profile].get(key,1.0)
					if info.rule=="formula":
						row.formula = info.formula
						row.people = people[sid]
						var result = Allocation.evaluate(info.code,row.absorption,row.people,row.requested)
						row.weight = result.weight
						if result.error and not info.issue: row.issue = "公式无效 · "+result.error
					else:
						row.weight = float(people[sid])*row.absorption
				if info.issue: continue
				after.get_or_add(info.owner,{})[info.field] = info.stock
				if row.has("weight"):
					weighted.get_or_add(info.owner,{}).get_or_add(info.field,[]).append(row)
					continue
				var totals = demand.get_or_add(info.owner,{})
				totals[info.field] = totals.get(info.field,0.0)+row.requested
				requests.append(row)
		if claims:
			view[t] = conditions[t].merged({"consumption":claims},true)
	var issue = Stocks.settle_stock(after,requests,demand)
	assert(not issue,str(issue))
	for owner in weighted:
		for field in weighted[owner]:
			var group = weighted[owner][field]
			after[owner][field] = Allocation.by_weight(after[owner][field],group)
			requests.append_array(group)
	for row in requests:
		row.settled = true
		row.left = after[row.from][row.src]
		if row.issue: continue
		if row.get("weight",1)==0: row.issue = "权重为 0" if row.has("formula") else "吸收能力为 0"
		elif row.before==0: row.issue = "库存耗尽"
		elif not row.has("weight") and demand[row.from][row.src]<1.0: row.issue = "按需求比例分配"
	return {"view":view,"after":after}


static func ledger(e,seen={}):
	var lines = []
	for claims in e.get("consumption",{}).values():
		for row in claims.values():
			if not row.get("settled",false): continue
			var fields = seen.get_or_add(row.from,{})
			if fields.has(row.src): continue
			fields[row.src] = true
			lines.append("%s · %s库存 %s → %s　合计扣取 %s" % [row.from,row.source,
				Links.number(row.before),Links.number(row.left),Links.number(row.before-row.left)]
				+"　·　"+Allocation.MODES[row.get("rule","demand")])
			if row.has("formula"): lines.append("权重 = "+row.formula)
	return lines


static func describe(key,row,show_count=true):
	var report = "%s 需求 %s，实得 %s" % [key,Links.number(row.need),Links.number(row.gain)]
	if row.get("settled",false):
		report+="　·　%s申请 %s，扣取 %s" % [row.source,Links.number(row.requested),Links.number(row.actual)]
	if row.has("formula"):
		report+="\n"
		if show_count: report+="%d 人 · " % row.people
		report+="吸收能力 %s · 权重 %s" % [Links.number(row.absorption),Allocation.weight_text(row.weight)]
	elif row.has("weight") and row.weight>0:
		report+=" · 吸收能力 "+Links.number(row.absorption)
	if row.issue: report+=" · "+row.issue
	return report
