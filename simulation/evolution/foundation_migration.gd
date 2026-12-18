extends RefCounted
## 只分配自愿迁居的名额。居民、身份、组成、营养等一律由 Population._move 交割。
const F = preload("foundation.gd")


static func _budget(tile,b):
	var people = 0
	var demand = 0
	for sid in tile.people:
		people += tile.people[sid]
		demand += tile.people[sid]*b.rates.get(sid,100)
	var balance = b.available*100-demand
	var gap = b.get("gap",maxf(0,-1000.0*balance/maxi(1,demand)))
	if b.has("reserve"): balance = mini(balance,b.reserve*100)
	return {"food":maxi(0,balance),"gap":gap,"room":maxi(0,mini(b.capacity,tile.get("settlement_limit",b.capacity))-people)}


static func _requests(civil,state,budgets,space):
	var queue = []
	for t in state.tiles:
		var tile = state.tiles[t]
		if not tile.owner: continue
		var b = budgets[t]
		var free = _budget(tile,b)
		space[t] = free
		var actors = civil._residents(t,tile)
		if not actors: continue
		for sid in actors:
			actors[sid].merge({"余位":free.room,"容量":b.capacity,"缺粮率":free.gap,
				"预警":b.get("warning",0),"需粮率":b.rates.get(sid,100),"余粮":free.food/100.0})
		var result = F.evaluate(civil.plan,"迁居",civil.year,actors,civil.values["种族"].get(t,{}),civil.extra)
		var out = civil._accept("迁居",result,t)
		for sid in out:
			var requested = floori(out[sid].get("迁出",0))
			if requested<1: continue
			var available = int(tile.people.get(sid,0))
			queue.append({"origin":t,"sid":sid,"asked":requested,"left":mini(available,requested),"blocked":{},
				"weights":out[sid],"priority":out[sid].get("优先迁出",0),"refugee":free.gap>0})
	queue.sort_custom(func(a,b):
		if a.priority!=b.priority: return a.priority>b.priority
		return a.sid<b.sid if a.origin==b.origin else a.origin<b.origin)
	return queue


# 名额随已批准申请减少。年内迁出和本轮抵达不会重新产生可供分配的名额或可迁人口。
static func _candidates(civil,state,budgets,space,q):
	var origin = state.tiles[q.origin]
	var options = []
	var w = q.weights
	for t in origin.near:
		if not space.has(t) or t==q.origin: continue
		var dest = state.tiles[t]
		if q.origin not in dest.near: continue
		if civil.unavailable.has([t,q.sid]):
			q.blocked[t] = "供养试算失败"
			continue
		var fit = budgets[t].get("adaptation",{}).get(q.sid,{})
		if not fit.get("settle",true) or (dest.has("deep_allowed") and not dest.deep_allowed.has(q.sid)):
			q.blocked[t] = "环境不适居"
			continue
		var domestic = origin.owner==dest.owner
		if not domestic:
			if civil.decisions.get(origin.owner,{}).get("拒绝出境",0)>0: q.blocked[t] = "拒绝出境"
			elif civil.decisions.get(dest.owner,{}).get("拒绝入境",0)>0: q.blocked[t] = "拒绝入境"
			if q.blocked.has(t): continue
		var room = space[t].room
		var price = budgets[t].rates.get(q.sid,100)
		if price>0: room = mini(room,floori(float(space[t].food)/price))
		if room<=0:
			q.blocked[t] = "余粮不足" if space[t].room else "没有余位"
			continue
		var same = int(dest.people.get(q.sid,0)>0)
		var score = same*w.get("偏同族",0)+int(domestic)*w.get("偏境内",0)+room*w.get("偏余位",0)
		score += (100-fit.get("stress",100))*w.get("偏宜居",0)
		options.append({"to":t,"score":score,"room":room,"price":price,"same":same})
	options.sort_custom(func(a,b): return a.to<b.to if a.score==b.score else a.score>b.score)
	return options


static func propose(civil,state,budgets,entry_filter):
	var space = {}
	var orders = []
	var outcomes = {}
	for q in _requests(civil,state,budgets,space):
		var origin = state.tiles[q.origin]
		var receipt = {"requested":q.asked,"eligible":q.left,"moved":0,"destinations":{},"blocked":q.blocked}
		outcomes.get_or_add(q.origin,{})[q.sid] = receipt
		for candidate in _candidates(civil,state,budgets,space,q):
			if not q.left: break
			var dest = candidate.to
			var count = mini(q.left,candidate.room)
			var order = {"from":q.origin,"to":dest,"species":q.sid,"count":count}
			var owner = state.tiles[dest].owner
			if entry_filter.is_valid() and owner!=origin.owner and not entry_filter.call(order,origin.owner,owner,true):
				q.blocked[dest] = "迁入特性限制"
				continue
			order.decision = {"basis":"civil_law","unmet":q.left,"room":candidate.room,"attraction":candidate.score,
				"same_species":candidate.same,"refugee":q.refugee,"destination_rate":candidate.price,
				"source_ids":[budgets[q.origin].source_id,budgets[dest].source_id]}
			orders.append(order)
			space[dest].room -= count
			space[dest].food -= count*candidate.price
			q.left -= count
			receipt.moved += count
			receipt.destinations[dest] = count
	civil.report.migration = outcomes
	return {"error":"","orders":orders,"outcomes":outcomes}
