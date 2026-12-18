extends RefCounted
## 所有命中项先求和，再按目标定义限幅。内置项由人口结算提供起值，新增项由各地族群持有。
const Links = preload("resource_links.gd")
const SIGNS = {"<":"低于","<=":"不高于","=":"等于",">=":"不低于",">":"高于"}
const BUILTINS = {
	"work":{"name":"劳动效率","min":-100,"max":100,"unit":" 个百分点","reading":"效率修正（百分点）"},
	"birth":{"name":"生育潜力","min":0,"max":200,"unit":" 个百分点","reading":"生育潜力（%）"},
	"mortality":{"name":"额外死亡","min":0,"max":1000,"unit":"‰","reading":"额外死亡（‰）"}
}
const BOUND = 1000000


static func targets(attributes):
	var names = {}
	for key in attributes: names[key] = attributes[key].name
	for key in BUILTINS: names[key] = BUILTINS[key].name
	return names


# 单条件沿用原字段，避免改变已有种族的编号和回放记录。
static func conditions(rule):
	return rule.conditions if rule.has("conditions") else [rule]


static func is_species(condition):
	return condition.get("source","tile")=="species"


static func uses_species(rule):
	for condition in conditions(rule):
		if is_species(condition): return true
	return false


static func source_name(condition,attributes):
	if not is_species(condition): return condition.field
	return BUILTINS.get(condition.field,attributes.get(condition.field,{})).get("name","未选择属性")


static func _integer(n):
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and is_finite(n) and n==floor(n)


static func attribute_problem(attributes):
	if not attributes is Dictionary: return "种族属性需要按编号保存"
	var names = targets({}).values()
	for id in attributes:
		var a = attributes[id]
		if not id is String or not id.begins_with("attr_") or not id.substr(5).is_valid_int() or id.length()>32:
			return "种族属性编号无效"
		if not a is Dictionary or a.size()!=5 or not a.has_all(["name","initial","min","max","carry"]) or not a.carry is bool:
			return "种族属性需要名称、初值、上下限和结转方式"
		if not a.name is String or not a.name or a.name!=a.name.strip_edges() or a.name.length()>12 or "\n" in a.name or "\r" in a.name:
			return "属性名称请填写 1 至 12 个字"
		if a.name in names: return "已有同名属性「%s」，请换一个名称。" % a.name
		names.append(a.name)
		for n in [a.initial,a.min,a.max]:
			if not _integer(n) or abs(n)>BOUND: return a.name+" 的数值应为 ±1000000 以内的整数"
		if a.min>a.max: return a.name+" 的下限不能高于上限"
		if a.initial<a.min or a.initial>a.max: return a.name+" 的初值应在上下限之间"
	return ""


static func problem(rules,attributes={}):
	var issue = attribute_problem(attributes)
	if issue: return issue
	if not rules is Array: return "响应规律应为列表"
	var identifier = RegEx.create_from_string("^"+Links.Formula.IDENT+"$")
	for rule in rules:
		if not rule is Dictionary or not rule.has_all(["effect","amount"]): return "响应规律格式无效"
		var grouped = rule.has("conditions")
		if grouped and (rule.size()!=3 or not rule.conditions is Array or rule.conditions.size()<2):
			return "组合规律至少需要两个触发条件"
		var items = conditions(rule)
		for c in items:
			if not c is Dictionary or not c.has_all(["field","sign","threshold"]): return "触发条件格式无效"
			if c.size()!=(3 if grouped else 5)+int(c.has("source")) or c.get("source","tile") not in ["tile","species"]:
				return "响应条件来源无效"
			if is_species(c):
				if not attributes.has(c.field) and not BUILTINS.has(c.field): return "触发条件引用的种族属性不存在"
			elif not c.field is String or c.field.length()>12 or not identifier.search(c.field):
				return "请检查响应的地块属性名"
			if not SIGNS.has(c.sign): return "未知的响应条件"
			if not _integer(c.threshold) or abs(c.threshold)>BOUND: return "响应阈值必须是 ±1000000 以内的整数"
		var name = source_name(items[0],attributes)
		if not attributes.has(rule.effect) and not BUILTINS.has(rule.effect): return "请为「%s」选择有效的种族属性" % name
		if not _integer(rule.amount): return "响应变化量必须是整数"
		var limit = BUILTINS[rule.effect].max if BUILTINS.has(rule.effect) else BOUND
		if not rule.amount or abs(rule.amount)>limit:
			return "请为「%s」填写非零变化量，绝对值不超过 %d" % [name,limit]
	return ""


