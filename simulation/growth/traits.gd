extends RefCounted
## 可选词条包。仅建局时按编号装配，结算只认效果种类和参数。

const SPECIES := ["mixed_study", "terrain_work", "terrain_room", "pioneer",
	"pairing", "cluster", "no_food", "bodiless", "adapt"]
const Conditions = preload("conditions.gd")
const Entity = preload("entity_trait.gd")
const National = preload("national.gd")
const Narrative = preload("narrative.gd")


# 性质独立于适用范围、成长方式和收益。自建词条沿用同一判断。
static func nature(skill: Dictionary) -> String:
	var effect = skill.get("effect")
	var hook = skill.get("hook")
	if effect == "entity": return "实体特性"
	if effect == "landless": return "规则改写"
	if effect == "narrative":
		return "叙事"
	if effect in ["pairing","no_food","bodiless"] or hook in ["stock","demand"]:
		return "规则改写"
	if hook != null:
		return "事件响应"
	if skill.get("when") == "always" or effect == "cluster":
		return "常驻修正"
	return "条件修正"


# 同一技能可被多个对象选取。特殊技能的适用名单由内容包声明。
static func allowed(item: Dictionary, owner: String) -> bool:
	match item.get("scope", "common"):
		"common":
			return not item.has("owners")
		"special":
			return item.get("owners") is Array and owner in item.owners
	return false


static func available(pack: Dictionary, table: String, owner: String) -> Array:
	var ids := []
	var library: Dictionary = pack.get("catalog", {}).get(table, {})
	for id in library:
		if library[id] is Dictionary and allowed(library[id], owner):
			ids.append(id)
	ids.sort()
	return ids


static func _resolve(pack: Dictionary, table: String, selection: Array) -> Array:
	var library: Dictionary = pack.get("catalog", {}).get(table, {})
	var items := []
	for ref in selection:
		if ref is String:
			# 未解析的编号留给 run 整批拒绝，不隐藏缺失配置。
			if not library.get(ref) is Dictionary:
				items.append(ref)
				continue
			var definition: Dictionary = library[ref].duplicate(true)
			definition.id = ref
			items.append(definition)
		elif ref is Dictionary:
			items.append(ref.duplicate(true))
		else:
			items.append(ref)
	return items


# 建局的技能可能是目录编号，也可能是已展开的定义。
static func pairing(items,catalog={}):
	for item in items:
		var skill = item if item is Dictionary else catalog.get(item,{})
		if skill.get("effect")=="pairing" and skill.get("groups",[]).size()==2:
			return skill.groups
	return []


static func attach(state: Dictionary, pack: Dictionary) -> Dictionary:
	var copy := state.duplicate(true)
	for table in ["species", "countries"]:
		for id in pack.get(table, {}):
			if not copy[table].has(id):
				continue
			var target: Dictionary = copy[table][id]
			if target.has("growth_skill") or target.has("growth_skills"):
				continue
			if table == "countries" and not state.has("growth"):
				var initial = pack.get("initial_stats", {}).get(id, {})
				for stat in National.LEVELS:
					if not target.has(stat) and initial.has(stat):
						target[stat] = initial[stat]
			var value = pack[table][id]
			if value is Array:
				target.growth_skills = _resolve(pack, table, value)
			else:
				target.growth_skill = value.duplicate(true) if value is Dictionary else value
	return copy


static func _positive(n) -> bool:
	return (n is int or n is float) and n >= 1 and n <= 1000000 and n == int(n)


static func valid_species(group: Dictionary, sid: String) -> bool:
	if not group.has("growth_skills"):
		var legacy = group.get("growth_skill", {})
		return legacy is Dictionary and legacy.get("effect") != "narrative" and allowed(legacy, sid) and _valid_effect(legacy)
	if group.has("growth_skill") or not group.growth_skills is Array:
		return false
	var seen := {}
	var unique := {}
	for skill in group.growth_skills:
		if not skill is Dictionary or not skill.get("id") is String or skill.id.strip_edges().is_empty():
			return false
		if seen.has(skill.id) or not allowed(skill, sid) or not _valid_effect(skill):
			return false
		seen[skill.id] = true
		if skill.effect in ["no_food", "pairing"]:
			if unique.has(skill.effect):
				return false
			unique[skill.effect] = true
	return Conditions.compatible(group.growth_skills)


static func species_skills(group: Dictionary) -> Dictionary:
	var old: Dictionary = group.get("growth_skill", {})
	if not old.is_empty():
		return {old.get("id", "legacy"):old}
	var by_id := {}
	for item in group.get("growth_skills", []):
		by_id[item.id] = item
	var ids := by_id.keys()
	ids.sort()
	var ordered := {}
	for id in ids:
		ordered[id] = by_id[id]
	return ordered


