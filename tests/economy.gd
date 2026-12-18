extends SceneTree
## 同一结算逐轮对照原河谷账本和新增比例试算。
const Economy = preload("res://simulation/economy/economy.gd")
const ORIGINAL = {6:"harvest",7:"eat",8:"paid",9:"overflow",10:"short",11:"food",12:"mined",
	13:"farm_cost",14:"study_cost",15:"ore",16:"study",17:"research",18:"level",19:"born",
	20:"lost",21:"pop",22:"deaths",23:"waste"}
const SHARES = {4:"pop",5:"food",6:"ore",7:"lost",8:"deaths",9:"born",10:"waste"}


func _init():
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/atlas.json"))
	var sim = Economy.new(cfg)
	if not _check_edges(sim):
		quit(1)
		return
	var args = OS.get_cmdline_user_args()
	var file = null
	if args.size() and not args[0].begins_with("--"):
		file = FileAccess.open(args[0],FileAccess.WRITE)
		assert(file)
		file.store_string("\uFEFF")
		file.store_csv_line(["情景","路线","回合","目标农工研%","当轮农工研%","实际农业","实际工业","实际科研","闲置",
			"产粮","口粮","增长耗粮","余粮","余矿","研究","人口","累计减员","累计溢出"])
	var cases = {}
	for stress in [false,true]:
		var results = sim.run(stress)
		assert(results == sim.run(stress))
		var weather = "旱灾" if stress else "常年"
		cases[weather] = {}
		for i in results.size():
			var route = sim.p.routes[i]
			var rows = results[i]
			cases[weather][route.name] = rows
			for n in range(1,rows.size()):
				var s = rows[n]
				var old = rows[n-1]
				assert(sim.valid(s.shares) and sim.valid(s.target))
				assert(s.pop == old.pop + s.born - s.lost and s.pop >= 0 and s.pop <= sim.p.limit)
				assert(s.food >= 0 and s.food <= sim.p.storagePerPerson * s.pop and s.ore >= 0)
				assert(s.food == sim.quant(old.food + s.harvest - s.eat + s.short - s.paid - s.overflow))
				assert(s.ore == sim.quant(old.ore + s.mined - s.farm_cost - s.study_cost))
				assert(s.research == sim.quant(old.research + s.study))
				assert(not s.switched or (route.get("adapt",false) and s.shares[1] < route.shares[1]))
				assert(not s.born or (s.harvest >= s.eat and s.food >= s.pop * sim.rules.foodPerPop * sim.p.reserveTurns))
				if file:
					file.store_csv_line([weather,route.name,str(n),sim.format_shares(s.target),sim.format_shares(s.shares),
						str(s.active[0]),str(s.active[1]),str(s.active[2]),str(s.idle),str(s.harvest),str(s.eat),
						str(s.paid),str(s.food),str(s.ore),str(s.research),str(s.pop),str(s.deaths),str(s.waste)])
		assert(results[2][-1].deaths > 0 and results[3][-1].deaths == 0)
		assert(results[3][-1].ore > results[2][-1].ore)
		assert(results[0][-1].waste > results[1][-1].waste)
		assert(results[1][-1].level == sim.p.discoveries.size())
	if file:
		file.close()
	if not _compare(cases,"ledger.csv",false,480) or not _compare(cases,"shares.csv",true,240):
		quit(1)
		return
	if not _check_feedback(cfg,sim):
		quit(1)
		return
	print("ECONOMY PASS")
	quit()


func _compare(cases,name,new_routes,expected):
	var source = FileAccess.open("res://tests/fixtures/"+name,FileAccess.READ)
	assert(source)
	source.get_csv_line()
	var seen = {}
	while source.get_position() < source.get_length():
		var row = source.get_csv_line()
		var route = "农业 "+row[1] if new_routes else row[1]
		var n = int(row[3 if new_routes else 2])
		if n == 0:
			continue
		var id = row[0]+route+str(n)
		assert(not seen.has(id))
		seen[id] = true
		var state = cases[row[0]][route][n]
		var fields = SHARES if new_routes else ORIGINAL
		for index in fields:
			var key = fields[index]
			assert(absf(state[key] - float(row[index])) < 0.000001, id+" "+key)
		if not new_routes:
			assert(state.switched == (row[24]=="true") and state.dry == (row[25]=="true"))
	assert(seen.size()==expected)
	print(name," verified ",seen.size()," settlements")
	return true


func _check_edges(sim):
	var c = sim.initial()
	for bad in [null,[],[0,0,0],[-1,1,100],[50.5,49.5,0],["a",0,0],[101,0,0]]:
		assert(not sim.valid(bad))
	c.ore = 0
	var b = sim.produce(c,[60,0,40],sim.valley)
	assert(b.harvest == b.active[0]*sim.p.manualFood and b.study == 0)
	c.ore = 1.0
	b = sim.produce(c,[60,0,40],sim.valley)
	assert(b.farm_cost==0.9 and b.study_cost==0.1 and b.study==0.2 and b.idle==1.0)
	var no_land = sim.capacity([],{})
	b = sim.produce(c,[60,40,0],no_land)
	assert(b.idle == c.pop and not b.harvest and not b.mined)
	c.ore = 3
	b = sim.produce(c,[100,0,0],sim.valley)
	c.food = c.pop*sim.p.growthPerPerson + (c.pop+1)*sim.rules.foodPerPop*sim.p.reserveTurns - b.harvest + b.eat
	assert(sim.settle(c,b,sim.p.limit).born == 1)
	c.food -= sim.rules.foodPerPop
	assert(sim.settle(c,b,sim.p.limit).born == 0)
	c.food = 0
	c.pop = 0
	assert(sim.step(c,sim.p.routes.front(),false).pop == 0)
	c.pop = 50
	c.ore = 30
	var r = sim.settle(c,sim.produce(c,[0,0,100],sim.valley),c.pop)
	assert(r.level == sim.p.discoveries.size())
	var mixed = sim.capacity(["a","b","c"],{"a":"森林","b":"水域","c":"平原"})
	assert(sim.produce(c,[100,0,0],mixed).herd == mixed.forest + mixed.water)
	return true


func _check_feedback(cfg, sim):
	var control = cfg.duplicate(true)
	control.economy.foodPerDiscovery = 0
	var baseline = Economy.new(control).run(true)
	var active = sim.run(true)
	for i in active.size():
		if not sim.p.routes[i].shares[2]:
			assert(active[i] == baseline[i])
			continue
		var first = active[i].filter(func(row): return row.level > 0).front().turn
		assert(active[i][first].harvest == baseline[i][first].harvest)
		assert(active[i][first+1].harvest > baseline[i][first+1].harvest)
		var end = int(sim.p.droughtStart + sim.p.droughtLength - 1)
		assert(active[i][end].food > baseline[i][end].food)
		print("After drought, research food with / without gains: ", [active[i][end].food,baseline[i][end].food])

	return true
