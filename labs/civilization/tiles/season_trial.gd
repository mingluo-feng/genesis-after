extends SceneTree
## 每张正式预设图先均匀降雨 20 年，从同一份第 20 年末快照分支，逐地比较 30 年。
const Map = preload("res://map/region_world.gd")
const Farm = preload("settlement_trial.gd")
const PATTERNS = {"均匀":[25,25,25,25],"春雨集中":[70,10,10,10],"夏雨集中":[10,70,10,10],
	"秋雨集中":[10,10,70,10],"冬雨集中":[10,10,10,70]}
const YEARS = 30
var csv: FileAccess
var folder: String


func _init():
	folder = OS.get_cmdline_user_args()[0]
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas())).world_maps.regional
	csv = FileAccess.open(folder.path_join("seasons.csv"),FileAccess.WRITE)
	csv.store_csv_line(["地图","方案","年份","年初存水","降雨","蒸散","入海","年末存水","各地径流合计","百人平均产粮","不足百粮地区"])
	var report = {"patterns":PATTERNS,"years":YEARS,"cases":[]}
	for key in cfg.presets:
		var preset = cfg.presets[key]
		var map = Map.new()
		map.build(key,int(preset.get("sea",cfg.sea)),int(preset.get("hills",cfg.hills)),
			int(preset.get("regions",cfg.default_count)),cfg)
		var start = map.natural_world().state
		if report.cases.is_empty():
			_checks(start)
		for i in 20:
			var warm = Map.Nature.run(start,{"ecology":true,"rain_shares":PATTERNS["均匀"]})
			assert(warm.ok)
			start = warm.state
			start.year += 1
		var sample = _compare(start)
		assert(sample.runs.size() == PATTERNS.size())
		report.cases.append(sample)
	csv.close()
	var page = FileAccess.open(folder.path_join("seasons.html"),FileAccess.WRITE)
	var template = FileAccess.get_file_as_string("res://labs/civilization/tiles/seasons.html.in")
	page.store_string(template.replace("__DATA__",JSON.stringify(report).replace("<","\\u003c")))
	page.close()
	print("SEASONS PASS ",report.cases.size()," maps x ",PATTERNS.size()," patterns x ",YEARS," years")
	quit()


func _checks(state):
	var original = state.duplicate(true)
	for bad in [null,[],[10,20,70],[70,10,10,11],[90,5,6,-1],[25,25,25,25.0]]:
		var rejected = Map.Nature.run(state,{"rain_shares":bad})
		assert(not rejected.ok and rejected.state == original and rejected.events.is_empty())
	var opts = {"rain_shares":[0,0,0,100],"ecology":true}
	var r = Map.Nature.run(state,opts)
	assert(r.ok and state == original)
	var whole = Map.Nature.run(state,{"ecology":true})
	assert(not whole.local.values()[0].has("seasons"))
	for t in r.local:
		var row = r.local[t]
		assert(row.rain == whole.local[t].rain and row.rain == row.seasons[3].rain)
		assert(row.seasons[0].rain == 0 and row.seasons[1].rain == 0 and row.seasons[2].rain == 0)
	var reversed = state.duplicate(true)
	var ids = state.tiles.keys()
	ids.reverse()
	reversed.tiles.clear()
	for t in ids:
		reversed.tiles[t] = state.tiles[t]
	assert(Map.Nature.run(reversed,opts) == r)
	var saved = bytes_to_var(var_to_bytes(r.state))
	saved.year += 1
	r.state.year += 1
	assert(Map.Nature.run(saved,opts) == Map.Nature.run(r.state,opts))
	print("SEASON CHECKS PASS shares / annual totals / order / immutable / resume")


func _audit(row, area):
	var water = row.before
	var rain = 0
	var runoff = 0
	var evap = 0
	var demand = 0
	for s in row.seasons:
		assert(s.before == water and s.water >= 0 and s.pool >= 0 and s.evap >= 0 and s.runoff >= 0)
		water = s.water + s.pool
		assert(s.before + s.rain == water + s.evap + s.runoff)
		rain += s.rain
		evap += s.evap
		runoff += s.runoff
		demand += s.demand
	assert(water + row.incoming == row.after and rain == row.rain and runoff == row.runoff and evap == row.evap)
	assert(demand == (120 + row.heat) * area)


func _compare(start):
	var sample = {"seed":start.seed,"count":start.tiles.size(),"runs":[]}
	var climates = []
	for pattern in PATTERNS:
		var state = start.duplicate(true)
		var run = {"name":pattern,"sites":{},"yearly":[]}
		for t in state.tiles:
			run.sites[t] = {"water":[0.0,0.0,0.0,0.0],"rain":0.0,"runoff":0.0,"harvest":0.0,"short":0,"cover":0.0}
		var total = 0
		var short_years = 0
		var sea = 0
		for i in YEARS:
			var r = Map.Nature.run(state,{"rain_shares":PATTERNS[pattern],"ecology":true})
			assert(r.ok and r.state.year == state.year)
			var w = r.world
			assert(w.before + w.rain == w.after + w.evap + w.sea and w.eroded == w.deposit + w.sediment_sea)
			var harvest = Farm._samples(r)
			var food = 0
			var scarce = 0
			if sample.runs.is_empty():
				climates.append({})
			for t in state.tiles:
				var n = r.state.tiles[t].nature
				var row = r.local[t]
				_audit(row,n.area)
				if sample.runs.is_empty():
					climates[i][t] = [row.rain,row.heat]
				assert(climates[i][t] == [row.rain,row.heat])
				var site = run.sites[t]
				var value = harvest[t][3]
				food += value
				scarce += int(value < 100)
				site.short += int(value < 100)
				site.harvest += value / float(YEARS)
				site.rain += row.rain / float(n.area * YEARS)
				site.runoff += row.runoff / float(n.area * YEARS)
				site.cover += n.cover / (10.0 * YEARS)
				for j in 4:
					site.water[j] += row.seasons[j].water / float(n.area * YEARS)
			var mean = food / float(sample.count)
			run.yearly.append([mean,scarce,w.sea])
			csv.store_csv_line([start.seed,pattern,str(state.year),str(w.before),str(w.rain),str(w.evap),
				str(w.sea),str(w.after),str(w.runoff),str(mean),str(scarce)])
			total += food
			short_years += scarce
			sea += w.sea
			state = r.state
			state.year += 1
		assert(start.year == 21 and state.year == 21+YEARS)
		run.food = total / float(sample.count * YEARS)
		run.short = short_years / float(YEARS)
		run.sea = sea / float(YEARS)
		sample.runs.append(run)
		print(start.seed, " ",pattern," yield=%.2f short=%.2f sea=%.0f" % [run.food,run.short,run.sea])
	return sample
