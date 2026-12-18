extends SceneTree

const Model = preload("res://simulation/tiles/model.gd")
const Generator = preload("res://simulation/tiles/world_gen.gd")
const LongTrial = preload("long_trial.gd")
const TerrainTrial = preload("terrain_trial.gd")
var runs = 0
var failures = 0


func _check(ok: bool, label: String):
	if not ok:
		failures += 1
		push_error("Run %d: %s" % [runs, label])


func _population(people: Dictionary) -> int:
	var count = 0
	for n in people.values():
		_check(n >= 0, "negative population")
		count += int(n)
	return count


func _audit(state: Dictionary, options: Dictionary = {}) -> Dictionary:
	runs += 1
	var saved = JSON.stringify([state, options], "", false)
	var r = Model.run(state, options)
	_check(not r.has("error"), r.get("error", ""))
	_check(saved == JSON.stringify([state, options], "", false), "input mutated")
	_check(r.state.year == state.year and r.state.countries == state.countries, "year or country mutated")
	var events = {}
	var shipped = 0
	var delivered = 0
	var routes = {}
	var cost_units = {}
	for id in state.tiles:
		cost_units[id] = 0
		routes[id] = {"sent":0, "received":0, "food_hops":0, "transit":0, "loss":0}
	for e in r.events:
		_check(e.year == state.year and not events.has(e.id), "event year or id")
		events[e.id] = e
		for id in e.tiles:
			_check(r.tiles[id].event_ids.count(e.id) == 1, "tile evidence")
			var cid = r.tiles[id].owner
			_check(e.countries == ([] if cid == "" else [cid]), "event owner")
			var report = r.unowned if cid == "" else r.countries[cid]
			_check(report.event_ids.count(e.id) == 1, "national evidence")
		var d = e.data
		if e.kind == "harvest":
			var row = r.tiles[e.tiles[0]]
			_check(d.production == row.production and d.harvest == row.harvest, "production evidence")
			if d.production.source == "land":
				_check(d.harvest <= d.production.food_capacity and d.harvest <= d.production.potential, "land cap")
				_check(state.tiles[e.tiles[0]].land == r.state.tiles[e.tiles[0]].land, "base land changed")
		elif e.kind == "food_transfer":
			_check(e.tiles == d.path and d.path.front() == d.from and d.path.back() == d.to, "route")
			_check(d.hops == d.path.size() - 1 and d.hops <= options.get("max_hops", 1), "hop limit")
			_check(d.allocation == r.tiles[d.to].allocation and not e.countries.is_empty(), "transfer policy")
			var fee = 0
			for i in d.hops:
				_check(d.path[i+1] in state.tiles[d.path[i]].near and d.path.count(d.path[i]) == 1, "valid edge")
				var road = state.tiles[d.path[i+1]].get("land_state", {}).get("road", 0)
				fee += maxi(0, d.distance_percent - 5 * road)
			_check(fee == d.route_percent, "road fee evidence")
			cost_units[d.from] += fee * d.received
			_check(d.received > 0 and d.sent == d.received + d.loss, "shipment loss")
			routes[d.from].sent += d.sent
			routes[d.from].loss += d.loss
			routes[d.from].food_hops += d.received * d.hops
			routes[d.to].received += d.received
			for i in range(1, d.hops):
				routes[d.path[i]].transit += d.received
			shipped += d.sent
			delivered += d.received
		elif e.kind == "tile_settlement":
			for ref in d.sources:
				_check(events[ref].kind in ["harvest","food_transfer"] and e.tiles[0] in events[ref].tiles, "local source")
			var groups = d.by_species
			for group in d.people_before:
				var delta = groups.births[group] - groups.natural_deaths[group] - groups.famine_deaths[group]
				_check(d.people_after[group] == d.people_before[group] + delta, "species balance")
		elif e.kind == "famine":
			_check(events[d.source].kind == "tile_settlement" and events[d.source].tiles == e.tiles, "famine source")
			_check(d.shortage > 0 and d.shortage == events[d.source].data.shortage, "famine evidence")
	_check(events.keys() == r.world.event_ids, "world evidence")
	_check(shipped == r.world.sent and delivered == r.world.received, "shipment counted twice")
	_check(r.world.food_hops == delivered + r.world.transit, "transit volume")
	for id in state.tiles:
		var row = r.tiles[id]
		for field in routes[id]:
			_check(row[field] == routes[id][field], "route evidence " + field)
		var tile = r.state.tiles[id]
		_check(row.food_before == state.tiles[id].food and row.harvest == tile.harvest, "opening stock")
		_check(row.food_after == tile.food and tile.food >= 0, "closing stock")
		_check(row.materials_before == state.tiles[id].get("materials", 0) and row.materials_after == tile.get("materials", 0), "material stock")
		var spent = 0
		var labor = 0
		for job in row.development.get("jobs", {}).values():
			spent += job.materials
			labor += job.workers
		_check(spent == row.materials_used and labor == row.development.get("workers", 0), "project costs")
		_check(row.pop_before == _population(state.tiles[id].people) and row.pop_after == _population(tile.people), "population")
		_check(row.famine_ids.size() == int(row.shortage > 0), "famine index")
		_check(row.sent <= maxi(0, row.food_before + row.harvest - row.need), "donor reserve")
		_check(row.received <= row.shortage_before, "excess delivery")
		var base = options.get("loss_percent", 0)
		if base < 100:
			var charge = row.sent * (100 - base) * 100
			var exact = (row.sent - row.loss) * 10000 + cost_units[id] * (100 - base)
			_check(charge >= exact and charge - exact < 100 * (100 - base), "rounded dispatch cost")
	var aggregates = r.countries.values() + [r.unowned]
	for row in aggregates + [r.world]:
		_check(row.sent == row.received + row.loss, "national transfer loss")
	for row in aggregates + [r.world] + r.tiles.values():
		_check(row.materials_before - row.materials_used == row.materials_after and row.materials_after >= 0, "material balance")
		_check(row.need == row.pop_before and row.consumed + row.shortage == row.need, "demand")
		_check(row.food_after == row.food_before + row.food_delta, "stock delta")
		_check(row.food_delta == row.harvest + row.received - row.sent - row.consumed, "stock balance")
		_check(row.pop_after == row.pop_before + row.pop_delta, "population delta")
		_check(row.pop_delta == row.births - row.natural_deaths - row.famine_deaths, "population balance")
	for field in Model.TOTALS:
		var national = 0
		var local = 0
		for row in aggregates:
			national += row[field]
		for row in r.tiles.values():
			local += row[field]
		_check(national == local and local == r.world[field], "aggregation " + field)
	return r


