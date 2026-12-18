extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Maps = preload("res://game/world/workshop_map.gd")
const Supply = Sim.Habitat.Supply
const LINKS = {"魔力":{"source":"灵气","ratio":0.8}}


static func mixed():
	var p = Sim.Packs.builtin("tuomatou")
	p.name = "灵谷"
	p.stats.pop = 2
	p.id = "user_1234567890abcdef12345678"
	var profile = {"name":"修仙族","description":"","traits":[],"habitat":{"consumption":{"灵气":100}}}
	var sid = Sim.Packs.Species.key(profile)
	p.population_mix = {"elf":5000,sid:5000}
	p.species_profiles = {sid:profile}
	return p


func _init():
	assert(not Sim.Habitat.resource_problem({"minimums":{"甲":1},"consumption":{"乙":1,"丙":1,"丁":1,"戊":1}}))
	for bad in [0,-1,1.5,INF,"3"]:
		assert(Sim.Habitat.resource_problem({"consumption":{"魔力":bad}}))
	_examples()
	var w = Sim.new(false)
	var p = mixed()
	var map = Sim.RegionWorld.new()
	map.build("灵山",0,58,40,w.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var t = map.frozen.locations.front()[0]
	var rules = Maps.bind_fields({},map,{"灵气":{t:100},"魔力":{t:60}})
	var habitat = Sim.Habitat.defaults()
	habitat.profiles.elf.consumption = {"魔力":80}
	var options = {"regions":map,"capitals":{p.id:t},"habitat":habitat,"tile_laws":rules,"resource_links":LINKS}
	assert(w.set_world(options) and w.configure({p.id:p}))
	w.start(map.key)
	var sid = p.species_profiles.keys().front()
	var saved = Records.fingerprint(w)
	var h = w.habitat
	var expected = h.current[t].consumption
	assert(expected.elf["魔力"].gain==40 and expected[sid]["灵气"].gain==50)
	for i in 2:
		var trial = w.Regional.run(w)
		assert(trial.ok and trial.resource_bill.after[t]["图_灵气"]==0)
		assert(w.surface_cycle.law_system.pending.state[t]["图_灵气"]==100)
		assert(Records.fingerprint(w)==saved)
	w.close_year()
	var frame = w.history[1]
	assert(frame.tile_laws.state[t]["图_灵气"]==0 and frame.tile_laws.state[t]["图_魔力"]==60)
	assert(w.history[0].tile_laws.state[t]["图_灵气"]==100)
	assert(frame.habitat.conditions[t].consumption==expected)
	assert(h.current[t].consumption.elf["魔力"].actual==0)
	assert(h.settle(w.opening_state,true).view[t].consumption==expected)
	print("STOCK SETTLEMENT PASS")
	# 正式指令必须可回放。
	var play = Sim.new(false)
	assert(play.set_world(options) and play.configure({p.id:p}))
	play.start(map.key)
	play.step()
	play.step()
	var replay = Records.restore(Records.store(play))
	assert(replay and replay.history==play.history)
	var branch = Records.branch(play,1)
	branch.step()
	assert(branch.history==play.history)
	print("SHARED SUPPLY PASS")
	quit()


func _examples():
	var profiles = {"elf":{"consumption":{"魔力":80}},"cult":{"consumption":{"灵气":100}}}
	var laws = {"model":{"modes":{"图_灵气":"存量","海拔":"只读"},"discrete":{},"resets":[]},"roles":{},
		"sources":{"东":["田"],"西":["井"]},"pending":{"state":{"田":{"图_灵气":100},"井":{"图_灵气":300}},"error":""}}
	var state = {"tiles":{"东":{"people":{"elf":100,"cult":100}},"西":{"people":{"elf":100,"cult":100}}}}
	var view = {"东":{},"西":{}}
	var pool = Supply.new(laws,profiles,"zero",LINKS)
	var a = pool.project(state,view)
	assert(a.after["田"]["图_灵气"]==0 and a.after["井"]["图_灵气"]==100)
	var east = a.view["东"].consumption
	assert(east.elf["魔力"].actual==50 and east.elf["魔力"].gain==40 and east.cult["灵气"].gain==50)
	assert(a.view["西"].consumption.elf["魔力"].gain==80)
	state.tiles["东"].people = {"cult":100,"elf":100}
	var reverse = pool.project(state,{"西":{},"东":{}})
	assert(reverse==a and laws.pending.state["田"]["图_灵气"]==100)
	laws.sources["西"] = ["田"]
	var shared = Supply.new(laws,profiles,"zero",LINKS).project(state,view)
	assert(shared.view["西"].consumption.elf["魔力"].gain==20)
	assert(shared.after.size()==1 and shared.after["田"]["图_灵气"]==0)
	var readonly = Supply.new(laws,{"elf":{"consumption":{"海拔":10}}},"zero",{}).project(state,view)
	assert(not readonly.after and readonly.view["东"].consumption.elf["海拔"].gain==0)
	var seen = {}
	assert(Supply.ledger(shared.view["东"],seen).size()==1 and not Supply.ledger(shared.view["西"],seen))
	state.tiles["东"].people = {"cult":100}
	state.tiles["西"].people = {}
	profiles.cult.consumption["灵气"] = 3
	laws.pending.state["田"]["图_灵气"] = 5
	for expected in [3,2,0]:
		var year = Supply.new(laws,profiles,"zero",LINKS).project(state,view)
		assert(year.view["东"].consumption.cult["灵气"].gain==expected)
		laws.pending.state["田"] = year.after["田"]
	print("STOCK ORDER PASS")
