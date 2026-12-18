extends RefCounted
## 仅更新生效中的世界配置。调用者在临时副本上更新，全部通过才提交。
const Pack = preload("res://simulation/genesis/package.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")


static func attach(plan,payload,owners):
	var reason = Pack.problem(payload)
	if reason: return reason
	if payload.get("tile_types",{}): return "作品含有无关的地块挂载"
	for key in payload.objects:
		if key not in owners or payload.objects[key].kind!=key.get_slice("/",0): return "作品持有者编号不匹配"
	var joined = Pack.merge_pack(plan.genesis if plan.get("genesis",{}) else Pack.blank(),payload)
	if joined.error: return joined.error
	plan.genesis = joined.pack
	return ""


static func change(plan,old,new_key=""):
	if old==new_key or not plan.get("genesis",{}): return ""
	var p = plan.genesis
	if new_key: return Pack.rename_holder(p,old,new_key)
	for rule in p.rules.values():
		if rule.get("select",{}).get("id")==old:
			return "规律「"+rule.get("name","未命名")+"」仍指定此对象，请先更换目标。"
	for table in [p.objects,p.templates]:
		for id in table:
			var row = table[id]
			if row.kind=="relation" and old in [row.from,row.to]:
				return "关系「"+row.get("name",row.edge)+"」仍连接此对象，请先更换端点。"
	if old.begins_with("type/"):
		p.get("tile_types",{}).erase(old.trim_prefix("type/"))
		if not p.get("tile_types",{}): p.erase("tile_types")
	else:
		p.objects.erase(old)
	return ""


static func note(plan,keys):
	var titles = []
	for title in plan.get("collection",{}).get("opening",{}):
		if plan.collection.opening[title].roster.any(func(id):return "country/"+id in keys):
			titles.append(title)
	var text = ""
	if titles:
		text = "\n同步更新开局方案「"+"」「".join(titles.slice(0,3))+"」"+("等 %d 项"%titles.size() if titles.size()>3 else "")+"。"
	var p = plan.get("genesis",{})
	if p:
		for key in keys:
			if p.objects.has(key) or (key.begins_with("type/") and p.get("tile_types",{}).has(key.trim_prefix("type/"))):
				return text+"\n同时移除对象的演化初值和挂载，保留共用定义。"
	return text


static func roster(plan,countries,previous,selected):
	for id in plan.bundled:
		if countries.has(id): continue
		var next = selected if previous==id else ""
		var error = change(plan,"country/"+id,"country/"+next if next else "")
		if error: return plan.bundled[id].name+" · "+error
		if plan.player==id: plan.player = next
	var collection = plan.get("collection",{})
	for item in [plan]+collection.get("opening",{}).values():
		if previous and previous!=selected and item.roster.has(previous):
			item.roster[item.roster.find(previous)] = selected
		item.roster = item.roster.filter(func(id):return countries.has(id))
		for field in ["capitals","origins"]:
			var sites = item.get(field,{})
			if previous and previous!=selected and sites.has(previous):
				sites[selected] = sites[previous]
				sites.erase(previous)
			for cid in sites.keys():
				if not countries.has(cid) or Packs.needs_capital(countries[cid])!=(field=="capitals"):
					sites.erase(cid)
	if not countries.has(plan.player) or not Packs.needs_capital(countries[plan.player]):
		plan.player = ""
		plan.manual = false
	plan.bundled = countries.duplicate(true)
	return ""
