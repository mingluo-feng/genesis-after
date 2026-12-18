extends RefCounted
## 世界内的编号随作品保留。模拟仍用 Species.key 标识某一份具体定义。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Species = Packs.Species
const Residents = Packs.Residents
const References = preload("world_references.gd")
const FORMAT = "genesis-species-1"


static func profile_problem(profile):
	if not profile is Dictionary or not profile.has_all(["name","description","traits"]) or not profile.traits is Array:
		return "种族资料不完整"
	if profile.traits.any(func(t): return not t is String): return "种族特性编号无效"
	return Species.problem(profile,Species.key(profile))


static func problem(items):
	if not items is Dictionary: return "世界种族库格式无效"
	var names = {}
	for id in items:
		var row = items[id]
		if not id is String or id.length()!=32 or not id.is_valid_hex_number(): return "世界种族编号无效"
		if not row is Dictionary or row.size()!=3 or not row.get("source") is String:
			return "世界种族缺少来源"
		var version = row.get("version")
		if not (version is int or version is float) or version<1 or version!=int(version): return "种族版本无效"
		var issue = profile_problem(row.get("profile"))
		if issue: return issue
		var title = row.profile.name
		if names.has(title): return "种族名称重复 · "+title
		names[title] = true
	return ""


static func add(items,profile,source=""):
	var id = Crypto.new().generate_random_bytes(16).hex_encode()
	items[id] = {"version":1,"source":source,"profile":profile.duplicate(true)}
	return id


static func users(draft,id):
	var key = Species.key(draft.world_species[id].profile)
	var names = []
	for country in draft.get("bundled",{}).values():
		if Residents.profiles(country).has(key): names.append(country.name)
	return names


static func put(draft,id,profile,source=""):
	var issue = profile_problem(profile)
	if issue: return {"error":issue}
	var items = draft.get_or_add("world_species",{})
	for other in items:
		if other!=id and items[other].profile.name==profile.name:
			return {"error":"本世界已有同名种族，请换一个名称"}
	if not id: return {"id":add(items,profile,source)}
	var row = items[id]
	var old = Species.key(row.profile)
	var key = Species.key(profile)
	if old==key: return {"id":id}
	var staged = draft.duplicate(true)
	issue = References.change(staged,"species/"+old,"species/"+key)
	if issue: return {"error":issue}
	issue = _replace(staged,old,profile)
	if issue: return {"error":issue}
	draft.merge(staged,true)
	row = draft.world_species[id]
	row.profile = profile.duplicate(true)
	row.version = int(row.version)+1
	return {"id":id}


static func remove(draft,id,replacement=""):
	if not draft.get("world_species",{}).has(id): return "该种族已移除"
	var staged = draft.duplicate(true)
	var old = Species.key(draft.world_species[id].profile)
	if users(draft,id):
		if replacement==id or not draft.world_species.has(replacement): return "请为使用该种族的国家选择替代居民。"
		var issue = _replace(staged,old,draft.world_species[replacement].profile)
		if issue: return issue
	var blocked = References.change(staged,"species/"+old)
	if blocked: return blocked
	staged.world_species.erase(id)
	draft.merge(staged,true)
	return ""


static func _replace(draft,old,profile):
	var key = Species.key(profile)
	# 只替换本世界自带国家中的旧版居民，保留混居比例、顺序及其他属性。
	var countries = draft.get("bundled",{}).duplicate()
	for cid in countries:
		var country = countries[cid]
		var custom = Residents.profiles(country)
		var contact = country.get("entity_rules",{}).get("contact",{})
		if old in contact.get("immune",[]):
			country = country.duplicate(true)
			var exempt = country.entity_rules.contact.immune
			exempt.erase(old)
			if not key in exempt: exempt.append(key)
			countries[cid] = country
		if not custom.has(old): continue
		var mix = {}
		var keys = {}
		var weights = Residents.weights(country)
		for sid in weights:
			keys[sid] = key if sid==old else sid
			mix[keys[sid]] = mix.get(keys[sid],0)+weights[sid]
		var copy = country.duplicate(true)
		Residents.copy_primary(copy,country,keys)
		for field in ["species","custom_species","population_mix","species_profiles"]: copy.erase(field)
		Residents.write(copy,mix,custom.merged({key:profile},true),Packs.SPECIES)
		countries[cid] = copy
	var issue = Packs.species_conflict(countries)
	if issue: return issue
	if countries: draft.bundled = countries
	return ""


