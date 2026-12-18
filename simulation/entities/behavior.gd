extends RefCounted
## 国家持有实体特性，种族编号只由种族资料决定。
const Residents = preload("res://simulation/populations/founding_population.gd")
const Species = Residents.Species
const Traits = preload("../growth/traits.gd")
const Base = preload("base.gd")
const FORMAT = "entity-country-1"
const LANDLESS = "landless"
const STYLES = ["entity_narrative","objective_record"]
const REQUIRED = ["format","country","profile","stats"]
const TRANSPORT = {"air":"空气载体","sediment":"水中载体","animals":"动物存量"}


static func channel(link,key):
	return link.get(key,"")


const OPTIONAL = ["deposit","contact","archive","birth","entity_base","feedback"]
const EXAMPLES = {
	"originium":{"path":"res://simulation/entities/originium/originium.json","crest":"originium","color":"#707786"},
	"frost":{"path":"res://simulation/entities/originium/frost.json","crest":"polaris","color":"#9eddec"}}
static var library = Species.skill_pack.catalog.countries


static func entity_trait(pack):
	var items = pack.get("country",{}).get("traits",[])
	if not items is Array: return {}
	var activities = items.filter(func(item): return not item is String or (item != LANDLESS and item not in STYLES))
	if activities.size() != 1: return {}
	var ref = activities[0]
	if ref is String and not library.has(ref): return {}
	if not (ref is String or ref is Dictionary): return {}
	var skill = Traits._resolve(Species.skill_pack,"countries",activities).front()
	if skill.get("effect") != "entity" or not Traits.National.valid({"growth_skills":[skill]}): return {}
	return skill


# 只决定是否需要提醒，不参与存续判定。正数居民属性仍需要实际住地。
static func independent_start(component,pop):
	var deposit = component.get("deposit",{})
	if deposit.get("population"): return pop > 0
	if pop > 0: return false
	if deposit: return true
	var skill = entity_trait({"country":component})
	return skill.get("entity",{}).get("initial",0) > 0


static func examples():
	var packs = []
	for id in EXAMPLES:
		var pack = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLES[id].path))
		if not problem(pack) and pack.country.id==id:
			if not pack.has("entity_base"): pack.entity_base = Base.standard(pack,entity_trait(pack).get("entity",{}))
			packs.append(pack)
	return packs


# 常规国家只保存一次名称、种族和属性。试验与年度结算取相同的开局截面。
static func from_country(p):
	var result = p.entity_rules.duplicate(true)
	result.format = FORMAT
	result.country = {"id":p.id,"name":p.name,"traits":result.get("traits",[])}
	result.erase("traits")
	result.stats = p.stats.duplicate()
	result.stats.erase("ap")
	result.profile = p.get("custom_species",{"name":p.name,"description":"","traits":[]})
	return result


static func component(pack):
	var result = {"traits":pack.country.traits.duplicate(true)}
	for key in OPTIONAL:
		if pack.has(key): result[key] = pack[key].duplicate(true) if pack[key] is Dictionary or pack[key] is Array else pack[key]
	return result