func _sample(state: Dictionary):
	var on = _audit(state)
	var off = _audit(state, {"transport":false})
	var loss = _audit(state, {"loss_percent":20})
	_check([on.world.food_before, on.world.harvest, on.world.consumed, on.world.food_after] == [8,21,20,9], "sample stock")
	_check(on.world.pop_after == 20 and on.world.births == 0 and on.world.deaths == 0, "baseline population")
	_check(on.tiles.a.food_after == 6 and on.tiles.b.food_after == 0 and on.tiles.c.food_after == 3, "sample tiles")
	_check(on.countries.tuomatou.pop_after == 14 and on.countries.leviathan.pop_after == 6, "sample countries")
	_check(on.events.size() == 7 and on.events[3].kind == "food_transfer" and on.events[3].tiles == ["a","b"], "one transfer after harvest")
	_check(on.tiles.b.shortage_before == 4 and on.tiles.b.received == 4 and on.world.loss == 0, "sample receipt")
	_check(off.world.sent == 0 and off.tiles.b.shortage == 4 and off.countries.tuomatou.food_after == 10, "local famine")
	_check(off.countries.tuomatou.famine_ids == off.tiles.b.famine_ids and off.world.deaths == 0, "famine report")
	_check(off.world.food_after == 13 and off.world.consumed == 16, "unmet demand costs no food")
	_check(loss.world.sent == 5 and loss.world.received == 4 and loss.world.loss == 1 and loss.world.food_after == 8, "loss counted once")
	_check(_audit(state, {"loss_percent":100}).world.sent == 0, "no futile shipment")
	_check(_audit(state, {"transport_by_country":{"tuomatou":false}}).world == off.world, "national policy")
	_check(_audit(state, {"transport":false,"transport_by_country":{"tuomatou":true}}).world == on.world, "override")
	for r in [on, off, loss]:
		var w = r.world
		print("sent=%d received=%d lost=%d consumed=%d stock=%d b_short=%d pop=%d" %
			[w.sent,w.received,w.loss,w.consumed,w.food_after,r.tiles.b.shortage,w.pop_after])
	if "--report" in OS.get_cmdline_user_args():
		print(JSON.stringify(on, "  "))


func _demography(state: Dictionary):
	var famine = _audit(state, {"transport":false, "famine_percent":50})
	_check(famine.tiles.b.famine_deaths == 2 and famine.world.pop_after == 18, "famine deaths")
	_check(famine.state.tiles.b.people == {"group_a":2,"group_b":2}, "proportional deaths")
	var natural = _audit(state, {"birth_percent":50, "death_percent":25})
	_check(natural.world.natural_deaths == 4 and natural.world.births == 7 and natural.world.pop_after == 23, "births and deaths")
	var mixed = _audit(state, {"transport":false, "birth_percent":100, "death_percent":50, "famine_percent":100})
	_check(mixed.tiles.b.pop_after == 1 and mixed.tiles.b.births == 0, "death order and birth pause")
	var extinct = _audit(state, {"death_percent":100, "birth_percent":100})
	_check(extinct.world.pop_after == 0, "no births without survivors")
	print("famine_deaths=%d famine_pop=%d natural_deaths=%d births=%d natural_pop=%d" %
		[famine.world.deaths,famine.world.pop_after,natural.world.deaths,natural.world.births,natural.world.pop_after])


func _ownership(state: Dictionary):
	var start = state.duplicate(true)
	start.tiles.b.note = {"other_module":[1,2]}
	start.countries.tuomatou.pen = "test"
	var first = _audit(start)
	var next = first.state.duplicate(true)
	next.year = 2
	next.tiles.b.owner = null
	next.tiles.a.owner = ""
	next.tiles.c.erase("owner")
	var free = _audit(next)
	_check(free.world.sent == 0 and free.unowned == free.world and free.unowned.shortage == 5, "independent unowned")
	_check(free.countries.tuomatou.pop_after == 0 and free.countries.leviathan.food_after == 0, "no land")
	var final = free.state.duplicate(true)
	final.year = 3
	final.tiles.b.owner = "leviathan"
	final.tiles.c.owner = "leviathan"
	var third = _audit(final)
	_check(third.tiles.b.received == 3 and third.tiles.b.shortage == 2, "new owner relief")
	var history = Model.local_history(first.events + free.events + third.events, "b")
	_check(history.map(func(e): return e.data.owner) == ["tuomatou","","leviathan"], "owner timeline")
	_check(history[1].data.people_before == history[0].data.people_after and history[2].data.food_before == history[1].data.food_after, "continuity")
	third.state.tiles.b.note.other_module.append(3)
	_check(start.tiles.b.note.other_module == [1,2] and third.state.countries.tuomatou.pen == "test", "foreign data alias")


