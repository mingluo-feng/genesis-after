extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const F = preload("res://simulation/evolution/foundation.gd")
var map
var ids
var hosts


func _start(pack):
	var w = Sim.new(false)
	var plan = F.prepare(pack,hosts)
	assert(plan.ok,plan.get("error",""))
	assert(w.set_world({"regions":map,"variant":"ruling","habitat":Sim.Habitat.defaults(),"civil_laws":pack}))
	assert(w.configure_templates(ids))
	w.start(map.key)
	return w


func _initialize():
	var base = Sim.new(false)
	map = Sim.RegionWorld.new()
	map.build("合流",0,58,60,base.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	ids = base.catalog.initial.slice(0,3)
	assert(base.configure_templates(ids))
	hosts = F.Live.registry(map,base.races)
	assert(_validation())
	assert(_delayed())
	assert(_refused())
	assert(_reuse())
	assert(_people())
	assert(_conflict())
	assert(_cycle())
	print("CIVIL STRUCTURE PASS")
	quit()


func _validation():
	var pack = F.cycle(ids)
	for key in ["对象","待建国家","组合动作"]:
		assert(not F.prepare(pack.merged({key:42},true),hosts).ok)
	var bad = pack.duplicate(true)
	bad["关系"][0][4] = true
	assert(not F.prepare(bad,hosts).ok)
	bad = pack.duplicate(true)
	bad["组合动作"]["递归"] = {"环节":"存续","步骤":[{"动作":"递归"}]}
	assert(not F.prepare(bad,hosts).ok)
	bad = pack.duplicate(true)
	bad["组合动作"]["撤离"]["步骤"][0]["目标"] = ["不存在","国家",ids[0],ids[1]]
	assert(not F.prepare(bad,hosts).ok)
	bad = pack.duplicate(true)
	bad["规律"]["元年建邦"]["环节"] = "生死"
	assert(not F.prepare(bad,hosts).ok)
	return true


func _delayed():
	var pack = F.cycle(ids)
	pack["规律"]["元年建邦"]["条件"] = "T.年份-2"
	pack["规律"].erase("三年解约")
	var w = _start(pack)
	var id = ids[1]
	for i in 2:
		w.step()
		assert(w.nations[id].has("awaiting") and not w.nations[id].pop and not w.local_state.foundation["国家"].has(id))
	var loaded = Records.restore(Records.store(w))
	assert(loaded and loaded.history==w.history and not loaded.take(id))
	loaded.step()
	assert(loaded.nations[id].established==3 and loaded.nations[id].pop>0 and loaded.owners[loaded.capital_site(id)]==id)
	loaded.step()
	assert(loaded.annual.foundation.structure.any(func(e):return e.reason=="国家已在场"))
	assert(loaded.annual.pop_after==loaded.annual.pop_before and Records.restore(Records.store(loaded)))
	return true


func _refused():
	var pack = F.cycle(ids)
	pack["类型"] = {"国家":{"金库":"守恒量"}}
	pack["属性"]["国家"]["金库"] = 4
	var steps = pack["组合动作"]["筹建"]["步骤"]
	steps.append({"操作":"消亡","目标":["国家","自身"],"公式":"1"})
	steps.append({"操作":"消亡","目标":["国家",ids[1]],"公式":"1"})
	var w = _start(pack)
	w.step()
	var receipts = w.annual.foundation.structure
	assert(receipts.any(func(e):return "守恒量" in e.reason))
	assert(receipts.any(func(e):return e.op=="产生" and e.reason=="同一期消亡优先"))
	assert(receipts.any(func(e):return e.op=="建立" and e.target[0]=="互助" and not e.actual))
	assert(w.nations[ids[1]].has("awaiting") and w.evolution_state.graph.links.size()==1)
	assert(w.local_state.foundation["国家"][ids[0]]["金库"]==4)
	return true


func _reuse():
	var p = F.cycle(ids)
	p["规律"]["第二次筹建"] = p["规律"]["元年建邦"].duplicate()
	p["组合动作"]["筹建"]["步骤"].append({"操作":"消亡","目标":["国家","自身"],"公式":"0"})
	var w = _start(p)
	var link = F.Design.edge_ref(p["关系"][0])
	assert(not w.preview_evolution([{"op":"建立","target":link,"source":"提前建交"}]).ok)
	var a = Records.fingerprint(w)
	var op = {"op":"产生","target":["site","驿站"],"source":"建立驿站"}
	var trial = w.preview_evolution([op])
	assert(trial.ok and trial.civil.structure.size()==4 and Records.fingerprint(w)==a)
	assert(w.apply_evolution([op]).ok)
	w.step()
	assert(w.annual.foundation.structure==trial.civil.structure)
	assert(w.local_state.foundation["国家"][ids[0]]["工艺"]==2)
	assert(w.evolution_state.graph.objects.size()==2)
	assert(w.annual.foundation.structure.all(func(e):return e.actual and e.sources.size()==2))
	assert(Records.restore(Records.store(w)))
	var fork = Records.branch(w,1)
	assert(fork.apply_evolution([{"op":"断开","target":link,"source":"提前解约"}]).ok)
	fork.step()
	w.step()
	assert(w.local_state.foundation["国家"][ids[0]]["工艺"]==5 and fork.local_state.foundation["国家"][ids[0]]["工艺"]==4)
	return true


func _people():
	var base = _start(F.blank())
	var home = base.capital_site(ids[0])
	var residents = base.local_state.tiles[home].people
	var sid = residents.keys()[0]
	var guest = hosts.species.keys().filter(func(id):return not residents.get(id,0))[0]
	var p = F.blank()
	p["规则群"]["人口"] = true
	var entry = {"环节":"生死","群":"人口","发起者":sid,"公式":"3","操作":"产生","目标":["种族",guest],"条件":"2-T.年份"}
	p["规律"]["萌生"] = entry
	p["规律"]["再萌生"] = entry.duplicate(true)
	p["规律"]["消退"] = entry.merged({"发起者":guest,"操作":"消亡","目标":["种族","自身"],"条件":"T.年份-1"},true)
	var w = _start(p)
	w.step()
	assert(not w.annual.foundation.errors and w.annual.foundation.structure[0].sources.size()==2)
	assert(w.local_state.tiles[home].people[guest]==3)
	assert(w.annual.births==w.annual.pop_after-w.annual.pop_before)
	w.step()
	assert(not w.local_state.tiles[home].people.get(guest,0))
	assert(w.annual.deaths==w.annual.pop_before-w.annual.pop_after)
	assert(Records.restore(Records.store(w)))
	return true


func _conflict():
	var p = F.blank()
	p["规则群"]["往来"] = true
	p["对象"] = {"遗迹":false}
	p["关系"] = [["互助","国家",ids[0],ids[1],false]]
	var request = {"环节":"存续","群":"往来","公式":"1","发起者":ids[0]}
	for op in F.Design.OPS:
		var object = op in ["产生","消亡"]
		var row = request.merged({"操作":op,"目标":["对象","遗迹"] if object else "本关系"})
		if not object: row.merge({"关系":"互助","未连接":true})
		row["条件"] = "B.人口" if op=="建立" else "2-T.年份"
		p["规律"][op] = row
	var w = _start(p)
	w.step()
	var log = w.annual.foundation.structure
	assert(log.size()==4 and not log.any(func(e):return e.actual))
	w.step()
	assert(w.evolution_state.graph.links.size()==1 and not w.evolution_state.graph.objects)
	assert(Records.restore(Records.store(w)))
	return true


func _cycle():
	var w = _start(F.cycle(ids))
	var home = w.capital_site(ids[1])
	assert(not w.owners.has(home) and w.nations[ids[1]].pop==0)
	assert(Records.restore(Records.store(w)))
	for year in range(1,5):
		var before = Records.fingerprint(w)
		var trial = w.Regional.run(w)
		assert(trial.ok and Records.fingerprint(w)==before)
		w.step()
		var r = w.annual.foundation
		if year==3: assert(r.structure.any(func(e):return e.implicit and e.target[0]=="匠会"))
		assert(not r.errors and trial.world.foundation==r)
		assert(w.annual.pop_before==w.annual.pop_after)
		assert(w.local_state.foundation["国家"][ids[0]]["工艺"]==[1,4,7,7][year-1])
		assert(w.evolution_state.graph.links.size()==(2 if year<3 else 0))
		assert(w.owners.has(home)==(year<3))
		assert(Records.restore(Records.store(w)))
	var copy = Records.restore(Records.store(w))
	var fork = Records.branch(copy,1)
	assert(fork and fork.evolution_state.graph.links.size()==2)
	for i in 3: fork.step()
	assert(fork.history==w.history)
	return true