static func matches(value,rule):
	if value==null: return false
	match rule.sign:
		"<": return value<rule.threshold
		"<=": return value<=rule.threshold
		"=": return value==rule.threshold
		">=": return value>=rule.threshold
		">": return value>rule.threshold
	return false


static func describe(rule,attributes={}):
	var target = BUILTINS.get(rule.effect,attributes.get(rule.effect,{}))
	var parts = []
	for c in conditions(rule):
		var prefix = "自身 · " if is_species(c) else ("地块 · " if rule.has("conditions") else "")
		parts.append("%s%s%s%d" % [prefix,source_name(c,attributes),SIGNS[c.sign],c.threshold])
	return "%s，%s %+d%s" % [" 且 ".join(parts),target.get("name","未选择属性"),rule.amount,target.get("unit","")]


static func evaluate(rule,tiles,local):
	var values = []
	var met = true
	for c in conditions(rule):
		var value = (local if is_species(c) else tiles).get(c.field)
		values.append(value)
		if not matches(value,c): met = false
	return {"met":met,"values":values}


static func reading_text(rule,values,attributes):
	var parts = []
	var items = conditions(rule)
	for i in items.size():
		var c = items[i]
		var label = ""
		if items.size()>1:
			label = ("自身" if is_species(c) else "地块")+source_name(c,attributes)+" "
		parts.append(label+("无读数" if values[i]==null else Links.number(values[i])))
	return "、".join(parts)


static func _changes(result,rules,tiles,local):
	var changes = {}
	for rule in rules:
		var check = evaluate(rule,tiles,local)
		if not check.met: continue
		var key = rule.effect
		changes[key] = changes.get(key,0)+int(rule.amount)
		var trigger = {"rule":rule.duplicate(true)}
		if rule.has("conditions"): trigger.values = check.values
		else: trigger.value = check.values[0]
		result.get_or_add("responses",[]).append(trigger)
	return changes


static func _apply(result,changes,attributes,species):
	for key in changes:
		if BUILTINS.has(key):
			var spec = BUILTINS[key]
			result[key] = clampi(result[key]+changes[key],spec.min,spec.max)
		else:
			var spec = attributes[key]
			var row = result.attributes[key]
			if species:
				row.after_tile = row.value
				row.tile_requested = row.requested
			row.requested += changes[key]
			row.value = clampi(row.value+changes[key],int(spec.min),int(spec.max))


static func apply_to(result,rules,readings,attributes={},prior={}):
	for key in attributes:
		var spec = attributes[key]
		var before = int(prior.get(key,spec.initial) if spec.carry else spec.initial)
		result.get_or_add("attributes",{})[key] = {"name":spec.name,"before":before,"requested":0,"value":before}
	# 混合条件与自身条件同时判断，所有地块条件始终读取同一批地块读数。
	var tile_rules = []
	var local_rules = []
	for rule in rules:
		if uses_species(rule): local_rules.append(rule)
		else: tile_rules.append(rule)
	_apply(result,_changes(result,tile_rules,readings,{}),attributes,false)
	if not local_rules: return
	var local = {}
	for rule in local_rules:
		for c in conditions(rule):
			if not is_species(c): continue
			local[c.field] = result[c.field] if BUILTINS.has(c.field) else result.attributes[c.field].value
	result.species_readings = local
	_apply(result,_changes(result,local_rules,readings,local),attributes,true)