func _reverse(table: Dictionary) -> Dictionary:
	var ids = table.keys()
	ids.reverse()
	var result = {}
	for id in ids:
		result[id] = table[id]
	return result


func _compare_order(state: Dictionary, options: Dictionary) -> Dictionary:
	var original = _audit(state, options)
	var reversed = state.duplicate(true)
	reversed.countries = _reverse(reversed.countries)
	reversed.tiles = _reverse(reversed.tiles)
	for tile in reversed.tiles.values():
		tile.near.reverse()
		tile.people = _reverse(tile.people)
	var again = _audit(reversed, options)
	# near 是保留的地图输入，仅在比较快照时恢复原顺序。
	for tile in again.state.tiles.values():
		tile.near.reverse()
	_check(JSON.stringify(original) == JSON.stringify(again), "order-dependent report, events or snapshot")
	return original


func _routes(state: Dictionary):
	_compare_order(state, {})
	var map = state.duplicate(true)
	map.tiles = {
		"x":{"owner":"tuomatou","near":["q","p","q"],"food":2,"harvest":0,"people":{}},
		"y":{"owner":"tuomatou","near":["p"],"food":2,"harvest":0,"people":{}},
		"p":{"owner":"tuomatou","near":["x","y"],"food":0,"harvest":0,"people":{"group_a":2}},
		"q":{"owner":"tuomatou","near":["x"],"food":0,"harvest":0,"people":{"group_b":2}}
	}
	# 按编号贪心会将 x 全部给 p，使 q 无粮。最终计划应让 y 供应 p。
	var full = _compare_order(map, {})
	_check(full.world.shortage == 0 and full.world.sent == 4 and full.events.size() == 10, "reroute without double booking")
	for method in Model.POLICIES:
		var rerouted = _compare_order(map, {"allocation":method})
		_check(rerouted.world.shortage == 0 and rerouted.world.sent == 4, "policy rerouting")
	map.tiles.y.owner = "leviathan"
	map.tiles.x.food = 5
	var split = _compare_order(map, {"loss_percent":20})
	_check(split.tiles.x.sent == 5 and split.world.loss == 1 and split.world.shortage == 0, "loss across split routes")
	map.tiles.x.food = 1
	var scarce = _compare_order(map, {})
	_check(scarce.world.shortage == 3 and scarce.tiles.p.received == 1 and scarce.tiles.y.sent == 0, "scarcity and border")
	map.tiles.x.near = []
	map.tiles.q.near = []
	map.tiles.p.near = ["y"]
	_check(_audit(map).world.sent == 0, "disconnected")


func _stress(state: Dictionary):
	var rng = RandomNumberGenerator.new()
	rng.seed = 20261215
	var snapshot = state.duplicate(true)
	snapshot.tiles = {}
	for i in 240:
		var near = []
		for step in [-20, -1, 1, 20]:
			near.append(str(posmod(i + step, 240)))
		snapshot.tiles[str(i)] = {
			"owner":["tuomatou","leviathan",""][rng.randi_range(0,2)], "near":near,
			"food":rng.randi_range(0,8), "harvest":rng.randi_range(0,20),
			"people":{"group_a":rng.randi_range(0,12),"group_b":rng.randi_range(0,12)}
		}
	var direct = _audit(snapshot)
	for policy in Model.POLICIES:
		var fixed = _compare_order(snapshot, {"allocation":policy})
		_check(fixed.world.shortage == direct.world.shortage, "no cost direct max flow")
		var run = _compare_order(snapshot, {"allocation":policy, "max_hops":4,
			"loss_percent":10, "distance_percent":15, "famine_percent":40})
		_check(run.world.transit > 0 and run.world.loss > 0, "multi-donor transit")
	for year in range(1, 11):
		snapshot.year = year
		var options = {"loss_percent":year * 3, "birth_percent":15, "death_percent":10, "famine_percent":50}
		snapshot = _compare_order(snapshot, options).state


func _invalid(state: Dictionary):
	var broken = state.duplicate(true)
	broken.tiles.a.food = -1
	var unknown = state.duplicate(true)
	unknown.tiles.a.owner = 7
	for result in [Model.run(broken, {}), Model.run(state, {"death_percent":101}), Model.run(unknown, {})]:
		_check(result.has("error") and result.events.is_empty(), "invalid input partially booked")
	_check(Model.run(broken, {}).state == broken, "invalid snapshot mutated")
	for options in [{"allocation":"none"}, {"max_hops":0}, {"max_hops":1.5}, {"distance_percent":-1},
			{"work_by_terrain":{"plain":{"group_a":-10}}},
			{"allocation_by_country":{"unknown":"severity"}}, {"allocation_by_country":{"tuomatou":"none"}}]:
		var failed = Model.run(state, options)
		_check(failed.has("error") and failed.events.is_empty() and failed.state == state, "invalid relief options")


func _relief_map(state: Dictionary, reserve: int, swap: bool = false) -> Dictionary:
	var map = state.duplicate(true)
	var direct = "village" if swap else "town"
	var distant = "town" if swap else "village"
	map.tiles = {
		"depot":{"owner":"tuomatou","near":[direct,"pass"],"food":reserve,"people":{"group_a":5},
			"land":{"terrain":"plain","food_capacity":20}},
		"pass":{"owner":"tuomatou","near":["depot",distant],"food":0,"people":{"group_b":4},
			"land":{"terrain":"ridge","food_capacity":4}},
		"town":{"owner":"tuomatou","near":["pass" if swap else "depot"],"food":0,"people":{"group_a":30},
			"land":{"terrain":"valley","food_capacity":18}},
		"village":{"owner":"tuomatou","near":["depot" if swap else "pass"],"food":0,"people":{"group_b":8},
			"land":{"terrain":"marsh","food_capacity":0}}
	}
	return map


