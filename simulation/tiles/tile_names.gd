extends RefCounted
## 只在开局按地区编号依次取名。沿用地图键做模拟，显示名随开局封存。
const Words = preload("res://map/landmark_rules.gd")
const Geo = preload("res://map/geography.gd")
const LAST = {
	"coast":"湾港浦岬滩屿潮洲","ocean":"洋渊海潮涡溟","lake":"湖泽泊潭池淀",
	"valley":"谷川溪渡津涧","forest":"林苑森野谷麓","plain":"原野丘川洲田陵畴",
	"ridge":"岭峰崖岗山关岩岳","marsh":"泽滩洼浦沼汀"
}


static func defaults(kind):
	return {"first":Geo.FIRST,"last":LAST.get(kind,Geo.LAST),"pattern":"{甲}{乙}",
		"condition":{},"retry":true}


static func problem(rule,fields):
	if not rule is Dictionary: return "命名方案无效"
	if rule.is_empty(): return ""
	if rule.size()!=5 or not rule.get("retry") is bool or not rule.get("condition") is Dictionary:
		return "请检查命名方案和重名处理"
	var issue = Words.pattern_problem(rule)
	if issue: return issue
	var c = rule.condition
	if c:
		if c.size()!=4 or c.get("field") not in fields or c.get("op") not in Words.OPS:
			return "请检查条件引用的环境或属性"
		var maximum = 100 if c.field.begins_with("环境·") else 1000000
		if not Words._number(c.get("threshold"),0,maximum): return "请检查条件阈值"
		if "{甲}" not in rule.pattern: return "条件词库需要在格式中使用 {甲}"
		issue = Words.pattern_problem(rule.merged({"first":c.get("first")},true))
		if issue: return "条件词库 · "+issue
	for value in [rule.first,rule.last,rule.pattern,c.get("first","")]:
		if value!=value.strip_edges() or "〔" in value or "〕" in value or "←" in value:
			return "首尾不能留空，不能使用史料引用符号"
	return ""


static func matches(c,env,attributes):
	if not c: return false
	var value = env.get(c.field.trim_prefix("环境·")) if c.field.begins_with("环境·") else attributes.get(c.field)
	if value==null: return false
	match c.op:
		"<": return value<c.threshold
		"<=": return value<=c.threshold
		">": return value>c.threshold
		">=": return value>=c.threshold
	return value==c.threshold


static func pick(seed_text,id,rule,env,attributes,used):
	var bank = rule.condition.first if matches(rule.condition,env,attributes) else rule.first
	var a = Words.words(bank) if "{甲}" in rule.pattern else [""]
	var b = Words.words(rule.last) if "{乙}" in rule.pattern else [""]
	var start = (seed_text+"/tile-name/"+str(id)).hash()
	var label = ""
	for offset in (a.size()*b.size() if rule.retry else 1):
		var n = start+offset
		label = rule.pattern.replace("{甲}",a[n%a.size()]).replace("{乙}",b[(n/a.size())%b.size()])
		if not used.has(label): break
	return Words.reserve(label,used)


static func generate(map,overrides):
	var used = {}
	var pending = {}
	var names = {}
	for id in range(1,map.regions.size()):
		var t = map.regions[id].name
		var d = map.Types.definition(map,t)
		if d.has("naming"): pending[t] = d
		else: used[t] = true
	for t in pending:
		var d = pending[t]
		var rule = d.naming
		if not rule:
			if d.has("params"): rule = defaults("").merged({"last":d.params.suffix},true)
			else: rule = defaults(d.get("foundation",{}).get("id",map.Types.Bases.kind(map,t)))
		var attributes = d.attributes.duplicate()
		for key in attributes:
			attributes[key] = overrides.get(key,{}).get(t,attributes[key])
		var env = map.cells.get(t,{}).get("environment",{})
		names[t] = pick(map.key,map.index[t],rule,env,attributes,used)
	return names


static func valid_names(names,land):
	if not names is Dictionary or names.size()>land.size(): return false
	var used = {}
	for t in land:
		var label = names.get(t,t)
		if not label is String or used.has(label) or not label.strip_edges() or label!=label.strip_escapes(): return false
		if names.has(t) and label.length()>15: return false
		used[label] = true
	return land.has_all(names.keys())
