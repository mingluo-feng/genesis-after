extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Habitat = Sim.Habitat
const Records = preload("res://game/history/records.gd")


func make(base,pack,entities=false):
	var w = Sim.new(false)
	var cfg = {"regions":base.geography,"variant":"ruling"}
	if pack: cfg.habitat = pack
	if entities: cfg.entities = Sim.EntityCatalog.defaults()
	assert(w.set_world(cfg) and w.configure(base.races,base.order))
	w.start(base.master)
	return w


func _init():
	var base = Sim.new()
	base.start("云海")
	assert(not base.history[0].has("habitat"))
	var pack = Habitat.defaults()
	assert(Habitat.problem(pack)=="")
	for bad in [{"breath":"other"},{"oxygen":[70,40]},{"waves":[0,101]},{"heat":"hot"},{"script":"foo"}]:
		var invalid = pack.duplicate(true)
		invalid.profiles.x = bad
		assert(Habitat.problem(invalid) and not Sim.new(false).set_world({"regions":base.geography,"habitat":invalid}))
	var w = make(base,pack,true)
	var h = w.habitat
	assert(h.current.size()==w.land.size())
	var sea = h.current.keys().filter(func(t): return h.current[t].sea)
	print("ENVIRONMENT PASS land=",w.land.size()-sea.size()," sea=",sea.size())
	_contrast(w,sea)
	_mechanics(w)
	var first = w.history[0].duplicate(true)
	var stamp = Records.fingerprint(w)
	w.preview(w.nations[w.order[0]],[60,40,0])
	assert(stamp==Records.fingerprint(w))
	for year in range(1,11):
		var expected = h.current.duplicate(true)
		w.step()
		assert(w.history.back().habitat.year==year)
		assert(w.history.back().habitat.conditions==expected)
		for t in w.history.back().surface:
			assert(w.history.back().surface[t].rain==expected[t].rain)
		assert(w.annual.materials_before==w.annual.materials_after+w.annual.materials_used)
	assert(w.history[0]==first)
	var sample = Habitat.read(w.history[0],sea.front())
	sample.conditions.waves = -1
	assert(w.history[0]==first)
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history)
	var branch = Records.branch(w,4)
	branch.step()
	assert(branch.history.back().habitat==w.history[5].habitat)
	print("STEP PASS forecast / rain / entities / preview / replay / branch")
	var args = OS.get_cmdline_user_args()
	var out = FileAccess.open((args[0] if args.size() else "user://").path_join("habitat.csv"),FileAccess.WRITE)
	out.store_line("enabled,year,population,harvest,births,deaths,migrants,held_seas")
	var off = _trial(make(base,{}),sea,out,false)
	var on = _trial(make(base,pack),sea,out,true)
	assert(on!=off)
	out.close()
	print("HABITAT PASS")
	quit()


func _contrast(w,sea):
	var h = w.habitat
	var high = {"sea":false,"heat":500,"humidity":55,"oxygen":60,"wind":10}
	var low = high.merged({"oxygen":100},true)
	var human = h.assess("human",high)
	var dwarf = h.assess("dwarf",high)
	assert(human.stress>dwarf.stress and not h.assess("human",low).stress)
	assert(human.work<dwarf.work and human.birth<dwarf.birth and human.mortality>dwarf.mortality)
	assert(h.assess("human",high,12).stress==human.stress-12)
	assert(not h.assess("sign",high).stress)
	h.profiles["test_fish"] = {"breath":"water"}
	assert(not h.assess("test_fish",low).settle)
	h.profiles.erase("test_fish")
	var t = sea.front()
	var calm = h.current[t].merged({"heat":500,"wind":20,"humidity":80,"waves":10,"salt":60,
		"water_heat":560,"water_pressure":8,"dissolved":70},true)
	var storm = calm.merged({"waves":75},true)
	var safe = w.water_terms("chong",{"human":100},t,{t:calm})
	var risky = w.water_terms("chong",{"human":100},t,{t:storm})
	var mixed = w.water_terms("chong",{"human":50,"merfolk":50},t,{t:storm})
	var aquatic = w.water_terms("chong",{"merfolk":100},t,{t:storm})
	var navy = w.water_terms("leviathan",{"human":100},t,{t:storm})
	assert(risky.food>safe.food and risky.extraRisk>safe.extraRisk and navy.food<risky.food)
	assert(risky.environment>mixed.environment and mixed.environment>aquatic.environment)
	assert(h.assess("merfolk",storm.merged({"dissolved":0},true)).stress>0)
	var frame = w.history[0]
	assert(w.voyage(w.nations[w.order[0]],t)==w.voyage(frame.nations[w.order[0]],t,frame.tiles,frame.habitat.conditions))
	print("CONTRAST PASS high human/dwarf=",human.stress,"/",dwarf.stress," calm/storm food=",safe.food,"/",risky.food,
		" storm mixed/aquatic/navy=",mixed.food,"/",aquatic.food,"/",navy.food)