func _trials(state: Dictionary):
	print("TRIAL reserve,far,max_hops,distance_percent,allocation,town_gap,village_gap,famine_tiles,worst_percent,shortage,consumed,sent,received,loss,stock,transit")
	for swap in [false, true]:
		for reserve in [6,12,20,28]:
			var map = _relief_map(state, reserve, swap)
			for hops in [1,2]:
				for cost in [0,20]:
					for method in Model.POLICIES:
						var options = {"max_hops":hops, "distance_percent":cost, "allocation":method}
						var r = _compare_order(map, options)
						var c = r.countries.tuomatou
						var t = r.tiles.town.shortage
						var v = r.tiles.village.shortage
						var worst = maxf(t / 30.0, v / 8.0) * 100
						print("TRIAL %d,%s,%d,%d,%s,%d,%d,%d,%.2f,%d,%d,%d,%d,%d,%d,%d" %
							[reserve,"town" if swap else "village",hops,cost,method,t,v,c.famine_ids.size(),
							worst,c.shortage,c.consumed,c.sent,c.received,c.loss,c.food_after,c.transit])
						_check(c.food_after == reserve + 27 - c.consumed - c.loss, "national stock")
						_check(r.tiles["pass"].food_after == 0 and r.tiles["pass"].received == 0, "relay kept food")
						_check(c.transit == (12 - t if swap else 8 - v), "relay reference")
						if hops == 1:
							_check(c.transit == 0, "relay disabled")
						elif reserve == 28:
							_check(c.shortage == 0, "sufficient supplies")
						if not swap and reserve == 12 and hops == 2:
							var expected = [5,3] if method == "proportional" else [8,0]
							if cost == 20:
								expected = [7,4] if method == "proportional" else [12,0]
							_check([t,v] == expected, "scarcity policy outcome")


func _relay_edges(state: Dictionary):
	var map = _relief_map(state, 28)
	var options = {"max_hops":3,"distance_percent":20,"loss_percent":10,
		"allocation_by_country":{"tuomatou":"severity"}}
	var r = _compare_order(map, options)
	_check(r.tiles.village.allocation == "severity" and r.world.loss == 8 and r.world.shortage == 0, "combined costs")
	var references = Model.local_history(r.events, "pass")[0].data.sources
	_check(references.size() == 2 and r.tiles["pass"].transit == 8, "relay evidence")
	for owner in ["leviathan", "", null]:
		map.tiles["pass"].owner = owner
		_check(_audit(map, options).tiles.village.received == 0, "cross-border relay")
	map.tiles["pass"].owner = "tuomatou"
	map.tiles["pass"].near = ["depot","extra"]
	map.tiles["extra"] = {"owner":"tuomatou","near":["pass","village"],"food":0,"harvest":0,"people":{}}
	map.tiles.village.near = ["extra"]
	_check(_audit(map, {"max_hops":2}).tiles.village.received == 0, "three hops blocked")
	var three = _compare_order(map, {"max_hops":3,"distance_percent":20})
	_check(three.world.transit == 16 and three.world.loss == 8 and three.world.shortage == 0, "three hops allowed")
	_check(_audit(map, {"max_hops":3,"transport":false}).world.sent == 0, "no transport")
	_check(_audit(map, {"max_hops":3,"loss_percent":100}).world.sent == 0, "no effective route")


func _similar_severity(state: Dictionary):
	# 近似灾情时，按年初灾情排定整年的顺序可能让另一地完全得不到救济。
	var map = _relief_map(state, 8)
	map.tiles.town.people = {"group_a":10}
	map.tiles.town.land.food_capacity = 3
	map.tiles.village.people = {"group_b":10}
	map.tiles.village.land.food_capacity = 2
	var share = _compare_order(map, {"allocation":"proportional", "max_hops":2})
	var ranked = _compare_order(map, {"allocation":"severity", "max_hops":2})
	_check([share.tiles.town.shortage, share.tiles.village.shortage] == [3,4], "close proportional")
	_check([ranked.tiles.town.shortage, ranked.tiles.village.shortage] == [7,0], "close severity")
	# 相同缺粮率，两个策略均按缺口分粮。两条等长路线走编号较小的中转地。
	map.tiles.town.land.food_capacity = 2
	map.tiles["bridge"] = map.tiles["pass"].duplicate(true)
	map.tiles.depot.near.append("bridge")
	map.tiles.village.near.append("bridge")
	var equal = _compare_order(map, {"allocation":"severity", "max_hops":2})
	_check(equal.tiles.bridge.transit == 4 and equal.tiles["pass"].transit == 0, "equal routes and ratios")
	_check(equal.tiles.town.received == 4 and equal.tiles.village.received == 4, "equal severity split")


func _carryover(state: Dictionary):
	for hops in [1, 2]:
		var options = {"allocation":"proportional", "max_hops":hops, "distance_percent":20}
		var first = _audit(_relief_map(state, 28), options)
		var next = first.state.duplicate(true)
		next.year += 1
		var second = _audit(next, options)
		var a = first.countries.tuomatou
		var b = second.countries.tuomatou
		_check(a.food_after == b.food_before, "reserve carryover")
		_check(a.consumed + b.consumed + a.loss + b.loss + b.food_after == 28 + 2 * 27, "two-year balance")
		var expected = [8,13,10,1] if hops == 1 else [0,2,19,0]
		_check([a.shortage,a.food_after,b.shortage,b.food_after] == expected, "carryover outcome")
		print("hops=%d year1_gap=%d year1_stock=%d year2_gap=%d year2_stock=%d two_year_loss=%d" %
			[hops,a.shortage,a.food_after,b.shortage,b.food_after,a.loss + b.loss])


