extends RefCounted
## 模板只在建图时展开。年度修正从快照中的基础值重算，不回写模板。

const BUILT_INS = ["food_capacity", "yield_percent"]
const TERRAIN_FILE = "res://simulation/tiles/terrains.json"


static func _integer(n) -> bool:
	return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(n) and n == int(n)


static func _key(id) -> bool:
	return (id is String or id is StringName) and not str(id).strip_edges().is_empty()


static func problem(land) -> String:
	if not land is Dictionary or not _key(land.get("terrain")):
		return "land.terrain 需要非空的地形编号"
	for key in BUILT_INS:
		var n = land.get(key, 100 if key == "yield_percent" else null)
		if not _integer(n) or n < 0:
			return "land.%s 需要非负整数" % key
	var attributes = land.get("attributes", {})
	if not attributes is Dictionary:
		return "land.attributes 需要属性表"
	for key in attributes:
		if not _key(key) or key in BUILT_INS or not _integer(attributes[key]):
			return "land.attributes.%s 需要独立的属性名和整数值" % str(key)
	return ""


static func effects_problem(effects) -> String:
	if not effects is Dictionary:
		return "effects_by_group 需要群体影响表"
	for group in effects:
		if not _key(group) or not effects[group] is Dictionary:
			return "effects_by_group 需要群体编号和属性修正表"
		for key in effects[group]:
			if not _key(key) or not _integer(effects[group][key]):
				return "effects_by_group.%s.%s 需要属性名和整数修正值" % [group, str(key)]
	return ""


static func expand(config: Dictionary) -> Dictionary:
	var templates = config.get("land_templates", {})
	if not templates is Dictionary or not config.get("options", {}) is Dictionary:
		return {"ok":false, "error":"land_templates 和 options 必须为字典"}
	for key in templates:
		if not _key(key):
			return {"ok":false, "error":"地块模板编号不能为空"}
		var issue = problem(templates[key])
		if issue != "":
			return {"ok":false, "error":"land_templates.%s 的 %s" % [key, issue]}
	if not config.get("state") is Dictionary or not config.state.get("tiles") is Dictionary:
		return {"ok":false, "error":"需要 state.tiles 地块表"}
	var state = config.state.duplicate(true)
	var infer_owners = not state.has("countries")
	var infer_groups = not state.has("species")
	state.merge({"year":1, "countries":{}, "species":{}})
	for id in state.tiles:
		var tile = state.tiles[id]
		if not _key(id) or not tile is Dictionary:
			return {"ok":false, "error":"需要非空地块编号和地块资料"}
		tile.merge({"food":0, "near":[], "people":{}})
		var owner = tile.get("owner")
		if infer_owners and _key(owner):
			state.countries[owner] = {}
		if infer_groups and tile.people is Dictionary:
			for group in tile.people:
				if _key(group):
					state.species[group] = {}
		if not tile.has("land_template"):
			continue
		var key = tile.land_template
		if not _key(key) or not templates.has(key):
			return {"ok":false, "error":"地块 %s 找不到模板 %s" % [id, str(key)]}
		var local = tile.get("land", {})
		if not local is Dictionary or not local.get("attributes", {}) is Dictionary:
			return {"ok":false, "error":"地块 %s 的 land 和 attributes 需要字典" % id}
		var land = templates[key].duplicate(true)
		var attrs = land.get("attributes", {})
		land.merge(local, true)
		if land.has("attributes"):
			attrs.merge(local.get("attributes", {}), true)
			land.attributes = attrs
		tile.land = land
	return {"ok":true, "state":state, "options":config.get("options", {}).duplicate(true)}


static func evaluate(land: Dictionary, people: Dictionary, effects: Dictionary, deltas: Dictionary = {}) -> Dictionary:
	var base = {}
	for key in land.get("attributes", {}):
		base[str(key)] = land.attributes[key]
	base["food_capacity"] = land.food_capacity
	base["yield_percent"] = land.get("yield_percent", 100)
	var keys = base.keys()
	keys.sort()
	var groups = people.keys()
	groups.sort()
	var result = {}
	for key in keys:
		var value = int(base[key])
		var contributions = {}
		for group in groups:
			var rate = int(effects.get(group, {}).get(key, 0))
			var count = int(people[group])
			if rate == 0 or count == 0:
				continue
			contributions[group] = {"count":count, "per_person":rate, "delta":count * rate}
			value += count * rate
		value += deltas.get(key, 0)
		result[key] = {"base":int(base[key]), "by_group":contributions,
			"value":maxi(0, value) if key in BUILT_INS else value}
		if deltas.has(key):
			result[key].modifier_delta = deltas[key]
	return result
