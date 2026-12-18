extends RefCounted
## 将现有国家技能装成基底内可关闭、可调参的规律。地区条件和事件仍由原模块判定。
const Species = preload("res://simulation/species/species_profile.gd")
const National = preload("res://simulation/growth/national.gd")
const FIELDS = {"capacity":"容量","work":"劳力","study_yield":"研究产出","retreat_reduction_pct":"撤守风险减免",
	"natural_pct":"自然增长率","production_pct":"产出率"}
const LIMITS = {"min_population":"人口下限","max_population":"人口上限","value":"作用值","cap":"上限",
	"every":"每级所需点数","max_rank":"等级上限"}
const STATS = {"tech":"科技","culture":"文化","housing":"住房","rule":"统治"}
const WHEN = {"linked":"相邻本国居民区","dense":"人口达到下限","sparse":"人口不超过上限",
	"terrain":"限定地形"}
const TRIGGERS = {"always":"常驻","mixed":"多族混居","mono":"单一种族","dense":"人口达到下限","sparse":"人口不超过上限",
	"odd":"奇数年","even":"偶数年","terrain":"指定地形","lean":"口粮不足","stocked":"口粮充足","road":"有道路",
	"tired":"地力受损","linked":"相邻本国居民区","isolated":"孤立","border":"边境"}
const LAND = {"plain":"平原","forest":"森林","marsh":"湿地","ridge":"山地","coast":"海岸","riverbank":"河岸","bay":"海湾","valley":"河谷"}


static func definition(id):
	if not id is String: return {}
	var skill = Species.skill_pack.catalog.countries.get(id,{})
	if skill.has("notes"): return skill
	if not skill.has("hook") and not skill.has("when"): return {}
	if skill.has("effect"): return {}
	return skill


static func fields(skill):
	var result = {}
	for key in LIMITS:
		if skill.has(key) or (key in ["every","max_rank"] and skill.has("per_rank")):
			result[key] = LIMITS[key]
	for group in ["base","per_rank"]:
		for key in skill.get(group,{}):
			result[group+"."+key] = ("基础" if group=="base" else "每级")+FIELDS[key]
	return result


static func values(skill):
	var data = {}
	for key in fields(skill):
		var parts = key.split(".")
		var n = skill[parts[0]][parts[1]] if parts.size()==2 else skill.get(key,3 if key=="every" else 4)
		data[key] = float(n)
	return data


static func describe(id):
	var skill = definition(id)
	if skill.has("hook") or skill.has("notes"): return skill.name+"　"+skill.get("hint","按原事件触发")
	var condition = WHEN.get(skill.when,Species.TRIGGERS.get(skill.when,skill.when))
	if skill.has("terrain"): condition += "　"+"、".join(skill.terrain.map(func(t): return LAND.get(t,t)))
	if skill.has("stat"): condition += "　按"+STATS[skill.stat]+"分级"
	return skill.name+"　"+condition


static func trigger(item):
	var condition = {"when":item.when}
	for key in ["min_population","max_population","terrain"]:
		if item.has(key): condition[key] = item[key]
	return condition


static func _apply_trigger(item,condition):
	if not item.has("when") or not condition is Dictionary or not TRIGGERS.has(condition.get("when")): return false
	var names = {"dense":"min_population","sparse":"max_population","terrain":"terrain"}
	var field = names.get(condition.when,"")
	if condition.size()!=1+int(not field.is_empty()) or (field and not condition.has(field)): return false
	for k in names.values(): item.erase(k)
	item.merge(condition,true)
	return true


static func resolve(rule):
	var source = definition(rule["国技"])
	var params = rule["参数"]
	if not source or not params is Dictionary: return {}
	var defaults = values(source)
	if params.size()!=defaults.size() or not params.has_all(defaults.keys()): return {}
	var item = source.duplicate(true)
	item.id = rule["国技"]
	for key in params:
		var n = params[key]
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n): return {}
		if n==defaults[key]: continue
		var parts = key.split(".")
		if parts.size()==2: item[parts[0]][parts[1]] = float(n)
		else: item[key] = float(n)
	if rule.has("触发") and not _apply_trigger(item,rule["触发"]): return {}
	if rule.has("分级"):
		if not item.has("per_rank") or not STATS.has(rule["分级"]): return {}
		item.stat = rule["分级"]
	if rule.has("旁注"):
		if not item.has("notes") or not National.Narrative.valid_notes(rule["旁注"]): return {}
		item.notes = rule["旁注"].duplicate()
		item.topics = item.notes.keys()
	if not National.valid({"growth_skills":[item]}): return {}
	return item


# 国技只来自国家草稿。触发顺序由地区结算按技能编号统一排序。
static func attach(plan,cid):
	var result = []
	for skill in plan.get("institutions",[]):
		var item = skill.duplicate(true)
		if item.get("scope")=="special": item.owners = [cid]
		result.append(item)
	return result
