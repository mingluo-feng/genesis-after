extends SceneTree
## 接入前双跑。共用成长结算结果，独立重建给地方经济的请求，禁止两张表合并。
const World = preload("res://simulation/core/world.gd")
const Bridge = preload("growth_bridge.gd")
const Growth = World.Growth
const Tiles = World.Tiles
var coverage = {"districts":0,"mixed":0,"unowned":0,"capacity":0,"reserved":0,"exempt":0}
var terrain = {}


func _compare(state, policy, local):
	var before = state.duplicate(true)
	var g = Growth.prepare(state,policy)
	assert(g.ok,str(g.get("error","")))
	var projected = Bridge.project(g.state,g.tiles,g.events)
	assert(projected.ok,str(projected.get("error","")))
	var reserved = {}
	for tid in g.jobs: reserved[tid] = g.jobs[tid].size()
	assert(projected.reserved_workers == reserved and projected.modifiers == g.modifiers)
	var old = local.merged({"modifiers":g.modifiers,"reserved_workers":reserved})
	var current = local.merged({"modifiers":projected.modifiers,"reserved_workers":projected.reserved_workers})
	var prior = Tiles.economy(g.state,old)
	var view = Tiles.preview(g.state,current)
	var candidate = Tiles.economy(g.state,current)
	assert(prior.ok and view.ok and candidate.ok)
	assert(prior == candidate and state == before)
	var w = candidate.world
	assert(w.food_before + w.harvest == w.food_after + w.consumed + w.loss)
	assert(w.sent == w.received + w.loss and w.need == w.consumed + w.shortage)
	assert(w.materials_before == w.materials_after + w.materials_used)
	assert(w.pop_after == w.pop_before and w.pop_before == g.world.people)
	for tid in candidate.tiles:
		var e = candidate.tiles[tid]
		var crop = e.production
		var preview = view.tiles[tid]
		assert(crop == preview.production and e.harvest == preview.harvest)
		assert(e.need == preview.need and e.need == g.tiles[tid].food_need)
		assert(e.consumed + e.shortage == e.need)
		assert(crop.get("reserved_workers",0) + e.development.farmers + e.development.workers == e.pop_before)
		assert(e.harvest <= mini(crop.potential,crop.food_capacity))
		terrain[crop.terrain] = true
		coverage.districts += 1
		coverage.mixed += int(g.tiles[tid].groups.size() > 1)
		coverage.unowned += int(not e.owner)
		coverage.capacity += int(crop.potential > crop.food_capacity and e.harvest == crop.food_capacity)
		coverage.reserved += crop.get("reserved_workers",0)
		coverage.exempt += int(e.pop_before > 0 and e.need == 0)
	return candidate


func _controlled():
	var skills = JSON.parse_string(FileAccess.get_file_as_string(World.Founding.SKILL_FILE))
	skills.species.human = ["farming","thrift"]
	skills.species.elf = []
	skills.countries.tuomatou = ["port"]
	var built = World.create({"enabled":["plain"],"mode":"activity","skills":skills})
	assert(built.ok)
	var state = built.state
	state.erase("reserve_years")
	state.tiles["0-0"].people = {"human":6,"elf":2}
	state.tiles["1-0"].people = {"human":6,"elf":2}
	state.tiles["1-0"].owner = ""
	state.tiles["2-0"].people = {"human":200}
	state.tiles["0-1"].people = {}
	var orders = [{"country":"tuomatou","tile":"0-0","action":"study"},
		{"country":"tuomatou","tile":"0-0","action":"rule"}]
	var policy = {"mode":"activity","orders":orders}
	var plan = {"projects":{"0-0":{"road":1}},"transport":false}
	var out = _compare(state,policy,plan)
	assert(out.ok)
	var mixed = out.tiles["0-0"]
	assert(mixed.need == 7 and mixed.production.reserved_workers == 2)
	assert(mixed.development.workers == 1 and mixed.development.farmers == 5)
	assert(mixed.production.labor == 950 and mixed.production.farm_labor == 593)
	assert(mixed.production.yield_percent == 201 and mixed.harvest == 11)
	assert(out.tiles["1-0"].need == 7 and out.tiles["1-0"].harvest == 17)
	assert(out.tiles["2-0"].production.potential == 457 and out.tiles["2-0"].harvest == 225)
	assert(out.tiles["2-0"].need == 150)
	assert(out.tiles["0-1"].harvest == 0 and out.tiles["0-1"].need == 0)
	var without = state.duplicate(true)
	without.countries.tuomatou.growth_skills = []
	var refused = Growth.prepare(without,policy)
	assert(not refused.ok and refused.error == "no_work")
	print("CONTROL PASS | mixed 11/7, unowned 17/7, cap 457 -> 225, empty 0/0")
	return true


func _run_world(mode,seed_value):
	var built = World.create({"seed":seed_value,"mode":mode,"variant":"ruling"})
	assert(built.ok)
	var state = built.state
	for year in 3:
		var policy = {"mode":mode,"orders":World._orders(state,state.experiment)}
		var local = {"max_hops":4,"distance_percent":3,"priority_by_country":state.experiment.priority}
		var candidate = _compare(state,policy,local)
		assert(candidate.ok)
		var actual = World.run(state)
		assert(actual.ok)
		for tid in actual.tiles:
			assert(candidate.tiles[tid] == actual.tiles[tid].economy)
		state = JSON.parse_string(JSON.stringify(actual.state))
	return true


func _initialize():
	if not OS.is_debug_build():
		printerr("请使用支持 assert 的 Godot 编辑器控制台版进行对照。")
		quit(1)
		return
	if not _controlled():
		quit(1)
		return
	for mode in ["activity","points"]:
		for seed_value in [20261215,20261216,20261217]:
			if not _run_world(mode,seed_value):
				quit(1)
				return
	assert(terrain.size() == 5)
	for count in coverage.values(): assert(count > 0)
	print("EQUIVALENCE PASS | ",coverage," | terrains ",terrain.size())
	quit()
