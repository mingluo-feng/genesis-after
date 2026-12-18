extends SceneTree
## 每个进程只跑一个种子和一个版本，避免长局历史与快照相互占用内存。
const Sim = preload("res://simulation/core/simulation.gd")


func _init():
	var args = OS.get_cmdline_user_args()
	var key = args[0] if args.size() else "云海"
	var version = args[1] if args.size() > 1 else Sim.SurfaceCycle.VERSION
	var years = int(args[2]) if args.size() > 2 else 100
	var rain = int(args[3]) if args.size() > 3 else 100
	var duration = int(args[4]) if args.size() > 4 else 5
	assert(duration > 0 and rain in range(0,501) and version==Sim.SurfaceCycle.VERSION)
	var w = Sim.new()
	w.start(key)
	if version != w.world_setup.surface_cycle or args.has("old"):
		var old = Sim.new(false)
		var setup = w.world_setup.duplicate(true)
		setup.surface_cycle = version
		setup.erase("nutrition")
		assert(old.set_world(setup) and old.configure(w.races,w.order))
		old.start_recorded(key)
		w = old
	var params = w.world_setup.duplicate()
	params.erase("surface_cycle")
	params.erase("nutrition")
	var line = {"seed":key,"version":version,"years":years,"setup":JSON.stringify(params).sha256_text().left(12),
		"harvest":0,"need":0,"short":0,"made":0,"used":0,"lost":0,"deaths":0,"births":0,
		"dry":0,"flood":0,"land":0,"limited":0,"soil":0,"cover":0,"grain_lost":0,"eroded":0}
	line.rain = rain
	line.duration = duration
	line.nutrition = w.world_setup.get("nutrition","old")
	var path = "user://balance-%s-%s-%d-%d%s.csv" % [key.validate_filename(),version,rain,duration,"-old" if args.has("old") else ""]
	var csv = FileAccess.open(path,FileAccess.WRITE)
	csv.store_line("year,population,food,harvest,need,shortage,materials_made,materials_used,lands,weather_loss,land_grain,field_before,field_after,cover,damaged,failed,dryland_count,dryland_loss,dryland_damage,river_count,river_loss,river_damage,births,deaths,hunger_deaths,refugees,hungry,recovering,spoilage,exempt,migrants")
	# 按开局水系固定取样，即使灾中停耕或人口迁出也不替换样本。
	var groups = {}
	if w.surface_cycle.climate:
		for t in w.surface_cycle.climate.sites:
			var source = w.surface_cycle.climate.sites[t]
			if source.river: groups[t] = "river"
			elif not source.basin: groups[t] = "dryland"
	for year in range(1,years+1):
		if rain != 100 and year >= 11 and year <= 10+duration: w.surface_cycle._forecast(rain)
		w.step()
		var f = w.history.back()
		assert(f.round == year)
		var a = f.annual
		for k in ["harvest","need","deaths","births"]: line[k] += a[k]
		line.short += a.shortage
		line.made += a.materials_made
		line.used += a.materials_used
		for c in f.nations.values():
			if c.balance.get("turn") == year: line.lost += c.balance.lost
		var prev = w.history[-2]
		var grain = 0
		var stock = 0
		var prior_loss = line.grain_lost
		var field = [0,0,0,0,0,0]
		var sample = {"dryland":[0,0,0],"river":[0,0,0]}
		var ledger = w.surface_cycle.totals
		assert(ledger.before+ledger.rain == ledger.after+ledger.evap+ledger.sea)
		assert(ledger.eroded == ledger.deposit+ledger.sediment_sea)
		var bio = ledger.biomass
		assert(bio.opening+bio.growth == bio.closing+bio.loss+bio.taken)
		for t in f.tiles:
			var tile = f.tiles[t]
			assert(tile.food >= 0 and tile.materials >= 0)
			grain += tile.harvest
			stock += tile.materials - prev.tiles[t].materials
			if not f.surface.has(t): continue
			var s = f.surface[t]
			field[0] += tile.harvest
			field[1] += s.get("field_before",0)
			field[2] += s.get("field_after",0)
			field[3] += s.cover
			field[4] += int(s.get("damage",0)>0)
			field[5] += int(s.get("percent",100)==0)
			if groups.has(t):
				var group = sample[groups[t]]
				group[0] += 1
				group[1] += 100-s.percent
				group[2] += s.damage
			if not tile.owner: continue
			line.land += 1
			line.soil += tile.land_state.soil
			line.cover += s.cover
			line.dry += int(s.get("drought",0)>0)
			line.flood += int(s.get("flood",0)>0)
			line.limited += s.get("unmade",0)
			line.grain_lost += s.get("grain_lost",0)
			line.eroded += int(s.get("natural_soil_delta",0)<0)
		assert(grain == a.harvest and stock == a.materials_made-a.materials_used)
		assert(a.consumed + a.shortage == a.need and a.sent == a.received + a.loss)
		assert(a.food_before+a.harvest == a.food_after+a.consumed+a.loss+a.overflow+a.get("spoilage",0))
		assert(a.pop_before+a.births-a.deaths == a.pop_after)
		assert(a.get("refugees",0) <= a.migrants and a.get("hunger_deaths",0) <= a.deaths)
		var summary = [year,a.pop_after,a.food_after,a.harvest,a.need,a.shortage,a.materials_made,a.materials_used,f.owners.size(),line.grain_lost-prior_loss]
		var people = [a.births,a.deaths,a.get("hunger_deaths",0),a.get("refugees",0),a.get("hungry",0),
			a.get("recovering",0),a.get("spoilage",0),a.get("exempt",0),a.migrants]
		csv.store_line(",".join(summary+field+sample.dryland+sample.river+people))
		if year in [1,10,25,50,100]: line[str(year)] = a.pop_after
	csv.close()
	line.food = w.annual.food_after
	line.alive = w.nations.values().filter(func(c):return not c.has("fell")).size()
	line.held = w.owners.size()
	print("BALANCE ",JSON.stringify(line))
	quit()
