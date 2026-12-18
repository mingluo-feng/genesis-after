extends "res://tests/plant_cycle.gd"
const Basin = Surface.Basins


func _cell(water):
	return {"area":1,"bottom":0,"sill":10,"water":water,"capacity":100,"draw":0,"channel":90}


func _initialize():
	var sites = {A:_cell(100),B:_cell(20),C:_cell(100)}
	var near = {A:[B],B:[C,A],C:[B]}
	sites[A].draw = 90
	var pair = Basin.settle(sites,near,{})
	assert(pair[A].draw+pair[A].outgoing==100 and pair[B].after<=100)
	assert(pair[A].after+pair[B].after+pair[C].after+pair[A].draw==220)
	near[B].reverse()
	assert(Basin.settle({C:sites[C],B:sites[B],A:sites[A]},near,{})==pair)
	sites[B].capacity=25
	var limited = Basin.settle(sites,near,{})
	assert(limited[B].incoming==5 and limited[B].after==25)
	assert(limited[A].outgoing+limited[C].outgoing==5)
	var chain = Basin.settle({A:_cell(90),B:_cell(0),C:_cell(0)},near,{})
	assert(chain[B].after>0 and chain[C].after==0)
	var sea = Basin.settle({A:_cell(90)},near,{B:true})
	assert(sea[A].sea>0 and sea[A].after+sea[A].sea==90)
	var passage = Basin.settle({A:_cell(700),B:_cell(700)},near,{})
	assert(passage[A].waterways==[B] and passage[B].waterways==[A])
	var map = sample()
	var pack = Native.build(map,false,true)
	for o in pack.objects:
		if o.kind=="地块":
			o.values["地表水"]=0
			o.values["通道能力"]=0
	var issue = Sim.SurfaceCycle.Laws.problem(pack,map)
	assert(not issue,str(issue))
	var model = Surface.new(pack,map)
	var broken = pack.duplicate(true)
	broken.rules[0].enabled = false
	broken.rules.append(Native.P.rule("无源增水","自身","地块","全部",[],[Native.P.effect("增加","","A.地表水","1")],1,"年"))
	var invalid = Surface.new(broken,map)
	var result = invalid.forecast(invalid.preview_state)
	assert("水量不平衡" in invalid.pending.error and result.state.tiles[A].nature.pool==0)
	var state = model.preview_state
	assert(state.tiles[A].basin.depth==0)
	for rain in [400,0,0,0,0,0,0,0,0,0,0,0,0,0]:
		var year = model.forecast(state,rain)
		var amounts = year.world
		assert(amounts.before+amounts.rain==amounts.after+amounts.sea+amounts.evap+amounts.withdrawn)
		state = year.state
		if rain: assert(state.tiles[A].basin.closed)
		model.commit(state)
		state.year+=1
	assert(state.tiles[A].basin.after==0 and not state.tiles[A].basin.closed)
	print("BASIN EXCHANGE PASS")
	quit()