static func conflict(items,countries):
	var names = {}
	for row in items.values(): names[row.profile.name] = Species.key(row.profile)
	for country in countries.values():
		var issue = Packs.register_species(names,country)
		if issue: return issue
	return ""


static func collect(draft,countries):
	# 展开被引用的库内种族。写回前先验证整批，避免改动公共模板。
	var items = draft.get("world_species",{}).duplicate()
	var converted = countries.duplicate()
	var templates = {}
	var origins = {}
	for cid in countries:
		var country = countries[cid]
		var profiles = Residents.profiles(country)
		if profiles and profiles.size()==Residents.weights(country).size(): continue
		var weights = Residents.weights(country)
		var keys = {}
		var mix = {}
		var library = profiles.duplicate()
		for sid in weights:
			var key = sid
			if not profiles.has(sid):
				if not Packs.SPECIES.has(sid): return "缺少居民种族 · "+str(sid)
				if not templates.has(sid):
					var profile = Species.builtin(sid,Packs.SPECIES[sid].name)
					var settings = draft.get("habitat",{}).get("profiles",{}).get(sid,{})
					if settings: profile.get_or_add("habitat",{}).merge(settings.duplicate(true),true)
					templates[sid] = profile
				key = Species.key(templates[sid])
				origins[key] = sid
				library[key] = templates[sid]
			keys[sid] = key
			mix[key] = mix.get(key,0)+weights[sid]
		var copy = country.duplicate(true)
		for field in ["species","custom_species","population_mix","species_profiles"]: copy.erase(field)
		Residents.write(copy,mix,library,Packs.SPECIES)
		Residents.copy_primary(copy,country,keys)
		converted[cid] = copy
	var issue = conflict(items,converted)
	if issue: return issue
	var known = {}
	for row in items.values(): known[row.profile.name] = true
	for country in converted.values():
		var profiles = Residents.profiles(country)
		for sid in profiles:
			var profile = profiles[sid]
			if known.has(profile.name): continue
			add(items,profile,origins.get(sid,sid))
			known[profile.name] = true
	countries.merge(converted,true)
	if items: draft.world_species = items
	return ""


static func read_profile(path):
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>4194304: return {"error":"种族文件无法读取或超过 4 MiB"}
	var json = JSON.new()
	if json.parse(file.get_as_text())!=OK or not json.data is Dictionary or json.data.get("format")!=FORMAT:
		return {"error":"无法识别种族文件"}
	var issue = profile_problem(json.data.get("profile"))
	if issue: return {"error":issue}
	if json.data.has("genesis"):
		issue = References.attach({},json.data.genesis,["species/"+Species.key(json.data.profile)])
		if issue: return {"error":issue}
	return json.data


static func write_profile(path,profile,program={}):
	if not path.to_lower().ends_with(".species"): return "请选择 .species 文件名"
	var issue = profile_problem(profile)
	if issue: return issue
	var data = {"format":FORMAT,"profile":profile}
	var part = References.Pack.extract(program,"species/"+Species.key(profile))
	if part.objects: data.genesis = part
	var payload = JSON.stringify(data,"",false,true).to_utf8_buffer()
	if payload.size()>4194304: return "种族文件超过 4 MiB"
	var temp = path+"."+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var file = FileAccess.open(temp,FileAccess.WRITE)
	if not file: return "无法创建种族文件"
	var ok = file.store_buffer(payload)
	file.flush()
	ok = ok and file.get_error()==OK
	file.close()
	if ok and DirAccess.rename_absolute(temp,path)==OK: return ""
	DirAccess.remove_absolute(temp)
	return "导出失败，请检查文件权限"
