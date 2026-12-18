extends SceneTree
## 从正式预设建局。云海四组只改两个开关，另三张地图测试同时开启。
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Kernel = preload("res://tests/regional_kernel.gd")
const CASES = [["云海",false,false],["云海",true,false],["云海",false,true],
	["云海",true,true],["南海",true,true],["重峦",true,true],["苍原",true,true]]


func _init():
	var args = OS.get_cmdline_user_args()
	var folder = args[0] if args.size() else "user://"
	var report = FileAccess.open(folder.path_join("joint.csv"),FileAccess.WRITE)
	assert(report)
	report.store_csv_line(["map","entities","habitat","years","first","held_years","resident_years",
		"deep_harvest","deep_final_pop","world_final_pop","spoilage","hunger_deaths"])
	var base = Sim.new()
	base.start("云海")
	var tested = 0
	for i in CASES.size():
		if args.size() > 1 and not str(i) in args.slice(1): continue
		var row = _case(base,CASES[i][0],CASES[i][1],CASES[i][2])
		assert(row != null)
		tested += 1
		report.store_csv_line(PackedStringArray(row))
		report.flush()
		print("JOINT ",row)
	report.close()
	assert(tested > 0)
	print("DEEP JOINT PASS")
	quit()


func _case(base,key,entities,comfort):
	var rules = base.cfg.world_maps.regional
	var p = rules.presets[key]
	var map = Sim.RegionWorld.new()
	map.build(key,int(p.get("sea",rules.sea)),int(p.get("hills",rules.hills)),int(p.get("regions",rules.default_count)),rules)
	map.enable_waters(map.Deep.VERSION)
	var setup = {"regions":map,"variant":"ruling"}
	if entities: setup.entities = Sim.EntityCatalog.defaults()
	if comfort: setup.habitat = Sim.Habitat.defaults()
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure(base.races,base.order))
	w.start(key)
	assert(w.world_setup.nutrition == Sim.Regional.Nutrition.VERSION)
	assert(w.world_setup.has("deep_rules") == (not comfort))
	assert(map.deep and w.history[0].deep == map.deep)
	var first = 0
	var held = 0
	var settled = 0
	var harvest = 0
	var residents = 0
	var spoilage = 0
	var starvation = 0
	for year in range(1,101):
		w.step()
		var frame = w.history.back()
		assert(frame.round == year and frame.deep == map.deep)
		assert(frame.has("entities") == entities and frame.has("habitat") == comfort)
		Kernel.audit(w)
		var ledger = w.surface_cycle.totals
		assert(ledger.before + ledger.rain == ledger.after + ledger.sea + ledger.evap)
		assert(ledger.eroded == ledger.deposit + ledger.sediment_sea)
		var b = ledger.biomass
		assert(b.opening + b.growth == b.closing + b.loss + b.taken)
		spoilage += frame.annual.spoilage
		starvation += frame.annual.hunger_deaths
		var hunger_deaths = 0
		for vital in frame.annual.vitals.values():
			assert(vital.get("deep_deaths",0) == 0)
			hunger_deaths += vital.get("hunger_deaths",0)
		assert(hunger_deaths == frame.annual.hunger_deaths)
		residents = 0
		for t in map.deep:
			var tile = w.local_state.tiles[t]
			assert(not frame.surface.has(t) and tile.deep_allowed == {"merfolk":true})
			if comfort:
				var e = frame.habitat.conditions[t]
				assert(e.deep and e.water_pressure == map.deep[t].water_pressure)
			if tile.owner:
				held += 1
				if not first: first = year
			harvest += tile.harvest
			for sid in tile.people:
				if tile.people[sid] <= 0: continue
				assert(sid == "merfolk")
				settled += 1
				residents += tile.people[sid]
		if year == 12:
			var stamp = Records.fingerprint(w)
			w.preview(w.nations.leviathan,[60,40,0])
			var copy = Records.restore(Records.store(w))
			assert(copy and copy.history == w.history and copy.local_state == w.local_state)
			var fork = Records.branch(copy,10)
			assert(fork and fork.world_setup == w.world_setup)
			fork.step()
			fork.step()
			assert(fork.history == w.history and Records.fingerprint(w) == stamp)
	if key == "云海": assert(first > 0 and settled > 0 and harvest > 0)
	return [key,entities,comfort,100,first,held,settled,harvest,residents,w.annual.pop_after,spoilage,starvation]
