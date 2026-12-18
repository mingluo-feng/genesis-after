extends RefCounted
## 五国对照草案。只读原设定，所有示例分配都可以在建国前改写。
const PRESETS = "res://simulation/populations/five_presets.json"


static func population_pack() -> Dictionary:
	return {"species":basic_species(),"countries":{},"origins":{},"people_per_point":100}


static func basic_species() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://simulation/species/species.json")).species


## 按权重分配整数人口。余数大的族群优先补齐，同余数按族号排序。
static func _allocate(shares: Dictionary, total: int, species: Dictionary) -> Dictionary:
	var weight := 0
	for group in shares:
		var n = shares[group]
		if not species.has(group) or not _positive_int(n):
			return {}
		weight += int(n)
	if weight <= 0 or total <= 0:
		return {}
	var people = {}
	var remains = {}
	var left := total
	var groups = shares.keys()
	for group in groups:
		var product = total * int(shares[group])
		@warning_ignore("integer_division")
		people[group] = product / weight
		remains[group] = product % weight
		left -= people[group]
	groups.sort_custom(func(a, b):
		return a < b if remains[a] == remains[b] else remains[a] > remains[b])
	for i in range(left):
		people[groups[i]] += 1
	for group in groups:
		if people[group] == 0:
			people.erase(group)
	return people


static func _positive_int(value) -> bool:
	return (value is int or value is float) and is_finite(value) and value > 0 and value == int(value)


## 只提供定义与初始居民，不指定年份、地块编号、地形、库存或邻接关系。
static func preset_pack(niciyuan_mode: String) -> Dictionary:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(_data_root() + "civilizations.json"))
	var presets = JSON.parse_string(FileAccess.get_file_as_string(PRESETS))
	if not catalog is Dictionary or not catalog.get("initial") is Array or not presets is Dictionary \
			or not presets.get("countries") is Dictionary or not _positive_int(presets.get("people_per_point")):
		return {}
	return _pack(catalog.initial, presets.countries, basic_species(), int(presets.people_per_point), niciyuan_mode)


## 五国连线仅供快速试算。正式地图可直接用 preset_pack 和 create_from_packs。
static func preset_draft(niciyuan_mode: String) -> Dictionary:
	return _linear_draft(preset_pack(niciyuan_mode))


## 保留成长组的旧 18 单位对照接口，旧试验族与新预设隔离。
static func five_draft(niciyuan_mode: String) -> Dictionary:
	var species = basic_species()
	species["group_b"] = {"name":"非人智慧族（试验）"}
	if niciyuan_mode == "ruling":
		species["group_c"] = {"name":"试验族丙", "traits":[]}
	var comparison = {
		"tuomatou":{"government":"港口城邦", "shares":{"human":2, "group_b":1}},
		"leviathan":{"government":"精英制海上联邦", "shares":{"human":1, "group_b":1}},
		"chong":{"government":"牛牛首脑统一", "shares":{"swarm":1}},
		"mingmingming":{"government":"社会结构未知", "shares":{"sign":1}},
		"niciyuan":{"government":"阶层制度", "required_primary":"newt", "variants":{
			"single":{"shares":{"newt":1}},
			"ruling":{"shares":{"newt":2, "group_c":1}}
		}}
	}
	return _linear_draft(_pack(comparison.keys(), comparison, species, 1, niciyuan_mode))


static func _data_root() -> String:
	return "res://data/" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("data/")


static func _pack(roster: Array, presets: Dictionary, species: Dictionary, scale: int, mode: String) -> Dictionary:
	if roster.size() != presets.size():
		return {}
	var countries = {}
	var origins = {}
	for id in roster:
		var entry = presets.get(id)
		if countries.has(id) or not entry is Dictionary:
			return {}
		if entry.has("variants"):
			if not entry.variants is Dictionary or not entry.variants.get(mode) is Dictionary:
				return {}
			entry = entry.merged(entry.variants[mode], true)
		var root = _data_root() + "races/" + id + "/"
		var pack = JSON.parse_string(FileAccess.get_file_as_string(root + "race.json"))
		if not pack is Dictionary or pack.get("id") != id or not pack.get("stats") is Dictionary \
				or not _positive_int(pack.stats.get("pop")) \
				or not entry.get("shares") is Dictionary or not entry.get("government") is String:
			return {}
		var people = _allocate(entry.shares, int(pack.stats.pop) * scale, species)
		if people.is_empty():
			return {}
		var country = pack.stats.duplicate(true)
		country.erase("pop")
		country.merge({"name":pack.name, "crest":id, "pen":id, "government":entry.government,
			"policy":pack.policy, "industries":pack.industries, "color":pack.color,
			"story":FileAccess.get_file_as_string(root + "lore.md").strip_edges()})
		if entry.has("required_primary"):
			country.required_primary = entry.required_primary
		countries[id] = country
		origins[id] = {"name":pack.name + "初始居民", "people":people}
	return {"species":species, "countries":countries, "origins":origins, "people_per_point":scale}


static func _linear_draft(pack: Dictionary) -> Dictionary:
	if pack.is_empty():
		return {}
	var tiles = {}
	var previous := ""
	for id in pack.countries:
		var place = "home_" + id
		tiles[place] = {"owner":id, "people":pack.origins[id].people, "near":[], "food":0, "harvest":0}
		if previous != "":
			tiles[place].near.append(previous)
			tiles[previous].near.append(place)
		previous = place
	return {"year":1, "species":pack.species, "countries":pack.countries, "tiles":tiles,
		"people_per_point":pack.people_per_point}
