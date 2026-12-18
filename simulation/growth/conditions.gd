extends RefCounted
## 静态条件只看本次地块截面。邻地须双向可达，不受人口表顺序影响。
const LOCAL := ["always","mixed","mono","dense","sparse","odd","even","terrain",
	"lean","stocked","road","tired","linked","isolated","border"]
const GROUP := ["few","many","near_kin","far_kin"]


static func compatible(items: Array) -> bool:
	var seen := {}
	for item in items:
		for field in ["hook","exclusive"]:
			if not item.has(field):
				continue
			var key = item[field]
			if not key is String or key.is_empty() or seen.has(field + "/" + key):
				return false
			seen[field + "/" + key] = true
	return true


static func _neighbor(state: Dictionary, tid: String, kind: String, sid: String) -> bool:
	var tile: Dictionary = state.tiles[tid]
	for other in tile.get("near", []):
		if other == tid or not state.tiles.has(other):
			continue
		var neighbor: Dictionary = state.tiles[other]
		if not tid in neighbor.get("near", []):
			continue
		if kind in ["near_kin","far_kin"]:
			if neighbor.people.get(sid,0) > 0:
				return true
			continue
		if not neighbor.get("owner") or not tile.get("owner"):
			continue
		if (kind == "border") != (tile.owner != neighbor.owner):
			continue
		for n in neighbor.people.values():
			if n > 0:
				return true
	return false


static func matches(state: Dictionary, tid: String, row: Dictionary, skill: Dictionary, sid := "") -> bool:
	var tile: Dictionary = state.tiles[tid]
	match skill.when:
		"always": return true
		"mixed": return row.groups.size() >= 2
		"mono": return row.groups.size() == 1
		"few": return row.groups[sid].count * 2 < row.people
		"many": return row.groups[sid].count * 2 > row.people
		"dense": return row.people >= skill.min_population * row.people_per_point
		"sparse": return row.people <= skill.max_population * row.people_per_point
		"odd", "even": return int(state.year) % 2 == int(skill.when == "odd")
		"terrain":
			var land = tile.get("land",{})
			return land.get("skills",[land.get("terrain","")]).any(func(tag):return tag in skill.terrain)
		"lean": return tile.has("food") and tile.food < row.people
		"stocked": return tile.has("food") and tile.food >= row.people
		"road": return tile.get("land_state", {}).get("road",0) > 0
		"tired": return tile.get("land_state", {}).get("soil",100) < 100
		"linked","isolated","border","near_kin","far_kin":
			var present := _neighbor(state, tid, skill.when, sid)
			return not present if skill.when in ["isolated","far_kin"] else present
	return false