func _trial(w,sea,out,enabled):
	var harvest = 0
	var deaths = 0
	var births = 0
	var migrants = 0
	var held = 0
	for year in range(1,101):
		w.step()
		var a = w.annual
		assert(a.pop_before+a.births-a.deaths==a.pop_after)
		assert(a.materials_before==a.materials_after+a.materials_used)
		if enabled: assert(w.history[-1].habitat.year==year)
		held = sea.filter(func(t):return w.owners.has(t)).size()
		harvest += a.harvest
		deaths += a.deaths
		births += a.births
		migrants += a.migrants
		out.store_line("%s,%d,%d,%d,%d,%d,%d,%d" % [enabled,year,a.pop_after,a.harvest,a.births,a.deaths,a.migrants,held])
	var totals = [w.annual.pop_after,harvest,births,deaths,migrants,held]
	print("100 YEARS ",enabled," pop / harvest / births / deaths / migrants / sea ",totals)
	return totals


func _mechanics(w):
	var high = {"sea":false,"heat":500,"humidity":55,"oxygen":60,"wind":10}
	var state = {"countries":{"A":{"tech":0}},"tiles":{"a":{"owner":"A","people":{"human":100},"near":[]}}}
	var h = w.habitat
	var conditions = {"a":high}
	var shelter = {"places":{"a":{"active":{"hall":true}}},"defs":{"hall":{"kind":"facility","tags":["shelter"]}}}
	var aided = h.ratings(state,"a",state.tiles.a.people,conditions,shelter)
	assert(aided.human.aid==12)
	var old = h.current
	h.current = conditions
	var opts = {"modifiers":{},"facility_orders":{"a":{"hall":{"workers":4,"maintain":false}}}}
	var rows = h.prepare(state,opts,null,false)
	h.current = old
	assert(opts.facility_orders.a.hall.workers==5 and opts.construction_cost.a==25)
	assert(opts.modifiers["habitat/a/human"].add.work_percent==-30)
	var tile = {"materials":2,"land":{"development":{"road_limit":4,"costs":{"road":{"workers":4,"materials":1}}}}}
	var dev = preload("res://simulation/tiles/development.gd")
	assert(dev.begin(tile,{"road":4},4).road==1 and dev.begin(tile,{"road":4},4,25).road==0)
	var demo = preload("res://simulation/populations/demography.gd")
	var growth = {"tiles":{"a":{"birth_slots":100,"capacity":200,"room":100,"natural_pct":100,
		"groups":{"human":{"count":100,"natural_per_1000":20000}}}}}
	var economy = {"tiles":{"a":{"shortage":0,"settlement_id":"test"}}}
	var orders = demo.changes(state.duplicate(true),growth,economy,{"a":{"adaptation":rows.a.groups}})
	assert(orders.size()==2 and orders[1].count==1 and orders[0].count==1)
	var normal = demo.changes(state.duplicate(true),growth,economy,{"a":{}})
	assert(normal[1].count==3)
	var mobility = preload("res://simulation/populations/mobility.gd")
	state.tiles.a.near = ["b","c"]
	var settled = {"a":{"rates":{"human":100},"available":98,"capacity":120,"source_id":"a"}}
	for t in ["b","c"]:
		state.tiles[t] = {"owner":"A","people":{},"near":["a"]}
		settled[t] = {"rates":{"human":100},"available":10,"capacity":10,"source_id":t,
			"adaptation":{"human":{"stress":10 if t=="c" else 40,"settle":true}}}
	assert(mobility.plan(state,settled).orders[0].to=="c")
	settled.c.adaptation.human.settle = false
	assert(mobility.plan(state,settled).orders[0].to=="b")
	print("MECHANICS PASS shelter / work / costs / births / migration")
