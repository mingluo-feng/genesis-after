extends "res://tests/plant_cycle.gd"


func make_world():
	var map = sample()
	var pack = Native.build(map,false,true)
	# 只在第一年给 A 降雨，其他年蒸发，固定出口关闭。
	pack.rules[0].enabled = false
	pack.rules.append(Native.P.rule("暴雨","自身","地块","全部",[
		Native.P.condition("A.取水深度",">","0"),Native.P.condition("T.年份","=","1")],
		[Native.P.effect("增加","","A.年降雨","1100")],1,"年"))
	for o in pack.objects:
		if o.kind=="地块":
			o.values["地表水"]=0
			o.values["取水深度"]=1 if o.name==A else 0
			o.values["通道能力"]=0
	var issue = Sim.SurfaceCycle.Laws.problem(pack,map)
	assert(not issue,str(issue))
	var w = Sim.new(false)
	var stock = w.rules.STARTING_STOCK.duplicate()
	stock.foodPerPop=6
	assert(w.set_world({"regions":map,"stock":stock,"surface_cycle":Sim.SurfaceCycle.VERSION,"tile_laws":pack,
		"habitat":Sim.Habitat.defaults(),"entities":Sim.EntityCatalog.defaults(),"capitals":{"tuomatou":A,"leviathan":B}}))
	assert(w.configure_templates(["tuomatou","leviathan"]))
	w.start("林草")
	return w


# 独立损毁样本。用已有道路、田地和设施，避免零初值掩盖未扣损的问题。
func _damage():
	var w = make_world()
	var cycle = w.surface_cycle.entities
	var tile = w.local_state.tiles[A]
	tile.land_state.road = 1
	tile.land_state.cleared = 1
	var id = cycle.defs.keys().filter(func(k):return cycle.defs[k].kind=="facility").front()
	var slots = cycle.Space.occupied(cycle.places[A].items,cycle.defs)
	var cells = cycle.Space.site_cells(cycle.space.regions[A],slots,cycle.defs[id])
	assert(cells.size()>0)
	cycle.places[A].items[id] = {"since":0,"founder":"tuomatou","progress":1,"idle":0,
		"status":"active","cells":cells}
	cycle._index()
	w.step()
	var land = w.history[1].tiles[A].land_state
	assert(land.road==0 and land.cleared==0)
	assert(cycle.places[A].items[id].status in ["idle","ruin"])
	assert(not cycle.places[A].active.has(id))


func _initialize():
	_damage()
	var w = make_world()
	var stamp = Records.fingerprint(w)
	var preview = w.Regional.run(w,"tuomatou",w.nations.tuomatou.shares)
	assert(preview.ok and stamp==Records.fingerprint(w))
	w.step()
	var wet = w.history[1]
	var moved = wet.annual.transfers.filter(func(e):return e.kind=="migration" and e.from==A and e.to==B)
	assert(moved.any(func(e):return e.species=="human" and e.count>0))
	assert(not wet.tiles[A].people.get("human",0))
	var local = settlement(w)
	assert(local.sites[A].basin.depth==wet.surface[A].depth)
	assert(Report.place(local,A).any(func(line):return "陆路中断" in line))
	assert(wet.nations.tuomatou.balance.equipped==0)
	assert(wet.surface[A].basin.closed and wet.tiles[A].harvest==0)
	assert(w.near[A].is_empty() and w.geography.near[A]==[B])
	assert(wet.tiles[A].land_state.road==0 and wet.tiles[A].land_state.cleared==0)
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.history==w.history)
	for year in 7:
		w.step()
		restored.step()
		assert(w.history.back()==restored.history.back())
		var totals = w.surface_cycle.totals
		assert(totals.before+totals.rain==totals.after+totals.evap+totals.sea+totals.withdrawn)
	assert(w.history.back().surface[A].basin.after==0 and w.near[A]==[B])
	assert(w.geography_at(wet).routes[A].is_empty())
	var fork = Records.branch(w,1)
	assert(fork and fork.near[A].is_empty())
	fork.step()
	assert(fork.history[2]==w.history[2])
	print("BASIN WORLD PASS")
	quit()
