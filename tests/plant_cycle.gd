extends "res://tests/originium_surface.gd"
const Report = preload("res://game/history/regional_report.gd")
const Map = Sim.RegionWorld
const Surface = Sim.SurfaceCycle.SurfaceWorld
const Native = Surface.Native
const A = "区001"
const B = "区002"
const C = "区003"


func settlement(w):
	for entry in w.journal.pages[1].tuomatou:
		if entry.evidence.inputs.has("local"): return entry.evidence.inputs.local
	return {}


func sample(shared_name=""):
	var map = Map.new()
	var biomes = {"types":{},"sites":{}}
	var rules = Map.PartitionMap.P.preset("规则方格")
	rules.overrides = {"1-2":true,"2-3":true,"1-3":false}
	for t in [A,B,C]:
		var d = Types.natural().filter(func(x):return x.name=="平原地块").front().duplicate(true)
		d.name = shared_name if shared_name else {A:"湿林",B:"草场",C:"裸地"}[t]
		d.id = Types.identity(d.name)
		d.attributes = {"初始林冠":800 if t==A else 0,"初始草被":{A:300,B:750,C:0}[t]}
		if shared_name: d.attributes = {}
		var trait_data = Types.Features.local("普通树草")
		trait_data.attributes = {"树耗水率":100,"草耗水率":55}
		d.features = [Types.Features.switch_kind(trait_data)]
		biomes.types[d.id] = d
		biomes.sites[t] = d.id
	Map.PartitionMap.build(map,"林草",3,rules,biomes)
	assert(not map.shape_error,map.shape_error)
	assert(map.near[A]==[B])
	return map


func _initialize():
	var map = sample()
	var pack = Native.build(map,true)
	var issue = Sim.SurfaceCycle.Laws.problem(pack,map)
	assert(not issue,str(issue))
	var other = pack.duplicate(true)
	other.rules.reverse()
	other.objects.reverse()
	var model = Surface.new(pack,map)
	var reversed = Surface.new(other,map)
	var frame = model.current
	var swap = reversed.current
	for year in 6:
		frame = model.trial(frame)
		swap = reversed.trial(swap)
		assert(not frame.error,frame.error)
		assert(frame.state==swap.state)
		var tree = frame.state[B]["树量"]
		print(year," ",tree," ",frame.state[C]["树量"])
		if year==0:
			assert(tree>0 and frame.state[C]["树量"]==0)
	var dry = Surface.new(pack,map)
	var forecast = dry.forecast(dry.preview_state,0)
	var x = forecast.world
	assert(x.before+x.rain==x.after+x.evap+x.sea)
	var requests = dry.pending.events.filter(func(e):return e.from==A and e.src=="土壤水" and e.phase==13)
	assert(requests.size()==2 and requests.all(func(e):return e.actual<e.requested))
	assert(is_equal_approx(requests[0].actual/requests[0].requested,requests[1].actual/requests[1].requested))
	var bad = pack.duplicate(true)
	bad.objects[0].values.erase("树量")
	assert("缺少树量" in Sim.SurfaceCycle.Laws.problem(bad,map))
	bad = pack.duplicate(true)
	bad.objects.append(Native.P.object("林地副本","其它",{"树量":10}).merged({"scope":"@"+A}))
	assert("唯一持有" in Sim.SurfaceCycle.Laws.problem(bad,map))
	var off = pack.duplicate(true)
	for o in off.objects:
		if o.name==B: o.values["图_树耗水率"]=0
	var paused = Surface.new(off,map)
	var held = paused.forecast(paused.preview_state)
	assert(not held.state.tiles[B].nature.trees)
	assert(held.state.tiles[B].uptake.any(func(r):return r.reason=="过程停用"))
	assert(held.state.tiles[C].uptake.any(func(r):return r.reason=="等待种源"))
	var state = dry.preview_state
	for i in 5:
		var next = dry.forecast(state,0)
		state = next.state
		dry.commit(state)
		state.year+=1
	var low = state.tiles[A].nature.canopy
	assert(low<800)
	for i in 5:
		var next = dry.forecast(state,200)
		state = next.state
		dry.commit(state)
		state.year+=1
	assert(state.tiles[A].nature.canopy>low)
	print("PLANT TRIAL PASS")
	quit()
