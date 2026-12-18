extends RefCounted
## 能力和产业随作品记录编号、名称。仅在作者确认后，将初值、优先投入和产业权重换算到目标世界。
const Packs = preload("res://simulation/countries/civilizations.gd")
const WorldBasis = preload("res://simulation/economy/world_basis.gd")
const Production = preload("res://simulation/economy/production.gd")
var skills
var industry
var items
var rows = []
var names = {}


static func weights(c):
	if c.industries is Dictionary: return c.industries
	var result = {}
	for i in Production.BASE.size(): result[Production.BASE[i].id] = c.industries[i]
	return result


static func levels(c):
	var result = c.get("initial_skills",{}).duplicate()
	for id in Packs.PRIORITIES: result[id] = c.stats[id]
	var housing = c.get("country_base",{}).get("属性",{}).get("住房",{})
	if housing and not result.has("pop"): result.pop = housing["初值"]
	return result


static func describe(c,plan):
	var labels = {}
	for id in levels(c).keys()+[c.policy[2]]:
		var skill = plan.get("basis",{}).get("skills",{}).get(id,{})
		if skill and skill.name!=WorldBasis.SKILLS.get(id): labels["skill/"+id] = skill.name
	var used = weights(c)
	for row in plan.get("production",{}).get("rows",[]):
		if used.has(row.id) and not Production.BASE.has(row): labels["industry/"+row.id] = row.name
	return c.merged({"import_labels":labels},true) if labels else c


static func label_problem(c):
	var labels = c.get("import_labels",{})
	if not labels is Dictionary or labels.size()>WorldBasis.LIMIT+Production.LIMIT+5: return "国家引用名称无效"
	for k in labels:
		if not k is String or k.length()>60 or not labels[k] is String or labels[k].length()>24 or labels[k]!=labels[k].strip_escapes():
			return "国家引用名称无效"
	return ""


func _init(plan,countries):
	skills = plan.basis.skills if plan.has("basis") else WorldBasis.defaults().skills
	industry = Production.new(plan.get("production",Production.defaults()))
	items = countries
	for row in Production.BASE: names["industry/"+row.id] = row.name
	for id in WorldBasis.SKILLS: names["skill/"+id] = WorldBasis.SKILLS[id]
	var seen = {}
	for c in items:
		names.merge(c.get("import_labels",{}),true)
		var values = levels(c)
		var priority = c.policy[2]
		if priority and not values.has(priority): values[priority] = null
		for id in values:
			var key = "skill/"+id
			var skill = skills.get(id)
			if not skill:
				if id in WorldBasis.SKILLS and id!=priority and not values[id]: continue
				seen[key] = "缺少能力"
			elif id==priority and not skill.enabled:
				seen[key] = "未开放投入"
			elif values[id]!=null and values[id]>skill.cap and not seen.has(key):
				seen[key] = "上限 %d"%skill.cap
		var prefs = weights(c)
		for id in prefs:
			if prefs[id] and id not in industry.ids: seen["industry/"+id] = "缺少产业"
	for key in seen:
		var id = key.get_slice("/",1)
		var skill = key.begins_with("skill/")
		var options = {"":"使用本世界默认值" if skill else "按剩余比例分配"}
		if skill:
			for dest in skills:
				var row = skills[dest]
				if row.enabled or (dest==id and seen[key].begins_with("上限")):
					options[dest] = "%s（上限 %d）"%[row.name,row.cap]
		else:
			for row in industry.rows: options[row.id] = row.name
		var chosen = id if options.has(id) else ""
		var title = names.get(key,skills.get(id,{}).get("name",id) if skill else id)
		if not chosen:
			for dest in options:
				if dest and title==(skills[dest].name if skill else options[dest]): chosen = dest
		var reason = "同名，编号不同" if chosen and chosen!=id else seen[key]
		rows.append({"key":key,"id":id,"name":title,"reason":reason,"options":options,"choice":chosen})


func _set_level(c,id,value):
	if id in Packs.PRIORITIES: c.stats[id] = value
	elif id=="pop" and c.get("country_base",{}).get("属性",{}).has("住房"):
		c.country_base["属性"]["住房"]["初值"] = value
		c.get("initial_skills",{}).erase(id)
	else: c.get_or_add("initial_skills",{})[id] = value


func resolve():
	var result = []
	var lines = PackedStringArray()
	for original in items:
		var c = original.duplicate()
		for field in ["stats","initial_skills","industries","country_base"]:
			if original.has(field): c[field] = original[field].duplicate(true)
		c.erase("import_labels")
		var values = levels(c)
		var prefs = weights(c)
		var changes = PackedStringArray()
		var assigned = {}
		var remapped = {}
		var prior_weights = []
		for row in rows:
			var id = row.id
			var dest = str(row.choice)
			if not row.options.has(dest): return {"error":"请重新选择对应项"}
			if row.key.begins_with("industry/"):
				if not prefs.get(id,0): continue
				var weight = prefs[id]
				prior_weights.append("%s %d%%"%[row.name,weight])
				prefs.erase(id)
				if dest: prefs[dest] = prefs.get(dest,0)+weight
				continue
			var priority = original.policy[2]==id
			var existing = skills.get(id,{})
			var over_cap = existing and values.get(id,0)>existing.cap
			if existing and not over_cap and not (priority and not existing.enabled): continue
			if not values.has(id) and not priority: continue
			if priority:
				c.policy = Packs.make_policy(c.policy[1],dest,skills)
				changes.append("优先投入 "+skills[dest].name if dest else "自主投入")
			if not values.has(id): continue
			if existing and not existing.enabled and priority:
				if over_cap:
					_set_level(c,id,int(existing.cap))
					changes.append("%s %d → %d"%[row.name,values[id],existing.cap])
				continue
			if id in WorldBasis.SKILLS:
				_set_level(c,id,int(skills.get(id,{}).get("start",0)))
			else: c.initial_skills.erase(id)
			var text = "%s %d → "%[row.name,values[id]]
			if dest:
				if assigned.has(dest): return {"error":c.name+" · 多项初值指向「"+skills[dest].name+"」，请分开选择"}
				assigned[dest] = true
				remapped[dest] = mini(int(values[id]),int(skills[dest].cap))
				var prior = "（原 %d）"%values[dest] if dest!=id and values.has(dest) else ""
				changes.append(text+"%s %d"%[skills[dest].name,remapped[dest]]+prior)
			else: changes.append(text+"不导入")
		for dest in remapped: _set_level(c,dest,remapped[dest])
		if not c.get("initial_skills",{}): c.erase("initial_skills")
		if prior_weights:
			var shares = industry.target(prefs)
			c.industries = industry.preferences(shares)
			var parts = []
			for i in shares.size():
				if shares[i]: parts.append("%s %d%%"%[industry.names[i],shares[i]])
			changes.append("、".join(prior_weights)+" → "+"、".join(parts))
		if changes: lines.append(c.name+"　"+" · ".join(changes))
		result.append(c)
	return {"items":result,"summary":"\n".join(lines)}