static func _valid_effect(skill) -> bool:
	if not skill is Dictionary:
		return false
	if skill.is_empty():
		return true
	if skill.has("hook"):
		return National.Originals.valid(skill,true)
	var effect = skill.get("effect")
	if not skill.get("name") is String or skill.name.is_empty():
		return false
	if effect == "narrative":
		return Narrative.valid(skill)
	if effect not in SPECIES or not _positive(skill.get("points")) or skill.points > 3:
		return false
	match effect:
		"adapt":
			if skill.get("when") not in Conditions.LOCAL + Conditions.GROUP:
				return false
			if not skill.get("base") is Dictionary or skill.base.is_empty():
				return false
			for key in skill.base:
				if key not in ["ration_pct","natural_pct","work_pct","capacity","work","study_yield"]:
					return false
				var value = skill.base[key]
				if not (value is int or value is float) or value != int(value) or abs(value) > 100:
					return false
			if skill.base.has("work_pct") and skill.when not in ["always","terrain"]:
				return false
			if skill.when == "terrain":
				return skill.get("terrain") is Array and not skill.terrain.is_empty()
			if skill.when == "dense":
				return _positive(skill.get("min_population"))
			if skill.when == "sparse":
				return _positive(skill.get("max_population"))
		"no_food","bodiless":
			return skill.points == 1
		"terrain_work", "terrain_room":
			if not skill.get("terrain") is Array or skill.terrain.is_empty():
				return false
			for terrain in skill.terrain:
				if not terrain is String or terrain.is_empty() or skill.terrain.count(terrain) > 1:
					return false
		"pairing":
			var keys = skill.get("groups")
			return keys is Array and keys.size() == 2 and keys[0] is String and keys[1] is String and keys[0] != keys[1]
		"pioneer":
			return _positive(skill.get("max_population"))
		"cluster":
			return _positive(skill.get("per"))
	return true


# 传给地块模块的绝对效率表。同一地形、同一族只设一次。
static func terrain_options(state: Dictionary) -> Dictionary:
	var rates := {}
	var tags = {}
	for tile in state.tiles.values():
		if tile.has("land"):
			rates[tile.land.terrain] = {}
			tags[tile.land.terrain] = tile.land.get("skills",[tile.land.terrain])
	for group in state.species.values():
		for skill in species_skills(group).values():
			for terrain in skill.get("terrain", []):
				rates[terrain] = {}
	for sid in state.species:
		var skills := species_skills(state.species[sid])
		for terrain in rates:
			var rate := 100
			for item in skills.values():
				if item.effect == "terrain_work" and tags.get(terrain,[terrain]).any(func(key):return key in item.terrain):
					rate += 25 * int(item.points)
				if item.effect == "adapt" and (item.when == "always" or tags.get(terrain,[terrain]).any(func(key):return key in item.get("terrain",[]))):
					rate += int(item.base.get("work_pct",0)) * int(item.points)
			rates[terrain][sid] = clampi(rate, 0, 200)
	return {"work_by_terrain":rates}


# 每条记录保留该族自身的贡献，混居时仍可逐族追溯。
static func _apply_species(row: Dictionary, group: Dictionary, skill: Dictionary, terrain, mix: Dictionary, active: bool) -> Dictionary:
	var p := int(skill.points)
	var delta := {}
	match skill.effect:
		"original":
			if skill.hook == "learn":
				row.learning[skill.id] = int(skill.value)
				delta.experience_bonus = int(skill.value)
		"adapt":
			if active:
				for field in skill.base:
					delta[field] = int(skill.base[field]) * p
		"mixed_study":
			if row.groups.size() >= 2:
				delta.study_yield = p
		"terrain_work":
			if terrain.any(func(key):return key in skill.terrain):
				delta.work_pct = 25 * p
		"terrain_room":
			if terrain.any(func(key):return key in skill.terrain):
				delta.capacity = mini(ceili(float(group.count) / row.people_per_point), p)
		"pioneer":
			if row.people <= skill.max_population * row.people_per_point:
				delta.work = p
		"cluster":
			var room := mini(3, floori(float(group.count) / (skill.per * row.people_per_point)) * p)
			if room > 0:
				delta.capacity = room
		"no_food":
			delta.food_need = -int(group.count)
		"pairing":
			var a := int(mix.get(skill.groups[0], 0))
			var b := int(mix.get(skill.groups[1], 0))
			group.mix = mix
			group.unknown = group.count - a - b
			group.pairs = mini(a, b)
			delta.natural_per_1000 = row.pair_growth_per_1000 * group.pairs * p - group.natural_per_1000
	for key in delta:
		if key in ["work_pct","food_need","natural_per_1000","natural_pct","ration_pct"]:
			group[key] += delta[key]
		else:
			row[key] += delta[key]
	return {"skill":skill, "active":not delta.is_empty(), "delta":delta}


