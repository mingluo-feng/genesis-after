extends RefCounted
const Composition = preload("composition.gd")
const Feedback = preload("../tiles/feedback.gd")
## 旧种族只存技能编号。自建特性跟随使用它的种族保存，入局时从受支持的条件和数值构建。
const Habitat = preload("res://simulation/tiles/habitat/habitat.gd")
const Conditions = preload("res://simulation/growth/conditions.gd")
const TERRAIN = preload("res://map/region_world.gd").TERRAIN
const MAX_NAME = 12
const MAX_DESCRIPTION = 240
const STATS = {"ration_pct":"耗粮","natural_pct":"自然增长","work_pct":"劳动效率","capacity":"居住容量","work":"劳力","study_yield":"研究产出"}
const TRIGGERS = {"always":"始终生效","mixed":"多族混居","mono":"单族聚居","near_kin":"邻地有同族","far_kin":"邻地无同族",
	"few":"同族不足一半","many":"同族过半","lean":"粮食不足","stocked":"粮食充足","road":"有道路","tired":"地力受损",
	"border":"接壤异国居民区","isolated":"没有相邻本国居民区","odd":"奇数年","even":"偶数年"}
const OVERVIEWS = {
	"human":"擅长在平原耕作，与其他种族混居时能互相学习。",
	"dwarf":"依山筑居，善于开垦梯田，也能利用道路回收旧物。",
	"elf":"栖居林冠，在森林中采食。幼年期长，善于积累知识。",
	"orc":"善于经营人口稀少的新聚落，食量较大。",
	"merfolk":"临水聚居，在水域劳动更高效，也善于借潮汐传讯。",
	"newt":"繁衍依赖本地配对。人口较少时，擅长隐蔽栖居。",
	"swarm":"成群筑巢，善于分工。相邻地区有同族时能共享经验。",
	"sign":"日常不消耗口粮，擅长学习和保存记忆。",
}
static var skill_pack = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/growth/skills.json"))
static var library = skill_pack.catalog.species


# 新建种族的身份与技能独立保存。环境只保存相对公共基底的覆盖项。
static func blank():
	return {"name":"","description":"","traits":[]}


static func effective(profile):
	return Habitat.presets["*"].merged(Composition.environment(profile),true).duplicate(true)


static func builtin(id,title):
	var profile = {"name":title,"description":OVERVIEWS.get(id,""),"traits":skill_pack.species[id].duplicate()}
	if Habitat.presets[id]: profile.habitat = Habitat.presets[id].duplicate(true)
	return profile


# 地区世界没有谷地。其他特性按适用范围开放，不按效果类型删减。
static func available():
	var result = {}
	for id in library:
		var item = library[id]
		if item.has("terrain") and not item.terrain.any(func(t): return t in TERRAIN.values()):
			continue
		result[id] = item
	return result


static func describe(item):
	match item.effect:
		# 展示文案与史书写作提示分开，后者也参与旧回放的指纹校验。
		"narrative": return skill_pack.species_descriptions.get(item.get("id",library.find_key(item)),item.hint)
		"original": return item.hint
		"mixed_study": return "多族混居时 · 研究产出 +%d" % item.points
		"pioneer": return "人口不超过 %d 点时 · 劳力 +%d" % [item.max_population,item.points]
		"cluster": return "同族每 %d 人口点 · 居住容量 +%d，最多 +3" % [item.per,item.points]
		"pairing": return "按当地配对数计算自然增长，未配对者不计入。"
		"bodiless": return "没有实体，免受接触转化。口粮由饮食特性决定。"
		"no_food":
			if item.get("bodiless",false):
				return "没有实体，模仿其他种族生活。免口粮，仍占用居住空间。默认不受源石等接触转化影响。"
			return "本族不消耗口粮，仍占用居住空间。"
	var condition = item.get("when","terrain")
	var prefix = TRIGGERS.get(condition,"")+"时"
	match condition:
		"always": prefix = ""
		"dense": prefix = "人口达到 %d 点时" % item.min_population
		"sparse": prefix = "人口不超过 %d 点时" % item.max_population
		"terrain":
			var places = TERRAIN.keys().filter(func(k): return TERRAIN[k] in item.terrain)
			prefix = "、".join(places)
	var base = item.get("base",{})
	if item.effect == "terrain_work":
		base = {"work_pct":25}
	elif item.effect == "terrain_room":
		base = {"capacity":1}
	var parts = []
	for stat in base:
		var amount = int(base[stat]*item.points)
		parts.append(STATS[stat]+(" +" if amount > 0 else " −")+str(abs(amount))+("%" if stat.ends_with("_pct") else ""))
	return (prefix+" · " if prefix else "")+"，".join(parts)


static func conflict(item,others):
	if not item.has("exclusive") and not item.has("hook"):
		return ""
	for other in others:
		if not Conditions.compatible([item,other]):
			return other.name
	return ""


