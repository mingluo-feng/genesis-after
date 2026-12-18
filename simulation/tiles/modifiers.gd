extends RefCounted
## 只接收本年数值，不解释来源的解锁条件或持续时间。

const FILTERS = ["country", "tile", "terrain", "group"]
const GROUP_RATES = ["work_percent", "need_percent"]
const LAND_RATES = ["food_capacity", "yield_percent"]


static func _key(value) -> bool:
	return (value is String or value is StringName) and not str(value).strip_edges().is_empty()


static func problem(state: Dictionary, table) -> String:
	if not table is Dictionary:
		return "modifiers 需要以来源编号为键的修正表"
	for source in table:
		var rule = table[source]
		if not _key(source) or not rule is Dictionary:
			return "需要非空来源编号和修正字典"
		for key in rule:
			if key != "add" and (key not in FILTERS or not _key(rule[key])):
				return "%s 的筛选条件 %s 无效" % [source, str(key)]
		if rule.has("tile") and not state.tiles.has(rule.tile):
			return "%s 指向未知地块" % source
		if rule.has("country") and not state.countries.has(rule.country):
			return "%s 指向未知国家" % source
		if not rule.get("add") is Dictionary or rule.add.is_empty():
			return "%s 缺少 add 修正值" % source
		for key in rule.add:
			var n = rule.add[key]
			if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or int(n) != n:
				return "%s 的修正值必须是整数" % source
			if key in GROUP_RATES:
				continue
			if rule.has("group") or key not in LAND_RATES:
				return "%s 的修正项 %s 不适用" % [source, str(key)]
	return ""


## 先按地块分桶，避免每块地重复扫描所有地方指令。
static func index_by_tile(table: Dictionary) -> Dictionary:
	var index = {"global":[], "local":{}}
	var sources = table.keys().map(func(key): return str(key))
	sources.sort()
	for source in sources:
		var rule = table[source]
		if rule.has("tile"):
			index.local.get_or_add(rule.tile, []).append(source)
		else:
			index.global.append(source)
	return index


static func resolve(table: Dictionary, index: Dictionary, id: String, tile: Dictionary) -> Dictionary:
	var out = {"sources":{}, "land":{}, "work_percent":{}, "need_percent":{}}
	for source in index.global + index.local.get(id, []):
		var rule = table[source]
		if rule.has("country") and tile.get("owner") != rule.country:
			continue
		if rule.has("terrain") and tile.get("land", {}).get("terrain") != rule.terrain:
			continue
		if rule.has("group") and tile.people.get(rule.group, 0) <= 0:
			continue
		var used = {}
		for key in rule.add:
			var delta = int(rule.add[key])
			if key in GROUP_RATES:
				if key == "work_percent" and not tile.has("land"):
					continue
				for group in tile.people:
					if tile.people[group] > 0 and (not rule.has("group") or group == rule.group):
						out[key][group] = out[key].get(group, 0) + delta
						used[key] = delta
			elif tile.has("land") or key == "yield_percent":
				out.land[key] = out.land.get(key, 0) + delta
				used[key] = delta
		if not used.is_empty():
			var evidence = rule.duplicate(true)
			evidence.add = used
			out.sources[source] = evidence
	return out


static func demand(people: Dictionary, deltas: Dictionary) -> int:
	var hundredths = 0
	for group in people:
		hundredths += int(people[group]) * maxi(0, 100 + deltas.get(group, 0))
	@warning_ignore("integer_division")
	return (hundredths + 99) / 100
