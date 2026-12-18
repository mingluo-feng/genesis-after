extends RefCounted
## 无人世界的年结算。水量以毫米 × 地图像素计，年末汇入的水下年才可再次外流。
const SUMS = ["before", "rain", "evap", "incoming", "runoff", "sea", "after",
	"eroded", "deposit", "sediment_sea", "renewed", "buried"]
const BIOMASS = ["opening","growth","loss","requested","taken","unfilled","closing"]


static func _reject(state, error):
	return {"ok":false, "error":error, "state":state.duplicate(true), "events":[]}


static func _weather(key, year, t, n):
	# 年景与当地偏差按键取样，重排地块、读档、改变蓄水量均不消耗随机序列。
	var tag = "%s/%d/" % [key, year]
	var local = (tag + t).sha256_text()
	var anomaly = tag.hash() % 51 - 25
	var rain_pct = 100 + anomaly + local.left(4).hex_to_int() % 41 - 20
	var heat = clampi(n.heat + local.substr(4,4).hex_to_int() % 161 - 80, 0, 1000)
	return {"rain":roundi((160 + n.wet * 0.95) * rain_pct / 100.0), "heat":heat}


static func _water_step(n, water, pool, rain, demand, ecology):
	var area = n.area
	var cover = n.cover if ecology else 0
	var cap = (n.capacity + roundi(cover * 0.10)) * area
	var available = pool + rain
	var soak = mini(maxi(0, cap - water), roundi(available * (0.32 + cover * 0.0004)))
	var soil = water + soak
	var surface = available - soak
	# 土壤越干越难蒸散。需求再大也只能蒸掉土壤水的一部分。
	var transpired = mini(demand, roundi(soil * float(demand) / (demand + 270 * area)))
	var evaporated = mini(surface, roundi((demand - transpired) * 0.38))
	surface -= evaporated
	var runoff = maxi(0, surface - n.pond_limit * area)
	return {"before":water + pool, "rain":rain, "soak":soak,
		"evap":transpired + evaporated, "water":soil - transpired, "pool":surface - runoff,
		"runoff":runoff}


# 四季只细分本地水账，跨区河道仍按年同步结算。当季已流出的水不能重复入渗。
const DEMAND_CUMULATIVE = [20,60,90,100]


@warning_ignore("integer_division")
static func _balance(n, weather, ecology, shares):
	var rain = weather.rain * n.area
	var demand = (120 + weather.heat) * n.area
	var row = {"before":n.water + n.pool,"rain":rain,"heat":weather.heat,"soak":0,
		"evap":0,"water":n.water,"pool":n.pool,"runoff":0,"incoming":0,"sea":0,
		"transit":{},"flows":{},"eroded":0,"deposit":0,"sediment_sea":0,"renewed":0,"buried":0}
	if shares == null:
		row.merge(_water_step(n,n.water,n.pool,rain,demand,ecology),true)
		return row
	row.seasons = []
	var percent = 0
	var received = 0
	var used = 0
	var growing = 0
	for i in 4:
		percent += shares[i]
		var rain_to_date = rain * percent / 100
		var demand_to_date = demand * DEMAND_CUMULATIVE[i] / 100
		var part = _water_step(n,row.water,row.pool,rain_to_date-received,demand_to_date-used,ecology)
		part.demand = demand_to_date - used
		row.seasons.append(part)
		row.water = part.water
		row.pool = part.pool
		row.runoff += part.runoff
		row.soak += part.soak
		row.evap += part.evap
		received = rain_to_date
		used = demand_to_date
		if i < 3:
			growing += part.water
	row.growing_water = growing / 3.0
	return row


