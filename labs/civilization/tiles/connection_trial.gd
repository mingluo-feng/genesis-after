extends SceneTree
## 两阶段共用同一批开局与收支检查。制度与技能在分支开局时确定，年内只使用现有结算接口。
const Fixture = preload("resident_fixture.gd")
const Trial = Fixture.Trial
const Relief = preload("res://simulation/tiles/relief.gd")
const YEARS = 100
var fixture
var stage
var csv: FileAccess
var report = {"cases":[],"years":YEARS}
var climates = []


func _init():
	var args = OS.get_cmdline_user_args()
	var folder = args[0]
	stage = args[1]
	assert(stage in ["flows","institutions"])
	fixture = Fixture.new()
	var start = fixture.start
	report.merge({"stage":stage,"seed":start.seed,"version":start.rules_version,"sites":fixture.sites,
		"start":start.year,"places":{}})
	for t in fixture.sites:
		var tile = fixture.initial.tiles[t]
		report.places[t] = {"kind":fixture.map.land[t],"owner":tile.owner,"people":tile.people,"food":tile.food}
	_checks()
	csv = FileAccess.open(folder.path_join(stage+".csv"),FileAccess.WRITE)
	if stage == "flows":
		for back in [false,true]:
			for ship in [false,true]:
				for move in [false,true]:
					var name = ("回田" if back else "固定") + " · " + (("调粮与迁移" if move else "只调粮") if ship else ("只迁移" if move else "不流动"))
					_run(name,ship,move,back,true)
	else:
		for ship in [false,true]:
			for move in [true,false]:
				for skill in [true,false]:
					var name = ("调粮" if ship else "不调粮") + " · " + ("迁移" if move else "不迁移") + " · " + ("有梯田" if skill else "无梯田")
					_run(name,ship,move,false,skill)
	csv.close()
	assert(report.cases.size() == 8)
	var template = FileAccess.get_file_as_string("res://labs/civilization/tiles/connections.html.in")
	assert(template.contains("__DATA__"))
	var output = FileAccess.open(folder.path_join(stage+".html"),FileAccess.WRITE)
	output.store_string(template.replace("__DATA__",JSON.stringify(report).replace("<","\\u003c")))
	output.close()
	print(stage.to_upper()," PASS ",report.cases.size()," x ",YEARS," years x ",fixture.sites.size()," sites")
	quit()


func _checks():
	var state = fixture.opening()
	var saved = state.duplicate(true)
	for bad in [{"transport":1},{"migrate":null}]:
		var fail = Trial.run(state,bad,fixture.sim)
		assert(not fail.ok and fail.events.is_empty() and fail.state == saved)
	var opts = {"industry":40,"priority":"road","transport":true,"migrate":true}
	var normal = Trial.run(state,opts,fixture.sim)
	var reverse = state.duplicate(true)
	reverse.tiles.clear()
	var ids = state.tiles.keys()
	ids.reverse()
	for t in ids:
		reverse.tiles[t] = state.tiles[t]
	var other = Trial.run(reverse,opts,fixture.sim)
	assert(normal.ok and normal.state == other.state and state == saved)
	var off = fixture.opening(false)
	assert(off.tiles == state.tiles and off.countries == state.countries)
	var result = Trial.run(off,opts,fixture.sim)
	assert(result.ok,str(result.get("error","")))
	var a = fixture.sites[0]
	assert(normal.tiles[a].economy.production.by_species.dwarf.work_percent > result.tiles[a].economy.production.by_species.dwarf.work_percent)
	print("CONNECTION CHECKS PASS invalid / immutable / order / matched opening / terrace")


