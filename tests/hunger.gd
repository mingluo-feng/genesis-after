extends SceneTree
## 正式年度路径与小规模可控的接收地。
const Sim = preload("res://simulation/core/simulation.gd")
const Regional = Sim.Regional
const Population = Regional.Population
const Nutrition = Regional.Nutrition


func _init():
	var half = Nutrition.assess({},500)
	var twice = Nutrition.assess(half,500)
	assert(twice.risk > half.risk and twice.fertility < half.fertility)
	var rested = Nutrition.assess(twice,0)
	assert(rested.damage > 0 and rested.streak == 0 and rested.fertility < 1000)
	for i in 5: rested = Nutrition.assess(rested,0)
	assert(rested.damage == 0 and rested.risk == 0 and rested.fertility == 1000)
	var row = {"food_before":200,"sent":50,"consumed":50,"food_after":200}
	assert(Nutrition.spoilage({"granary":true},row) < Nutrition.spoilage({"granary":false},row))
	assert(Nutrition.reserve({"granary":true},100,2) == 200)
	assert(Nutrition.reserve({"granary":false},100,2) == 60)
	_migration()
	_years()
	print("HUNGER PASS cumulative / refugees / reserves / recovery / ledger")
	quit()


func _migration():
	var state = {"year":2,"countries":{"a":{},"b":{}},"species":{"human":{}},
		"tiles":{"dry":{"near":["safe"],"owner":"a","people":{"human":40},"nutrition":{"human":{"damage":600,"streak":2}}},
		"safe":{"near":["dry"],"owner":"b","people":{"human":6}}}}
	var budgets = {
		"dry":{"rates":{"human":100},"reserve":0,"available":20,"gap":500,"capacity":60,"source_id":"demo/a"},
		"safe":{"rates":{"human":100},"reserve":6,"available":12,"gap":0,"capacity":20,"source_id":"demo/b"}}
	var plan = Population.Mobility.plan(state,budgets)
	assert(plan.orders.size() == 1 and plan.orders[0].decision.refugee and plan.orders[0].count == 6)
	state.tiles.safe.deep_allowed = {}
	assert(Population.Mobility.plan(state,budgets).orders.is_empty())
	state.tiles.safe.erase("deep_allowed")
	budgets.safe.capacity = 8
	assert(Population.Mobility.plan(state,budgets).orders[0].count == 2)
	budgets.safe.reserve = 0
	assert(Population.Mobility.plan(state,budgets).orders.is_empty())
	assert(Population._move(state,[],plan.orders[0]) == "")
	assert(state.tiles.dry.people.human == 34 and state.tiles.safe.people.human == 12)
	assert(state.tiles.safe.nutrition.human.damage == 300 and state.tiles.dry.nutrition.human.damage == 600)


func _years():
	var w = Sim.new()
	w.start("岛屿")
	var bad = w.world_setup.duplicate(true)
	bad.nutrition = "other"
	assert(not Sim.new(false).set_world(bad))
	var refugees = 0
	var losses = 0
	var recovering = 0
	for year in range(1,23):
		if year >= 11 and year <= 15: w.surface_cycle._forecast(0)
		if year == 15 or year == 16:
			var before = w.local_state.duplicate(true)
			var c = w.nations.tuomatou
			var trial = w.preview(c,c.shares)
			assert(w.local_state == before and trial == w.preview(c,c.shares))
		w.step()
		var a = w.annual
		assert(a.pop_before+a.births-a.deaths == a.pop_after)
		assert(a.food_before+a.harvest == a.food_after+a.consumed+a.loss+a.overflow+a.spoilage)
		var deaths = 0
		var moves = 0
		for v in a.vitals.values(): deaths += v.get("hunger_deaths",0)
		for e in a.transfers:
			if e.get("refugee",false):
				assert(e.kind == "migration" and e.from in w.near[e.to])
				moves += e.count
		assert(deaths == a.hunger_deaths and moves == a.refugees and a.exempt > 0)
		if year >= 11 and year <= 15:
			refugees += moves
			losses += deaths
		if year >= 16: recovering += a.recovering
	assert(refugees > 0 and losses > 0 and recovering > 0)
	print("ISLAND moves=",refugees," losses=",losses," convalescent person-years=",recovering)

