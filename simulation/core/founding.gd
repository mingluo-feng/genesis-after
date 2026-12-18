extends RefCounted
## 五国试验的地图与建局。模板地的四个劳动单位折成一百名居民。
const Generator = preload("../tiles/world_gen.gd")
const Tiles = preload("../tiles/model.gd")
const Population = preload("../populations/model.gd")
const Scenarios = preload("../populations/scenarios.gd")
const Growth = preload("../growth/model.gd")
const TERRAIN_FILE = "res://simulation/tiles/terrains.json"
const SKILL_FILE = "res://simulation/growth/skills.json"
const WIDTH = 8
const HEIGHT = 5


static func owner_at(x: int, y: int) -> String:
	if x < 3:
		return "tuomatou" if y < 3 else "leviathan"
	if x < 5:
		return "chong"
	return "mingmingming" if y < 3 else "niciyuan"


static func create(options: Dictionary = {}) -> Dictionary:
	var variant = options.get("variant","single")
	var mode = options.get("mode","points")
	var world_seed = int(options.get("seed",20261215))
	if mode not in ["points","activity"] or variant not in ["single","ruling"]:
		return {"ok":false,"error":"未知的开局模式"}
	var pack = Scenarios.preset_pack(variant)
	if pack.is_empty():
		return {"ok":false,"error":"无法读取五国预设"}
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(TERRAIN_FILE))
	var map = Generator.draft(catalog,options.get("enabled",catalog.keys()),world_seed,WIDTH,HEIGHT)
	if not map.ok:
		return map
	var config = map.config
	@warning_ignore("integer_division")
	var unit = maxi(1, int(pack.people_per_point) / 4)
	for terrain in config.land_templates.values():
		terrain.local_people_per_point = roundi(float(pack.people_per_point) * pack.countries.size() / (WIDTH * HEIGHT))
		terrain.habitat = 30 + int(terrain.food_capacity) * 6
		terrain.yield_percent = roundi(terrain.yield_percent * 1.22)
		terrain.food_capacity = int(terrain.food_capacity) * unit
		terrain.development.food_unit = unit
		terrain.development.renew = true
	var skills = options.get("skills")
	if skills == null:
		skills = JSON.parse_string(FileAccess.get_file_as_string(SKILL_FILE))
	if not skills is Dictionary:
		return {"ok":false,"error":"无法读取技能包"}
	var layout = config.state
	layout.reserve_years = 2
	layout.pair_growth_per_1000 = 150
	layout.year = 1
	layout.seed = world_seed
	layout.experiment = {"version":1,"variant":variant,"mode":mode,"vitals":true,
		"auto_migrate":true,"focus":{},"priority":{}}
	var sites = {}
	for y in HEIGHT:
		for x in WIDTH:
			var tid = "%d-%d" % [x,y]
			var tile = layout.tiles[tid]
			tile.owner = owner_at(x,y)
			tile.people = {}
			tile.food = 0
			sites.get_or_add(tile.owner,[]).append(tid)
	for cid in sites:
		var places = sites[cid]
		layout.experiment.priority[cid] = "farm"
		layout.experiment.focus[cid] = pack.countries[cid].policy[2]
		# 每族只分摊一次，余数轮流分给下一块地。
		var offset = 0
		for sid in pack.origins[cid].people:
			var total = int(pack.origins[cid].people[sid])
			for i in places.size():
				var tile = layout.tiles[places[(i + offset) % places.size()]]
				@warning_ignore("integer_division")
				var n = total / places.size() + int(i < total % places.size())
				if n == 0:
					continue
				tile.people[sid] = n
				tile.food += n
				var pair = Growth.Traits.pairing(skills.get("species",{}).get(sid,[]),skills.get("catalog",{}).get("species",{}))
				if pair:
					@warning_ignore("integer_division")
					var males = (n + i % 2) / 2
					tile.get_or_add("mix",{})[sid] = {pair[0]:males,pair[1]:n-males}
			offset = (offset + total) % places.size()
	var created = Population.create_from_packs(layout,[pack])
	if not created.ok:
		return created
	config.state = created.state
	var expanded = Tiles.create(config)
	if not expanded.ok:
		return expanded
	var state = Growth.Traits.attach(expanded.state,skills)
	var check = Growth.prepare(state,{"mode":mode})
	if not check.ok:
		return {"ok":false,"error":check.error}
	for tid in check.tiles:
		for entry in check.tiles[tid].national.values():
			if entry.delta.has("starting_food"):
				state.tiles[tid].food = entry.delta.starting_food
	return {"ok":true,"state":state,"events":created.events}
