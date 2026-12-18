extends SceneTree
## 同年同地天气配对。只在年末改变植被，次年才能影响水土。
const Map = preload("res://map/region_world.gd")
const Nature = Map.Nature
const LABELS = ["自然演替","持续高采","高采百年后停采","留三成采百年","仅上游采百年","持续低采"]
const FRAMES = [1,10,100,101,102,110,150,200,201,210,225,250,300,500,1000]
const QUOTA = 50
const LIGHT = 15
var csv: FileAccess
var area = 0
var route: Array
var trace = {}
var report = {"frames":FRAMES,"labels":LABELS,"years":[],"sites":{},"samples":{}}


func _init():
	var folder = OS.get_cmdline_user_args()[0]
	var map = Map.new()
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas())).world_maps.regional
	map.build("云海",int(cfg.sea),int(cfg.hills),int(cfg.default_count),cfg)
	var built = map.natural_world()
	assert(built.ok)
	var start = built.state
	route = Map.Watershed.example(map,start.tiles).route
	assert(route.size() >= 3)
	_checks(start)
	var all = {}
	var light = {}
	var protected = {}
	var upstream = {route[0]:{"quota":QUOTA}}
	for t in start.tiles:
		var n = start.tiles[t].nature
		area += n.area
		report.sites[t] = n.area
		all[t] = {"quota":QUOTA}
		light[t] = {"quota":LIGHT}
		protected[t] = {"quota":QUOTA,"reserve":300}
	report.merge({"seed":start.seed,"version":start.rules_version,"route":route,"area":area,"quota":QUOTA,"light":LIGHT})
	csv = FileAccess.open(folder.path_join("resources.csv"),FileAccess.WRITE)
	csv.store_csv_line(PackedStringArray(["year","case"] + Nature.BIOMASS + Nature.SUMS + ["dense","bare","near_control"]))
	var states = []
	states.resize(LABELS.size())
	states.fill(start)
	for year in range(1,1001):
		var results = []
		var lines = []
		var orders = [{},all,all,protected,upstream,light]
		for k in LABELS.size():
			var active = year > 100 and (year <= 200 or k in [1,5])
			var requests = orders[k] if active else {}
			var state = states[k]
			var r
			# 共同前史及相同采集指令只结算一次，首次分叉时由 Nature.run 生成副本。
			if year <= 100 and k > 0:
				r = results[0]
			elif k == 2 and year <= 200:
				r = results[1]
			else:
				r = Nature.run(state,{"ecology":true,"gather":requests})
			assert(r.ok and state.year == year and r.state.year == year)
			if year == 101 and k > 0:
				assert(r.world.runoff == results[0].world.runoff and r.world.eroded == results[0].world.eroded)
			if year == 201 and k == 2:
				assert(r.world.biomass.taken == 0 and r.world.runoff == results[1].world.runoff)
			results.append(r)
			lines.append(_audit(state,r,results[0],requests,k))
			states[k] = r.state
		_record(year,results,lines)
		for state in states:
			state.year = year + 1
	csv.close()
	assert(trace.has(route[1]) and trace[route[1]].year == 102)
	report.trace = trace
	var template = FileAccess.get_file_as_string("res://labs/civilization/tiles/resources.html.in")
	assert(template.contains("__DATA__"))
	var page = FileAccess.open(folder.path_join("resources.html"),FileAccess.WRITE)
	page.store_string(template.replace("__DATA__",JSON.stringify(report).replace("<","\\u003c")))
	page.close()
	print("RESOURCES PASS ",LABELS.size()," x 1000 years / ",start.tiles.size()," sites / ",trace.size()," river sites")
	quit()


