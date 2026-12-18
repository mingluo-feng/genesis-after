extends SceneTree
const Trial = preload("residents.gd")
const Farm = Trial.Farm
const Fixture = preload("resident_fixture.gd")
const YEARS = 100
const CASES = {
	"只耕作":{"priority":"none"},
	"库存养地":{},
	"两成工业养地":{"industry":20},
	"两成工业修路":{"industry":20,"priority":"road"},
	"四成工业修路":{"industry":40,"priority":"road"},
	"四成工业留三成":{"industry":40,"priority":"road","reserve":300},
	"四成工业免原料":{"industry":40,"priority":"road","raw":false},
	"四成工业缺粮回田":{"industry":40,"priority":"road","food_first":true}
}
var sim
var sites = []
var csv: FileAccess


func _init():
	var folder = OS.get_cmdline_user_args()[0]
	var fixture = Fixture.new()
	sim = fixture.sim
	sites = fixture.sites
	var map = fixture.map
	var start = fixture.start
	var state = fixture.opening()
	var report = {"seed":start.seed,"version":start.rules_version,"sites":sites,"start":state.year,"places":{},
		"years":YEARS,"cases":[],"raw":Trial.RAW_PER_UNIT}
	for t in sites:
		var tile = state.tiles[t]
		report.places[t] = {"kind":map.land[t],"pop":Trial.World.Growth._population(tile),
			"owner":tile.owner,"area":tile.nature.area,"cover":tile.nature.cover,"stock":tile.materials,"food":tile.food}
	print("opening ",report.places)
	_checks(state)
	csv = FileAccess.open(folder.path_join("residents.csv"),FileAccess.WRITE)
	var original = state.duplicate(true)
	var climates = []
	for label in CASES:
		var branch = state
		var lines = []
		var missed = 0
		for i in YEARS:
			var r = Trial.run(branch,CASES[label],sim)
			assert(r.ok,str(r.get("error","")))
			var rows = fixture.audit(branch,r)
			var climate = sites.map(func(t):return [r.water[t].rain,r.water[t].heat])
			if report.cases.is_empty():
				climates.append(climate)
			assert(climates[i] == climate)
			for t in sites:
				if i == 0 and t == sites.front() and report.cases.is_empty():
					csv.store_csv_line(PackedStringArray(["case","year","tile"] + rows[t].keys()))
				var line = PackedStringArray([label,str(branch.year),t])
				for value in rows[t].values():
					line.append(str(value))
				csv.store_csv_line(line)
			lines.append({"tiles":rows,"ore":r.state.resident_ore,"mined":r.industry[Farm.WEST].mined,
				"farm_cost":r.industry[Farm.WEST].farm_cost})
			missed += r.world.shortage
			branch = r.state
		assert(original == state and branch.year == state.year + YEARS)
		report.cases.append({"name":label,"policy":CASES[label],"lines":lines})
		print(label," pop=",sites.map(func(t):return lines.back().tiles[t].end_pop)," total shortage=",missed)
	csv.close()
	var template = FileAccess.get_file_as_string("res://labs/civilization/tiles/residents.html.in")
	assert(template.contains("__DATA__"))
	var page = FileAccess.open(folder.path_join("residents.html"),FileAccess.WRITE)
	page.store_string(template.replace("__DATA__",JSON.stringify(report).replace("<","\\u003c")))
	page.close()
	print("RESIDENTS PASS ",CASES.size()," x ",YEARS," years x ",sites.size()," sites")
	quit()


func _checks(state):
	var saved = state.duplicate(true)
	for bad in [{"industry":-1},{"industry":101},{"priority":"bad"},{"raw":1},{"reserve":1001},{"unknown":1}]:
		var fail = Trial.run(state,bad,sim)
		assert(not fail.ok and fail.state == saved and fail.events.is_empty())
	var opts = {"industry":40,"priority":"road"}
	var a = Trial.run(state,opts,sim)
	assert(a.ok,str(a.get("error","")))
	var rev = state.duplicate(true)
	rev.tiles.clear()
	var ids = state.tiles.keys()
	ids.reverse()
	for id in ids:
		rev.tiles[id] = state.tiles[id]
	var b = Trial.run(rev,opts,sim)
	assert(a.state == b.state and a.supply == b.supply and a.water == b.water)
	for i in 3:
		var resumed = bytes_to_var(var_to_bytes(a.state))
		a = Trial.run(a.state,opts,sim)
		b = Trial.run(resumed,opts,sim)
		assert(a.ok and a == b)
	assert(state == saved)
	print("RESIDENT CHECKS PASS invalid / order / immutable / resume")


