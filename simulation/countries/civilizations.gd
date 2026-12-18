extends RefCounted
## 国家编辑器与开局选择共用一份有序名单。进入世界时冻结各国的开局设定。
const Economy = preload("res://simulation/economy/economy.gd")
const Art = preload("res://game/ui/civilization_art.gd")
const Crests = preload("res://game/ui/crest_library.gd")
const Voice = preload("res://game/narrative/voice_pack.gd")
const Design = preload("res://text_core/voice_design.gd")
const Species = preload("res://simulation/species/species_profile.gd")
const Behavior = preload("res://simulation/entities/behavior.gd")
const Residents = preload("res://simulation/populations/founding_population.gd")
const Base = preload("res://simulation/countries/country_base.gd")
const Files = preload("res://game/game_files.gd")
static var ROOT = Files.path("data/races/")
const ROSTER = "user://countries.json"
const LEGACY_DIR = "user://civilizations/"
static var SPECIES = preload("res://simulation/populations/scenarios.gd").basic_species()
const STATS = ["pop","ap","rule","tech","culture"]
const PRIORITIES = {"tech":"科技","rule":"统治","culture":"文化"}
const PREFERENCES = {"coastal":"沿海优先","support_first":"支援优先"}
const TERRAINS = ["平原","山地","森林","水域"]
const MAX_STORY = 2400
const MAX_NAME = 8


static func catalog():
	return JSON.parse_string(FileAccess.get_file_as_string(Files.path("data/civilizations.json")))


static var per_region = Base.Core.defaults.frontier.populationPerRegion


static func with_base(country):
	if not country.has("country_base"):
		country.country_base = Base.standard(country,needs_capital(country),per_region)
	else:
		country.country_base = Base.upgrade(country.country_base,country.id)
	return country


static func entity_population(p):
	return p.get("entity_rules",{}).get("deposit",{}).get("population",false)


# 名称只在当前名单中校验。预设库不占用世界中的名字。
static func register_species(names,country):
	var additions = {}
	var profiles = Residents.profiles(country)
	for id in profiles:
		var label = profiles[id].name.strip_edges()
		if names.get(label,id) != id or additions.get(label,id) != id:
			return "已有同名种族「%s」，请选用已有种族或修改族名。" % label
		additions[label] = id
	names.merge(additions)
	return ""


static func species_conflict(countries):
	var names = {}
	for p in countries.values():
		var issue = register_species(names,p)
		if issue: return issue
	return ""


static func has_entities(p):
	var component = p.get("entity_rules",{})
	return component.has("deposit") or not Behavior.entity_trait({"country":component}).is_empty()


static func needs_capital(p):
	if Behavior.LANDLESS in p.get("entity_rules",{}).get("traits",[]): return false
	# 旧名单和回放未封存国土选项，沿用当时的建都判定。
	return not p.has("entity_rules") or (not entity_population(p) and p.stats.pop > 0)


static func with_entities():
	var all = {}
	var data = catalog()
	for example in Behavior.examples():
		var p = data.new_country.duplicate(true)
		p.id = example.country.id
		p.name = example.country.name
		p.story = example.profile.description
		p.custom_species = example.profile
		p.species = Species.key(example.profile)
		p.stats.merge(example.stats,true)
		p.entity_rules = Behavior.component(example)
		p.style = data.initial[0]
		p.crest_id = Behavior.EXAMPLES[p.id].crest
		p.color = Behavior.EXAMPLES[p.id].color
		all[p.id] = with_base(p)
	return all


static func policy_summary(policy):
	return "偏好"+policy[1]+(" · "+PRIORITIES[policy[2]]+"优先" if policy[2] in PRIORITIES else " · "+policy[0].get_slice("·",1))


static func make_policy(terrain,priority,skills={}):
	# 旧版文明包的首项是八字以内的名称，保留短名以便旧版读取。
	var name = skills.get(priority,{}).get("name",PRIORITIES.get(priority,""))
	return [terrain+"·"+(name+"优先" if name else "自主投入"),terrain,priority]


static func preferences(pack):
	var source = pack.get("field_preferences",{})
	var active = {}
	for key in PREFERENCES:
		if source.get(key,false):
			active[key] = true
	return active


static func initial_roster(data,originals):
	var countries = {}
	for id in data.initial: countries[id] = originals[id]
	var optional = with_entities()
	for id in data.get("default_unchecked",[]):
		if optional.has(id): countries[id] = optional[id]
	return countries