func _land_and_people(state: Dictionary):
	var options = {"max_hops":2, "distance_percent":20, "allocation":"severity",
		"work_by_terrain":{"plain":{"group_a":200,"group_b":100},"marsh":{"group_a":100,"group_b":200}}}
	var map = _relief_map(state, 0)
	var depot = map.tiles.depot
	for terrain in ["plain","marsh"]:
		depot.land.terrain = terrain
		for a in [6,2]:
			depot.people = {"group_a":a, "group_b":8-a}
			var result = _compare_order(map, options)
			var row = result.tiles.depot
			var strong = (terrain == "plain") == (a == 6)
			_check(row.harvest == (14 if strong else 10) and row.need == 8, "local labor and terrain")
			_check(result.tiles.village.received == (4 if strong else 1), "local output reaches remote village")
			_check(result.world.shortage == (16 if strong else 19), "national impact of composition")
			print("terrain=%s A=%d B=%d harvest=%d village_received=%d national_gap=%d" %
				[terrain,a,8-a,row.harvest,result.tiles.village.received,result.world.shortage])
	depot.land.yield_percent = 150
	var capped = _audit(map, options)
	_check(capped.tiles.depot.production.potential == 21 and capped.tiles.depot.harvest == 20, "yield and cap")
	var next = capped.state.duplicate(true)
	next.year = 2
	next.tiles.depot.people = {"group_a":1,"group_b":1}
	var smaller = _audit(next, options)
	_check(smaller.tiles.depot.harvest == 4 and smaller.tiles.depot.need == 2, "recalculate from new population")
	next.tiles.depot.people = {}
	_check(_audit(next, options).tiles.depot.harvest == 0, "empty land")
	depot.owner = null
	var free = _audit(map, options)
	_check(free.unowned.harvest == 20 and free.unowned.food_after == 12 and free.world.sent == 0, "unowned production")
	depot.land.food_capacity = -1
	_check(Model.run(map, options).has("error"), "invalid land")


func _custom_land():
	var config = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/tiles/custom_tiles.json"))
	var original = config.duplicate(true)
	var setup = Model.create(config)
	_check(setup.ok and config == original, "read-only map preparation")
	var state = setup.state
	_check(state.year == 1 and state.countries == {"demo":{}} and state.species.size() == 2, "independent ids")
	_check(state.tiles.island.people.is_empty() and state.tiles.island.near.is_empty(), "unclaimed defaults")
	var upper = state.tiles.upper.land
	var lower = state.tiles.lower.land
	_check(lower.food_capacity == 2 and lower.yield_percent == 150, "partial override")
	_check(lower.attributes.water_balance == 7 and lower.attributes.road_access == 2, "individual attribute override")
	var r = _compare_order(state, setup.options)
	var attrs = r.tiles.upper.production.attributes
	_check(attrs.food_capacity.base == 6 and attrs.food_capacity.value == 10, "local capacity")
	_check(attrs.water_balance.value == 8 and attrs.water_balance.by_group.group_1.delta == -4, "negative contribution")
	_check(r.tiles.lower.production.attributes.road_access.value == 6, "custom local attribute")
	_check(not r.tiles.island.production.attributes.has("road_access"), "undeclared attribute")
	_check(r.world.harvest == 11 and r.world.received == 2 and r.world.food_after == 1, "custom map balance")
	var next = JSON.parse_string(JSON.stringify(r.state))
	next.year = 2
	var again = _audit(next, setup.options)
	_check(again.tiles.upper.harvest == 9 and again.tiles.upper.production.attributes == attrs, "no stacking")
	next.tiles.upper.people = {"new_group":6}
	var changed = _audit(next, setup.options)
	_check(changed.tiles.upper.harvest == 6 and changed.tiles.lower.shortage == 1, "neutral group with one carried grain")
	_check(changed.tiles.upper.production.attributes.water_balance.value == 12, "resident effect removed")
	setup.options.effects_by_group.group_1.yield_percent = -50
	var limited = _audit(state, setup.options)
	_check(limited.tiles.upper.harvest == 0 and limited.tiles.upper.production.yield_percent == 0, "yield floor")
	upper.tags.append("local")
	upper.attributes.road_access = 99
	_check(lower.tags.size() == 2 and lower.attributes.road_access == 2 and config == original, "template isolation")
	_check(r.tiles.upper.production.attributes.road_access.value == 4, "historical value")
	for invalid in [
		{"land_template":"missing"},
		{"land_template":"terrace","land":{"attributes":{"food_capacity":3}}},
		{"land_template":"terrace","land":{"attributes":{"water_balance":"bad"}}},
		{"land_template":"terrace","land":{"food_capacity":-1}},
		{"land_template":"terrace","near":["missing"]}
	]:
		var bad = config.duplicate(true)
		bad.state.tiles.upper = invalid
		var failed = Model.create(bad)
		_check(not failed.ok and failed.error.contains("upper") and not failed.has("state"), "invalid tile rejected")
	var malformed = config.duplicate(true)
	malformed.options.effects_by_group.group_1.water_balance = 0.5
	_check(not Model.create(malformed).ok, "non-integer effect")
	var explicit = config.duplicate(true)
	explicit.state.countries = {"other":{}}
	_check(not Model.create(explicit).ok, "declared countries respected")
	var single = Model.create({"state":{"tiles":{"solo":{"land":{"terrain":"自定义","food_capacity":4},
		"people":{"visitor":3}}}}})
	_check(single.ok and single.state.countries.is_empty(), "standalone unnamed world")
	_check(_audit(single.state, single.options).unowned.harvest == 3, "no country module")