# 植被覆盖以千分数表示，也表示可再生生物量。扩散取年初邻地值。
static func _ecology(tiles, t, row):
	var tile = tiles[t]
	var n = tile.nature
	var neighbor = 0
	for other in tile.near:
		neighbor = maxi(neighbor, tiles[other].nature.cover)
	var moisture = clampf((row.get("growing_water",row.water) / float(n.area) - 32) / 112.0, 0, 1)
	var warmth = clampf((row.heat - 40) / 320.0, 0, 1)
	var fertility = n.topsoil / (10000.0 * n.area)
	var target = 1000 * moisture * warmth * fertility
	var change = (target - n.cover) * (0.035 + 0.065 * neighbor / 1000.0)
	row.cover = clampi(n.cover + roundi(change), 0, 1000)
	# 地表径流携带表土，缓坡和植被削弱侵蚀。入境泥沙本年沉积，不能再次冲走。
	var bare = 1.0 - n.cover * 0.0009
	# 本区坡面水冲刷表土。上游来水超过洼地容量的部分沿河道过境，只取一成参与冲刷。
	var through = mini(row.runoff, maxi(0, n.pool - n.pond_limit * n.area))
	var erosive = row.runoff - through * 0.9
	row.eroded = mini(n.topsoil, roundi(erosive * minf(n.slope, 300) * bare * fertility * 0.00006))
	row.renewed = roundi(n.area * (0.35 + 0.012 * n.cover) * moisture)


# 仅用整数累计份额，最后一条河段拿到剩余水量。来水沿原河道走，不倒灌到同区支流。
@warning_ignore("integer_division")
static func _route(n, row, rows):
	var arrived = 0
	var weights = 0
	for p in n.channels:
		arrived += n.transit.get(p,0)
		weights += n.channels[p].weight
	var through = mini(arrived, row.runoff)
	var carried = 0
	var local = 0
	var sent = 0
	var eroded = 0
	for p in n.channels:
		var edge = n.channels[p]
		carried += n.transit.get(p,0)
		local += edge.weight
		var sum = (row.runoff - through) * local / weights
		if arrived:
			sum += through * carried / arrived
		var water = sum - sent
		if not water:
			continue
		var sediment = row.eroded * sum / row.runoff - eroded
		sent = sum
		eroded += sediment
		row.flows[p] = {"to":edge.to,"water":water,"sediment":sediment}
		if edge.to:
			var dest = rows[edge.to]
			dest.incoming += water
			dest.deposit += sediment
			dest.transit[edge.next] = dest.transit.get(edge.next,0) + water
		else:
			row.sea += water
			row.sediment_sea += sediment


# 指令以覆盖率千分点计。先自然演替，再按保留线限采；采出物离开生态系统。
# 全图存量与流量按面积加权，单位为千分点 × 地图像素。
static func _gather(n, row, order, totals):
	var quota = order.get("quota",0)
	var reserve = order.get("reserve",0)
	var change = row.cover - n.cover
	var take = mini(quota,maxi(0,row.cover - reserve))
	row.cover -= take
	row.biomass = {"opening":n.cover,"growth":maxi(0,change),"loss":maxi(0,-change),
		"requested":quota,"taken":take,"unfilled":quota-take,"closing":row.cover,"reserve":reserve}
	for key in BIOMASS:
		totals[key] += row.biomass[key] * n.area


