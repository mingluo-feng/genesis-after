extends RefCounted
## 国家约束与流民去向。判断只读地块和建国定义，不生成国家或个人。


static func failure(country: Dictionary, row: Dictionary) -> Dictionary:
	if country.has("fallen_year") or country.get("standby", false):
		return {}
	if row.total == 0:
		return {"reason":"zero_population", "population":0}
	if not country.has("required_primary"):
		return {}
	var primary = country.required_primary
	var n = int(row.people.get(primary, 0))
	var other = 0
	for group in row.people:
		if group != primary:
			other = maxi(other, row.people[group])
	if n > other:
		return {}
	return {"reason":"lost_primary", "population":row.total, "people":row.people.duplicate(),
		"required_primary":primary, "primary_count":n, "largest_other":other}


## 只经过无主地。按距离逐层找接收地，同距离优先有余粮者，再按地块编号。
static func route(state: Dictionary, start: String, group: String) -> Array:
	var parents = {start:""}
	var frontier = [start]
	while not frontier.is_empty():
		var upcoming = []
		var best := ""
		var best_food := 0
		for place in frontier:
			var near = state.tiles[place].get("near", []).duplicate()
			near.sort()
			for dest in near:
				if parents.has(dest) or not state.tiles.has(dest):
					continue
				var tile = state.tiles[dest]
				if place not in tile.get("near", []):
					continue
				parents[dest] = place
				if not tile.get("owner"):
					upcoming.append(dest)
					continue
				if tile.has("deep_allowed") and not tile.deep_allowed.has(group): continue
				var food = tile.get("food", 0)
				var stock = int(food) if food is int or food is float else 0
				if best == "" or stock > best_food or (stock == best_food and dest < best):
					best = dest
					best_food = stock
		if best != "":
			var path = []
			while best != "":
				path.push_front(best)
				best = parents[best]
			return path
		frontier = upcoming
	return []
