extends SceneTree

const World = preload("res://simulation/core/world.gd")

func _initialize():
	_reference()
	_rates()
	_five()
	for mode in ["points","activity"]:
		var first = World.create({"mode":mode,"variant":"ruling"})
		if not first.ok:
			print(first.error)
			quit(1)
			return
		var state = first.state
		for year in range(1,61):
			var r = World.run(state)
			if not r.ok:
				print(year, " ",r.stage," ",r.error)
				quit(1)
				return
			assert(r.year == year and r.state.year == year+1)
			assert(r.world.pop_after == r.world.pop_before + r.world.births - r.world.deaths)
			assert(r.world.food_after == r.world.food_before + r.world.harvest - r.world.consumed - r.world.loss)
			assert(r.world.materials_before == r.world.materials_after + r.world.materials_used)
			for cid in state.countries:
				assert(r.state.countries[cid].ap == first.state.countries[cid].ap)
			for cell in r.tiles.values():
				var e = cell.economy
				assert(e.production.get("reserved_workers",0)+e.development.farmers+e.development.workers == e.pop_before)
				assert(e.need == cell.growth.food_need)
			if year in [1,2,10,30,60]:
				print(mode,year," pop ",r.world.pop_after," need ",r.world.need," short ",r.world.shortage," stock ",r.world.food_after," move ",r.world.migrants)
			state = r.state
		assert(World.Population.census(state).world.total in range(1500,5000))
		assert(World.Population.census(state).species.sign.total < 1500)
	print("INTEGRATED PASS")
	quit()


func _reference():
	var sample = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/case.json"))
	var before = sample.duplicate(true)
	var move = {"from":"b","to":"c","species":"group_b","count":1}
	var r = World.run(sample,{"population":{"moves":[move]}})
	assert(r.ok and sample == before and r.world.pop_after == 20)
	assert(r.world.received == 4 and r.world.food_after == 9 and r.world.migrants == 1)
	assert(r.state.tiles.b.people.group_b == 2 and r.state.tiles.c.people.group_b == 5)
	assert(r.countries.tuomatou.population.delta == -1 and r.countries.leviathan.population.delta == 1)
	var extra = {"boost":{"tile":"a","add":{"yield_percent":50}},"ration":{"tile":"b","group":"group_a","add":{"need_percent":-50}}}
	var boost = World.run(sample,{"tiles":{"modifiers":extra}})
	assert(boost.ok and boost.world.food_after == 17 and boost.state.tiles.a.harvest == 14)
	assert(World.run(boost.state).tiles.a.economy.harvest == 14)
	for options in [{"growth":{"mode":"bad"}},{"tiles":{"modifiers":{"growth/duplicate":{}}}},
			{"tiles":{"projects":{"missing":{}}}},{"population":{"moves":[move,move,move,move]}}]:
		var bad = World.run(sample,options)
		assert(not bad.ok and bad.state == before and bad.events.is_empty() and sample == before)
	print("REFERENCE PASS")


func _rates():
	var draft = {"year":1,"countries":{"a":{"name":"甲"},"b":{"name":"乙"}},
		"species":World.Founding.Scenarios.basic_species(),"tiles":{
		"x":{"owner":"a","food":0,"harvest":0,"near":["y"],"people":{"sign":4,"orc":4}},
		"y":{"owner":"b","food":3,"harvest":0,"near":["x"],"people":{}}}}
	var pack = JSON.parse_string(FileAccess.get_file_as_string(World.Founding.SKILL_FILE))
	var start = World.Growth.Traits.attach(draft,pack)
	var r = World.run(start,{"population":{"auto_migrate":true}})
	assert(r.ok and r.world.need == 6 and r.world.migrants == 2)
	assert(r.state.tiles.x.people.sign==4 and r.state.tiles.y.people.orc == 2)
	assert(r.world.food_after == 3 and r.world.pop_after == 8)
	var gap = World.run(start,{"population":{"auto_migrate":true},"tiles":{"modifiers":{
		"cost":{"tile":"y","group":"orc","add":{"need_percent":70}}}}})
	assert(gap.ok and gap.world.migrants == 1)
	var empty = World.run({"year":1,"tiles":{"x":{"near":[],"people":{},"food":0,"harvest":0}},"countries":{},"species":{}})
	assert(empty.ok and empty.world.pop_after == 0)
	print("RATIONS PASS")


func _five():
	var first = World.create()
	assert(first.ok and first.state.tiles.size() == 40 and first.state.species.size() == 8)
	var census = World.Population.census(first.state)
	assert(census.world.total == 1800 and census.countries.tuomatou.people == {"human":255,"dwarf":15,"elf":6,"merfolk":24})
	assert(census.countries.leviathan.people.merfolk == 160 and census.countries.niciyuan.people.newt == 300)
	var r = World.run(first.state)
	assert(r.ok and r.countries.mingmingming.economy.need == 0)
	assert(r.state.countries.tuomatou.tech == 4 and r.state.growth.pending.size() == 5)
	var following = World.run(r.state)
	var restored = World.run(JSON.parse_string(JSON.stringify(r.state)))
	assert(following.ok and restored.ok and following.state.countries.tuomatou.tech == 5)
	assert(JSON.parse_string(JSON.stringify(following.state)) == JSON.parse_string(JSON.stringify(restored.state)))
	assert(World.run(first.state).state == r.state)
	var branches = World.create({"variant":"ruling","enabled":["plain"]})
	assert(branches.ok)
	var trial = branches.state
	trial.experiment.vitals = false
	var changes = []
	var left = 100
	for tid in trial.tiles:
		if trial.tiles[tid].owner == "niciyuan" and left > 0:
			var n = mini(left,trial.tiles[tid].people.newt)
			changes.append({"tile":tid,"kind":"death","species":"newt","count":n})
			left -= n
	var fall = World.run(trial,{"population":{"changes":changes,"auto_migrate":false}})
	assert(fall.ok and fall.state.countries.niciyuan.fallen_year == 1 and fall.world.pop_after == 1700)
	assert(World.run(fall.state).ok and not trial.countries.niciyuan.has("fallen_year"))
	print("FIVE PASS")
