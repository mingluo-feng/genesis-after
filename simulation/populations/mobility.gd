extends RefCounted
## 先按同一批快照分配名额，再交由普通迁移接口执行。此处不扣粮、不增减人口。


static func _score(candidate: Dictionary, other: Dictionary) -> bool:
	for field in ["attraction", "same_species", "room"]:
		if candidate[field] != other[field]:
			return candidate[field] > other[field]
	return candidate.to < other.to


static func _whole(value) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 9007199254740991 and value == int(value)


# 按群体占用口粮的份额决定先后。种子、年份、地块和族号相同就能复现。
static func _priority(state, id, tile, rates, groups):
	var scores = {}
	for group in groups:
		var weight = int(tile.people[group]) * int(rates.get(group,100))
		var key = JSON.stringify([int(state.get("seed",0)),int(state.year),id,group])
		var u = (key.sha256_text().left(10).hex_to_int()+1.0) / 1099511627777.0
		scores[group] = -log(u) / weight if weight > 0 else INF
	groups.sort_custom(func(a,b): return a < b if scores[a] == scores[b] else scores[a] < scores[b])


static func plan(state: Dictionary, settled: Dictionary, entry_filter=Callable()) -> Dictionary:
	var rooms = {}
	var no_reserve = {}
	var food = {}
	var rates = {}
	var origins = []
	var seeking = []
	var orders = []
	var outcomes = {}
	for id in state.tiles:
		var tile = state.tiles[id]
		if not tile.get("owner"):
			continue
		for key in ["attraction", "settlement_limit"]:
			if tile.has(key) and not _whole(tile[key]):
				return {"error":"tiles.%s.%s 应为非负整数" % [id,key]}
		var n := 0
		for amount in tile.people.values():
			n += int(amount)
		var balance: int
		if settled.get(id,{}).has("rates"):
			# 按百分之一粮保留取整余量。出生、死亡及先前手动迁移均以现在的人数为准。
			var budget = settled[id]
			rates[id] = budget.rates
			balance = int(budget.available) * 100
			for group in tile.people:
				balance -= int(tile.people[group]) * int(rates[id].get(group,100))
			if budget.has("reserve"):
				# 死亡或迁走不会退回已吃掉的口粮。灾民在幸存者内按断粮比例寻找去处。
				var demand = int(budget.available)*100-balance
				var pressure = maxi(budget.gap,budget.get("warning",0))
				if pressure and demand:
					@warning_ignore("integer_division")
					origins.append({"id":id,"need":maxi(1,demand*pressure/1000),"refugee":true})
					continue
				balance = mini(balance,budget.reserve*100)
			food[id] = balance
			if balance < 0 and n > 0:
				origins.append({"id":id,"need":-balance})
			elif balance >= 0:
				if not balance: no_reserve[id] = true
				rooms[id] = maxi(0,mini(int(budget.capacity),int(tile.get("settlement_limit",budget.capacity))) - n)
				if tile.get("inundated",false): rooms[id] = 0
				for sid in tile.people:
					var fit = budget.get("adaptation",{}).get(sid,{})
					if tile.get("inundated",false) and tile.people[sid]>0 and (not fit or fit.cause=="地块/积水深度"):
						seeking.append({"id":id,"species":sid,"need":tile.people[sid],"stress":100,"cause":"积水断路"})
						continue
					if not fit.get("seek_pct",0) or tile.people[sid]<=0: continue
					var movers = ceili(tile.people[sid]*fit.seek_pct/100.0)
					seeking.append({"id":id,"species":sid,"need":movers,"stress":fit.stress,"cause":fit.cause})
			continue
		elif settled.has(id):
			# 只用当年真实结余或缺口。先前指令已迁走的人不再占用缺口。
			var row = settled[id]
			balance = row.balance + row.population - n
		else:
			if not tile.has("food") and not tile.has("harvest"):
				continue
			if not _whole(tile.get("food", 0)) or not _whole(tile.get("harvest", 0)):
				return {"error":"%s 缺少有效的库存或收获" % id}
			balance = int(tile.get("food", 0)) + int(tile.get("harvest", 0)) - n
		if balance < 0 and n > 0:
			origins.append({"id":id, "need":mini(n, -balance)})
		elif balance > 0:
			rooms[id] = mini(balance, maxi(0, int(tile.get("settlement_limit", n + balance)) - n))
	origins.sort_custom(func(a,b): return a.need > b.need if a.need != b.need else a.id < b.id)
	# 先避荒，再按环境压力迁居。共用剩余名额和口粮，不使用本批迁出腾出的空位。
	seeking.sort_custom(func(a,b):
		if a.stress!=b.stress: return a.stress>b.stress
		return a.id<b.id if a.id!=b.id else a.species<b.species)
	for origin in origins+seeking:
		var moving = origin.has("species")
		var tile = state.tiles[origin.id]
		var groups = [origin.species] if moving else tile.people.keys()
		if rates.has(origin.id) and groups.size() > 1:
			_priority(state,origin.id,tile,rates[origin.id],groups)
		else:
			groups.sort()
		var need = origin.need
		for group in groups:
			if need == 0:
				break
			var cost = 1 if moving else int(rates.get(origin.id,{}).get(group,1))
			if cost == 0:
				continue
			var available = int(tile.people.get(group,0))
			if available == 0:
				continue
			var candidates = []
			for dest in tile.get("near", []):
				if rooms.get(dest, 0) <= 0 or (not moving and no_reserve.has(dest)):
					continue
				var target = state.tiles[dest]
				if target.has("deep_allowed") and not target.deep_allowed.has(group): continue
				var fit = settled.get(dest,{}).get("adaptation",{}).get(group,{})
				if not fit.get("settle",true): continue
				if moving and fit.get("stress",100)>=origin.stress: continue
				if origin.id not in target.get("near", []):
					continue
				var room = rooms[dest]
				var price = int(rates.get(dest,{}).get(group,100))
				if food.has(dest) and price > 0:
					@warning_ignore("integer_division")
					room = mini(room, food[dest] / price)
				if room <= 0:
					continue
				var relief = mini(100,room) if origin.get("refugee",false) else 0
				candidates.append({"to":dest, "room":room, "price":price, "stress":fit.get("stress",100), "attraction":int(target.get("attraction", 0))+100-fit.get("stress",100)+relief,
					"same_species":int(target.people.get(group, 0) > 0)})
			candidates.sort_custom(_score)
			for candidate in candidates:
				var dest = candidate.to
				@warning_ignore("integer_division")
				var count = mini(mini((need + cost - 1) / cost, available), candidate.room)
				if count == 0:
					continue
				# 按实际可迁人数检查，拒绝时保留余粮、名额和本批人，继续考虑下一处。
				if entry_filter.is_valid() and tile.owner != state.tiles[dest].owner:
					var proposal = {"from":origin.id,"to":dest,"species":group,"count":count}
					if not entry_filter.call(proposal,tile.owner,state.tiles[dest].owner,true): continue
				var evidence = {"unmet":need, "room":candidate.room, "attraction":candidate.attraction,
					"same_species":candidate.same_species, "basis":"settled" if settled.has(origin.id) else "estimate"}
				if settled.has(origin.id):
					evidence.source_ids = [settled[origin.id].source_id, settled[dest].source_id]
				if origin.get("refugee",false): evidence.refugee = true
				orders.append({"from":origin.id, "to":dest, "species":group, "count":count, "decision":evidence})
				if moving:
					evidence.unit = "people"
					evidence.cause = origin.cause
					evidence.stress_before = origin.stress
					evidence.stress_after = candidate.stress
				if food.has(dest):
					food[dest] -= count * candidate.price
					if not moving: evidence.unit = "food_hundredths"
					evidence.origin_rate = rates[origin.id].get(group,100) if moving else cost
					evidence.destination_rate = candidate.price
				need = maxi(0, need - count * cost)
				available -= count
				rooms[dest] -= count
		if moving:
			outcomes.get_or_add(origin.id,{}).get_or_add("habitat",{})[origin.species] = {
				"requested":origin.need,"moved":origin.need-need,"remaining":need,"cause":origin.cause}
			continue
		outcomes[origin.id] = {"need":origin.need, "moved":origin.need - need, "remaining":need}
		if food.has(origin.id):
			outcomes[origin.id] = {"shortage_100":origin.need,"relieved_100":origin.need - need,"remaining_100":need}
	return {"error":"", "orders":orders, "outcomes":outcomes}
