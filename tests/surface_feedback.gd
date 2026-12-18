extends SceneTree
## 对同一块地只改变水土条件，在正式结算路径上核实实际粮仓、物料和恢复。
const Sim = preload("res://simulation/core/simulation.gd")
const Regional = Sim.Regional


func _init():
	var w = Sim.new()
	w.start("云海")
	var c = w.nations.tuomatou
	var t = c.land.front()
	var clock = w.surface_cycle
	var tile = w.local_state.tiles[t]
	var n = clock.state.tiles[t].nature
	var farm = [25,0,75] # 留出普通储粮空间，分别验证田间减产与满仓停收。
	var works = [0,100,0]
	# 清空这一处粮仓，让试验能量出田间损失，不被储粮目标截断。
	Regional.food(w.local_state,c,-c.food)
	Regional.sync(w.local_state,c)
	var initial = w.local_state.duplicate(true)
	var climate = clock.state.duplicate(true)
	var yields = []
	for pct in [100,0,300]:
		clock._forecast(pct)
		var expected = w.preview(c,farm)
		var result = Regional.run(w,c.id,farm)
		var r = result.tiles[t].economy
		var a = clock.effects[t]
		assert(expected.harvest == r.harvest and expected.food == result.state.tiles[t].food)
		assert(r.production.before_weather <= r.need + r.production.reserve_target)
		assert(r.harvest == r.production.before_weather-r.production.weather_loss)
		assert(r.production.soil == a.soil and r.production.weather_percent == a.percent)
		assert(w.local_state == initial and climate == clock.state)
		yields.append(r.harvest)
		print("FIELD ",t," rain%=",pct," water=",roundi(clock.forecast.local[t].water/float(n.area)),
			" factor=",a.percent," harvest=",r.harvest," food=",expected.food," shortage=",r.shortage)
	assert(yields[0]>yields[1] and yields[0]>yields[2])
	# 库存已足时，田间减产不能扣掉仓内的旧粮。
	tile.food = 4*c.need
	Regional.sync(w.local_state,c)
	var full = Regional.run(w,c.id,farm).tiles[t].economy
	assert(full.harvest == 0 and full.production.weather_loss == 0)
	tile.food = 0
	Regional.sync(w.local_state,c)
	n.water = 0
	n.cover = 850
	clock._forecast(0)
	var wooded = Regional.run(w,c.id,works)
	n.cover = 0
	clock._forecast(0)
	var bare = Regional.run(w,c.id,works)
	var made = wooded.budgets[c.id].materials_made
	assert(made > 0 and bare.budgets[c.id].materials_made == 0 and bare.unmade[t] == made)
	assert(wooded.tiles[t].economy.materials_before == tile.materials+made)
	assert(bare.tiles[t].economy.materials_before == tile.materials)
	assert(w.preview(c,works).materials_made == 0)
	print("MATERIALS stocked=",made," bare=",bare.budgets[c.id].materials_made)
	# 控制表土在下一个地力刻度边缘，用冲刷使地力在收粮前下降。
	n.topsoil = 9951*n.area
	n.slope = 300
	n.pond_limit = 0
	clock._forecast(500)
	var partial = [40,0,60] # 留出产能余量，避免地力差别被每区粮食上限截断。
	var erosion = Regional.run(w,c.id,partial).tiles[t].economy
	assert(clock.forecast.local[t].eroded > 0 and erosion.production.soil < tile.land_state.soil)
	n.slope = 0
	clock._forecast(500)
	var protected = Regional.run(w,c.id,partial).tiles[t].economy
	print("EROSION soil=",erosion.production.soil," harvest=",erosion.harvest," protected=",protected.harvest)
	assert(protected.production.soil > erosion.production.soil and protected.harvest > erosion.harvest)
	# 同一地块停采，恢复自然供水，不从外部补植被。
	clock._forecast(100)
	tile.food = 3*c.need
	Regional.sync(w.local_state,c)
	var restored = 0
	for i in 12:
		c.shares = [0,0,100]
		w.close_year()
		restored = w.preview(c,works).materials_made
		if restored > 0: break
	assert(restored > 0)
	print("REGROWTH idle years=",w.turn-1," material capacity=",restored)
	print("SURFACE FEEDBACK PASS")
	quit()