static func trait_key(spec):
	return "trait_"+JSON.stringify([spec.name,spec.trigger,spec.stat,int(spec.amount)]).sha256_text().left(24)


static func trait_problem(spec):
	if not spec is Dictionary or spec.size() != 4:
		return "自定义特性格式有误。"
	var title = spec.get("name")
	if not title is String or not title or title != title.strip_edges() or title.length() > MAX_NAME or "\n" in title or "\r" in title:
		return "请填写 1 至 %d 字的特性名称。" % MAX_NAME
	if spec.get("stat") not in STATS or (spec.get("trigger") not in TRIGGERS and spec.get("trigger") not in TERRAIN.values()):
		return "请选择有效的条件和效果。"
	if spec.stat == "work_pct" and spec.trigger != "always" and spec.trigger not in TERRAIN.values():
		return "劳动效率只能常驻或按地形生效。"
	var value = spec.get("amount")
	if not (value is int or value is float) or not is_finite(value) or abs(value) > 100 or value != int(value) or value == 0:
		return "变化量须为 −100 到 100 之间的非零整数。"
	return ""


static func custom_skill(spec):
	var item = {"name":spec.name,"id":trait_key(spec),"scope":"common","family":"自定义","effect":"adapt",
		"when":spec.trigger,"points":1,"base":{spec.stat:int(spec.amount)}}
	if spec.trigger in TERRAIN.values():
		item.when = "terrain"
		item.terrain = [spec.trigger]
	return item


static func resolve(profile,id):
	return library[id] if library.has(id) else custom_skill(profile.custom_traits[id])


static func skills(profile):
	var result = []
	for id in Composition.skills(profile):
		var item = resolve(profile,id)
		if item.scope == "special":
			# 按居民实际携带的特性绑定技能，保留旧回放的全局技能表。
			var inherited = item.duplicate(true)
			inherited.id = id
			inherited.owners = [key(profile)]
			result.append(inherited)
		else:
			result.append(id if library.has(id) else item)
	return result


static func key(profile):
	# 同一份设定被多个国家引用时共享种族，改写任一副本都不会修改原作。
	var ids = profile.traits.duplicate()
	ids.sort()
	var identity = [profile.name,profile.description,ids]
	if profile.get("habitat",{}):
		# 读入 JSON 后整数变为浮点数。规范化后再计算编号，保留显式 false 和 0。
		identity.append(JSON.parse_string(JSON.stringify(profile.habitat)))
	if profile.has("feedback"):
		identity.append({"feedback":JSON.parse_string(JSON.stringify(profile.feedback))})
	if profile.has("组合"):
		identity.append({"组合":JSON.parse_string(JSON.stringify(profile["组合"]))})
	return "species_"+JSON.stringify(identity).sha256_text().left(24)


static func problem(profile, sid):
	if not profile is Dictionary or profile.size() != 3 + int(profile.has("custom_traits")) + int(profile.has("habitat")) + int(profile.has("feedback")) + int(profile.has("组合")):
		return "无法读取种族。"
	if profile.has("feedback"):
		var error = Feedback.problem(profile.feedback,"种族")
		if error: return error
	if profile.has("habitat"):
		var issue = Habitat.problem({"format":Habitat.FORMAT,"profiles":{"*":profile.habitat}})
		if issue: return issue
	var title = profile.get("name")
	if not title is String or title.strip_edges().is_empty() or title != title.strip_edges() or title.length() > MAX_NAME or "\n" in title or "\r" in title:
		return "请填写 1 至 %d 个字的种族名称。" % MAX_NAME
	if not profile.get("description") is String or profile.description.length() > MAX_DESCRIPTION:
		return "种族设定请控制在 %d 字以内。" % MAX_DESCRIPTION
	if not profile.get("traits") is Array or not profile.get("custom_traits",{}) is Dictionary:
		return "请检查种族特性。"
	var pool = available()
	var custom = profile.get("custom_traits",{})
	var used = {}
	var custom_count = 0
	for id in profile.traits:
		if not id is String:
			return "种族特性未登记。"
		if used.has(id):
			return "不能重复选择同一特性。"
		if pool.has(id):
			used[id] = pool[id]
		elif custom.has(id):
			var spec = custom[id]
			var issue = trait_problem(spec)
			if issue:
				return issue
			if id != trait_key(spec):
				return "自定义特性与种族记录不符。"
			used[id] = custom_skill(spec)
			custom_count += 1
		else:
			return "种族特性未登记。"
	if custom_count != custom.size():
		return "自定义特性与种族记录不符。"
	if profile.has("组合"):
		var plan = Composition.plan(profile)
		if not plan.ok: return plan.error
	if not Conditions.compatible(used.values()):
		return "所选种族特性互斥。"
	return "" if sid == key(profile) else "种族编号与设定不符。"


static func summary(profile):
	var names = Composition.skills(profile).map(func(id): return resolve(profile,id).name)
	return profile.name + ("　·　"+"、".join(names) if names else "")
