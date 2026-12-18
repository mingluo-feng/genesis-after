extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	# 固定沿岸版本，另有 deep_water 覆盖深海。
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	var r = w.cfg.world_maps.regional
	map.build_legacy("云海",int(r.sea),int(r.hills),int(r.default_count),r)
	assert(w.set_world({"regions":map}) and w.configure_templates(w.catalog.initial))
	w.start("云海")
	var waters = w.land.keys().filter(func(t): return w.land[t] == "水域")
	assert(waters.size() > 0 and w.land.size() <= 255)
	for t in waters:
		var id = map.index[t]
		var center = map.regions[id].center
		var p = int(center.y)*map.W+int(center.x)
		assert(map.district_ids[p] == id and not map.ids[p])
		assert(not w.owners.has(t) and w.near[t].any(func(n): return n not in waters))
		assert(w.near[t].all(func(n): return t in w.near[n]))
		assert(w.local_state.tiles[t].near == w.near[t])
	var invalid = Sim.new(false)
	assert(not invalid.set_world({"regions":map,"capitals":{"leviathan":waters.front()}}))
	var setup = w.world_setup.duplicate(true)
	setup.regions.waters = "unknown"
	assert(not invalid.set_world(setup))
	setup.regions.erase("waters")
	setup.erase("tile_laws")
	var old = Sim.new(false)
	assert(old.set_world(setup) and old.configure(w.races,w.order))
	old.start_recorded(w.master)
	assert(old.land.size() == w.capacity and old.owners == w.owners and old.geography.ids == map.ids)
	old.step()
	assert(Records.restore(Records.store(old)).history == old.history)
	assert(_manual(map,waters.front()))
	var claims = 0
	var retreats = 0
	var harvest = 0
	var first = 0
	var countries = {}
	for year in range(1,101):
		w.step()
		for t in waters:
			if w.owners.has(t): harvest += w.history.back().tiles[t].harvest
		for cid in w.order:
			for e in w.journal.pages[year][cid]:
				var d = e.data
				if d.get("terrain") != "水域": continue
				if e.kind == "expand":
					assert(d.check.cost.food == d.check.voyage.food)
					if not d.success: continue
					assert(d.check.settlers > 0 and w.history[year].owners.get(d.region) == cid)
					if not first: first = year
					claims += 1
					countries[cid] = true
				elif e.kind == "retreat":
					assert(not w.owners.has(d.region))
					if e.evidence.inputs.has("base_chance"):
						assert(e.evidence.inputs.base_chance >= w.rules.frontier.baseRisk+e.evidence.inputs.waters.extraRisk)
						retreats += 1
	assert(claims and retreats and harvest and countries.has("leviathan"))
	var held = waters.filter(func(t): return w.owners.has(t)).size()
	print("COAST PASS districts=",waters.size()," first=",first," claims=",claims," ordinary retreats=",retreats,
		" harvest=",harvest," held=",held," nations=",countries.keys())
	quit()


func _manual(map,t):
	var w = Sim.new(false)
	var port = map.near[t].filter(func(n): return map.land[n] != "水域").front()
	assert(w.set_world({"regions":map,"capitals":{"leviathan":port}}))
	assert(w.configure_templates(["leviathan","chong"]))
	w.start(map.key)
	assert(w.take("leviathan"))
	var c = w.nations.leviathan
	var ordinary = w.water_terms("chong",{"human":100})
	var seafarers = w.water_terms("chong",{"merfolk":100})
	var mixed = w.water_terms("chong",{"merfolk":50,"human":50})
	var navy = w.water_terms("leviathan",{"human":100})
	var p = w.voyage(c,t)
	assert(p.origin == port and p.policy == 25 and p.residents == 30)
	for key in ["food","extraRisk","sourcePopulation"]:
		assert(seafarers[key] < mixed[key] and mixed[key] < ordinary[key])
		assert(p[key] < navy[key] and navy[key] < ordinary[key])
	var tech = c.tech
	c.tech = p.tech-1
	assert(not w.hand.act(w,["explore",t]))
	c.tech = tech
	assert(w.hand.act(w,["explore",t]))
	var food = c.food
	c.food = p.food-1
	assert(not w.hand.act(w,["expand",t]))
	c.food = food
	var tile = w.local_state.tiles[port]
	var people = tile.people
	tile.people = {"merfolk":1}
	assert(not w.hand.act(w,["expand",t]))
	tile.people = people
	assert(w.hand.act(w,["expand",t]) and c.food == food-p.food)
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.geography.district_ids == map.district_ids and replay.local_state == w.local_state)
	assert(w.hand.undo(w) and w.nations.leviathan.food == food and not w.owners.has(t))
	return true