func _decade():
	var setup = Model.create({"state":{"tiles":{
		"store":{"owner":"demo","near":["valley"],"people":{"settlers":6},"food":240,"harvest":0},
		"valley":{"owner":"demo","near":["store","port"],"people":{"builders":6},"food":3,
			"land":{"terrain":"valley","food_capacity":4,"yield_percent":130,
				"development":{"clear_limit":3,"road_limit":3,"wear":1}}},
		"port":{"owner":"demo","near":["valley"],"people":{"locals":8},"harvest":0}
	}}})
	var snapshot = setup.state
	var history = []
	print("LAND year,residents,temporary_yield,cleared,road,soil_start,soil_end,harvest,route_percent,loss,world_stock")
	for year in range(1,11):
		var options = {"max_hops":2,"distance_percent":20,"effects_by_group":{"builders":{"yield_percent":5}}}
		snapshot.year = year
		if year <= 3:
			options.projects = {"valley":{"clear":1,"road":1}}
		if year == 4:
			snapshot.tiles.store.people["builders"] = 6
			snapshot.tiles.valley.people = {}
		if year == 7:
			snapshot.tiles.store.people.erase("settlers")
			snapshot.tiles.valley.people = {"settlers":6}
		var r = _compare_order(snapshot, options)
		history.append_array(r.events)
		var row = r.tiles.valley
		var dev = row.development
		var shipment = r.events.filter(func(e): return e.kind == "food_transfer" and e.data.to == "port")[0].data
		var temp = row.production.yield_percent - 130
		print("LAND %d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [year,row.pop_before,temp,dev.after.cleared,
			dev.after.road,dev.before.soil,dev.after.soil,row.harvest,shipment.route_percent,r.world.loss,r.world.food_after])
		_check(r.world.pop_after == 20 and r.world.shortage == 0, "controlled population and supply")
		_check(temp == (30 if year <= 3 else 0), "temporary effect cleared")
		_check(dev.after.cleared == mini(year,3) and dev.after.road == mini(year,3), "permanent works")
		_check(shipment.route_percent == 40 - 5 * mini(year - 1, 3), "next year road")
		_check(row.production.food_capacity == 4 + mini(year - 1,3), "next year capacity")
		_check(dev.after.soil == dev.before.soil - row.harvest, "soil tied to harvest")
		if year in [4,5,6]:
			_check(dev.before.soil == 86 and row.harvest == 0 and row.transit == 8, "abandoned road")
		if year == 5:
			var no_road = snapshot.duplicate(true)
			no_road.tiles.valley.land_state.road = 0
			_check(_audit(no_road, options).world.loss == 4 and r.world.loss == 2, "road savings")
			var free = snapshot.duplicate(true)
			free.tiles.valley.owner = null
			var vacant = _audit(free, options)
			_check(vacant.world.sent == 0 and vacant.tiles.valley.development.after.road == 3, "abandoned ownership")
			free.tiles.valley.land.development.rest = 2
			_check(_audit(free, options).state.tiles.valley.land_state.soil == 88, "optional recovery")
		if year == 7:
			var other = snapshot.duplicate(true)
			other.tiles.valley.land_state.cleared = 0
			_check(_audit(other, options).tiles.valley.harvest == 4 and row.harvest == 6, "cleared land result")
			other = snapshot.duplicate(true)
			other.tiles.valley.land_state.soil = 100
			_check(_audit(other, options).tiles.valley.harvest == 7, "past exhaustion")
			other.countries["next"] = {}
			other.tiles.valley.owner = "next"
			_check(_audit(other, options).tiles.valley.development.before.road == 3, "retained on transfer")
			var capped = options.duplicate(true)
			capped.projects = {"valley":{"road":2,"clear":1}}
			_check(_audit(snapshot, capped).tiles.valley.development.farmers == 6, "completed work releases labor")
		# 每年读回存档格式，验证持久状态不靠进程内对象维持。
		snapshot = JSON.parse_string(JSON.stringify(r.state))
	var records = Model.local_history(history, "valley")
	_check(records.size() == 10 and records[3].data.development.before.road == 3, "land history")
	for bad in [{"valley":{"clear":7}}, {"valley":{"road":-1}}, {"missing":{}}, {"port":{"road":1}}]:
		_check(Model.run(snapshot, {"projects":bad}).has("error"), "invalid project")


func _maintenance_edges():
	var state = LongTrial.initial(350)
	var valley = state.tiles.valley
	valley.land_state = {"soil":99,"road":1,"cleared":1,"field_age":3,"road_age":5}
	var idle = {"projects":{"valley":{"fallow":true}}}
	var last = _audit(state, idle).tiles.valley.development
	_check(last.field_lost == 1 and last.road_lost == 1 and last.natural_gain == 1, "simultaneous loss, capped recovery")
	_check(last.after.field_age == 0 and last.after.road_age == 0, "no wear below zero")
	var repair = {"projects":{"valley":{"fallow":true,"keep_field":1,"keep_road":1}}}
	var kept = _audit(state, repair).tiles.valley.development
	_check(kept.after.field_age == 1 and kept.after.road_age == 3 and kept.workers == 2, "last year repair")
	var other = state.duplicate(true)
	other.tiles.valley.owner = null
	other.tiles.valley.people = {}
	_check(_audit(other).tiles.valley.development.after == last.after, "unowned neglect")
	other.tiles.valley.land_state = {"cleared":0,"road":0,"soil":0}
	var empty = _audit(other).tiles.valley.development
	_check(empty.after.soil == 2 and empty.field_lost + empty.road_lost == 0, "barren soil recovery")
	valley.land_state = {"cleared":0,"road":0,"soil":100}
	var unused = _audit(state, repair).tiles.valley.development
	_check(unused.workers == 0 and unused.after.soil == 100, "nothing to repair")
	valley.land.development.field_years = 1
	valley.land.development.road_years = 1
	var new_work = _audit(state, {"projects":{"valley":{"fallow":true,"clear":1,"road":1}}})
	_check(new_work.tiles.valley.development.after.road == 1 and new_work.tiles.valley.development.after.cleared == 1, "new works do not decay immediately")
	var next = new_work.state
	next.year += 1
	var lost = _audit(next,idle).tiles.valley.development
	_check(lost.field_lost == 1 and lost.road_lost == 1, "custom short periods")
	for bad in [{"keep_field":-1},{"fallow":1},{"keep_road":0.5},{"care":4,"road":1,"keep_field":2}]:
		var invalid = Model.run(state,{"projects":{"valley":bad}})
		_check(invalid.has("error") and invalid.state == state and invalid.events.is_empty(), "invalid maintenance plan")
	valley.land_state.road_age = 1
	_check(Model.run(state,{}).has("error"), "invalid saved wear")


