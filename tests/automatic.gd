extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Maps = preload("res://game/world/workshop_map.gd")
const Records = preload("res://game/history/records.gd")
const Auto = Sim.Automatic


func _init():
	var policy = Auto.defaults()
	assert(not Auto.problem(JSON.parse_string(JSON.stringify(policy))))
	for change in [{"migration_pct":101},{"site":["relief","relief"]},{"stress":0},{"ore_target":"3"},{"version":"unknown"},{"other":1}]:
		assert(Auto.problem(policy.merged(change,true)))
	assert(Auto.site_rank(policy,{"relief":50,"comfort":95},false)>Auto.site_rank(policy,{"relief":0,"comfort":60},true))
	var custom = policy.merged({"site":["terrain","comfort"],"ore_target":3},true)
	assert(Auto.site_rank(custom,{"relief":50,"comfort":95},false)<Auto.site_rank(custom,{"relief":0,"comfort":60},true))
	assert(Auto.industry_rank(custom,{"local_gap":0,"ore":1},true)>Auto.industry_rank(custom,{"local_gap":20,"ore":3},true))
	assert(Auto.industry_rank(custom,{"local_gap":0,"ore":3},true)>Auto.industry_rank(custom,{"local_gap":0,"ore":1},true))
	assert(not Sim.Habitat.minimum_problem({"水":1,"火":2,"土":3,"风":4,"雷":5}))
	for bad in [{"魔力":0},{"水":0.1},{"错 名":1},["水"]]:
		assert(Sim.Habitat.minimum_problem(bad))
	_move()
	var base = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("山林",0,58,40,base.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var home = map.land.keys().filter(func(t):return map.land[t]!="水域" and map.natural_neighbors(t).size()>=3).front()
	var dest = map.natural_neighbors(home)[1]
	var cid = "tuomatou"
	var habitat = Sim.Habitat.defaults()
	habitat.profiles["*"] = {"breath":"air","heat":[0,1000],"oxygen":[0,100],"wind":[0,100],"humidity":[0,100]}
	for sid in habitat.profiles:
		if sid!="*": habitat.profiles[sid] = {"minimums":{"灵气":300}}
	var laws = Maps.bind_fields({},map,{"灵气":{dest:600}})
	var opts = {"regions":map,"capitals":{cid:home},"tile_laws":laws,"habitat":habitat}
	assert(not Sim.new(false).set_world(opts.merged({"auto_policy":{"bad":1}})))
	assert(base.set_world(opts) and base.configure_templates([cid]))
	base.start(map.key)
	var h = base.habitat
	var actor = base.local_state.tiles[home].people.keys().front()
	assert(h.assess(actor,h.current[home]).stress==100)
	assert(h.assess(actor,h.current[dest]).stress==0,str([actor,h.current[dest],h.assess(actor,h.current[dest])]))
	assert(h.assess("unrelated",h.current[home]).stress==0)
	assert(not h.assess(actor,{"sea":false}).stress)
	assert(not Auto.destination(base,base.nations[cid],map.natural_neighbors(home)[0]))
	var silent = Sim.new(false)
	assert(silent.set_world({"regions":map,"capitals":{cid:home},"habitat":habitat,"auto_policy":custom}))
	assert(silent.configure_templates([cid]))
	silent.start(map.key)
	assert(not silent.habitat.assess(actor,silent.habitat.current[home]).stress)
	silent.step()
	var restored = Records.restore(Records.store(silent))
	assert(restored and restored.world_setup.auto_policy==silent.world_setup.auto_policy)
	assert(restored.history==silent.history)
	var stamp = Records.fingerprint(base)
	base.preview(base.nations[cid],[80,20,0])
	assert(Records.fingerprint(base)==stamp)
	base.step()
	var actions = base.journal.pages[1][cid].filter(func(e):return e.kind=="explore")
	assert(actions and actions[0].data.region==dest)
	assert(actions[0].evidence.decision.eligible[dest].fit.relief>0)
	for i in 4: base.step()
	var replay = Records.restore(Records.store(base))
	assert(replay and replay.history==base.history)
	var branch = Records.branch(base,2)
	branch.step()
	assert(branch.history.back()==base.history[3])
	var old = base.world_setup.duplicate(true)
	old.erase("auto_policy")
	var legacy = Sim.new(false)
	assert(legacy.set_world(old) and legacy.configure(base.races,base.order))
	legacy.start_recorded(map.key)
	assert(not legacy.world_setup.has("auto_policy"))
	legacy.step()
	assert(Records.branch(legacy,1).history==legacy.history)
	print("AUTOMATIC PASS · demand / choices / movement / preview / replay / legacy")
	quit()


func _move():
	var plan = Sim.Regional.Population.Mobility
	var state = {"countries":{"a":{},"b":{}},"year":1,"tiles":{
		"home":{"owner":"a","people":{"x":30},"near":["bad","good"]},
		"good":{"owner":"b","people":{},"near":["home","dry"]},
		"bad":{"owner":"a","people":{},"near":["home"]},
		"dry":{"owner":"a","people":{"x":1},"near":["good"]}}}
	var budgets = {}
	for t in state.tiles:
		budgets[t] = {"rates":{"x":100},"source_id":t,"available":40,"capacity":50,
			"adaptation":{"x":{"stress":90,"settle":true}}}
	budgets.home.adaptation.x = {"stress":80,"cause":"资源/灵气","seek_pct":10}
	budgets.good.adaptation.x.stress = 20
	budgets.good.available = 3
	budgets.dry.available = 0
	var result = plan.plan(state,budgets)
	assert(result.orders.size()==2 and result.orders[0].from=="dry")
	assert(result.orders[1].count==2 and result.orders[1].to=="good")
	assert(result.orders[1].decision.stress_after==20)
	state.tiles.good.deep_allowed = {}
	assert(not plan.plan(state,budgets).orders)
	state.tiles.good.erase("deep_allowed")
	budgets.good.available = 0
	assert(not plan.plan(state,budgets).orders)
	budgets.good.rates.x = 0
	budgets.home.rates.x = 0
	assert(plan.plan(state,budgets).orders.back().count==3)
	budgets.good.adaptation.x.settle = false
	assert(not plan.plan(state,budgets).orders)
