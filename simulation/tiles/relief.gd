extends RefCounted
## 先分配实收份额，最后每对起讫地只入账一次。中转地不动自己的库存。


static func _connect(origin, tiles, rows, targets, hops, rates, donor):
	# 有向邻接表按编号广搜，等长时固定路径，不能借道外国或无主地。
	var queue = [origin]
	var paths = {origin:[origin]}
	var charges = {origin:0}
	var head = 0
	while head < queue.size():
		var id = queue[head]
		head += 1
		if paths[id].size() > hops:
			continue
		var near = tiles[id].near.duplicate()
		near.sort()
		for next in near:
			if paths.has(next) or rows[next].owner != rows[origin].owner:
				continue
			queue.append(next)
			paths[next] = paths[id] + [next]
			# 入境地的道路每级抵扣本段 5 个百分点，只读取年初存量。
			var road = int(tiles[next].get("land_state", {}).get("road", 0))
			charges[next] = charges[id] + maxi(0, rates.distance_percent - 5 * road)
			if not targets.has(next):
				continue
			# 分母为 100 * (100 - 基础损耗率)，整数累计到粮源，避免逐粒取整。
			var cost = 10000 + charges[next] * (100 - rates.loss_percent)
			var route = {"origin":origin, "path":paths[next], "cost":cost, "amount":0,
				"route_percent":charges[next]}
			donor.routes[next] = route
			targets[next].routes.append(route)


static func _first(a, b) -> bool:
	# 灾情按调运前的缺粮率锁定。同级灾情和比例方案均用圣拉古法分配整数份额。
	if a.severe:
		var severity = a.gap * b.need - b.gap * a.need
		if severity != 0:
			return severity > 0
	var diff = a.gap * (2 * b.got + 1) - b.gap * (2 * a.got + 1)
	return a.id < b.id if diff == 0 else diff > 0


static func _supply(target, targets, donors) -> bool:
	# 从受援地反向找可用粮源。若粮源已用完，尝试为其另一受援地找替代粮源。
	# 链上各粮源只出现一次，找到完整方案后再改派，原受援地总量保持不变。
	var queue = [target]
	var via = {target:null}
	var head = 0
	while head < queue.size():
		var id = queue[head]
		head += 1
		for route in targets[id].routes:
			var donor = donors[route.origin]
			var cursor = id
			while via[cursor] != null and via[cursor].add.origin != route.origin:
				cursor = via[cursor].add.path.back()
			if via[cursor] != null:
				continue
			if donor.left >= route.cost:
				donor.left -= route.cost
				route.amount += 1
				while via[id] != null:
					var swap = via[id]
					swap.remove.amount -= 1
					swap.add.amount += 1
					donors[swap.add.origin].left += swap.remove.cost - swap.add.cost
					id = swap.add.path.back()
				return true
			for other in donor.routes:
				var old = donor.routes[other]
				if old.amount > 0 and not via.has(other) and donor.left + old.cost >= route.cost:
					via[other] = {"add":route, "remove":old}
					queue.append(other)
	return false


static func _allocate(active, targets, donors):
	while not active.is_empty():
		active.sort_custom(_first)
		var supplied = false
		for i in active.size():
			var target = active[i]
			if _supply(target.id, targets, donors):
				target.got += 1
				if target.got == target.gap:
					active.remove_at(i)
				supplied = true
				break
		if not supplied:
			break


static func plan(tiles: Dictionary, rows: Dictionary, rates: Dictionary, hops: int) -> Array:
	var scale = 100 * (100 - rates.loss_percent)
	if scale == 0:
		return []
	var targets = {}
	var donors = {}
	var countries = {}
	# model 已按编号构建 rows。各国的救济队列彼此独立。
	for id in rows:
		var row = rows[id]
		if not row.transport or row.allocation == "max_flow":
			continue
		var surplus = row.food_before + row.harvest - row.need
		if surplus > 0:
			donors[id] = {"left":surplus * scale, "routes":{}}
		elif surplus < 0:
			targets[id] = {"id":id, "need":row.need, "gap":-surplus, "got":0,
				"severe":row.allocation == "severity", "routes":[]}
	if targets.is_empty() or donors.is_empty():
		return []
	for origin in donors:
		_connect(origin, tiles, rows, targets, hops, rates, donors[origin])
	for id in targets:
		if targets[id].routes.is_empty():
			continue
		targets[id].routes.sort_custom(func(a, b):
			return a.origin < b.origin if a.path.size() == b.path.size() else a.path.size() < b.path.size())
		var cid = rows[id].owner
		if not countries.has(cid):
			countries[cid] = []
		countries[cid].append(targets[id])
	for active in countries.values():
		_allocate(active, targets, donors)
	var shipments = []
	for origin in donors:
		var spent = 0
		var dispatched = 0
		for route in donors[origin].routes.values():
			if route.amount == 0:
				continue
			spent += route.amount * route.cost
			@warning_ignore("integer_division")
			var total = (spent + scale - 1) / scale
			var sent = total - dispatched
			shipments.append({"from":origin, "to":route.path.back(), "path":route.path,
				"sent":sent, "received":route.amount, "loss":sent - route.amount,
				"loss_percent":rates.loss_percent, "route_percent":route.route_percent})
			dispatched = total
	return shipments
