extends SceneTree
const K = preload("res://simulation/genesis/regional.gd")
const Records = preload("res://game/history/records.gd")
const Sim = Records.Sim

func definition():
	var p = K.Pack.blank()
	var m = K.A.define(p.defs,{"name":"魔力","type":"int","base":30})
	var take = K.A.uuid()
	var gain = K.A.uuid()
	var q = {"path":["*"],"kind":"tile","where":[">",["fact","people"],0]}
	p.rules[take] = {"select":q,"actions":[{"op":"consume","attr":m,"expr":40,"id":"draw"}]}
	p.rules[gain] = {"stage":2,"select":q,"actions":[
		{"op":"request","port":"yield_percent","expr":["actual",take,"draw"]},
		{"op":"request","port":"need_percent","expr":50},
		{"op":"request","port":"mortality","expr":200}]}
	p.objects["world"] = {"kind":"world","rules":[take,gain]}
	return p

func check_receipts(batch,granted):
	var by_action = {}
	for row in batch.report.requests:
		by_action[row.get("port",row.id)] = row.actual
	assert(batch.report.requests.size()==4)
	assert(by_action=={"draw":granted,"yield_percent":granted,"need_percent":50,"mortality":200})

func _init():
	var p = definition()
	var h = K.new()
	assert(not h.start(p,"case"))
	var state = {"seed":"case","tiles":{"a":{"food":80,"materials":10,"owner":"c","near":[],"people":{"elf":10}}},
		"year":1,"species":{"elf":{}},"countries":{"c":{}}}
	h.objects["tile/a"] = h.instantiate_holder({"kind":"tile"})
	var first = h.project_year(state,null,{})
	assert(not first.report.error and first.modifiers.size()==2)
	check_receipts(first,30)
	assert(first.vitals.a.elf.mortality==200)
	assert(h.now==0 and not h.objects["tile/a"].values)
	var second = first.next.project_year(state,null,{})
	check_receipts(second,0)
	var changed = definition()
	var v = changed.rules.values()[0]
	v.enabled = false
	assert(not h.start(changed,"case"))
	print("GENESIS BUSINESS ISOLATED PASS")
	assert(live(p))
	assert(one_shot())
	assert(preference())
	quit()

func live(p):
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("税粮",6,58,80,w.cfg.world_maps.regional)
	assert(w.set_world({"regions":map,"genesis":p}) and w.configure_templates(w.catalog.initial))
	w.start("税粮")
	var stamp = Records.fingerprint(w)
	var trial = w.Regional.run(w)
	assert(trial.ok and trial.world.genesis.receipts.size()==w.order.size())
	assert(Records.fingerprint(w)==stamp and trial.world.genesis==w.Regional.run(w).world.genesis)
	var control = Sim.new(false)
	assert(control.set_world({"regions":map}) and control.configure_templates(w.catalog.initial))
	control.start("税粮")
	var prior = control.Regional.run(control)
	print("control/active · ",prior.world.harvest,"/",trial.world.harvest," need ",prior.world.need,"/",trial.world.need," deaths ",prior.world.deaths,"/",trial.world.deaths)
	assert(trial.world.harvest>prior.world.harvest and trial.world.need>prior.world.need and trial.world.deaths>prior.world.deaths)
	w.step()
	assert(w.genesis.now==1 and w.annual.genesis.receipts)
	assert(w.Regional.run(w,"",[],true).world.genesis==trial.world.genesis)
	w.step()
	var copy = Records.restore(Records.store(w))
	assert(copy and Records.fingerprint(copy)==Records.fingerprint(w))
	var branch = Records.branch(w,1)
	assert(branch)
	branch.step()
	assert(branch.history==w.history)
	print("GENESIS BUSINESS LIVE PASS")
	return true


func one_shot():
	var p = K.Pack.blank()
	var rid = K.A.uuid()
	var tid = K.A.uuid()
	p.rules[rid] = {"on":"attach","actions":[{"op":"request","port":"yield_percent","expr":17}]}
	p.traits[tid] = {"name":"丰收","rules":[rid]}
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("触发",6,58,80,w.cfg.world_maps.regional)
	var site = map.land.keys()[0]
	var other = map.land.keys()[1]
	p.objects["tile/"+site] = {"kind":"tile","traits":[tid]}
	assert(w.set_world({"regions":map,"genesis":p}) and w.configure_templates(w.catalog.initial))
	w.start("触发")
	var order = [{"op":"装配特性","target":"tile/"+other,"definition":tid,"origin":""}]
	assert(w.apply_evolution(order).ok)
	var stamp = Records.fingerprint(w)
	var estimate = w.Regional.run(w)
	assert(estimate.world.genesis.receipts.has_all([site,other]) and estimate.world.genesis.requests.size()==2)
	assert(Records.fingerprint(w)==stamp and w.Regional.run(w).world.genesis==estimate.world.genesis)
	var loaded = Records.restore(Records.store(w))
	assert(loaded and loaded.Regional.run(loaded).world.genesis==estimate.world.genesis)
	w.step()
	assert(w.annual.genesis.requests.size()==2)
	w.step()
	assert(not w.annual.genesis.requests)
	var fork = Records.branch(w,1)
	assert(fork)
	fork.step()
	assert(fork.history==w.history)
	print("EVENT REQUEST PASS")
	return true



func preference():
	var p = K.Pack.blank()
	var id = K.A.uuid()
	var custom = Sim.Automatic.defaults()
	custom.ore_target = 99
	p.traits[id] = {"kinds":["world"],"auto_policy":custom}
	p.objects["world"] = {"kind":"world","traits":[id]}
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("矿",6,58,80,w.cfg.world_maps.regional)
	assert(w.set_world({"regions":map,"genesis":p}) and w.configure_templates(w.catalog.initial))
	w.start("矿")
	assert(Sim.Automatic.active(w).ore_target==99 and w.world_setup.auto_policy.ore_target==0)
	w.step()
	var order = [{"op":"卸载特性","target":"world","definition":id,"origin":""}]
	assert(w.apply_evolution(order).ok)
	assert(Sim.Automatic.active(w).ore_target==0 and Sim.Automatic.active(w,true).ore_target==99)
	w.step()
	var loaded = Records.restore(Records.store(w))
	assert(loaded and Records.fingerprint(loaded)==Records.fingerprint(w))
	print("AUTOMATIC TRAIT PASS")
	return true
