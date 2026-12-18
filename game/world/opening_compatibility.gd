extends RefCounted
## 只比较开局居民的需求与组装后的地块法则。返回出生地初值建议，不修改地图、种族或国家。
const Residents = preload("res://simulation/populations/founding_population.gd")
const Links = preload("res://simulation/tiles/habitat/resource_links.gd")
const Responses = preload("res://simulation/tiles/habitat/responses.gd")
const Maps = preload("res://game/world/workshop_map.gd")
const MODES = {"zero":"按零供应","seed":"补给出生地","skip":"跳过评估"}


static func resolve(world,countries,world_key):
	var result = {"missing":{},"initial":{},"needs":[],"sources":[],"unavailable":{},"stocks":[],"responses":[]}
	var setup = world.world_setup
	if not setup.has("habitat") or not countries or countries.size()>world.capacity: return result
	var profiles = Residents.environment(countries,setup.habitat).profiles
	if not profiles.values().any(func(p):return p.get("minimums",{}) or p.get("consumption",{}) or p.get("responses",[])): return result
	var ids = countries.keys()
	var sites = world.starting_sites(world_key,ids)
	var pack = Residents.Scenarios.population_pack()
	var laws = setup.tile_laws if setup.has("tile_laws") else Maps.Native.build(world.geography)
	var fields = laws.fields.map(func(f):return f.name)
	var links = setup.get("resource_links",{})
	for field in fields:
		if field.begins_with(Links.PREFIX):
			result.sources.append(field.trim_prefix(Links.PREFIX))
	for field in fields:
		if not field.begins_with(Links.PREFIX) and field!=Maps.Types.MARKER and field not in result.sources:
			result.sources.append(field)
	for f in laws.fields:
		var key = f.name.trim_prefix(Links.PREFIX)
		if f.name!=Links.field(fields,key) or key not in result.sources: continue
		if Links.consumable(f,laws.outputs):
			result.stocks.append(key)
	for target in links:
		if not Links.field(fields,links[target].source): result.unavailable[target] = links[target].source
	for i in ids.size():
		var cid = ids[i]
		var c = countries[cid]
		var custom = Residents.profiles(c)
		var species = pack.species.merged(custom)
		var weights = Residents.weights(c)
		var people = Residents.Scenarios._allocate(weights,int(c.stats.pop)*int(pack.people_per_point),species)
		for sid in people:
			if not people[sid]: continue
			var profile = world.Habitat.effective(profiles,sid)
			for rule in profile.get("responses",[]):
				result.responses.append({"country":c.name,"species":species[sid].name,"sid":sid,"site":sites[i],"rule":rule})
			var needs = profile.get("minimums",{})
			var rates = profile.get("consumption",{})
			for name in needs.merged(rates):
				var t = sites[i]
				var limit = int(needs.get(name,0))
				var rate = int(rates.get(name,0))
				result.needs.append({"country":c.name,"species":species[sid].name,"sid":sid,
					"site":t,"people":people[sid],"absorption":profile.get("absorption",{}).get(name,1),
					"field":name,"limit":limit,"rate":rate})
				if Links.field(fields,name) or (links.has(name) and not result.unavailable.has(name)): continue
				result.missing[name] = true
				if setup.get("resource_mode")=="seed":
					var by_site = result.initial.get_or_add(name,{})
					var initial = by_site.get_or_add(t,{"minimum":0,"demand":0.0})
					initial.minimum = maxi(initial.minimum,limit)
					initial.demand += float(people[sid])*rate/100.0
	for by_site in result.initial.values():
		for t in by_site:
			var initial = by_site[t]
			by_site[t] = maxf(initial.minimum,initial.demand)
	return result


static func describe(world,fit,attributes):
	var lines = ["地图属性　"+("、".join(attributes.keys()) if attributes else "无自定义属性")]
	if not world.habitat: return lines[0]+"\n环境适应已关闭，本局不评估种族的资源需求和响应规律。"
	var consuming = fit.needs.any(func(r):return r.rate>0)
	if consuming:
		lines.append("首年试算 · 同一库存统一分配，缺口会增加环境负担。")
	else:
		lines.append("响应规律不扣取库存。")
	if fit.get("responses",[]).any(func(r):return Responses.uses_species(r.rule)):
		lines.append("先结算仅含地块条件的规律，再判断含自身属性的规律。每条规律须满足全部条件。")
	var assessments = {}
	for row in fit.get("responses",[]):
		var local = world.habitat.current[row.site]
		var groups = assessments.get_or_add(row.site,{})
		if not groups.has(row.sid):
			var ratings = world.habitat.ratings(world.local_state,row.site,{row.sid:1},world.habitat.current,world.surface_cycle.entities)
			groups[row.sid] = ratings[row.sid]
		var assessed = groups[row.sid]
		var check = Responses.evaluate(row.rule,local.get("observed",{}),assessed.get("species_readings",{}))
		var values = assessed.get("attributes",{})
		var status = "读数 "+Responses.reading_text(row.rule,check.values,values)
		if Responses.uses_species(row.rule) and not assessed.has("species_readings"):
			status = "呼吸或耐压条件不符，跳过"
		elif null in check.values:
			status = status+" · 跳过" if row.rule.has("conditions") else "当地无读数，跳过"
		elif check.met:
			status += " · 触发" if assessed.has("responses") else " · 呼吸或耐压条件不符"
		else: status += " · 未触发"
		if values.has(row.rule.effect):
			var a = values[row.rule.effect]
			status += "　合计 %d → %d" % [a.before,a.value]
		var place = "%s · %s · %s" % [row.country,row.species,world.geography.place_name(row.site)]
		var description = Responses.describe(row.rule,values)
		if row.rule.has("conditions"):
			lines.append("\n"+place+"\n"+description+"\n"+status)
		else:
			lines.append(place+"　"+description+"　"+status)
	if not fit.needs:
		lines.append("参演居民没有额外的资源需求。")
		return "\n".join(lines)
	for target in fit.unavailable:
		lines.append("关联未生效 · %s 的来源「%s」在本图未声明" % [target,fit.unavailable[target]])
	if fit.missing:
		match world.world_setup.get("resource_mode","skip"):
			"zero": lines.append("全图缺失时按零供应。低于需求会增加环境负担。")
			"seed": lines.append("全图缺失时，一次性补给出生地。取当地最高下限和首年总需求中的较大值。")
			"skip": lines.append("跳过全图缺失的资源。已声明的资源仍会参与评估。")
	var seen = {}
	if consuming:
		for t in world.habitat.current:
			lines.append_array(world.Habitat.Supply.ledger(world.habitat.current[t],seen))
	for row in fit.needs:
		var local = world.habitat.current[row.site]
		lines.append("\n%s · %s · %s　%d 人" % [row.country,row.species,world.geography.place_name(row.site),row.people])
		if row.limit:
			var value = local.get("resources",{}).get(row.field)
			var via = local.get("resource_sources",{}).get(row.field,{})
			var text = "未声明，跳过评估"
			if value!=null:
				var reading = Links.describe(row.field,value,via) if via else "读数 "+Links.number(value)
				text = reading+" · "+("低于需求" if value<row.limit else "达标")
				if fit.initial.has(row.field): text = "开局补给 · "+text
				elif fit.missing.has(row.field): text = "全图缺失 · "+text
			lines.append("%s 需求 %d　%s" % [row.field,row.limit,text])
		if row.rate:
			var claim = local.get("consumption",{}).get(row.sid,{}).get(row.field)
			lines.append(world.Habitat.Supply.describe(row.field,claim,false) if claim else row.field+" 全图缺失，跳过消耗")
	return "\n".join(lines)