static func read_legacy_roster(originals,defaults):
	var entries = JSON.parse_string(FileAccess.get_file_as_string(ROSTER))
	if not entries is Array: return null
	var countries = {}
	for item in entries:
		var country = item
		if item is String:
			if defaults.has(item):
				country = defaults[item].duplicate(true)
			elif personal(item):
				# 仅在升级时读取旧名单明确指定的国家文件。
				var path = LEGACY_DIR+item+".json"
				if not FileAccess.file_exists(path): return null
				country = JSON.parse_string(FileAccess.get_file_as_string(path))
				if not country is Dictionary or country.get("id") != item: return null
			else:
				return null
		elif not item is Dictionary:
			return null
		if problem(country,originals.keys()) or countries.has(country.id): return null
		countries[country.id] = with_base(country)
	return countries


# 笔法与事件旁注都是国家技能。模板只选一支正文译笔，允许沿用多项独立旁注。
static func pen_skills():
	var result = {}
	for id in Behavior.library:
		var item = Behavior.library[id]
		if item.get("effect")=="narrative" and "edition" in item.topics: result[id] = item.name
	return result


static func builtin(id):
	var folder = ROOT+id+"/"
	var pack = JSON.parse_string(FileAccess.get_file_as_string(folder+"race.json"))
	pack.story = FileAccess.get_file_as_string(folder+"lore.md").strip_edges()
	return with_base(pack)


static func reports(pack,order):
	var skill = pack.get("national_pen","")
	for profile in order:
		if not skill or Behavior.library.get(skill,{}).get("report")!=profile: continue
		var report = JSON.parse_string(FileAccess.get_file_as_string(ROOT+profile+"/reports.json"))
		var path = ROOT+profile+"/annals.json"
		if FileAccess.file_exists(path):
			report.annals = JSON.parse_string(FileAccess.get_file_as_string(path))
		return report
	return {"title":pack.name+"纪事","turningPoints":{
		"setup":"在此定都，留下建国时的第一笔记录。","famine":"粮食不足，人口降至 {pop}。",
		"gain":"将{place}纳入疆域。","blocked":"向{place}扩张未果。",
		"scout":"完成对{place}的探索。","loss":"探索{place}受挫。","settle":"年末人口为 {pop}。"}}


static func crest(key,tint):
	if key in Crests.NAMES:
		return Crests.texture(key,tint)
	var img = Image.new()
	var svg = Files.artwork("data/races/"+key+"/crest.svg")
	if img.load_svg_from_string(FileAccess.get_file_as_string(svg),Crests.SIZE/96.0) != OK:
		return null
	return Crests.compose(img,tint)


static func pack_crest(pack):
	var custom = Art.texture(pack,"crest")
	if custom:
		return Crests.uploaded(custom,pack.color)
	return crest(Crests.for_pack(pack) if pack.has("crest_id") or personal(pack.id) or pack.has("entity_rules") else pack.id,pack.color)


static func new_id():
	return "user_"+Crypto.new().generate_random_bytes(12).hex_encode()


static func personal(id):
	if not id is String or not id.begins_with("user_") or id.length() != 29:
		return false
	for ch in id.substr(5):
		if not ch in "0123456789abcdef":
			return false
	return true


static func _text(value,limit):
	return value is String and not value.strip_edges().is_empty() and value.length() <= limit and not value.contains("\n") and not value.contains("\r")


