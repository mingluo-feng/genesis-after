extends RefCounted
## 只看宿主身份与端口声明。领域模块把快照投影成匹配行，自己裁决请求。
const Calendar = preload("../tiles/laws/calendar.gd")
const Formula = preload("../tiles/laws/formula.gd")
const FORMAT = "evolution-traits-1"
const LAST_TICK = 100000000


static func _fail(message):
	return {"ok":false, "error":message, "requests":[]}


static func _id(value):
	return value is String and value == value.strip_edges() and not value.is_empty() and value.length() <= 80


static func _shape(row, required, optional=[]):
	if not row is Dictionary or not row.has_all(required): return false
	for key in row:
		if key not in required and key not in optional: return false
	return true


static func in_integer_range(n, low, high):
	return (n is int or n is float) and is_finite(n) and n >= low and n <= high and n == int(n)


static func _rule(r, kind, ports, enabled, unit):
	if not _shape(r, ["port","amount"], ["when","every","unit"]) or not ports.has(r.port):
		return _fail("未知端口或规律字段")
	var port = ports[r.port]
	if kind not in port.hosts: return _fail("宿主无权使用 " + r.port)
	var clock = {"every":r.get("every",1), "unit":r.get("unit","随世界"), "enabled":enabled}
	if not in_integer_range(clock.every,1,999): return _fail("周期须为 1～999 的整数")
	var issue = Calendar.problem(clock,unit)
	if issue: return _fail(issue)
	var refs = port.fields + Calendar.REFS
	var gate = Formula.compile(r.get("when","1"),refs)
	var amount = Formula.compile(r.amount,refs)
	if not gate or not amount: return _fail("公式非法或引用了端口未开放的属性")
	if not gate.any(func(t): return t is Array) and not is_finite(Formula.calc(gate,{})):
		return _fail("常量条件无法计算")
	if not amount.any(func(t): return t is Array):
		if not in_integer_range(Formula.calc(amount,{}),port.low,port.high):
			return _fail("常量作用量非整数或越界")
	return {"ok":true, "gate":gate, "amount":amount, "port":r.port,
		"period":Calendar.period(clock,unit), "low":port.low, "high":port.high}


# 校验全部定义，包括未挂载和停用项。成功后才返回新方案，保留调用方的旧方案。
static func prepare(pack, ports, registry, unit="年"):
	if not _shape(pack,["format","groups","traits","bindings"]) or pack.format != FORMAT \
			or not pack.groups is Dictionary or not pack.traits is Dictionary or not pack.bindings is Array \
			or unit not in Calendar.UNITS:
		return _fail("规则包格式或时间单位无效")
	if pack.groups.size() > 128 or pack.traits.size() > 512 or pack.bindings.size() > 4096:
		return _fail("最多支持 128 个规则群、512 项特性和 4096 条挂载")
	for group in pack.groups:
		if not _id(group) or not pack.groups[group] is bool: return _fail("规则群开关无效")
	var compiled = {}
	for tid in pack.traits:
		var item = pack.traits[tid]
		if not _id(tid) or not _shape(item,["kind","group","rules"],["exclusive","marker"]) \
				or not registry.has(item.kind) or not pack.groups.has(item.group) \
				or not item.rules is Dictionary or not item.get("marker",false) is bool or item.rules.is_empty()!=item.get("marker",false) or item.rules.size() > 16 \
				or (item.has("exclusive") and not _id(item.exclusive)):
			return _fail("特性定义无效 · " + str(tid))
		compiled[tid] = []
		for rid in item.rules:
			if not _id(rid): return _fail("规律编号无效 · " + tid)
			var rule = _rule(item.rules[rid],item.kind,ports,pack.groups[item.group],unit)
			if not rule.ok: return _fail("%s / %s · %s" % [tid,rid,rule.error])
			rule.merge({"trait_id":tid, "rule":rid, "group":item.group})
			compiled[tid].append(rule)
	var index = {}
	var held = {}
	var occupied = {}
	for binding in pack.bindings:
		if not _shape(binding,["kind","id","trait_id"],["start","until"]) or not compiled.has(binding.trait_id):
			return _fail("挂载无效或特性不存在")
		var first = binding.get("start",1)
		var last = binding.get("until",LAST_TICK)
		if not in_integer_range(first,1,LAST_TICK) or not in_integer_range(last,first,LAST_TICK):
			return _fail("挂载有效期须为正整数且结束期不早于开始期 · " + binding.trait_id)
		var item = pack.traits[binding.trait_id]
		if binding.kind != item.kind or not binding.id is String or binding.id.is_empty() or not registry[item.kind].has(binding.id):
			return _fail("宿主不存在或类型不符 · " + binding.trait_id)
		var host = [item.kind,binding.id]
		var slots = occupied.get_or_add(host,{})
		var slot = ["exclusive",item.exclusive] if item.has("exclusive") else ["trait",binding.trait_id]
		slots.get_or_add(slot,[]).append([int(first),int(last),binding.trait_id])
		if not pack.groups[item.group]: continue
		held.get_or_add([item.kind,binding.id,binding.trait_id],[]).append([int(first),int(last)])
		for rule in compiled[binding.trait_id]:
			index.get_or_add([rule.port,host],[]).append(rule.merged({"start":int(first),"until":int(last)}))
	for slots in occupied.values():
		for intervals in slots.values():
			intervals.sort()
			for i in range(1,intervals.size()):
				if intervals[i][0] <= intervals[i-1][1]:
					return _fail("重复或互斥挂载 · %s / %s" % [intervals[i-1][2],intervals[i][2]])
	return {"ok":true, "unit":unit, "index":index, "held":held}


