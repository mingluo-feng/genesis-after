extends RefCounted
## 国家词条先读取相同的地块截面，按编号记账，最后统一限制结果。
const Effects = preload("ability_effects.gd")
const Originals = preload("originals.gd")
const Narrative = preload("narrative.gd")
const Conditions = preload("conditions.gd")
const Entity = preload("entity_trait.gd")
const CONDITIONS := Conditions.LOCAL
const FIELDS := ["capacity", "work", "study_yield", "retreat_reduction_pct", "natural_pct", "production_pct"]
const LEVELS := ["tech", "culture", "rule", "housing"]


# 兼容首轮的单技能配置，不给旧局增配新制度。
static func skills(country: Dictionary):
	if country.has("growth_skills"):
		return null if country.has("growth_skill") else country.growth_skills
	var old = country.get("growth_skill", {})
	if not old is Dictionary:
		return null
	if old.is_empty():
		return []
	var effect = old.get("effect")
	var item := {"id":effect, "name":old.get("name"), "stat":old.get("stat")}
	for key in ["scope","owners"]:
		if old.has(key):
			item[key] = old[key]
	match effect:
		"mixed_study":
			item.merge({"when":"mixed", "per_rank":{"study_yield":1}})
		"linked_room":
			item.merge({"when":"linked", "per_rank":{"capacity":1}})
		"dense_room":
			item.merge({"when":"dense", "min_population":old.get("min_population"), "per_rank":{"capacity":1}})
		"alternate_study":
			item.merge({"when":"odd", "per_rank":{"study_yield":1}})
		_:
			return null
	return [item]


static func _number(n, low: int, high: int) -> bool:
	return (n is float or n is int) and n >= low and n <= high and int(n) == n


static func _text(value) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func valid(country: Dictionary) -> bool:
	var list = skills(country)
	if not list is Array:
		return false
	var seen := {}
	for item in list:
		if not item is Dictionary or not _text(item.get("id")) or not _text(item.get("name")):
			return false
		if seen.has(item.id):
			return false
		seen[item.id] = true
		if item.get("effect") == "landless":
			if item.id != "landless" or item.get("family") != "特殊": return false
			for field in item:
				if field not in ["id","scope","family","name","effect","hint"]: return false
			continue
		if item.get("effect") == "entity":
			if not Entity.valid(item): return false
			continue
		if item.get("effect") == "narrative":
			if not Narrative.valid(item):
				return false
			continue
		if item.has("hook"):
			if not Originals.valid(item,false):
				return false
			continue
		if item.get("when") not in CONDITIONS:
			return false
		if not item.has("base") and not item.has("per_rank"):
			return false
		if item.has("per_rank"):
			if item.get("stat") not in LEVELS or not _number(item.get("every",3), 1, 10) or not _number(item.get("max_rank",4), 1, 10):
				return false
		elif item.has("stat") or item.has("every") or item.has("max_rank"):
			return false
		for key in ["base", "per_rank"]:
			if not item.has(key):
				continue
			if not item[key] is Dictionary or item[key].is_empty():
				return false
			for field in item[key]:
				if field not in FIELDS or not _number(item[key][field], -100, 100):
					return false
		match item.when:
			"dense":
				if not _number(item.get("min_population"), 1, 1000000):
					return false
			"sparse":
				if not _number(item.get("max_population"), 1, 1000000):
					return false
			"terrain":
				if not item.get("terrain") is Array or item.terrain.is_empty():
					return false
				for terrain in item.terrain:
					if not _text(terrain):
						return false
	return Conditions.compatible(list)


static func apply(state: Dictionary, tid: String, row: Dictionary) -> void:
	var country: Dictionary = state.countries[state.tiles[tid].owner]
	var programs = state.get("experiment",{}).get("ability_effects",{})
	row.capacity += Effects.value(country,"capacity",programs)
	row.study_yield += Effects.value(country,"study",programs)
	row.retreat_reduction_pct = Effects.value(country,"retreat",programs)
	if row.people == 0:
		return
	var by_id := {}
	for skill in skills(country):
		by_id[skill.id] = skill
	var ids := by_id.keys()
	ids.sort()
	var total := {}
	for id in ids:
		var skill: Dictionary = by_id[id]
		if skill.get("effect") in ["narrative","entity","landless"]:
			continue
		if skill.has("hook"):
			row.national[id] = Originals.local(state,tid,row,skill)
			continue
		var rank := 0
		if skill.has("stat"):
			rank = mini(int(skill.get("max_rank",4)), ceili(float(country[skill.stat]) / skill.get("every",3)))
		var entry := {"skill":skill, "rank":rank, "delta":{}}
		entry.active = Conditions.matches(state, tid, row, skill)
		row.national[id] = entry
		if not entry.active:
			continue
		for field in FIELDS:
			var value := int(skill.get("base", {}).get(field, 0))
			value += rank * int(skill.get("per_rank", {}).get(field, 0))
			if value != 0:
				entry.delta[field] = value
				total[field] = total.get(field, 0) + value
	for field in total:
		var before = row[field]
		var raw = before + total[field]
		match field:
			"study_yield", "capacity":
				row[field] = maxi(1, before + clampi(total[field], -6, 6))
			"work":
				row[field] = maxi(1, before + clampi(total[field], -2, 2))
			"production_pct": row[field] = clampf(raw,0,200) if before is float else clampi(raw,0,200)
			"natural_pct": row[field] = clampi(raw,0,200)
			"retreat_reduction_pct":
				row[field] = clampi(raw, 0, 100 if programs.has("retreat") else 80)
		row.national_totals[field] = {"before":before, "raw":raw, "after":row[field]}
	row.natural_per_1000 = floori(row.natural_per_1000 * row.natural_pct / 100.0)