static func problem(p,order):
	if not p is Dictionary or p.get("schema") != 1 or not p.get("id") is String:
		return "无法识别国家数据版本。"
	var example = p.id in Behavior.EXAMPLES and p.has("entity_rules")
	if not p.id in order and not personal(p.id) and not example:
		return "国家编号无效。"
	if p.has("country_base"):
		var plan = Base.compile_pack(p.country_base)
		if not plan.ok: return "国家基底 · "+plan.error
	if p.has("feedback"):
		var error = Species.Feedback.problem(p.feedback,"国家")
		if error: return error
	if p.has("national_pen") and p.national_pen!="" and not pen_skills().has(p.national_pen):
		return "请检查国家文风技能。"
	if p.has("pen_profile"):
		if not p.get("national_pen","") or not needs_capital(p): return "正文文风需要常规国家译笔"
		var issue = Design.problem(p.pen_profile)
		if issue: return issue
	if not _text(p.get("name"),MAX_NAME):
		return "请填写 1 至 %d 个字的国家名称。" % MAX_NAME
	if not p.get("story") is String or p.story.length() > MAX_STORY or not p.get("flavor") is String:
		return "国家故事请控制在 %d 字以内。" % MAX_STORY
	if not p.get("stats") is Dictionary or p.stats.size() != STATS.size():
		return "初始属性不完整。"
	if p.has("entity_rules"):
		if not p.entity_rules is Dictionary or not Behavior._fields(p.entity_rules,["traits"],Behavior.OPTIONAL):
			return "国家特性格式有误。"
		var error = Behavior.problem(Behavior.from_country(p))
		if error: return error
		if entity_population(p) and p.has("population_mix"): return "按遗留物计数时，请选择单一种族。"
	for key in STATS:
		var n = p.stats.get(key)
		var minimum = 0 if key in PRIORITIES or (key != "ap" and p.has("entity_rules")) else 1
		if not typeof(n) in [TYPE_INT,TYPE_FLOAT] or n < minimum or n > (100 if key in PRIORITIES else 10) or n != floorf(n):
			return "人口、行动力最高 10，能力初值为 0 到 100 的整数。"
	if p.get("country_base",{}).get("format")==Base.FORMAT and not needs_capital(p):
		for r in p.country_base["规律"].values():
			var target = r.get("目标","")
			if target in Base.Core.FIELDS and not Base.Core.supports(target,true,entity_population(p)):
				return "国家基底 · 本国没有对应的地区账户 · "+target
	if p.has("population_mix") or p.has("species_profiles"):
		var issue = Residents.problem(p,SPECIES)
		if issue:
			return issue
	elif p.has("custom_species"):
		var issue = Species.problem(p.custom_species,p.get("species"))
		if issue:
			return issue
	elif p.has("species") and (not p.species is String or not SPECIES.has(p.species)):
		return "请选择已登记的居民种族。"
	if p.has("required_primary") and not Residents.weights(p).has(p.required_primary): return "主体族不在居民名单中。"
	if not preload("res://simulation/economy/production.gd").valid_preferences(p.get("industries")):
		return "产业比例必须合计 100%。"
	var choices = p.get("field_preferences",{})
	if not choices is Dictionary:
		return "无法读取选址偏好。"
	for key in choices:
		if not key in PREFERENCES or not choices[key] is bool:
			return "选址偏好只能用已知的开关。"
	var policy = p.get("policy")
	if not policy is Array or policy.size() != 3 or not policy[0] is String or policy[1] not in TERRAINS or not policy[2] is String:
		return "请检查地形偏好和优先投入的属性。"
	if not p.get("initial_skills",{}) is Dictionary or p.get("initial_skills",{}).size()>12: return "国家能力初值无效"
	for id in [policy[2]]+p.get("initial_skills",{}).keys():
		if not id is String or (id not in ["","pop"] and id not in PRIORITIES and not (id.begins_with("custom_") and id.is_valid_ascii_identifier() and id.length()<=48)): return "能力编号无效"
	for id in p.get("initial_skills",{}):
		var n = p.initial_skills[id]
		if not id or id in PRIORITIES or typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n<0 or n>100 or n!=floorf(n): return "国家能力初值无效"
	if p.get("style") not in order or not p.get("color") is String or p.color.length() != 7 or not p.color.begins_with("#") or not Color.html_is_valid(p.color):
		return "请检查基础画风和国家颜色。"
	if p.has("crest_id") and not Crests.NAMES.has(p.crest_id) and p.crest_id not in order:
		return "请选择有效的地图国徽。"
	if p.has("illustration_id") and p.illustration_id not in order:
		return "无法识别内置背景插画。"
	if p.has("voice"):
		var error = Voice.problem(p.voice)
		if error:
			return error
	var artwork = p.get("artwork",{})
	if not artwork is Dictionary:
		return "无法读取自定义图片。"
	for kind in artwork:
		if not Art.LIMITS.has(kind) or not Art.image(artwork[kind],kind):
			return "无法读取自定义图片。"
	return ""


# 国家名单随作品带齐定义，旧版的纯编号名单仍可导入。
static func roster_entries(countries):
	return countries.values()


static func _write(path,value):
	var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file:
		return "无法写入文件，请检查存储空间。"
	file.store_string(JSON.stringify(value,"  ",false))
	file.flush()
	var result = file.get_error()
	file.close()
	if result != OK or DirAccess.rename_absolute(path+".tmp",path) != OK:
		return "保存失败，请检查剩余空间。"
	return ""
