extends RefCounted
## 需求名 → 真实来源。每次只读地块法则的原始值，不把换算结果写回，也不经其他关联转读。
const Formula = preload("../laws/formula.gd")
const PREFIX = "图_"


static func consumable(f,outputs):
	return f.get("mode")=="存量" and f.name not in outputs.values() and not f.has("input") \
		and not f.get("discrete",false) and not f.get("reset",false)


static func problem(links):
	if not links is Dictionary: return "属性关联应按需求名称保存"
	if not links: return ""
	var identifier = RegEx.create_from_string("^"+Formula.IDENT+"$")
	for target in links:
		var link = links[target]
		if not link is Dictionary or link.size()!=2 or not link.has_all(["source","ratio"]):
			return "每项属性关联需要来源和换算比例"
		for key in [target,link.source]:
			if not key is String or key.length()>12 or not identifier.search(key): return "请检查关联属性名"
		if target==link.source: return target+" 不能关联到自身"
		var n = link.ratio
		if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n<0.000001 or n>1000000:
			return target+" 的换算比例应为 0.000001～1000000"
	var checked = {}
	for target in links:
		var path = {}
		var key = target
		while links.has(key) and not checked.has(key):
			if path.has(key): return "属性关联存在循环 · "+key
			path[key] = true
			key = links[key].source
		checked.merge(path)
	return ""


static func field(fields,key):
	if fields.has(PREFIX+key): return PREFIX+key
	return key if fields.has(key) else ""


# 没有覆盖对象携带该值才返回 null。明确写入的 0（包括耗尽）始终是有效读数。
static func read(laws,t,name):
	if not name: return null
	var total = 0.0
	var count = 0
	for obj in laws.sources[t]:
		var values = laws.pending.state.get(obj,{})
		if values.has(name):
			total += values[name]
			count += 1
	return total/count if count else null


static func number(n):
	return String.num(n,10).trim_suffix(".0")


static func describe(target,value,via):
	if not via: return "%s %s" % [target,number(value)]
	if via.raw==null: return "当地无%s · %s 按 0 评估" % [via.source,target]
	return "%s %s × %s = %s %s" % [via.source,number(via.raw),number(via.ratio),target,number(value)]