static func run(state: Dictionary, options: Dictionary = {}) -> Dictionary:
	if not state.get("tiles") is Dictionary or state.tiles.is_empty() or not state.get("seed") is String or not state.get("year") is int or state.year < 1:
		return _reject(state, "缺少自然地图、种子或年份")
	var ecology = options.get("ecology", false)
	var rain_pct = options.get("rain_percent", 100)
	for key in options:
		if key not in ["ecology","rain_percent","rain_shares","gather"]:
			return _reject(state,"未知自然选项 " + str(key))
	var shares = options.get("rain_shares")
	if options.has("rain_shares"):
		if not shares is Array or shares.size() != 4 or not shares.all(func(v):return v is int and v >= 0 and v <= 100) \
			or shares.reduce(func(a,b):return a+b,0) != 100:
			return _reject(state,"rain_shares 按春夏秋冬指定四个整数百分比，合计须为 100")
	if not ecology is bool or not rain_pct is int or rain_pct < 0 or rain_pct > 500:
		return _reject(state, "ecology 须为布尔值，rain_percent 须为 0 至 500 的整数")
	var tiles = state.tiles
	var rows = {}
	var sums = {}
	for key in SUMS:
		sums[key] = 0
	var orders = options.get("gather")
	if options.has("gather"):
		if not ecology or not orders is Dictionary:
			return _reject(state,"采集需要开启生态并按地块指定指令")
		for t in orders:
			var order = orders[t]
			if not tiles.has(t) or not order is Dictionary or not order.has("quota"):
				return _reject(state,"采集地块或指令无效 " + str(t))
			for key in order:
				if key not in ["quota","reserve"] or not order[key] is int or order[key] < 0 or order[key] > 1000:
					return _reject(state,"采集量和保留线须为 0 至 1000 的整数 " + str(t))
		sums.biomass = {}
		for key in BIOMASS:
			sums.biomass[key] = 0
	for t in tiles:
		var tile = tiles[t]
		var n = tile.get("nature", {})
		if not n is Dictionary or not n.has_all(["area","capacity","water","pool","heat","wet","coast",
			"pond_limit","channels","transit","cover","topsoil","slope"]) or n.area <= 0 or n.capacity <= 0 \
			or n.water < 0 or n.pool < 0 or n.cover < 0 or n.cover > 1000 or n.topsoil < 0 \
			or n.topsoil > 10000 * n.area or n.slope < 0 or n.pond_limit < 0:
			return _reject(state, "自然属性越界 " + t)
		var weights = 0
		var arrived = 0
		for p in n.channels:
			var edge = n.channels[p]
			if edge.weight < 0 or (edge.to and (edge.to == t or not tiles.has(edge.to) \
				or not tiles[edge.to].nature.channels.has(edge.next))) or (not edge.to and edge.next != -1):
				return _reject(state, "出水口无效 " + t)
			weights += edge.weight
		for p in n.transit:
			if not n.channels.has(p) or n.transit[p] < 0:
				return _reject(state, "来水河道无效 " + t)
			arrived += n.transit[p]
		if not weights or arrived > n.pool:
			return _reject(state, "河道权重或来水无效 " + t)
		var weather = _weather(state.seed, state.year, t, n)
		var pct = rain_pct
		weather.rain = roundi(weather.rain * pct / 100.0)
		rows[t] = _balance(n, weather, ecology, shares)
		rows[t].rain_percent = pct
	for t in tiles:
		var row = rows[t]
		if ecology:
			_ecology(tiles, t, row)
		_route(tiles[t].nature,row,rows)
	var result = state.duplicate(true)
	var events = []
	var ids = rows.keys()
	ids.sort()
	for t in ids:
		var tile = result.tiles[t]
		var n = tile.nature
		var row = rows[t]
		n.water = row.water
		n.pool = row.pool + row.incoming
		n.transit = row.transit.duplicate()
		row.after = n.pool + n.water
		if ecology:
			if orders != null:
				_gather(n,row,orders.get(t,{}),sums.biomass)
			n.cover = row.cover
			var stock = n.topsoil + row.renewed + row.deposit - row.eroded
			row.buried = maxi(0, stock - 10000 * n.area)
			n.topsoil = stock - row.buried
			tile.land_state.soil = roundi(n.topsoil / (100.0 * n.area))
		for key in SUMS:
			sums[key] += row[key]
		var affected = [t]
		for flow in row.flows.values():
			if flow.to and flow.to not in affected:
				affected.append(flow.to)
		var owner = tile.get("owner","")
		row.owner = owner
		events.append({"kind":"water_balance", "year":state.year, "countries":[owner] if owner else [],
			"tiles":affected, "data":row})
	return {"ok":true, "state":result, "events":events, "world":sums, "local":rows}
