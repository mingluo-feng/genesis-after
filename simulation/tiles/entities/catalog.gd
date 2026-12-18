extends RefCounted
## 仅声明数据，不载入脚本、路径、着色器或图片。数组顺序也是同类争地时的优先次序。
const FORMAT = "tile-entities-1"
const KINDS = ["land","nature","settlement","facility","route"]
const DEFAULTS = [
	{"id":"field","name":"农田","kind":"land","driver":"harvest","limit":600,"pace":70,"retreat":45,"grace":2,
		"when":{"min":{"population":1,"harvest":1}},"effects":{"food_capacity":15},"symbol":"field"},
	{"id":"pasture","name":"牧场","kind":"land","driver":"farmers","limit":200,"pace":25,"retreat":30,"grace":1,
		"when":{"min":{"farmers":15,"soil":20},"max":{"cover":750}},"effects":{"yield_percent":2},"symbol":"pasture"},
	{"id":"grove","name":"自然林","kind":"nature","driver":"cover","limit":1000,"pace":40,"retreat":80,"grace":0,"symbol":"woods"},
	{"id":"village","name":"居民点","kind":"settlement","size":1,"grace":3,"when":{"min":{"population":1}},
		"tiers":[{"name":"村落","min":1},{"name":"集镇","min":150},{"name":"城市","min":350},{"name":"大城","min":700}],"symbol":"settlement"},
	{"id":"granary","name":"谷仓","kind":"facility","size":1,"when":{"requires":["village"],"min":{"population":60}},
		"build":{"workers":3,"materials":2,"years":2,"staff":1,"upkeep":0},"grace":4,"effects":{"food_capacity":40},"symbol":"granary"},
	{"id":"canal","name":"灌渠","kind":"facility","size":2,"when":{"requires":["field"],"min":{"water":30}},
		"build":{"workers":4,"materials":3,"years":2,"staff":1,"upkeep":1},"grace":5,"effects":{"yield_percent":5},"symbol":"irrigation"},
	{"id":"road","name":"陆路","kind":"route","when":{"min":{"road":1}},"effects":{"food_capacity":10},"symbol":"road"}
]
const LIMITS = {"population":10000000,"farmers":10000000,"harvest":100000000,"soil":100,"cover":1000,
	"water":100000,"road":100,"shortage":100000000,"food":100000000,"industry":10000000,"rain":100000}
const EFFECTS = {"food_capacity":10000,"yield_percent":100,"work_percent":100}
const COSTS = {"workers":10000,"materials":10000,"years":100,"staff":10000,"upkeep":10000}
const SHARED = ["id","name","kind","enabled","when","effects","symbol","tags","description","min_zoom"]
const FIELDS = {"land":["driver","limit","pace","retreat","grace"],"nature":["driver","limit","pace","retreat","grace"],
	"settlement":["size","grace","tiers","overlap"],"facility":["size","grace","build","overlap"],"route":[]}


static func defaults():
	return {"format":FORMAT,"name":"田园与城镇","definitions":unfreeze(DEFAULTS)}


# 统一 JSON 数值和字典顺序，保证文件导入、读档与回放得到一致快照。
static func unfreeze(value):
	return JSON.parse_string(JSON.stringify(value))


static func _num(v,lo,hi):
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(v) and v >= lo and v <= hi and v == floor(v)


static func _text(v,limit=40):
	return v is String and not v.strip_edges().is_empty() and v.length() <= limit and not "\n" in v


static func _identifier(v):
	return _text(v) and v.is_valid_ascii_identifier()


static func _numbers(row,limits,negative=false):
	if not row is Dictionary: return false
	for k in row:
		if not limits.has(k) or not _num(row[k],-limits[k] if negative else 0,limits[k]): return false
	return true


static func _strings(values):
	return values is Array and values.size() <= 32 and values.all(func(v): return _text(v))


static func _condition(rule,ids):
	if not rule is Dictionary: return false
	for k in rule:
		var v = rule[k]
		match k:
			"min","max":
				if not _numbers(v,LIMITS): return false
			"terrain","owners":
				if not _strings(v): return false
			"requires","excludes","nearby":
				if not _strings(v) or not ids.has_all(v): return false
			"species":
				if not v is Dictionary or v.size() > 32: return false
				for sid in v:
					if not _text(sid) or not _num(v[sid],1,10000000): return false
			_: return false
	for k in rule.get("min",{}):
		if rule.min[k] > rule.get("max",{}).get(k,LIMITS[k]): return false
	return true