func _world_types():
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/tiles/terrains.json"))
	var ids = catalog.keys()
	var full = Generator.draft(catalog, ids, 20261215, 8, 5).config
	_check(not Generator.draft(catalog, [], 1, 8, 5).ok, "empty selection")
	_check(not Generator.draft(catalog, ["missing"], 1, 8, 5).ok, "unknown type")
	_check(Generator.draft(catalog, ids, 1, 8, 5).config.state.tiles != full.state.tiles, "seed variation")
	for mask in range(1, 1 << ids.size()):
		var enabled = []
		for i in ids.size():
			if mask & (1 << i):
				enabled.append(ids[i])
		var config = Generator.draft(catalog, enabled, 20261215, 8, 5).config
		enabled.reverse()
		var reverse = Generator.draft(_reverse(catalog), enabled, 20261215, 8, 5).config
		_check(config == reverse and config.state.tiles.size() == 40, "stable world generation")
		for id in config.state.tiles:
			var tile = config.state.tiles[id]
			var old = full.state.tiles[id]
			_check(tile.land_template in enabled and tile.near == old.near, "selected types only")
			if old.land_template in enabled:
				_check(tile.land_template == old.land_template, "unchanged allowed cells")
		var prepared = Model.create(config)
		var restored = Model.create(JSON.parse_string(JSON.stringify(config)))
		var original = _audit(prepared.state, prepared.options)
		var reload = _audit(restored.state, restored.options)
		_check(original.world == reload.world and original.countries == reload.countries, "world reload")
		_check(JSON.stringify(original.events) == JSON.stringify(reload.events), "reloaded world evidence")
	print("WORLD checked %d selections" % ((1 << ids.size())-1))


