extends RefCounted
## 前三十年分别管理，第 31 年起统一人口与日常维护。重建组额外重修三年。

const Model = preload("res://simulation/tiles/model.gd")
const CASES = ["vacant","fallow","road_only","preserve","intensive","soil_only","managed","rotation","rebuild"]
const RULES = {"clear_limit":3,"road_limit":3,"wear":1,"rest":2,"care_gain":4,"field_years":4,"road_years":6}
const YEARS = 60


static func initial(stock: int) -> Dictionary:
	var setup = Model.create({"state":{"tiles":{
		"store":{"owner":"demo","near":["valley"],"people":{"residents":6},"food":stock,"harvest":20},
		"valley":{"owner":"demo","near":["store","port"],"people":{"residents":6},
			"land":{"terrain":"valley","food_capacity":4,"yield_percent":150,"development":RULES},
			"land_state":{"cleared":3,"road":3,"soil":60}},
		"port":{"owner":"demo","near":["valley"],"people":{"residents":8},"harvest":0}
	}}})
	return setup.state


static func prepare(snapshot: Dictionary, scenario: String, year: int) -> Dictionary:
	var residents = 6
	var work = {}
	var periodic = int(year % 3 == 0)
	if year > 30:
		work = {"care":1,"keep_road":periodic}
		if scenario == "rebuild" and year <= 33:
			work["clear"] = 1
			work["road"] = 1
	else:
		match scenario:
			"vacant", "rebuild":
				residents = 0
			"fallow", "road_only", "preserve":
				residents = 2
				work = {"fallow":true}
				if scenario != "fallow":
					work["keep_road"] = periodic
				if scenario == "preserve":
					work["keep_field"] = periodic
			"intensive":
				pass
			"soil_only":
				work = {"care":1}
			"managed":
				work = {"care":1,"keep_road":periodic}
			"rotation":
				if periodic:
					work = {"fallow":true,"keep_field":1,"keep_road":1}
	snapshot.year = year
	snapshot.tiles.store.people.residents = 12 - residents
	snapshot.tiles.valley.people.residents = residents
	return {"max_hops":2,"distance_percent":20,"projects":{"valley":work}}


static func run(audit: Callable, check: Callable):
	print("LONG scenario,year,residents,farmers,workers,cleared,field_age,road,road_age,soil,harvest,loss,stock,field_lost,road_lost,natural_gain,care_gain,depletion,low_shortage,low_stock")
	for scenario in CASES:
		var state = initial(350)
		var low = initial(30)
		var total = {"harvest":0,"loss":0,"workers":0,"shortage":0}
		var replay = {}
		for year in range(1,YEARS+1):
			var options = prepare(state,scenario,year)
			var r = audit.call(state,options)
			var lean_options = prepare(low,scenario,year)
			var lean = audit.call(low,lean_options)
			low = lean.state
			var row = r.tiles.valley
			var d = row.development
			var s = d.after
			check.call(r.world.pop_after == 20 and r.world.shortage == 0, "long population and supply")
			check.call(lean.world.pop_after == 20 and lean.world.harvest == r.world.harvest, "same production with low stock")
			check.call(d.workers + d.farmers <= d.population, "workforce budget")
			check.call(d.before.soil - d.depletion + d.natural_gain + d.care_gain == s.soil, "soil balance")
			check.call(s.soil >= 0 and s.soil <= 100, "soil bounds")
			check.call(s.cleared == d.before.cleared + d.clear - d.field_lost, "field balance")
			check.call(s.road == d.before.road + d.road - d.road_lost, "road balance")
			check.call(s.field_age < RULES.field_years and s.road_age < RULES.road_years, "age bounds")
			var history = Model.local_history(r.events,"valley")
			check.call(history.size() == 1 and history[0].data.development == d, "maintenance evidence")
			if scenario in ["vacant","rebuild","fallow"] and year <= 30:
				@warning_ignore("integer_division")
				check.call(s.cleared == maxi(0,3 - year / 4) and s.road == maxi(0,3 - year / 6), "decay schedule")
				check.call(s.soil == mini(100,60 + year * 2), "natural recovery")
			if scenario in ["preserve","managed","rotation"]:
				check.call(s.cleared == 3 and s.road == 3, "routine upkeep")
			if scenario == "road_only" and year == 30:
				check.call(s.cleared == 0 and s.road == 3, "independent road work")
			if scenario == "rebuild" and year == 33:
				check.call(s.cleared == 3 and s.road == 3, "reconstruction")
			total.harvest += row.harvest
			total.loss += r.world.loss
			total.workers += d.workers
			total.shortage += lean.world.shortage
			check.call(r.world.food_after == 350 + total.harvest - total.loss, "long inventory")
			print("LONG %s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [
				scenario,year,row.pop_before,d.farmers,d.workers,s.cleared,s.field_age,s.road,s.road_age,s.soil,
				row.harvest,r.world.loss,r.world.food_after,d.field_lost,d.road_lost,d.natural_gain,d.care_gain,d.depletion,lean.world.shortage,lean.world.food_after])
			if year == 19:
				replay = r.state.duplicate(true)
			elif year > 19:
				var branch = Model.run(replay,prepare(replay,scenario,year))
				check.call(JSON.stringify(branch.events) == JSON.stringify(r.events), "lossless replay of upkeep")
				replay = branch.state
			state = JSON.parse_string(JSON.stringify(r.state))
		print("YEARS %s harvest=%d loss=%d work=%d stock=%d low_shortage=%d" % [
			scenario,total.harvest,total.loss,total.workers,350 + total.harvest - total.loss,total.shortage])
