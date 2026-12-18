extends "res://tests/originium_surface.gd"
## 607523f 对照。按样本独立运行，避免前一局影响内存峰值。

func _sample(key):
	if key in ["plants","basins"]:
		var w = Sim.new(false)
		var m = Sim.RegionWorld.new()
		var rules = w.cfg.world_maps.regional
		m.build_tiles("云海",int(rules.sea),int(rules.hills),int(rules.default_count),rules)
		var pack = Sim.SurfaceCycle.SurfaceWorld.Native.build(m,key=="plants",key=="basins")
		var error = Sim.SurfaceCycle.Laws.problem(pack,m)
		assert(not error,str(error))
		var options = {"regions":m,"surface_cycle":Sim.SurfaceCycle.VERSION,"tile_laws":pack}
		if m.deep: options.deep_rules = Sim.Habitat.defaults()
		assert(w.set_world(options))
		assert(w.configure_templates(w.catalog.initial))
		w.start(m.key)
		return w
	if key in ["small","large"]:
		var w = Sim.new(false)
		var m = Sim.RegionWorld.new()
		var partition = Sim.RegionWorld.PartitionMap.P.preset("规则六边形")
		m.build_tiles("分区",0,58,40 if key=="small" else 240,w.cfg.world_maps.regional,{"partition":partition})
		assert(w.set_world({"regions":m,"surface_cycle":Sim.SurfaceCycle.VERSION}))
		assert(w.configure_templates(w.catalog.initial))
		w.start(m.key)
		return w
	var base = Sim.new()
	base.start("云海")
	if key=="normal": return base
	var setup = base.world_setup.duplicate(true)
	if key=="legacy":
		for k in ["surface_cycle","tile_laws","nutrition"]: setup.erase(k)
		var old = Sim.new(false)
		assert(old.set_world(setup) and old.configure(base.races,base.order))
		old.start_recorded(base.master)
		assert(not old.surface_cycle)
		return old
	else:
		assert(key=="traits")
		for d in setup.regions.biomes.types.values():
			d.features = [Types.Features.examples()[1]]
		Types.bind_initial(setup.tile_laws,Types.initial_fields(setup.regions.biomes,{}))
	return _world(base,setup)


func _initialize():
	var args = OS.get_cmdline_user_args()
	var key = args[0]
	var years = int(args[1])
	var start = Time.get_ticks_msec()
	var w = _sample(key)
	var elapsed = Time.get_ticks_msec()-start
	var times = []
	var frames = []
	var size = 0
	for year in range(years+1):
		if year:
			start = Time.get_ticks_usec()
			w.step()
			times.append((Time.get_ticks_usec()-start)/1000.0)
		assert(w.history.size()==year+1)
		if key in ["plants","basins"]:
			var laws = w.surface_cycle.law_system
			assert(not laws.pending.error,str(laws.pending.error))
			if year:
				var water = w.surface_cycle.totals
				assert(water.before+water.rain==water.after+water.evap+water.sea+water.get("withdrawn",0))
		var page = JSON.stringify(w.history.back())
		size += page.to_utf8_buffer().size()
		frames.append([page.sha256_text(),Records.fingerprint(w)])
		if year%10==0: print(key," ",year," ",frames.back()[0])
	var data = {"frames":frames,"orders":w.commands,"line":w.journal.line}
	var path = "user://%s-%d.json" % [key,years]
	var file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var peak = OS.get_static_memory_peak_usage()
	var name = Records.store(w)
	print("slot ",name)
	start = Time.get_ticks_msec()
	var replay = Records.restore(name)
	var load_ms = Time.get_ticks_msec()-start
	assert(replay and replay.history==w.history)
	times.sort()
	print("BASELINE PASS ",[key,w.land.size(),years,elapsed,times[ceili(years*.5)-1],times[ceili(years*.95)-1],peak,size,load_ms,JSON.stringify(frames).sha256_text()])
	quit()