func _checks(state):
	var original = state.duplicate(true)
	var t = route[0]
	for bad in [null,[],{"无此地":{"quota":1}},{t:5},{t:{}},{t:{"quota":-1}},
			{t:{"quota":5.0}},{t:{"quota":1,"reserve":1001}},{t:{"quota":1,"floor":2}}]:
		var rejected = Nature.run(state,{"ecology":true,"gather":bad})
		assert(not rejected.ok and rejected.state == original and rejected.events.is_empty())
	assert(not Nature.run(state,{"gather":{}}).ok)
	var opts = {"ecology":true,"rain_shares":[10,70,10,10]}
	var base = Nature.run(state,opts)
	assert(not base.world.has("biomass"))
	opts.gather = {t:{"quota":1000,"reserve":1000}}
	var protected = Nature.run(state,opts)
	assert(protected.state == base.state and protected.world.biomass.taken == 0)
	opts.gather[t].reserve = 0
	var cut = Nature.run(state,opts)
	assert(cut.state.tiles[t].nature.cover == 0 and cut.local[t].biomass.taken == base.local[t].cover)
	assert(cut.local[t].biomass.taken > 0 and cut.world.runoff == base.world.runoff)
	assert(state == original)
	var reverse = state.duplicate(true)
	reverse.tiles.clear()
	var ids = state.tiles.keys()
	ids.reverse()
	for id in ids:
		reverse.tiles[id] = state.tiles[id]
	assert(Nature.run(reverse,opts) == cut)
	var restored = bytes_to_var(var_to_bytes(cut.state))
	for i in 5:
		cut.state.year += 1
		restored.year += 1
		cut = Nature.run(cut.state,opts)
		var next = Nature.run(restored,opts)
		assert(cut == next)
		restored = next.state
	print("RESOURCE CHECKS PASS invalid / reserve / exhaustion / seasons / order / immutable / resume")


func _audit(state,r,base,requests,k):
	var w = r.world
	var b = w.biomass
	assert(w.before + w.rain == w.after + w.evap + w.sea)
	assert(w.eroded == w.deposit + w.sediment_sea)
	assert(b.opening + b.growth == b.closing + b.taken + b.loss and b.requested == b.taken + b.unfilled)
	var dense = 0
	var bare = 0
	var close = 0
	var closing = 0
	var taken = 0
	for t in state.tiles:
		var prev = state.tiles[t]
		var tile = r.state.tiles[t]
		var n = tile.nature
		var row = r.local[t]
		var m = row.biomass
		var order = requests.get(t,{})
		assert(m.opening == prev.nature.cover and m.closing == n.cover and n.cover == row.cover)
		assert(m.opening + m.growth - m.loss == m.closing + m.taken)
		assert(m.requested == order.get("quota",0) and m.requested == m.taken + m.unfilled)
		assert(m.taken == mini(m.requested,maxi(0,n.cover + m.taken - order.get("reserve",0))))
		assert(n.cover >= 0 and n.cover <= 1000 and tile.materials == prev.materials)
		assert(row.rain == base.local[t].rain and row.heat == base.local[t].heat)
		assert(n.topsoil == prev.nature.topsoil + row.renewed + row.deposit - row.eroded - row.buried)
		assert(row.before + row.incoming + row.rain == row.after + row.evap + row.runoff)
		closing += n.area * n.cover
		taken += n.area * m.taken
		dense += int(n.cover >= 600)
		bare += int(n.cover < 100)
		close += int(absi(n.cover - base.local[t].cover) <= 20)
	assert(b.closing == closing and b.taken == taken)
	var line = PackedStringArray([str(state.year),LABELS[k]])
	for key in Nature.BIOMASS:
		line.append(str(b[key]))
	for key in Nature.SUMS:
		line.append(str(w[key]))
	line.append_array(PackedStringArray([str(dense),str(bare),str(close)]))
	csv.store_csv_line(line)
	return [b.closing / (10.0*area),b.taken / (10.0*area),dense,bare,w.eroded,w.sea,close]


func _record(year,results,lines):
	report.years.append(lines)
	var base = results[0]
	var upstream = results[4]
	for t in route:
		var a = base.local[t]
		var b = upstream.local[t]
		if not trace.has(t) and (a.incoming != b.incoming or a.deposit != b.deposit or a.runoff != b.runoff or a.eroded != b.eroded):
			trace[t] = {"year":year,"incoming":[a.incoming,b.incoming],"deposit":[a.deposit,b.deposit],
				"runoff":[a.runoff,b.runoff],"eroded":[a.eroded,b.eroded]}
	if year in FRAMES:
		var sample = {}
		for t in base.state.tiles:
			sample[t] = []
			for r in results:
				var n = r.state.tiles[t].nature
				var row = r.local[t]
				sample[t].append([n.cover,row.biomass.taken,n.water,row.runoff,row.eroded,row.deposit,n.topsoil])
		report.samples[year] = sample
		print("year ",year," ",lines)

