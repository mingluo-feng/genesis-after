extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Regional = Sim.Regional
const Pop = Regional.Population


func _init():
	for arg in OS.get_cmdline_user_args():
		if arg.ends_with(".replay"):
			var prior = Records.restore(arg)
			assert(prior and prior.geography.frozen.waters=="coast-1" and not prior.geography.deep)
			var old_branch = Records.branch(prior,2)
			assert(old_branch and not old_branch.world_setup.has("deep_rules"))
			old_branch.step()
			assert(old_branch.history.back()==prior.history[3])
			print("OLD COAST PASS year=",prior.history.back().round)
	var base = Sim.new()
	base.start("云海")
	var map = Sim.RegionWorld.new()
	map.build("云海",0,58,160,base.cfg.world_maps.regional)
	map.enable_waters(map.Deep.VERSION)
	assert(not map.deep.is_empty())
	var t = map.deep.keys().filter(func(x): return map.near[x].any(func(n): return not map.deep.has(n))).front()
	var port = map.near[t].filter(func(n):return not map.deep.has(n)).front()
	var cap = map.near[port].filter(func(n):return map.land[n]!="水域").front()
	_custom(map,t)
	for comfort in [false,true]:
		_fixture(map,t,port,cap,comfort)
	var custom = Sim.Habitat.defaults()
	custom.profiles.merfolk.pressure_limit = 0
	var modified = Sim.new(false)
	assert(modified.set_world({"regions":map,"habitat":custom}) and modified.configure_templates(["leviathan","chong"]))
	modified.start("云海")
	assert(not modified.local_state.tiles[t].deep_allowed.has("merfolk"))
	var w = Sim.new(false)
	assert(w.set_world({"regions":map,"habitat":Sim.Habitat.defaults(),"variant":"ruling"}))
	assert(w.configure(base.races,base.order))
	w.start("云海")
	assert(w.history[0].deep==map.deep and w.habitat.current[t].deep)
	var stamp = Records.fingerprint(w)
	w.preview(w.nations[w.order[0]],[60,40,0])
	assert(Records.fingerprint(w)==stamp)
	var first = 0
	var harvested = 0
	var years = 0
	for year in range(1,101):
		w.step()
		assert(w.history.back().round==year)
		assert(w.annual.pop_before+w.annual.births-w.annual.deaths==w.annual.pop_after)
		assert(w.annual.materials_before==w.annual.materials_after+w.annual.materials_used)
		for zone in map.deep:
			var tile = w.local_state.tiles[zone]
			if not tile.owner: continue
			years += 1
			if not first: first = year
			harvested += tile.harvest
			for sid in tile.people:
				assert(not tile.people[sid] or tile.deep_allowed.has(sid))
		if year==10:
			var replay = Records.restore(Records.store(w))
			assert(replay and replay.history==w.history and replay.geography.district_ids==map.district_ids)
			var branch = Records.branch(w,4)
			branch.step()
			assert(branch.history.back()==w.history[5])
			print("DEEP REPLAY PASS")
	print("DEEP CENTURY first=",first," held-years=",years," harvest=",harvested," pop=",w.annual.pop_after)
	assert(first and harvested)
	print("DEEP WATER PASS")
	quit()


func _custom(map,t):
	var country = Sim.Packs.builtin("leviathan")
	country.id = "user_1234567890abcdef12345678"
	var profile = {"name":"渊民","description":"深水定居","traits":["farming"],
		"habitat":{"breath":"water","deep":true,"pressure_limit":map.deep[t].water_pressure}}
	var sid = Regional.Residents.Species.key(profile)
	country.species = sid
	country.custom_species = profile
	var roster = {country.id:country,"chong":Sim.Packs.builtin("chong")}
	var w = Sim.new(false)
	assert(w.set_world({"regions":map}) and w.configure(roster))
	w.start("云海")
	assert(w.local_state.tiles[t].deep_allowed.has(sid))
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.local_state==w.local_state)
	var disabled = Sim.new(false)
	var override = {"format":"habitat-1","profiles":{"*":{},sid:{"pressure_limit":0,"deep":false}}}
	assert(disabled.set_world({"regions":map,"habitat":override}) and disabled.configure(roster))
	disabled.start("云海")
	assert(not disabled.local_state.tiles[t].deep_allowed.has(sid))
	assert(disabled.habitat.profiles[sid].breath=="water" and disabled.habitat.profiles[sid].pressure_limit==0)
	print("DEEP CUSTOM PASS inherited / pressure boundary / zero / false / replay")


func _fixture(map,t,port,cap,comfort):
	var w = Sim.new(false)
	var cfg = {"regions":map,"capitals":{"leviathan":cap}}
	if comfort: cfg.habitat = Sim.Habitat.defaults()
	assert(w.set_world(cfg) and w.configure_templates(["leviathan","chong"]))
	w.start("云海")
	var c = w.nations.leviathan
	var s = w.local_state
	var tile = s.tiles[t]
	assert(tile.deep_allowed=={"merfolk":true})
	assert(tile.land.attributes.water_pressure==map.deep[t].water_pressure)
	assert(tile.land.habitat==map.Deep.layout(map.deep[t],s.people_per_point).habitat)
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.local_state==s)
	Regional.transfer(s,port,c.id)
	c.land.append(port)
	w.owners[port]=c.id
	var coast = s.tiles[port]
	coast.people = {"human":100}
	Regional.sync(s,c)
	c.tech=10
	assert(w.water_problem(c,"explore",t)=="" and w.water_problem(c,"expand",t)!="")
	coast.people["merfolk"] = 60
	Regional.sync(s,c)
	var plan = w.voyage(c,t)
	assert(plan.available==60 and plan.groups=={"merfolk":60} and plan.deep)
	assert(not w.water_problem(c,"expand",t))
	Regional.transfer(s,t,c.id)
	c.land.append(t)
	w.owners[t] = c.id
	var party = {}
	var count = Regional.expedition(s,c,t,party,w.habitat,plan)
	assert(count==15 and tile.people.merfolk==15 and not tile.people.get("human",0))
	var moved = Pop.run(s,{"moves":[{"from":port,"to":t,"species":"human","count":7},
		{"from":port,"to":t,"species":"merfolk","count":4}]})
	assert(moved.ok and moved.world.flows.deaths==7 and moved.state.tiles[t].people.human==0)
	assert(moved.state.tiles[t].people.merfolk==19 and moved.events[1].data.reason=="deep_water")
	# 直接构造已有混居，模拟一批未经过自动择居筛选的居民进入海底。
	tile.people["human"] = 7
	tile.food = 40
	Regional.sync(s,c)
	var result = Regional.run(w)
	assert(result.ok and not result.state.tiles[t].people.human and result.state.tiles[t].people.merfolk>0)
	assert(result.events.any(func(e):return e.kind=="death" and e.data.get("reason")=="deep_water" and e.data.count==7))
	assert(result.tiles[t].economy.production.by_species.human.labor==0)
	w.close_year()
	var annual = w.history.back().annual
	assert(annual.vitals[t].deep_deaths==7 and annual.vitals[t].get("hunger_deaths",0)==0)
	assert(annual.pop_before+annual.births-annual.deaths==annual.pop_after)
	assert(not w.local_state.tiles[t].people.human and w.local_state.tiles[t].people.merfolk>0)
	w.close_year()
	assert(w.history.back().annual.vitals.get(t,{}).get("deep_deaths",0)==0)
	assert(w.history[1].annual.vitals[t].deep_deaths==7)
	print("DEEP MIX PASS comfort=",comfort," pressure=",plan.pressure," arrived=",count," deaths=7")