# 只复制实体本身。是否将遗留物计入人口、领地和其他国家技能由接收方决定。
static func definition(component_data):
	var result = {}
	for key in OPTIONAL:
		if component_data.has(key):
			var value = component_data[key]
			result[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	if result.has("deposit"): result.deposit.erase("population")
	for ref in component_data.get("traits",[]):
		if ref is Dictionary or (ref!=LANDLESS and ref not in STYLES):
			result.activity = ref.duplicate(true) if ref is Dictionary else ref
	if not result.has("entity_base"):
		result.entity_base = Base.standard(result,entity_trait({"country":component_data}).get("entity",{}))
	return result


static func attach(current,source):
	var result = source.duplicate(true)
	result.traits = []
	if result.has("activity"):
		result.traits.append(result.activity)
		result.erase("activity")
	for ref in current.get("traits",[]):
		if ref is String and (ref==LANDLESS or ref in STYLES): result.traits.append(ref)
	if current.get("deposit",{}).get("population") and result.has("deposit"): result.deposit.population = true
	return result


static func activity(spec):
	var id = "activity_"+JSON.stringify(spec).sha256_text().left(20)
	return spec.merged({"id":id,"scope":"common","effect":"entity","family":"实体特性","exclusive":"regional_activity"})


static func fireflies():
	var skill = activity({"name":"流萤","entity":{"initial":1,"days":5,"motion":"wind","per_visit":1,"destroy":[]}})
	var data = {"activity":skill,"deposit":{"name":"萤光","area":4},"birth":{"min_percent":1,"cost":100,"daily_at_full":10}}
	var base = Base.standard(data,skill.entity)
	base["属性"]["余辉"] = {"初值":0.0,"上限":12.0}
	base["特性"]["蓄光"] = true
	base["规律"]["照亮"] = {"特性":"蓄光","目标":"余辉","阶段":2.0,"公式":"3*A.经过强度"}
	base["规律"]["余辉积能"] = {"特性":"蓄光","目标":"孕育能量","阶段":5.0,"条件":"A.遗留物数量","公式":"1000*A.余辉"}
	data.entity_base = base
	return data


static func _fields(row,required,optional=[]):
	if not row is Dictionary or not row.has_all(required): return false
	for k in row:
		if k not in required and k not in optional: return false
	return true


static func _number(n,lo=1,hi=1000000):
	return (n is int or n is float) and is_finite(n) and n >= lo and n <= hi and n == floor(n)


static func _name(value):
	return value is String and not value.strip_edges().is_empty() and value.length() <= 24 and not "\n" in value


static func problem(pack):
	if not _fields(pack,REQUIRED,OPTIONAL) or pack.format != FORMAT: return "国家数据格式不符。"
	if pack.has("entity_base"):
		var plan = Base.compile_pack(pack.entity_base)
		if not plan.ok: return plan.error
	var country = pack.country
	if not _fields(country,["id","name","traits"]) or not _name(country.name) or not country.id is String or country.id.is_empty():
		return "请检查国家编号和名称。"
	if not country.traits is Array or country.traits.count(LANDLESS) > 1: return "请检查国家的特殊技能。"
	var landless = LANDLESS in country.traits
	var extras = int(landless)
	for style in STYLES:
		if country.traits.count(style)>1: return "重复的国家文风。"
		extras += country.traits.count(style)
	if country.traits.size() > extras and not entity_trait(pack):
		return "请检查国家的实体特性。"
	# 先检查编号计算依赖的字段，再复用正式资料校验。
	var p = pack.profile
	if not p is Dictionary or not p.get("traits") is Array or not p.get("name") is String or not p.get("description") is String:
		return "种族资料不完整。"
	for id in p.traits:
		if not id is String: return "种族特性编号无效。"
	var issue = Species.problem(p,Species.key(p))
	if issue: return issue
	if not _fields(pack.stats,["pop","tech","rule","culture"]): return "缺少四维属性。"
	for n in pack.stats.values():
		if not _number(n,0,10): return "四维属性应为 0 至 10 的整数。"
	var skill = entity_trait(pack)
	if pack.has("feedback"):
		if not skill and not pack.has("deposit"): return "地块影响需要活动或遗留物"
		var error = Species.Feedback.problem(pack.feedback,"实体")
		if error: return error
	if not skill and (pack.has("birth") or (not landless and not pack.has("deposit"))):
		return "请先选择实体特性，或仅配置地区遗留物。"
	if pack.has("deposit"):
		var d = pack.deposit
		if not _fields(d,["name","area"],["population","initial_threshold","surface","brush"]) or not _name(d.name) or not _number(d.area):
			return "请检查遗留物的名称、数量和面积。"
		if d.get("brush","") not in ["","crystal"]: return "遗留物笔触无效"
		if d.has("surface"):
			if not d.surface is Dictionary or not _fields(d.surface,["feature","field","coverage"],TRANSPORT.keys()):
				return "地表绑定字段不完整"
			for k in TRANSPORT:
				var name_text = channel(d.surface,k)
				if name_text!="" and (not Base.valid_name(name_text) or name_text.length()>10): return "载体需要有效的地块属性名"
			if not [d.surface.feature,d.surface.field,d.surface.coverage].all(Base.valid_name):
				return "请填写地表要素编号、存量属性和覆盖千分比属性。"
		if not d.get("population",false) is bool or not d.get("initial_threshold",false) is bool:
			return "请检查人口与初始覆盖规则。"
		if d.get("initial_threshold") and not pack.has("birth"): return "初始覆盖需要孕育门槛。"
	elif pack.has("contact") or pack.has("birth"):
		return "接触和孕育需要先定义遗留物。"
	if pack.has("contact"):
		var c = pack.contact
		if not _fields(c,["name","reach","immune","delay","per_death"],["affects_bodiless"]):
			return "请检查接触规则字段。"
		if not _name(c.name) or not _number(c.reach,0,1) or not _number(c.delay) or not _number(c.per_death,0) or not c.immune is Array:
			return "请检查接触范围、延迟和转化数量。"
		if not c.get("affects_bodiless",false) is bool: return "请检查接触是否影响无实体种族。"
		for id in c.immune:
			if not id is String or id.is_empty(): return "免疫名单需要种族编号。"
	if pack.has("archive") and (not pack.has("contact") or not _name(pack.archive)):
		return "收纳需要有效名称和接触规则。"
	if pack.has("birth"):
		var g = pack.birth
		if not _fields(g,["min_percent","cost","daily_at_full"]) or not _number(g.min_percent,1,100) or not _number(g.cost) or not _number(g.daily_at_full,1,g.cost):
			return "请检查孕育密度、能量消耗和每日积累。"
	return ""


static func starting_units(pack,area):
	if not pack.has("deposit"): return 0
	if pack.deposit.get("population"): return int(pack.stats.pop)
	if not pack.has("birth") or pack.deposit.get("initial_threshold"): return 1
	return ceili(area*pack.birth.min_percent/(100.0*pack.deposit.area))


static func freeze(pack,countries={}):
	var issue = problem(pack)
	if issue: return {"ok":false,"error":issue}
	# 与磁盘往返后使用同一数字表示和键顺序，行为差异单独计入试验指纹。
	var rules = JSON.parse_string(JSON.stringify(pack))
	var entity = entity_trait(rules)
	var frozen = {"ok":true,"rules":rules,"sid":Species.key(rules.profile),"entity":entity}
	var inputs = [rules,entity]
	if rules.has("contact"):
		frozen.bodiless = Residents.bodiless_species(countries)
		inputs.append(frozen.bodiless)
	frozen.fingerprint = JSON.stringify(inputs).sha256_text()
	return frozen