static func _value(code, scope):
	# 地块公式允许缺省属性取零。跨模块读取必须区分缺失与显式零。
	for token in code:
		if token is Array:
			var n = scope.get(token[0],{}).get(token[1])
			if not (n is float or n is int) or not is_finite(n): return NAN
	return Formula.calc(code,scope)


static func collect(plan, tick, rows):
	if not plan.ok: return _fail(plan.error)
	if not in_integer_range(tick,1,LAST_TICK): return _fail("结算期数无效")
	var at = Calendar.date(int(tick),plan.unit)
	var by_source = {}
	for row in rows:
		if not _shape(row,["port","host","target"],["A","B"]) or not row.port is String \
				or not row.host is Array or row.host.size()!=2 or not row.target is Array or row.target.is_empty() \
				or not row.get("A",{}) is Dictionary or not row.get("B",{}) is Dictionary:
			return _fail("候选行缺少宿主、目标或属性")
		var scope = {"A":row.get("A",{}), "B":row.get("B",{}), "T":at}
		for rule in plan.index.get([row.port,row.host],[]):
			if tick < rule.start or tick > rule.until: continue
			if at["累计月"] % rule.period: continue
			var key = JSON.stringify([row.host,rule.trait_id,rule.rule,row.port,row.target])
			var gate = _value(rule.gate,scope)
			if not is_finite(gate): return _fail("条件无法计算 · " + key)
			if gate <= 0: continue
			var n = _value(rule.amount,scope)
			if not in_integer_range(n,rule.low,rule.high): return _fail("作用量非整数或越界 · " + key)
			if by_source.has(key): return _fail("重复请求 · " + key)
			by_source[key] = {"source":key, "time":at.duplicate(), "group":rule.group,
				"host":row.host.duplicate(), "trait_id":rule.trait_id, "rule":rule.rule,
				"port":row.port, "target":row.target.duplicate(), "requested":int(n)}
	var ids = by_source.keys()
	ids.sort()
	return {"ok":true, "requests":ids.map(func(id): return by_source[id])}


# 模板在分布前装配一次。标记走已有的挂载、规则群和互斥校验。
# 返回值只供编译使用，不写入世界级 bindings。具体属性值与规律均由宿主结算。
const TRAIT = "evolution-trait-1"


static func compose(kind, host_id, items, fields):
	var pack = {"format":FORMAT,"groups":{},"traits":{},"bindings":[]}
	var owners = {}
	for field in fields: owners[field] = ""
	var sources = {}
	for item in items:
		if not item is Dictionary or not item.has("format") or item.get("kind")!=kind or not _id(item.get("id")):
			return _fail("特性不适用于此类宿主")
		var id = item.id
		if sources.has(id): return _fail("重复的来源编号 · "+id)
		sources[id] = item
		for section in ["attributes","derived"]:
			if not item.get(section) is Dictionary: return _fail("缺少属性定义 · "+id)
			for field in item[section]:
				if owners.has(field): return _fail("属性重名 · "+str(field))
				owners[field] = id
		if item.format!=TRAIT: continue
		var enabled = item.get("enabled",true)
		if not enabled is bool: return _fail("特性开关无效 · "+id)
		# 同一模板的开关在装配时已确定。共享两组，容纳旧国家模板的 256 项特性。
		var group = "启用" if enabled else "停用"
		pack.groups[group] = enabled
		var marker = {"kind":kind,"group":group,"marker":true,"rules":{}}
		if item.has("exclusive"): marker.exclusive = item.exclusive
		pack.traits[id] = marker
		pack.bindings.append({"kind":kind,"id":host_id,"trait_id":id})
	var plan = prepare(pack,{},{kind:{host_id:true}})
	if not plan.ok: return plan
	var active = {}
	for id in sources:
		var item = sources[id]
		active[id] = item.format!=TRAIT or plan.held.has([kind,host_id,id])
		if not item.get("requires",[]) is Array: return _fail("依赖应为属性名列表")
		var seen = {}
		for field in item.get("requires",[]):
			if not field is String or not owners.has(field) or owners[field]==id or seen.has(field):
				return _fail(id+" · 缺少外部属性或依赖重复 · "+str(field))
			seen[field] = true
	return {"ok":true,"active":active,"owners":owners,"held":plan.held}
