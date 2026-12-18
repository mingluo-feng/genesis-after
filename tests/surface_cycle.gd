extends SceneTree
## 正式局地表随年份推进，旧局、行动预览、读档和分支保持可重复。
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	var w = Sim.new()
	w.start("云海")
	var old = Sim.new(false)
	var setup = w.world_setup.duplicate(true)
	setup.erase("nutrition")
	setup.erase("surface_cycle")
	setup.erase("tile_laws")
	setup.erase("entities")
	assert(old.set_world(setup) and old.configure(w.races,w.order))
	old.start_recorded(w.master)
	assert(not old.surface_cycle and not old.history[0].has("surface"))
	setup.surface_cycle = "surface-3"
	assert(not Sim.new(false).set_world(setup))
	var first = w.history[0].duplicate(true)
	var geo = w.geography.frozen.duplicate(true)
	var stamp = Records.fingerprint(w)
	var home = w.capital_site(w.order[0])
	var clock = w.surface_cycle
	assert(first.surface.size() == w.capacity and first.surface[home].rain == -1)
	assert(w.land.keys().all(func(t): return first.surface.has(t) == (w.land[t] != "水域")))
	var lab = w.geography.natural_world()
	assert(lab.ok and lab.state.tiles.size() == first.surface.size())
	for t in first.surface:
		assert(lab.state.tiles[t].nature == clock.state.tiles[t].nature)
		assert(lab.state.tiles[t].near == clock.state.tiles[t].near)
	w.preview(w.nations[w.order[0]],[60,40,0])
	assert(clock.state.year == 1 and stamp == Records.fingerprint(w))
	var farming = false
	var forestry = false
	var roads = false
	for year in range(1,21):
		w.step()
		old.step()
		assert(clock.state.year == w.turn and w.turn == year+1)
		var ledger = clock.totals
		assert(ledger.before + ledger.rain == ledger.after + ledger.sea + ledger.evap)
		assert(ledger.eroded == ledger.deposit + ledger.sediment_sea)
		var b = ledger.biomass
		assert(b.opening + b.growth == b.closing + b.loss + b.taken)
		var frame = w.history.back()
		for t in frame.surface:
			var s = frame.surface[t]
			assert(s.percent == 100-maxi(s.drought,s.flood))
			assert(frame.tiles[t].land_state.soil == clock.state.tiles[t].land_state.soil)
			assert(s.rain > 0 and s.water >= 0 and s.pool >= s.retained)
			assert(s.cover >= 0 and s.cover <= 1000 and s.fields >= 0 and s.fields <= 650)
			farming = farming or s.fields > 0
			forestry = forestry or (s.cut > 0 and s.fields <= w.history[-2].surface[t].fields)
			roads = roads or frame.tiles[t].land_state.road > 0
	assert(farming and forestry and roads)
	assert(w.history[0] == first and w.geography.frozen == geo)
	assert(Records.restore(Records.store(old)).history == old.history)
	var replay = Records.restore(Records.store(w))
	assert(replay.history == w.history and replay.surface_cycle.state == clock.state)
	var branch = Records.branch(w,7)
	assert(branch.history.back() == w.history[7])
	branch.step()
	assert(branch.history.back() == w.history[8] and w.history.size() == 21)
	for file in OS.get_cmdline_user_args():
		var data = JSON.parse_string(FileAccess.get_file_as_string(file))
		var legacy = Records.restore_data(data)
		assert(legacy and not legacy.world_setup.has("nutrition") and Records.fingerprint(legacy) == data.result)
		print("PREVIOUS SAVE PASS ",data.result)
	print("SURFACE CYCLE PASS 20 years / pack version / water / cover / feedback / old save / replay / branch")
	quit()
