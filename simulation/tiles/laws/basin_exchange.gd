extends RefCounted
## 平底洼地。水量为毫米·格，水位、渠限和取用深度为毫米，外海只接收。
## 先在同一快照限制出口，再按期初余量限制入口。未接收的水留在源地。
const Stocks = preload("world.gd")


static func _limit(offers,available):
	if not offers: return
	var total = 0
	var rows = []
	for offer in offers:
		total+=offer.amount
		rows.append({"from":"local","to":"","src":"water","requested":offer.amount,"ratio":1})
	var issue = Stocks.settle_stock({"local":{"water":available}},rows,{"local":{"water":total}},{},{"water":true})
	assert(not issue,str(issue))
	for i in offers.size(): offers[i].amount=int(rows[i].actual)


static func settle(sites,near,sea,opening=false):
	var keys = sites.keys()
	keys.sort()
	var rows = {}
	var inbox = {}
	var requests = []
	for t in keys:
		var s = sites[t]
		var row = {"before":s.water,"area":s.area,"bottom":s.bottom,"sill":s.sill,"capacity":s.capacity,
			"incoming":0,"outgoing":0,"sea":0,"draw":0,"requests":[]}
		rows[t]=row
		if opening: continue
		var level = s.bottom+s.water/float(s.area)
		var surplus = maxi(0,s.water-s.sill*s.area)
		var offers = []
		var neighbors = near[t].duplicate()
		neighbors.sort()
		for other in neighbors:
			if not sites.has(other) and not sea.has(other): continue
			var target = sites.get(other,{})
			var depth = target.bottom+target.water/float(target.area) if target else 0.0
			var gap = level-maxf(depth,s.bottom+s.sill)
			var quantity = mini(s.channel*s.area,floori(gap*s.area*.5))
			if quantity<=0: continue
			offers.append({"from":t,"to":other,"requested":quantity,"amount":quantity})
		_limit(offers,mini(surplus,s.channel*s.area))
		offers=offers.filter(func(e):return e.amount>0)
		if s.draw>0:
			offers.append({"from":t,"to":"","requested":s.draw*s.area,"amount":s.draw*s.area})
		_limit(offers,s.water)
		for e in offers:
			if e.amount and sites.has(e.to): inbox.get_or_add(e.to,[]).append(e)
			e.sent=e.amount
			requests.append(e)
	for t in inbox:
		_limit(inbox[t],maxi(0,sites[t].capacity-sites[t].water))
	for e in requests:
		var r = rows[e.from]
		e.reason = "接收余量不足" if e.amount<e.sent else ("出口或供水不足" if e.amount<e.requested else "足额")
		r.requests.append(e)
		if not e.to: r.draw+=e.amount
		elif sea.has(e.to): r.sea+=e.amount
		else:
			r.outgoing+=e.amount
			rows[e.to].incoming+=e.amount
	for t in rows:
		var r = rows[t]
		r.after = r.before+r.incoming-r.outgoing-r.draw-r.sea
		r.depth = r.after/float(r.area)
		r.level = r.bottom+r.depth
		# 平底区一旦积水即全区有水。超过耕作耐受深度或断路深度时分别处理。
		r.flooded = 100 if r.after>0 else 0
		r.arable = clampi(100-roundi(r.depth),0,100)
		r.closed = r.depth>=300
		r.navigable = r.depth>=600
		r.excess = maxi(0,r.after-r.capacity)
		r.waterways = []
	# 按提交后的两端深度读取通航邻接。封路不改变共边，也不要求本期有径流。
	for t in keys:
		if not rows[t].navigable or sites[t].channel<=0: continue
		for other in near[t]:
			if sea.has(other) or (rows.has(other) and rows[other].navigable and sites[other].channel>0):
				rows[t].waterways.append(other)
		rows[t].waterways.sort()
	return rows
