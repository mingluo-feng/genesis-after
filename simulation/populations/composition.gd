extends RefCounted
## 群体构成只记录互斥分组的人数，不解释分类的具体含义。
const UNKNOWN = "unrecorded"


static func _name(value) -> bool:
	return (value is String or value is StringName) and value != "" and str(value) == str(value).strip_edges()


static func _number(value) -> bool:
	return (value is float or value is int) and is_finite(value)


static func valid_mix(mix, count: int) -> bool:
	if not mix is Dictionary:
		return false
	var left = count
	for key in mix:
		var n = mix[key]
		if not _name(key) or not _number(n) or n < 0 or n > left or n != int(n):
			return false
		left -= int(n)
	return left == 0


static func tile_problem(tile: Dictionary, path: String) -> String:
	if not tile.get("mix", {}) is Dictionary:
		return path + ".mix 群体构成应为字典"
	for group in tile.get("mix", {}):
		if not tile.people.has(group) or not valid_mix(tile.mix[group], int(tile.people[group])):
			return "%s.mix.%s 分组人数须为非负整数且合计与该族人数一致" % [path, group]
	return ""


static func composition(tile, group) -> Dictionary:
	var count = int(tile.people.get(group, 0))
	var stored = tile.get("mix", {}).get(group)
	if stored == null:
		return {UNKNOWN:count} if count > 0 else {}
	var copy = {}
	for key in stored:
		copy[key] = int(stored[key])
	return copy


## 未指定迁移构成时，按来源地比例取整。固定排序保证字典顺序不影响结果。
static func share(source: Dictionary, count: int, total: int) -> Dictionary:
	var keys = source.keys()
	keys.sort()
	var share = {}
	var left = count
	var remaining = total
	for key in keys:
		var n = int(source[key])
		if n == 0:
			continue
		var take = clampi(roundi(float(left) * n / remaining), maxi(0, left - (remaining - n)), mini(left, n))
		if take:
			share[key] = take
		left -= take
		remaining -= n
	return share


## 出生没有来源，死亡没有去向。无分组资料的旧快照保持原结构。
static func transfer(a, b, order, evidence: Dictionary) -> String:
	var group = order.species
	var count = int(order.count)
	var tracked = (a != null and a.get("mix", {}).has(group)) or (b != null and b.get("mix", {}).has(group))
	if not order.has("mix") and not tracked:
		return ""
	var source = composition(a, group) if a != null else {}
	var target = composition(b, group) if b != null else {}
	var moved
	if order.has("mix"):
		moved = order.mix
		if not valid_mix(moved, count):
			return "分组构成与人数不符"
	elif a == null:
		moved = {UNKNOWN:count}
	else:
		moved = share(source, count, int(a.people[group]))
	for key in moved:
		var n = int(moved[key])
		if a != null:
			if n > source.get(key, 0):
				return "来源地分组人数不足 " + key
			source[key] = source.get(key, 0) - n
		if b != null:
			target[key] = target.get(key, 0) + n
	if a != null:
		a.get_or_add("mix", {})[group] = source
	if b != null:
		b.get_or_add("mix", {})[group] = target
	evidence.mix = moved.duplicate()
	return ""