static func problem(pack):
	if not pack is Dictionary or pack.get("format") != FORMAT or not _text(pack.get("name")) \
			or not pack.get("definitions") is Array or pack.size() != 3:
		return "需要包含 format、name 和 definitions 的 tile-entities-1 规则包"
	if pack.definitions.is_empty() or pack.definitions.size() > 48: return "每包可定义 1 至 48 项"
	var ids = {}
	for d in pack.definitions:
		if not d is Dictionary or not _identifier(d.get("id")) or ids.has(d.id):
			return "编号须为不重复的英文标识符，最多 40 字符"
		ids[d.id] = d
	for d in pack.definitions:
		var prefix = d.id+" · "
		if not _text(d.get("name")) or d.get("kind") not in KINDS: return prefix+"请检查名称和类型"
		for key in d:
			if key not in SHARED and key not in FIELDS[d.kind]: return prefix+"不支持字段 "+str(key)
		if not d.get("enabled",true) is bool or not _identifier(d.get("symbol",d.kind)) \
				or not _num(d.get("min_zoom",1),1,5) or not _strings(d.get("tags",[])) \
				or not _text(d.get("description","默认"),240): return prefix+"请检查启用、标签、说明或图符"
		if not _condition(d.get("when",{}),ids): return prefix+"条件无效或引用了不存在的编号"
		if not _numbers(d.get("effects",{}),EFFECTS,true): return prefix+"仅支持产粮上限、产率、劳动效率的整数修正"
		if not _num(d.get("grace",0),0,100) or not _num(d.get("size",1),1,64): return prefix+"宽限年数或占地无效"
		if not _strings(d.get("overlap",[])): return prefix+"共存类型须为数组"
		for other in d.get("overlap",[]):
			if not ids.has(other) or ids[other].kind not in ["land","nature"]: return prefix+"只能指定与已有用地或自然覆盖共存"
		if d.kind in ["land","nature"]:
			if d.get("driver") not in ["harvest","farmers","cover","fixed"] or not _num(d.get("limit"),1,1000) \
					or not _num(d.get("pace"),1,1000) or not _num(d.get("retreat"),1,1000): return prefix+"检查驱动、上限、扩张或退化速度"
		if d.kind == "settlement":
			if not d.get("tiers") is Array or d.tiers.is_empty() or d.tiers.size()>12: return prefix+"请设置 1 至 12 个聚落等级"
			var prior = 0
			for tier in d.tiers:
				if not tier is Dictionary or tier.size()!=2 or not _text(tier.get("name")) or not _num(tier.get("min"),prior+1,10000000):
					return prefix+"聚落人口门槛必须逐级递增"
				prior = int(tier.min)
		if d.kind == "facility":
			if not _numbers(d.get("build"),COSTS) or not d.build.has_all(COSTS.keys()) or d.build.years<1 or d.build.workers<1:
				return prefix+"设施需填写工人、材料、工期、值守和年耗，工人和工期至少为 1"
	if JSON.stringify(pack).to_utf8_buffer().size() > 131072: return "规则包超过 128 KiB"
	return ""


static func matches(d, facts, active, neighbors):
	if not d.get("enabled",true): return false
	var rule = d.get("when",{})
	if rule.has("terrain") and facts.terrain not in rule.terrain: return false
	if rule.has("owners") and facts.owner not in rule.owners: return false
	for k in rule.get("min",{}):
		if facts[k] < rule.min[k]: return false
	for k in rule.get("max",{}):
		if facts[k] > rule.max[k]: return false
	for sid in rule.get("species",{}):
		if facts.people.get(sid,0) < rule.species[sid]: return false
	for id in rule.get("excludes",[]):
		if active.has(id): return false
	return active.has_all(rule.get("requires",[])) and neighbors.has_all(rule.get("nearby",[]))


static func modifiers(d,t):
	var add = {}
	for k in d.get("effects",{}):
		add[k] = int(d.effects[k])
	return {"tile":t,"add":add}
