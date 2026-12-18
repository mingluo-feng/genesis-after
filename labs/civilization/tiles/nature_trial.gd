extends SceneTree
const Regions = preload("res://map/region_world.gd")
const Nature = Regions.Nature
const Settlement = preload("settlement_trial.gd")
const YEARS = [1,10,100,1000]
var folder = ""
var ledger: FileAccess
var final_state: Dictionary


func _init():
	folder = OS.get_cmdline_user_args()[0].path_join("")
	var map = Regions.new()
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas())).world_maps.regional
	map.build("云海",int(cfg.sea),int(cfg.hills),int(cfg.default_count),cfg)
	var built = map.natural_world()
	assert(built.ok, str(built.get("error","")))
	var state = built.state
	assert(state.countries.is_empty() and state.tiles.size() == 160 and state.people_per_point == 100)
	var sample = Regions.Watershed.example(map,state.tiles)
	var route = sample.route
	assert(route.size() >= 3)
	var source = route[0]
	var sites = {}
	for t in state.tiles:
		var tile = state.tiles[t]
		var n = tile.nature
		assert(tile.people.is_empty() and not tile.owner and tile.food == 0 and not tile.has("harvest"))
		assert(tile.land.development.food_unit == 100 and tile.land_state.soil == 100)
		var exits = []
		for edge in n.channels.values():
			var dest = edge.to if edge.to else "大海"
			if dest not in exits:
				exits.append(dest)
		sites[t] = {"area":n.area,"height":n.height,"outlet":"、".join(exits),"capacity":n.capacity,
			"wet":n.wet,"heat":n.heat,"pond":n.pond_limit,"cover":n.cover}
	print(state.rules_version," ",state.seed," ",state.tiles.size()," regions ",route)
	_checks(state)
	var alt = state.duplicate(true)
	var changed = alt.tiles[source].nature
	changed.capacity = maxi(60, roundi(changed.capacity * 0.45))
	var picture = {"w":map.W,"h":map.H,"pixels":Marshalls.raw_to_base64(map.ids),
		"names":[""] + map.frozen.locations.map(func(row): return row[0]),"line":sample.pixels}
	var report = {"map":picture, "sites":sites, "route":route, "seed":state.seed,
		"version":state.rules_version,"changed":changed.capacity, "runs":[]}
	ledger = FileAccess.open(folder.path_join("water.csv"), FileAccess.WRITE)
	ledger.store_csv_line(PackedStringArray(["ecology","changed","year"] + Nature.SUMS))
	for ecology in [false, true]:
		report.runs.append(_pair(state, alt, ecology, route))
	ledger.close()
	report.drought = Settlement.drought(final_state)
	# 旧三地经济样本按陆路相邻，独立于自动选出的跨区河道。
	var history = Settlement.trial(final_state,["云浦","金丘","霜丘"],map)
	assert(not history.is_empty() and report.drought.size() == 55)
	var file = FileAccess.open(folder.path_join("settlement.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(history,"  "))
	file.close()
	var template = FileAccess.get_file_as_string("res://labs/civilization/tiles/nature.html.in")
	var page = FileAccess.open(folder.path_join("nature.html"),FileAccess.WRITE)
	page.store_string(template.replace("__DATA__",JSON.stringify(report).replace("<","\\u003c")))
	page.close()
	print("NATURE PASS 4 x 1000 years")
	quit()


func _checks(state):
	# 单独构造一个洼地和相邻的高地、沿海出口，检查回水与溢流。
	var small = {"year":1, "seed":"河谷", "countries":{}, "tiles":{}, "sentinel":[1]}
	var sample = state.tiles.values()[0]
	for i in 3:
		var tile = sample.duplicate(true)
		tile.near = [["1"],["0","2"],["1"]][i]
		tile.nature.merge({"height":[400,50,100][i],"coast":i==2,"area":1,"pool":0,
			"water":0,"topsoil":10000,"heat":1000,"wet":0},true)
		tile.nature.channels = {i:{"to":str(i+1) if i < 2 else "","next":i+1 if i < 2 else -1,"weight":1}}
		tile.nature.pond_limit = 208 if i == 1 else 8
		small.tiles[str(i)] = tile
	var pit = small.tiles["1"].nature
	var dry = Nature.run(small)
	assert(Nature.run(small,{"rain_percent":0}).world.rain == 0)
	assert(not Nature.run(small,{"rain_percent":-5}).ok)
	assert(dry == Nature.run(small,{"rain_percent":100}))
	assert(dry.ok and dry.local["1"].runoff == 0)
	pit.pool = 4000
	var wet = Nature.run(small)
	assert(wet.local["1"].pool == 208 and wet.local["2"].incoming == wet.local["1"].runoff)
	assert(wet.local["2"].runoff == dry.local["2"].runoff)
	assert(wet.state.year == 1 and wet.state.sentinel == [1] and pit.pool == 4000)
	wet.state.sentinel.append(2)
	assert(small.sentinel == [1])
	pit.water = -1
	var invalid = Nature.run(small)
	assert(not invalid.ok and invalid.state == small and invalid.events.is_empty())
	var snapshot = state.duplicate(true)
	for flag in [false,true]:
		var opts = {"ecology":flag}
		var original = Nature.run(state,opts)
		var rev = state.duplicate(true)
		var ids = state.tiles.keys()
		ids.reverse()
		rev.tiles.clear()
		for t in ids:
			rev.tiles[t] = state.tiles[t].duplicate(true)
			rev.tiles[t].near.reverse()
		var other = Nature.run(rev,opts)
		assert(other.events == original.events and other.world == original.world)
		for t in ids:
			other.state.tiles[t].near.reverse()
		assert(other.state == original.state and state == snapshot)
		var file = folder.path_join("resume.bin")
		var handle = FileAccess.open(file,FileAccess.WRITE)
		var next = original.state
		next.year += 1
		handle.store_var(next)
		handle.close()
		handle = FileAccess.open(file,FileAccess.READ)
		var restored = handle.get_var()
		handle.close()
		for year in range(2,12):
			var a = Nature.run(next,opts)
			var b = Nature.run(restored,opts)
			assert(a.ok and a == b)
			next = a.state
			restored = b.state
			next.year += 1
			restored.year += 1
	print("CHECKS PASS pit / order / immutable / resume")


func _audit(state, r, ecology, changed):
	assert(r.ok, str(r.get("error","")))
	assert(r.state.year == state.year and r.events.size() == state.tiles.size())
	var w = r.world
	assert(w.before + w.rain == w.evap + w.sea + w.after)
	assert(w.runoff == w.sea + w.incoming and w.eroded == w.deposit + w.sediment_sea)
	var line = PackedStringArray([str(int(ecology)), str(int(changed)), str(state.year)])
	for key in Nature.SUMS:
		line.append(str(w[key]))
	ledger.store_csv_line(line)
	for t in state.tiles:
		var old = state.tiles[t].nature
		var tile = r.state.tiles[t]
		var n = tile.nature
		var b = r.local[t]
		var sent = 0
		var moved = 0
		for p in b.flows:
			var segment = b.flows[p]
			assert(segment.to == old.channels[p].to and segment.water > 0 and segment.sediment >= 0)
			sent += segment.water
			moved += segment.sediment
		assert(sent == b.runoff and moved == b.eroded)
		assert(b.before == old.water + old.pool and b.after == n.water + n.pool)
		assert(b.before + b.incoming + b.rain == b.after + b.evap + b.runoff)
		assert(n.water >= 0 and n.water <= (old.capacity + (roundi(old.cover * 0.1) if ecology else 0)) * n.area)
		assert(n.pool >= 0 and b.pool <= n.pond_limit * n.area)
		assert(n.topsoil == old.topsoil + b.renewed + b.deposit - b.eroded - b.buried)
		assert(n.cover >= 0 and n.cover <= 1000 and tile.land_state.soil >= 0 and tile.land_state.soil <= 100)
		assert(tile.people.is_empty() and not tile.owner and not tile.food)


func _frame(r):
	var frame = {"world":r.world, "tiles":{}}
	var forest = 0
	var bare = 0
	var dry = 0
	var min_soil = 100
	for t in r.state.tiles:
		var tile = r.state.tiles[t]
		var n = tile.nature
		var b = r.local[t]
		frame.tiles[t] = [n.water,n.pool,b.rain,b.evap,b.incoming,b.runoff,n.cover,tile.land_state.soil,b.eroded,b.deposit]
		forest += int(n.cover >= 600)
		bare += int(n.cover < 100)
		dry += int(n.water == 0)
		min_soil = mini(min_soil,tile.land_state.soil)
	frame.stats = [forest,bare,dry,min_soil]
	return frame


func _pair(initial, alternative, ecology, route):
	var pair = {"frames":{}, "first":{}, "trace":{}, "sea":[0,0], "evap":[0,0]}
	var states = [initial.duplicate(true), alternative.duplicate(true)]
	for year in range(1,1001):
		var results = []
		for k in 2:
			var r = Nature.run(states[k], {"ecology":ecology})
			_audit(states[k], r, ecology, k == 1)
			results.append(r)
			pair.sea[k] += r.world.sea
			pair.evap[k] += r.world.evap
			states[k] = r.state
			states[k].year += 1
		var a = results[0]
		var b = results[1]
		assert(a.world.rain == b.world.rain)
		for t in route:
			var x = a.local[t]
			var y = b.local[t]
			if not pair.first.has(t) and (x.after != y.after or x.runoff != y.runoff or x.incoming != y.incoming):
				pair.first[t] = year
				pair.trace[t] = [x.incoming,y.incoming,x.runoff,y.runoff,x.after,y.after]
		if year in YEARS:
			pair.frames[year] = [_frame(a), _frame(b)]
			print("eco=",ecology," y=",year," water=",a.world.after," / ",b.world.after,
				" cover>=60%,<10%,dry,min_soil=",pair.frames[year][0].stats)
	assert(pair.first.has(route[1]) and pair.first.has(route[0]))
	if ecology:
		final_state = states[0]
	print("first=",pair.first," trace=",pair.trace," sea=",pair.sea," evap=",pair.evap)
	return pair