static func project(state: Dictionary, tid: String) -> Dictionary:
	var tile: Dictionary = state.tiles[tid]
	var country: Dictionary = state.countries.get(tile.get("owner"), {})
	var land = tile.get("land",{})
	var terrain = land.get("skills",[land.get("terrain","")])
	var row := {"people_per_point":int(state.get("people_per_point",1)), "people":0, "groups":{}, "food_need":0, "natural_per_1000":0,
		"national":{}, "national_totals":{}, "learning":{}, "experience_bonus":0, "production_pct":100, "natural_pct":100,
		"capacity":5, "study_yield":1, "retreat_reduction_pct":0, "work":0}
	var ids: Array = tile.people.keys()
	row.pair_growth_per_1000 = int(state.get("pair_growth_per_1000",100))
	row.people_per_point = int(tile.get("land",{}).get("local_people_per_point",row.people_per_point))
	ids.sort()
	for sid in ids:
		var n := int(tile.people[sid])
		if n > 0:
			row.people += n
			row.groups[sid] = {"count":n, "food_need":n, "natural_per_1000":100*n,
				"work_pct":100, "natural_pct":100, "ration_pct":100}
	row.work = ceili(row.people / (4.0 * row.people_per_point))
	for sid in row.groups:
		var group: Dictionary = row.groups[sid]
		var skills := species_skills(state.species[sid])
		group.skills = {}
		for id in skills:
			if skills[id].effect == "narrative":
				continue
			var active: bool = skills[id].effect != "adapt" or Conditions.matches(state, tid, row, skills[id], sid)
			group.skills[id] = _apply_species(row, group, skills[id], terrain, tile.get("mix", {}).get(sid, {}), active)
		for field in ["natural_pct","ration_pct","work_pct"]:
			group[field] = clampi(group[field],0,200)
		group.natural_per_1000 = floori(group.natural_per_1000 * group.natural_pct / 100.0)
		group.need_pct = 0 if group.food_need == 0 else group.ration_pct
		if state.species[sid].has("growth_skill"):
			group.skill = state.species[sid].growth_skill
		row.natural_per_1000 += group.natural_per_1000
	National.Originals.rations(row, int(state.get("experiment",{}).get("ration",100))-100)
	row.work = maxi(0, row.work)
	if not row.learning.is_empty():
		row.experience_bonus = row.learning.values().max()
	if not country.is_empty() and not country.has("fallen_year"):
		National.apply(state, tid, row)
	row.capacity_points = maxi(1, row.capacity)
	row.capacity = row.capacity_points * row.people_per_point
	if tile.get("land",{}).has("habitat"):
		row.capacity = int(tile.land.habitat) + row.capacity_points * 4
	row.study_yield = maxi(1, row.study_yield)
	row.room = maxi(0, row.capacity - row.people)
	row.birth_slots = mini(row.room, ceili(row.natural_per_1000 / 1000.0))
	return row


# 只导出当年净增量。产粮上限与人口承载量是不同的量。
static func modifiers(result: Dictionary) -> Dictionary:
	var rules := {}
	for tid in result.tiles:
		var tile: Dictionary = result.state.tiles[tid]
		var row: Dictionary = result.tiles[tid]
		var prefix := "growth/" + str(tid).uri_encode() + "/"
		for sid in row.groups:
			var group: Dictionary = row.groups[sid]
			var add := {}
			if group.need_pct != 100:
				add.need_percent = int(group.need_pct) - 100
			if tile.has("land") and group.work_pct != 100:
				add.work_percent = int(group.work_pct) - 100
			if not add.is_empty():
				rules[prefix + "group/" + str(sid).uri_encode()] = {"tile":tid, "group":sid, "add":add}
		var base := int(tile.get("land", {}).get("yield_percent", 100))
		var delta := floori(base * row.production_pct / 100.0) - base
		if delta != 0:
			rules[prefix + "country"] = {"tile":tid, "country":tile.owner, "add":{"yield_percent":delta}}
	return rules


# 只用地块模块试算产量。内核的土地基础值与本组效果始终分开保存。
static func harvest_trial(growth: Dictionary, tile_model) -> Dictionary:
	if not growth.ok:
		return {"ok":false, "error":growth.error}
	var result: Dictionary = tile_model.preview(growth.state, {"modifiers":modifiers(growth)})
	if result.has("error"):
		return {"ok":false, "error":result.error}
	var yields := {}
	for tid in result.tiles:
		yields[tid] = result.tiles[tid].harvest
	return {"ok":true, "harvest":yields}