func _ports(sample: Dictionary):
	var baseline = Model.economy(sample)
	_check(baseline.ok and baseline.patch == {"a":{"food":6}, "b":{"food":0}}, "shared sample patch")
	_check(baseline.world.pop_after == 20 and baseline.world.food_after == 9 and baseline.tiles.b.received == 4, "shared sample economy")
	_check(baseline.events == Model.run(sample, {}).events, "unchanged sample events")
	var state = sample.duplicate(true)
	state.custom = {"notes":["untouched"]}
	state.tiles.a.external = {"values":[1, 2]}
	state.tiles.a.land = {"terrain":"plain", "yield_percent":100, "food_capacity":8,
		"development":{"road_limit":1, "wear":1, "costs":{"road":{"materials":2}}}}
	state.tiles.a.materials = 3
	var options = {"projects":{"a":{"road":1}}, "modifiers":{
		"local":{"tile":"a", "add":{"food_capacity":3}},
		"farm":{"country":"tuomatou", "terrain":"plain", "add":{"yield_percent":25}},
		"labor":{"group":"group_a", "add":{"work_percent":100}},
		"ration":{"tile":"b", "group":"group_a", "add":{"need_percent":-50}}}}
	var saved = JSON.stringify([state, options])
	var view = Model.preview(state, options)
	var result = Model.economy(state, options)
	_check(view.ok and result.ok and result.version == view.version and result.year == state.year, "port version")
	_check(JSON.stringify([state, options]) == saved, "ports mutated inputs")
	var a = view.tiles.a
	_check(a.harvest == 11 and a.surplus == 7 and a.production.labor == 1400, "preview production")
	_check(a.production.potential == 15 and a.production.yield_percent == 125, "modifiers before cap")
	_check(view.tiles.b.need == 5 and view.tiles.b.shortage_before == 3, "fractional demand rounded once")
	_check(not view.tiles.c.production.has("modifiers"), "fixed output ignores labor")
	_check(result.tiles.b.received == 3 and result.world.consumed == 19 and result.world.food_after == 7, "economic balance")
	_check(result.world.materials_used == 2 and result.patch.a.materials == 1, "patch project")
	_check(result.patch.a.land_state.road == 1 and result.patch.a.land_state.soil == 89, "patch land")
	var patched = state.duplicate(true)
	for id in result.patch:
		patched.tiles[id].merge(result.patch[id], true)
	_check(patched == result.state and not result.patch.has("c"), "sparse patch reconstructs snapshot")
	for id in state.tiles:
		var row = result.tiles[id]
		_check(view.tiles[id].production == row.production and view.tiles[id].need == row.need, "preview matches settlement")
		_check(row.settlement_id == Model.local_history(result.events, id)[0].id, "settlement lookup")
		_check(state.tiles[id].people == result.state.tiles[id].people, "economy population isolation")
	_check(result.state.custom == state.custom and result.state.tiles.a.external == state.tiles.a.external, "external fields")
	_check(result.events[0].data.production.modifiers.farm == options.modifiers.farm, "source evidence")
	var reversed = options.duplicate(true)
	reversed.modifiers = {}
	var keys = options.modifiers.keys()
	keys.reverse()
	for key in keys:
		reversed.modifiers[key] = options.modifiers[key]
	_check(Model.economy(state, reversed) == result, "modifier order")
	var restored = Model.economy(JSON.parse_string(JSON.stringify(state)), JSON.parse_string(JSON.stringify(options)))
	_check(JSON.stringify(restored.events) == JSON.stringify(result.events), "modifier replay")
	var later = result.state.duplicate(true)
	later.year += 1
	later.tiles.a.owner = "leviathan"
	var changed = Model.preview(later, {"modifiers":options.modifiers})
	_check(changed.tiles.a.production.yield_percent == 100 and changed.tiles.a.production.food_capacity == 11, "owner changed")
	later.tiles.a.owner = null
	later.tiles.a.people = {"group_b":8}
	_check(Model.preview(later, {"modifiers":options.modifiers}).tiles.a.production.labor == 800, "departed group")
	var reset = Model.preview(later)
	_check(reset.tiles.a.production.food_capacity == 8 and reset.tiles.a.production.soil == 89 and reset.tiles.b.need == 6, "temporary vs persistent")
	result.patch.a.land_state.road = 9
	a.near.clear()
	a.production.modifiers.farm.add.yield_percent = 0
	_check(result.state.tiles.a.land_state.road == 1 and JSON.stringify([state, options]) == saved, "independent outputs")
	var fixed = {"modifiers":{"bonus":{"tile":"a", "add":{"yield_percent":50}}}}
	var first = Model.economy(sample, fixed)
	_check(first.tiles.a.harvest == 21 and first.state.tiles.a.harvest == 14, "fixed harvest basis")
	_check(Model.preview(first.state, fixed).tiles.a.harvest == 21 and Model.preview(first.state).tiles.a.harvest == 14, "fixed harvest no stacking")
	fixed.modifiers.ration = options.modifiers.ration
	var example = Model.economy(sample, fixed)
	_check(example.ok and example.world.food_after == 17 and example.tiles.b.received == 3, example.get("error","documented port example"))
	var stacked = {"modifiers":{"all":{"add":{"need_percent":-150}},
		"recovery":{"tile":"b", "add":{"need_percent":100}}}}
	var demand = Model.economy(sample, stacked)
	_check(demand.tiles.a.need == 0 and demand.tiles.b.need == 3 and demand.world.need == 3, "sum modifiers before clamping")
	var stress = {"modifiers":{"high":{"tile":"b", "add":{"need_percent":200}}},
		"transport":false, "famine_percent":100}
	var famine = Model.run(sample, stress)
	_check(famine.tiles.b.need == 18 and famine.tiles.b.famine_deaths == 5 and famine.tiles.b.pop_after == 1, "famine bounded by population")
	for bad in [stress, {"birth_percent":1}, {"death_percent":5}, {"modifiers":[]},
			{"modifiers":{"x":{"tile":"missing","add":{"yield_percent":1}}}},
			{"modifiers":{"x":{"country":"missing","add":{"work_percent":1}}}},
			{"modifiers":{"x":{"group":"group_a","add":{"food_capacity":1}}}},
			{"modifiers":{"x":{"add":{"food_capacity":1.5}}}},
			{"modifiers":{"x":{"add":{"unknown":1}}}}]:
		var rejected = Model.economy(state, bad)
		_check(not rejected.ok and rejected.events.is_empty() and rejected.patch.is_empty() and rejected.state == state, "port rejection")
	print("TILE PORTS v%d harvest=%d need_b=%d received_b=%d stock=%d" %
		[result.version, a.harvest, result.tiles.b.need, result.tiles.b.received, result.world.food_after])


func _custom_preview():
	var json = JSON.new()
	var status = json.parse(FileAccess.get_file_as_string("res://preview.json").trim_prefix("\uFEFF"))
	if status != OK or not json.data is Dictionary:
		push_error("Invalid map JSON, line %d: %s" % [json.get_error_line(), json.get_error_message()])
		quit(1)
		return
	var setup = Model.create(json.data)
	if not setup.ok:
		push_error(setup.error)
		quit(1)
		return
	var result = Model.run(setup.state, setup.options)
	var args = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--custom":
		push_error("Use test.ps1 -CustomMap <file.json> to generate a report.")
		quit(1)
		return
	var file = FileAccess.open(args[1], FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(result, "  ")):
		push_error("Cannot write custom report.")
		quit(1)
		return
	file.close()
	print("CUSTOM PASS tiles=%d population=%d harvest=%d shortage=%d stock=%d" %
		[result.tiles.size(), result.world.pop_after, result.world.harvest, result.world.shortage, result.world.food_after])
	quit()


func _initialize():
	if "--custom" in OS.get_cmdline_user_args():
		_custom_preview()
		return
	var state = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/case.json"))
	_sample(state)
	_demography(state)
	_ownership(state)
	_routes(state)
	_trials(state)
	_relay_edges(state)
	_similar_severity(state)
	_carryover(state)
	_land_and_people(state)
	_custom_land()
	_decade()
	LongTrial.run(_audit, _check)
	TerrainTrial.run(_audit, _check)
	_maintenance_edges()
	_world_types()
	_stress(state)
	_invalid(state)
	_ports(state)
	if failures == 0:
		print("TILES PASS %d runs" % runs)
	quit(int(failures > 0))
