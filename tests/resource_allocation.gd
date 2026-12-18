extends SceneTree
const Example = preload("res://tests/shared_supply.gd")
const Supply = Example.Supply
const Sim = Example.Sim
const Records = Example.Records
const RULES = {"灵气":"absorption"}


func _init():
	for invalid in [1,{"灵气":"other"},{"":"absorption"},{"灵气":null}]:
		assert(Supply.Allocation.problem(invalid))
	for bad in [-1,NAN,INF,true,0.00000000001,0.0001,1000001,"1"]:
		assert(Sim.Habitat.resource_problem({"consumption":{"魔力":80},"absorption":{"魔力":bad}}))
	assert(Sim.Habitat.resource_problem({"absorption":{"灵气":5}}))
	_examples()
	_replay()
	print("RESOURCE ALLOCATION PASS")
	quit()


func _examples():
	var laws = {"model":{"modes":{"图_灵气":"存量","图_水":"存量"},"discrete":{},"resets":[]},"roles":{},
		"sources":{"东":["田"],"西":["田"]},"pending":{"state":{"田":{"图_灵气":100,"图_水":10}},"error":""}}
	var profiles = {"elf":{"consumption":{"魔力":80,"水":5}},"cult":{"consumption":{"灵气":100,"水":15},"absorption":{"灵气":3}}}
	var state = {"tiles":{"东":{"people":{"elf":100}},"西":{"people":{"cult":100}}}}
	var view = {"东":{},"西":{}}
	var base = Supply.new(laws,profiles,"zero",Example.LINKS,{"魔力":"absorption"}).project(state,view)
	assert(base.view["东"].consumption.elf["魔力"].actual==50)
	var direct = Supply.new(laws,profiles,"zero",{},{"水":"absorption"}).project(state,view)
	assert(direct.view["东"].consumption.elf["水"].actual==5 and direct.view["西"].consumption.cult["水"].actual==5)
	var pool = Supply.new(laws,profiles,"zero",Example.LINKS,RULES)
	var a = pool.project(state,view)
	assert(a.view["东"].consumption.elf["魔力"].actual==25 and a.view["东"].consumption.elf["魔力"].gain==20)
	assert(a.view["西"].consumption.cult["灵气"].gain==75 and a.after["田"]["图_灵气"]==0)
	assert(a.view["东"].consumption.elf["水"].actual==2.5 and a.after["田"]["图_水"]==0)
	assert(a==pool.project(state,{"西":{},"东":{}}))
	assert(laws.pending.state["田"]["图_灵气"]==100)
	state.tiles["东"].people.elf = 300
	assert(pool.project(state,view).view["东"].consumption.elf["魔力"].actual==50)
	state.tiles["东"].people.elf = 100
	profiles.cult.consumption["灵气"] = 10
	var capped = Supply.new(laws,profiles,"zero",Example.LINKS,RULES).project(state,view)
	assert(capped.view["东"].consumption.elf["魔力"].actual==90 and capped.view["西"].consumption.cult["灵气"].gain==10)
	profiles.elf.absorption = {"魔力":0}
	var zero = Supply.new(laws,profiles,"zero",Example.LINKS,RULES).project(state,view)
	assert(zero.view["东"].consumption.elf["魔力"].actual==0 and zero.after["田"]["图_灵气"]==90)
	profiles.cult.absorption["灵气"] = 0
	assert(Supply.new(laws,profiles,"zero",Example.LINKS,RULES).project(state,view).after["田"]["图_灵气"]==100)
	print("WEIGHTS / CAPS / ZERO PASS")


func _replay():
	var w = Sim.new(false)
	var p = Example.mixed()
	var sid = p.species_profiles.keys().front()
	var map = Sim.RegionWorld.new()
	map.build("灵山",0,58,40,w.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var t = map.frozen.locations.front()[0]
	var rules = Example.Maps.bind_fields({},map,{"灵气":{t:100}})
	var habitat = Sim.Habitat.defaults()
	habitat.profiles.elf.consumption = {"魔力":80}
	habitat.profiles[sid] = {"consumption":{"灵气":100},"absorption":{"灵气":3}}
	var options = {"regions":map,"capitals":{p.id:t},"habitat":habitat,"tile_laws":rules,
		"resource_links":Example.LINKS,"resource_allocation":RULES}
	assert(w.set_world(options) and w.configure({p.id:p}))
	w.start(map.key)
	var first = w.habitat.current[t].consumption
	assert(first.elf["魔力"].gain==20 and first[sid]["灵气"].gain==75)
	var stamp = Records.fingerprint(w)
	for i in 2:
		assert(w.Regional.run(w).resource_bill.view[t].consumption==first and Records.fingerprint(w)==stamp)
	w.step()
	assert(w.history[1].tile_laws.state[t]["图_灵气"]==0)
	assert(w.history[1].habitat.conditions[t].consumption.elf["魔力"].rule=="absorption")
	w.step()
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history and replay.world_setup.resource_allocation==RULES)
	var branch = Records.branch(w,1)
	branch.step()
	assert(branch.history==w.history)
