extends RefCounted
## 单族沿用原模板。混居以万分比保存，界面显示百分数，按建局算法分配整数人数。
const Species = preload("res://simulation/species/species_profile.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")
const TOTAL = 10000
const MINIMUM = 100


static func profiles(country):
	if country.has("custom_species"):
		return {country.species:country.custom_species}
	return country.get("species_profiles",{})


static func _bodiless(profile):
	for id in Species.Composition.skills(profile):
		var item = Species.resolve(profile,id)
		if item.get("bodiless",false) or item.get("effect")=="bodiless": return true
	return false


static func bodiless_species(countries={}):
	var ids = {}
	for sid in Species.skill_pack.species:
		if _bodiless({"traits":Species.skill_pack.species[sid]}): ids[sid] = true
	for country in countries.values():
		var custom = profiles(country)
		for sid in custom:
			if _bodiless(custom[sid]): ids[sid] = true
	var result = ids.keys()
	result.sort()
	return result


# 新局把当时生效的表封存，模板修改不会影响历史。指定编号的局内规则优先。
static func environment(countries,pack={}):
	var result = Species.Habitat.defaults()
	var rows = result.profiles
	for country in countries.values():
		var custom = profiles(country)
		for sid in custom:
			rows[sid] = Species.Composition.environment(custom[sid])
	for sid in pack.get("profiles",{}):
		rows.get_or_add(sid,{}).merge(pack.profiles[sid].duplicate(true),true)
	return result


static func weights(country):
	if country.has("population_mix"):
		var result = {}
		for id in country.population_mix:
			result[id] = int(country.population_mix[id])
		return result
	return {country.get("species","human"):TOTAL}


static func copy_primary(target,source,keys):
	var primary = source.get("required_primary","")
	target.erase("required_primary")
	if keys.has(primary): target.required_primary = keys[primary]


static func problem(country,builtins):
	var mix = country.get("population_mix")
	var custom = country.get("species_profiles",{})
	if not mix is Dictionary or mix.is_empty() or not custom is Dictionary or country.has("species") or country.has("custom_species"):
		return "请检查建国居民名单。"
	var sum = 0
	for id in mix:
		var share = mix[id]
		if not id is String or (not builtins.has(id) and not custom.has(id)):
			return "居民名单中有未登记的种族。"
		if not (share is float or share is int) or not is_finite(share) or share != int(share) or share < MINIMUM or share > TOTAL:
			return "每个建国种族至少占 1%。"
		sum += int(share)
	if sum != TOTAL:
		return "居民比例须合计 100%。"
	for id in custom:
		if not mix.has(id) or builtins.has(id):
			return "自建种族与居民名单不符。"
		var error = Species.problem(custom[id],id)
		if error:
			return error
	return ""


static func write(country,mix,library,builtins):
	if mix.size() == 1:
		var id = mix.keys()[0]
		country.species = id
		if not builtins.has(id):
			country.custom_species = library[id].duplicate(true)
		return
	country.population_mix = mix.duplicate()
	var custom = {}
	for id in mix:
		if not builtins.has(id):
			custom[id] = library[id].duplicate(true)
	if custom:
		country.species_profiles = custom


static func percent(weight):
	return ("%d" % (weight / 100.0) if weight % 100 == 0 else String.num(weight / 100.0,2))+"%"


static func largest(mix):
	return mix.find_key(mix.values().max())


static func append(mix,id):
	if mix.has(id) or mix.size()*MINIMUM >= TOTAL:
		return
	var donor = largest(mix)
	var part = mini(2000,roundi(mix[donor]/2.0))
	mix[id] = 0
	if mix[donor]-part >= MINIMUM:
		mix[donor] -= part
		mix[id] = part
	else:
		set_share(mix,id,MINIMUM)


static func remove(mix,id):
	if not mix.has(id) or mix.size() == 1:
		return
	var freed = mix[id]
	mix.erase(id)
	mix[largest(mix)] += freed


static func replace(mix,old_id,new_id):
	if old_id == new_id:
		return mix
	var result = {}
	for id in mix:
		var key = new_id if id == old_id else id
		result[key] = result.get(key,0)+mix[id]
	return result


static func set_share(mix,id,weight):
	# 优先从名单末尾补差，按顺序填写前几行时，已填的比例尽量不动。
	var target = clampi(weight,MINIMUM,TOTAL-(mix.size()-1)*MINIMUM)
	var delta = target - mix[id]
	var others = mix.keys()
	others.reverse()
	for other in others:
		if other == id or delta == 0:
			continue
		var taken = mini(delta,mix[other]-MINIMUM)
		mix[other] -= taken
		delta -= taken
	mix[id] = target
