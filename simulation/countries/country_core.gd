extends RefCounted
## 核心字段绑定已有国家和地区账。模板只保存开局值，年度公式只提交带符号的变化量。
const BINDINGS = {"人口":"pop","科技":"tech","统治":"rule","文化":"culture"}
const LEVELS = {"科技":"tech","统治":"rule","文化":"culture","住房":"housing"}
const FIELDS = ["人口","科技","统治","文化","住房","行动力"]
const Growth = preload("res://simulation/growth/model.gd")
const Profiles = preload("res://simulation/species/species_profile.gd")
const Files = preload("res://game/game_files.gd")
static var defaults = JSON.parse_string(FileAccess.get_file_as_string(Files.atlas())).rules


static func definitions(_cid=""):
	var fields = {}
	for label in BINDINGS: fields[label] = {"类型":"核心","绑定":BINDINGS[label]}
	fields["住房"] = {"类型":"核心","初值":0.0}
	fields["行动力"] = {"类型":"核心","初值":defaults.defaultActionPoints}
	return fields


static func valid(key,a):
	if not a is Dictionary or a.size()!=2 or a.get("类型")!="核心": return false
	if key in BINDINGS: return a.get("绑定")==BINDINGS[key]
	var n = a.get("初值")
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and n>=(1 if key=="行动力" else 0) and n<=(10 if key=="行动力" else 100) and n==floorf(n)


static func opening_ap(p,fallback):
	var base = p.get("country_base",{})
	if base.get("format")!="country-base-3": return fallback
	return int(base["属性"]["行动力"]["初值"])


static func supports(key,landless,counted):
	return not landless or key in ["科技","统治","文化"] or (key=="人口" and counted)


static func record(row,label,before,actual):
	row.get_or_add("settled",{})[label] = {"before":before,"actual":actual,"after":before+actual}


# 本年投入已登记，合并后和普通升级一样在下一轮生产生效。
static func levels(state,cid,row,skills=null):
	for label in LEVELS:
		var amount = row.get("requests",{}).get(label,0)
		if not amount: continue
		var stat = LEVELS[label]
		var n = int(state.countries[cid][stat])
		for gain in state.growth.pending:
			if gain.country==cid and gain.stat==stat: n = gain.to
		var id = "pop" if stat=="housing" else stat
		if skills!=null and not skills.has(id): continue
		var skill = skills[id] if skills!=null else {}
		var after = clampi(n+amount,0,int(skill.get("cap",Growth.LIMIT)))
		record(row,label,n,after-n)
		if n!=after:
			state.growth.pending.append({"country":cid,"stat":stat,"from":n,"to":after,"source":"country_base"})


# 按可分配数分摊，余数按稳定的地区、种族顺序分配。
static func _shares(weights,total):
	var result = {}
	var left = weights.values().reduce(func(n,v): return n+v,0)
	var keys = weights.keys()
	keys.sort()
	for key in keys:
		var weight = weights[key]
		if weight<=0: continue
		var n = clampi(roundi(float(total)*weight/left),0,mini(total,weight))
		if n: result[key] = n
		left -= weight
		total -= n
	return result


# 在地区本年生死申请之后、实体接触之前分配。人口模块统一处理分组、迁居和灭亡。
static func population(state,annual,rows):
	var changes = {}
	for item in annual:
		var delta = changes.get_or_add(item.tile,{})
		delta[item.species] = delta.get(item.species,0)+(item.count if item.kind=="birth" else -item.count)
	for cid in rows:
		var row = rows[cid]
		var amount = row.get("requests",{}).get("人口",0)
		if not amount or not state.countries.has(cid): continue
		var born = amount>0
		var groups = {}
		var weights = {}
		var before = 0
		for t in state.tiles:
			var tile = state.tiles[t]
			if tile.owner!=cid: continue
			var people = tile.people.duplicate()
			for sid in changes.get(t,{}): people[sid] = people.get(sid,0)+changes[t][sid]
			var n = int(people.values().reduce(func(a,b): return a+b,0))
			if not n: continue
			before += n
			groups[t] = people
			weights[t] = maxi(0,Growth.Traits.project(state,t).capacity-n) if born else n
		var total = mini(absi(amount),weights.values().reduce(func(a,b): return a+b,0))
		record(row,"人口",before,total if born else -total)
		var sites = _shares(weights,total)
		for t in sites:
			var count = sites[t]
			var people = groups[t]
			var size = people.values().reduce(func(a,b): return a+b,0)
			var parts = _shares(people,count%size)
			for sid in people:
				var n = int(count/size)*int(people[sid])+parts.get(sid,0)
				if n:
					annual.append({"kind":"birth" if born else "death","tile":t,"species":sid,"count":n,
						"source_id":"country_base/"+cid,"reason":"country_base"})


# 无国土国家按原有遗留物份数计数，只改逐日模型的副本。
static func entity(model,prior,origin,row):
	for label in LEVELS:
		var amount = row.get("requests",{}).get(label,0)
		var key = LEVELS[label]
		if not prior.stats.has(key): continue
		var n = int(prior.stats[key])
		model.rules.stats[key] = prior.stats[key]
		if amount:
			model.rules.stats[key] = clampi(n+amount,0,Growth.LIMIT)
			record(row,label,n,model.rules.stats[key]-n)
	var change = row.get("requests",{}).get("人口",0)
	if not change: return
	var actual = 0
	if prior.counted:
		actual = maxi(-int(prior.pop),change)
		if actual>0:
			if model.surface_changes!=null: model.request_stock(origin,"人口",actual,true)
			else: model.sites[origin].units += actual
		else:
			var weights = {}
			for t in model.sites: weights[t] = model.sites[t].units
			var removals = _shares(weights,-actual)
			for t in removals:
				if model.surface_changes!=null:
					model.request_stock(t,"人口",-removals[t],true)
					continue
				var s = model.sites[t]
				s.units -= removals[t]
				if not s.units: s.extra_area = 0
	record(row,"人口",prior.pop,actual)
