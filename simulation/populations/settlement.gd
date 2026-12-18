extends RefCounted
## 地块模块是生死数量的唯一来源。此处把结算凭据转为分组可用的逐族变动。
const PHASES = ["famine_deaths", "natural_deaths", "births"]


static func _fail(error: String) -> Dictionary:
	return {"ok":false, "error":error}


static func _whole(value) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 9007199254740991 and int(value) == value


static func _same_counts(a: Dictionary, b) -> bool:
	if not b is Dictionary or a.size() != b.size():
		return false
	for group in a:
		if not _whole(b.get(group)) or int(a[group]) != int(b[group]):
			return false
	return true


## 调用方应把送入地块结算的同一版快照交回。防止旧快照覆盖已更新的外部字段。
static func _kept(original: Dictionary, settled: Dictionary, changing: Array) -> bool:
	for field in original:
		if field in changing:
			continue
		if not settled.has(field) or typeof(original[field]) != typeof(settled[field]) or original[field] != settled[field]:
			return false
	return true


static func _read(tile, settled, place, entry, changes, harvests) -> String:
	var data = entry.data
	var owner = tile.get("owner") if tile.get("owner") != null else ""
	if data.get("owner") != owner or tile.get("owner") != settled.get("owner"):
		return "地块归属与结算依据不一致"
	if not _whole(settled.get("food")) or not _whole(settled.get("harvest")) \
			or tile.get("food") != data.get("food_before") or settled.food != data.get("food_after") \
			or not _whole(data.get("harvest")):
		return "粮食余额与结算依据不一致"
	# 固定产量地保留基数，临时修正后的收成只存在于本年凭据中。
	if not tile.has("land") and settled.harvest != tile.harvest:
		return "地块固定产量被覆盖"
	if settled.harvest != data.harvest:
		var record = harvests.get(place,{})
		var production = record.get("data",{}).get("production",{})
		if tile.has("land") or record.get("id") not in data.get("sources",[]) or record.get("year") != entry.year \
				or production.get("source") != "fixed" or production.get("base_harvest") != tile.harvest \
				or production.get("harvest") != data.harvest or record.data.get("harvest") != data.harvest:
			return "地块收获与结算依据不一致"
	if not _same_counts(tile.people, data.get("people_before")) or not data.get("by_species") is Dictionary:
		return "缺少逐族依据或期初人口不符"
	if tile.get("mix", {}) != settled.get("mix", {}):
		return "地块分组与期初不一致，不能重复调整"
	if not _kept(tile, settled, ["people", "food", "harvest", "materials", "land_state"]):
		return "地块结算覆盖了期初的其他字段"
	var expected = tile.people.duplicate()
	var groups = expected.keys()
	groups.sort()
	for phase in PHASES:
		var amounts = data.by_species.get(phase)
		if not amounts is Dictionary or amounts.size() != groups.size():
			return phase + " 缺少分族数据"
		var total := 0
		for group in groups:
			if not _whole(amounts.get(group)):
				return phase + " 分族人数无效"
			var n = int(amounts[group])
			if n == 0:
				continue
			var born = phase == "births"
			expected[group] = int(expected[group]) + (n if born else -n)
			if expected[group] < 0:
				return "死亡人数超出当时居民数"
			total += n
			changes.append({"kind":"birth" if born else "death", "tile":place,
				"species":group, "count":n, "source_id":entry.id, "reason":phase})
		if total != data.get(phase):
			return phase + " 合计不符"
	if not _same_counts(expected, data.get("people_after")) or not _same_counts(expected, settled.get("people")):
		return "逐族生死与期末人数不符"
	return ""


static func prepare(state: Dictionary, result: Dictionary) -> Dictionary:
	var settled = result.get("state")
	if result.get("ok", true) != true or result.get("error", "") != "" or not settled is Dictionary or not result.get("events") is Array:
		return _fail("地块结算失败或缺少记录")
	if settled.get("year") != state.year or settled.get("population_seq", 0) != state.get("population_seq", 0):
		return _fail("地块结算年份或人口事件序号不符")
	if settled.get("countries") != state.countries or settled.get("species") != state.species:
		return _fail("地块结算的国家或种族定义与期初不一致")
	if not _kept(state, settled, ["tiles", "countries", "species"]):
		return _fail("地块结算与期初快照不一致，请传入同一版本")
	if not settled.get("tiles") is Dictionary or settled.tiles.size() != state.tiles.size():
		return _fail("地块集合不一致")
	var records = {}
	var harvests = {}
	var seen = {}
	for entry in result.events:
		if entry is Dictionary and entry.get("kind") == "harvest" and entry.get("tiles") is Array and entry.tiles.size() == 1:
			harvests[entry.tiles[0]] = entry
		if not entry is Dictionary or entry.get("kind") != "tile_settlement":
			continue
		if not entry.get("tiles") is Array or entry.tiles.size() != 1 or not entry.get("data") is Dictionary:
			return _fail("地块结算凭据格式错误")
		var place = entry.tiles[0]
		if not state.tiles.has(place) or records.has(place) or entry.get("year") != state.year:
			return _fail("地块凭据重复、未知或年份不符")
		if not entry.get("id") is String or entry.id.is_empty() or seen.has(entry.id):
			return _fail("地块凭据编号缺失或重复")
		records[place] = entry
		seen[entry.id] = true
	var changes = []
	var balances = {}
	var prepared = settled.duplicate(true)
	var places = state.tiles.keys()
	places.sort()
	for place in places:
		var tile = settled.tiles.get(place)
		if not records.has(place) or not tile is Dictionary:
			return _fail(place + " 缺少地块结算凭据")
		var issue = _read(state.tiles[place], tile, place, records[place], changes, harvests)
		if issue != "":
			return _fail(place + " " + issue)
		var data = records[place].data
		var population := 0
		for count in tile.people.values():
			population += int(count)
		if not _whole(data.get("pop_after")) or data.pop_after != population or not _whole(data.get("shortage")) \
				or not _whole(data.get("need")) or not _whole(data.get("consumed")) or data.shortage != data.need - data.consumed:
			return _fail(place + " 期末人数或口粮缺口不符")
		balances[place] = {"population":population, "source_id":records[place].id,
			"balance":int(data.food_after) - maxi(0, int(data.shortage) - int(data.famine_deaths))}
		# 从期初人数与分组重算一次，保留地块模块写入的库存、土地状态及其他扩展字段。
		prepared.tiles[place].people = state.tiles[place].people.duplicate()
		if state.tiles[place].has("mix"):
			prepared.tiles[place].mix = state.tiles[place].mix.duplicate(true)
		else:
			prepared.tiles[place].erase("mix")
	return {"ok":true, "state":prepared, "changes":changes, "balances":balances}