func _run(label,ship,move,back,skill):
	var state = fixture.opening(skill)
	var options = {"industry":40,"priority":"road","food_first":back,"transport":ship,"migrate":move}
	var sample = {"name":label,"options":options,"terrace":skill,"lines":[]}
	var stats = {"sent":0,"loss":0,"shortage":0,"migrants":0,"cross":0,"bare_loss":0}
	var resumed = false
	for i in YEARS:
		var r = Trial.run(state,options,fixture.sim)
		assert(r.ok,str(r.get("error","")))
		var rows = fixture.audit(state,r,true)
		var climate = fixture.sites.map(func(t):return [rows[t].rain,rows[t].heat])
		if report.cases.is_empty():
			climates.append(climate)
		assert(climates[i] == climate)
		var evidence = _evidence(state,r)
		assert((ship or r.world.sent == 0) and (move or r.world.migrants == 0))
		if not resumed and (r.world.sent or r.world.migrants or i == 49):
			var restored = bytes_to_var(var_to_bytes(state))
			assert(Trial.run(restored,options,fixture.sim) == r)
			resumed = true
		for key in ["sent","loss","shortage","migrants"]:
			stats[key] += r.world[key]
		stats.cross += evidence.cross
		stats.bare_loss += evidence.bare_loss
		evidence.tiles = rows
		evidence.year = state.year
		sample.lines.append(evidence)
		for t in fixture.sites:
			if report.cases.is_empty() and i == 0 and t == fixture.sites.front():
				csv.store_csv_line(PackedStringArray(["case","year","tile"] + rows[t].keys()))
			var line = PackedStringArray([label,str(state.year),t])
			for value in rows[t].values():
				line.append(str(value))
			csv.store_csv_line(line)
		state = r.state
	assert(resumed and state.year == report.start+YEARS)
	print(label," ",stats," pop=",fixture.sites.map(func(t):return sample.lines.back().tiles[t].end_pop))
	report.cases.append(sample)


func _evidence(state,r):
	var line = {"moves":[],"shipments":[],"cross":0,"bare_loss":0,"bare_received":0}
	var moved = 0
	var sent = 0
	var received = 0
	var rates = {}
	for event in r.events:
		var d = event.data
		if event.kind == "migration":
			assert(d.reason == "food_shortage" and d.to in state.tiles[d.from].near)
			assert(d.decision.source_ids == [r.tiles[d.from].economy.settlement_id,r.tiles[d.to].economy.settlement_id])
			moved += d.count
			var border = d.from_country != d.to_country
			if border:
				line.cross += d.count
			line.moves.append({"id":event.id,"from":d.from,"to":d.to,"count":d.count,"species":d.species,
				"border":border,"sources":d.decision.source_ids})
		elif event.kind == "food_transfer":
			assert(state.tiles[d.from].owner == state.tiles[d.to].owner and d.hops == 1)
			rates = {"distance_percent":d.distance_percent,"loss_percent":d.loss_percent}
			assert(d.sent == d.received+d.loss and d.route_percent == maxi(0,d.distance_percent-5*state.tiles[d.to].land_state.road))
			sent += d.sent
			received += d.received
			line.shipments.append({"id":event.id,"from":d.from,"to":d.to,"sent":d.sent,"received":d.received,
				"loss":d.loss,"road":state.tiles[d.to].land_state.road,"rate":d.route_percent})
	assert(sent == r.world.sent and received == r.world.received and moved == r.world.migrants)
	# 只读重算同一年调粮前的供需，去掉入境道路，绝不回写替代路线或后续状态。
	if sent > 0:
		var bare = {}
		var roads = {}
		var rows = {}
		for t in fixture.sites:
			bare[t] = {"near":state.tiles[t].near.filter(func(q):return q in fixture.sites)}
			roads[t] = {"near":bare[t].near,"land_state":state.tiles[t].land_state}
			rows[t] = r.tiles[t].economy
		rows.sort()
		var original = Relief.plan(roads,rows,rates,4)
		assert(original.reduce(func(n,d):return n+d.sent,0) == sent)
		assert(original.reduce(func(n,d):return n+d.received,0) == received)
		for d in Relief.plan(bare,rows,rates,4):
			line.bare_loss += d.loss
			line.bare_received += d.received
		assert(line.bare_received <= received)
	return line
