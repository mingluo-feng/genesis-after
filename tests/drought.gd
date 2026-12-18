extends SceneTree
## 连续无雨、可用水源、绝收与恢复。气候试验只改当前测试实例。
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	var w = Sim.new()
	w.start("云海")
	var cycle = w.surface_cycle
	var climate = cycle.climate
	var weather_year = 0
	for year in range(1,33):
		var factors = climate.rain_factors(year)
		if not factors: continue
		assert(factors.size() < w.capacity and factors == climate.rain_factors(year))
		weather_year += 1
	assert(weather_year >= 2 and weather_year <= 5)
	for i in 10: w.step()
	var initial = w.history.back().duplicate(true)
	var fields = []
	for t in climate.sites:
		var site = climate.sites[t]
		if not site.river and not site.basin: fields.append(t)
	assert(fields.size()>0)
	var bounds = [[20,40],[50,75],[75,95],[90,100],[90,100]]
	var hit = ""
	var failed = false
	var min_cover = 1000
	for i in 5:
		cycle._forecast(0)
		var prev = cycle.state.duplicate(true)
		var stamp = Records.fingerprint(w)
		w.preview(w.nations.tuomatou,[80,20,0])
		assert(stamp == Records.fingerprint(w) and cycle.state == prev)
		w.step()
		var f = w.history.back()
		var loss = 0
		for t in fields:
			var s = f.surface[t]
			assert(s.rain == 0)
			loss += 100-s.percent
			if s.percent == 0:
				assert(f.tiles[t].harvest == 0 and s.field_after == 0)
				if s.field_before > 0: failed = true
			if s.damage >= 55 and s.cover < initial.surface[t].cover and s.cover < min_cover:
				hit = t
				min_cover = s.cover
		var average = loss/float(fields.size())
		assert(average >= bounds[i][0] and average <= bounds[i][1])
		var ledger = cycle.totals
		assert(ledger.rain == 0 and ledger.before == ledger.after+ledger.evap+ledger.sea)
		for t in cycle.state.tiles:
			var a = cycle.state.tiles[t]
			assert(a.groundwater <= prev.tiles[t].groundwater and a.groundwater >= 0)
		print("DRY ",i+1," loss=",snappedf(average,.1)," food=",w.annual.food_after)
	assert(failed and hit and initial == w.history[10])
	var damaged = w.history[15].surface[hit]
	for i in 25:
		w.step()
		if not i:
			assert(w.history.back().surface[hit].damage > 0)
			assert(w.history.back().surface[hit].percent < 100)
	var final = w.history.back().surface[hit]
	# 最干地区会再次被采集，单块植被不会单调回升。分别检查旱损消退和固定样本的总覆盖。
	assert(final.damage == 0)
	var low = 0
	var recovered = 0
	for t in fields:
		low += w.history[15].surface[t].cover
		recovered += w.history[40].surface[t].cover
	assert(recovered > low)
	print("RECOVERY ",hit," damage=",damaged.damage,"->",final.damage," cohort cover=",low,"->",recovered)
	assert(_sources(w))
	print("DROUGHT PASS")
	quit()


func _sources(w):
	var clock = w.surface_cycle
	var climate = clock.climate
	var t = climate.sites.keys().filter(func(k): return climate.sites[k].river)[0]
	var tile = clock.state.tiles[t]
	var n = tile.nature
	tile.groundwater = 50*n.area
	n.water = 0
	n.pool = 0
	n.transit.clear()
	clock._forecast(0)
	var base = clock.forecast.local[t]
	assert(base.draw == 18*n.area and base.diverted == 0)
	var ordinary = clock.effects[t].drought
	climate.entities = {"places":{t:{"active":{"ditch":true}}},"defs":{"ditch":{"kind":"facility","tags":["irrigation"]}}}
	for name in climate.sites: climate.entities.places.get_or_add(name,{"active":{}})
	clock._forecast(0)
	var pumped = clock.forecast.local[t]
	assert(pumped.draw == 36*n.area and pumped.groundwater == 14*n.area)
	assert(clock.effects[t].drought < ordinary)
	tile.groundwater = 0
	clock._forecast(0)
	assert(clock.effects[t].percent == 0 and clock.forecast.local[t].draw == 0)
	# 小土壤容量且有充足地表水，蒸散后仍有可引之水。
	n.capacity = 140
	n.cover = 0
	n.heat = 800
	n.pool = 1100*n.area
	clock._forecast(0)
	var supplied = clock.forecast.local[t]
	assert(supplied.diverted > 0 and supplied.draw == 0)
	assert(supplied.before == supplied.evap+supplied.runoff+supplied.pool+supplied.water)
	climate.entities.defs.ditch.tags = []
	climate.entities.defs.ditch.symbol = "irrigation"
	clock._forecast(0)
	assert(clock.forecast.local[t].diverted == 0)
	print("SOURCES PASS finite reserves / irrigation / depleted / water balance")
	return true
