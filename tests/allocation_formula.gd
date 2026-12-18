extends SceneTree
const Example = preload("res://tests/shared_supply.gd")
const Supply = Example.Supply
const Sim = Example.Sim
const Records = Example.Records
const Allocation = Supply.Allocation
const EXPR = "吸收能力 * 人口 + 3 * 需求量"
const RULES = {"灵气":{"formula":EXPR}}


func _init():
	for bad in [null,1,[],{},"","1 / 0","未知 * 2","A.人口","人口 +","人口 人口","-2","min(人口)","1".repeat(161),"人口 = 3","人口; 1","pow(2, 3)"]:
		assert(Allocation.problem({"灵气":{"formula":bad}}),str(bad))
	assert(Allocation.problem({"灵气":"formula"}))
	assert(Allocation.problem({"灵气":{"formula":"1","extra":1}}))
	assert(not Allocation.problem(RULES))
	var code = Allocation.compile_weight("max（0，人口 × 吸收能力 - 需求量 ÷ 2）")
	assert(Allocation.evaluate(code,3,100,80).weight==260)
	_examples()
	_replay()
	print("FORMULA ALLOCATION PASS")
	quit()


func _examples():
	var laws = {"model":{"modes":{"图_灵气":"存量"},"discrete":{},"resets":[]},"roles":{},
		"sources":{"东":["田"],"西":["田"]},"pending":{"state":{"田":{"图_灵气":100}},"error":""}}
	var profiles = {"elf":{"consumption":{"魔力":80}},"cult":{"consumption":{"灵气":100},"absorption":{"灵气":3}}}
	var state = {"tiles":{"东":{"people":{"elf":100}},"西":{"people":{"cult":100}}}}
	var view = {"东":{},"西":{}}
	var pool = Supply.new(laws,profiles,"zero",Example.LINKS,RULES)
	var a = pool.project(state,view)
	var elf = a.view["东"].consumption.elf["魔力"]
	var cult = a.view["西"].consumption.cult["灵气"]
	assert(elf.weight==400 and elf.actual==40 and elf.gain==32 and cult.weight==600 and cult.gain==60)
	assert(a.after["田"]["图_灵气"]==0 and laws.pending.state["田"]["图_灵气"]==100)
	assert(a==pool.project(state,{"西":{},"东":{}}))
	state.tiles["东"].people.elf = 50
	assert(pool.project(state,view).view["东"].consumption.elf["魔力"].weight==200)
	state.tiles["东"].people.elf = 100
	for expr in ["1 / (吸收能力 - 1)","吸收能力 - 2","人口 * 10000000000000000000000000000000"]:
		var fail = Supply.new(laws,profiles,"zero",Example.LINKS,{"灵气":{"formula":expr}}).project(state,view)
		var bad = fail.view["东"].consumption.elf["魔力"]
		assert(bad.actual==0 and "公式无效" in bad.issue)
		assert(fail.after["田"]["图_灵气"]==100-fail.view["西"].consumption.cult["灵气"].actual)
	var zero = Supply.new(laws,profiles,"zero",Example.LINKS,{"灵气":{"formula":"0"}}).project(state,view)
	assert(zero.after["田"]["图_灵气"]==100 and zero.view["东"].consumption.elf["魔力"].issue=="权重为 0")
	profiles.cult.consumption["灵气"] = 10
	var capped = Supply.new(laws,profiles,"zero",Example.LINKS,RULES).project(state,view)
	assert(capped.view["东"].consumption.elf["魔力"].actual==90 and capped.view["西"].consumption.cult["灵气"].gain==10)
	print("FORMULA CAPS / ORDER / INVALID PASS")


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
	assert(first.elf["魔力"].gain==32 and first[sid]["灵气"].gain==60)
	var stamp = Records.fingerprint(w)
	for i in 2:
		assert(w.Regional.run(w).resource_bill.view[t].consumption==first and Records.fingerprint(w)==stamp)
	w.step()
	assert(w.history[1].tile_laws.state[t]["图_灵气"]==0)
	assert(w.history[1].habitat.conditions[t].consumption.elf["魔力"].formula==EXPR)
	w.step()
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history and replay.world_setup.resource_allocation==RULES)
	var branch = Records.branch(w,1)
	branch.step()
	assert(branch.history==w.history)
