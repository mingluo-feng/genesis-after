extends RefCounted
## 按开局定义的区间比较效果。独立年度试验可以在期初调整规则群。
const Rules = preload("rules.gd")


static func _fail(reason):
	return {"ok":false,"error":reason,"events":[]}


static func _key(b):
	return [b.kind,b.id,b.trait_id]


static func _owns(b,tick):
	return tick >= b.get("start",1) and tick <= b.get("until",Rules.LAST_TICK)


static func _active(pack,tick):
	var result = {}
	for b in pack.bindings:
		if _owns(b,tick):
			var group = pack.traits[b.trait_id].group
			result[JSON.stringify(_key(b))] = pack.groups[group]
	return result


# 只比较本期与上期的持有、启停。条件不满足不等于失去特性。
static func _transitions(before,after,tick):
	var previous = _active(before,tick-1)
	var current = _active(after,tick)
	var ids = previous.merged(current).keys()
	ids.sort()
	var events = []
	for key in ids:
		var was = previous.get(key)
		var now = current.get(key)
		if was == now: continue
		var action = "启用" if now else "停用"
		if was == null: action = "获得"
		if now == null: action = "失去"
		events.append({"tick":tick,"binding":JSON.parse_string(key),"action":action,"enabled":now == true})
	return events


static func apply(pack,used,tick,orders):
	if not orders is Array or orders.size() > 4096 or not Rules.in_integer_range(tick,1,Rules.LAST_TICK):
		return _fail("变更列表或期数无效")
	var next = pack.duplicate(true)
	var ledger = used.duplicate()
	var targets = {}
	var sorted = {}
	for o in orders:
		if not o is Dictionary or not Rules._id(o.get("source")) or ledger.has(o.source):
			return _fail("变更缺少来源或事实已结算")
		ledger[o.source] = int(tick)
		if not Rules._shape(o,["op","source","group","enabled"]) or o.op!="group" or not next.groups.has(o.group) or not o.enabled is bool:
			return _fail("规则群变更无效")
		if targets.has(o.group): return _fail("同一期重复操作规则群 · "+o.group)
		targets[o.group] = true
		sorted[o.source] = o
	var ids = sorted.keys()
	ids.sort()
	var receipts = []
	for id in ids:
		var o = sorted[id]
		next.groups[o.group] = o.enabled
		receipts.append(o.duplicate(true))
	return {"ok":true,"pack":next,"used":ledger,"orders":receipts,"events":_transitions(pack,next,tick)}
