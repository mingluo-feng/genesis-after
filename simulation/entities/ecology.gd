extends RefCounted
const Channels = preload("behavior.gd")
## 仅计算本年申请。地块持有植被、野兽和尘量，国家持有驼兽，收纳只认实际转化量。
const Base = preload("base.gd")
const Impact = preload("impact.gd")
const Nature = preload("../tiles/laws/surface_world.gd")
const Realm = preload("realm.gd")


static func downstream(place,targets):
	var target = ""
	var weight = 0
	if place.has("basin"):
		for transfer in place.basin.requests:
			if transfer.amount>weight and targets.has(transfer.to):
				target = transfer.to
				weight = transfer.amount
	else:
		for stream in place.nature.channels.values():
			if stream.weight>weight and targets.has(stream.to):
				weight = stream.weight
				target = stream.to
	return target


static func amount(ports,key,scope):
	var law = ports.get(key)
	if not law or int(scope.T["日"])%law.period: return 0
	var ok = Base.Formula.calc(law.condition,scope)
	if not is_finite(ok) or ok<=0: return 0
	var value = Base.Formula.calc(law.code,scope)
	return clampi(roundi(value),0,1000000) if is_finite(value) else 0


static func requests(w,opening,state):
	var surface = w.surface_cycle
	if not surface or not surface.features.bindings: return {}
	var out = {}
	var frame = w.history[0].tile_laws if opening else surface.law_system.current
	var sites = surface.features.sites
	var prior = w.history[0].entity_countries if opening else w.entity_countries
	var streams = {}
	var edges = surface.law_system.model.graph.edges
	for key in frame.get("links",{}):
		var edge = edges.get(key,{})
		if edge.get("name")=="流向":
			var routes = streams.get_or_add(edge.from,[])
			routes.append(edge.to)
	for entry in w.world_setup.get("entity_countries",[]):
		var id = entry.rules.country.id
		var link = surface.features.bindings.get(id)
		if not link or not entry.rules.has("entity_base"): continue
		var ports = surface.realm_plans[id].ports
		if not ports.has("占地千分比") and not ports.has("生物转化千分比") and not ports.has("风送粉尘") and not ports.has("雨洗粉尘") and not ports.has("河运沉尘"): continue
		var previous = prior.filter(func(r):return r.id==id).front()
		if previous.has("fell"): continue
		var airborne = Channels.channel(link.link,"air")
		var sediment = Channels.channel(link.link,"sediment")
		for t in link.targets:
			var values = frame.state.get(link.targets[t],{})
			var units = int(values.get("图_"+link.link.field,0))
			var dust = int(values.get("图_"+airborne,0))
			var wet = int(values.get("图_"+sediment,0))
			if not units and not dust and not wet: continue
			var area = sites[t].env["面积"]
			var density = mini(1000,floori(1000.0*units*entry.rules.deposit.area/area))
			var rain = w.history[0].surface.get(t,{}).get("rain",0) if opening else surface.state.tiles.get(t,{}).get("rain",0)
			var stats = entry.rules.stats
			var scope = {"T":{"日":365*state.year},"A":{"面积":area,"覆盖千分比":density,"年降雨":maxi(0,rain),
				"遗留物数量":units,"粉尘量":dust,"水中沉尘":wet,"单位面积":entry.rules.deposit.area,
				"科技":stats.tech,"统治":stats.rule,"文化":stats.culture}}
			scope.A.merge(previous.sites.get(t,{}).get("attributes",{}))
			var row = {"id":id,"occupied":mini(1000,amount(ports,"占地千分比",scope)),
				"rate":mini(1000,amount(ports,"生物转化千分比",scope)),"losses":{},"flows":[]}
			# 同区多个投放者共用一种地表时，按最大占地率取一次，防止重复扣减。
			if out.has(t) and out[t].occupied>=row.occupied: continue
			out[t] = row
			var wash = mini(dust,amount(ports,"雨洗粉尘",scope)) if sediment and airborne!=sediment else 0
			var wind = mini(dust-wash,amount(ports,"风送粉尘",scope))
			var river = mini(wet,amount(ports,"河运沉尘",scope))
			if wash: row.flows.append({"from":airborne,"to":sediment,"dest":t,"amount":wash,"rule":ports["雨洗粉尘"].id})
			if wind:
				var region = w.geography
				var origin = region.regions[region.index[t]].center
				var direction = Vector2.from_angle(deg_to_rad(("%s/wind/%d"%[w.master,365*state.year]).hash()%360))
				var best = -2.0
				var target = ""
				var near = region.near[t].duplicate()
				near.sort()
				for other in near:
					if not link.targets.has(other): continue
					var score = direction.dot(origin.direction_to(region.regions[region.index[other]].center))
					if score>best:
						best = score
						target = other
				if target: row.flows.append({"from":airborne,"to":airborne,"dest":target,"amount":wind,"rule":ports["风送粉尘"].id})
			if river and surface.state.tiles.has(t):
				var target = downstream(surface.state.tiles[t],link.targets)
				if not target and streams.has(t):
					var choices = streams[t].filter(func(dest):return link.targets.has(dest))
					choices.sort()
					if choices: target = choices.front()
				if target: row.flows.append({"from":sediment,"to":sediment,"dest":target,"amount":river,"rule":ports["河运沉尘"].id})
	return out


static func herds(result,countries):
	for cid in result.budgets:
		var c = countries[cid]
		if not c.land: continue
		var b = result.budgets[cid]
		var stock = floori(c.beast+b.herd)
		var sum = 0
		var paid = 0
		for t in c.land:
			if not result.ecology.has(t): continue
			var row = result.ecology[t]
			sum += row.rate
			var count = roundi(stock*sum/(1000.0*c.land.size()))-paid
			if count: row.losses["驼兽"] = count
			paid += count
		if paid:
			b.herd_loss = paid
			b.herd = snappedf(b.herd-paid,.01)


static func cover(result,t,n):
	var hits = result.get("hits",{}).get(t,{})
	var row = result.get("ecology",{}).get(t,{})
	if not row and not hits: return
	var remaining = n.cover-Impact.take(hits.get("植被损失千分比",[]),n.cover,true)
	var rate = row.get("rate",0)
	var loss = roundi(remaining*rate*.001)
	if loss: row.losses["林草"] = loss
	remaining = mini(remaining-loss,1000-row.get("occupied",0))
	if n.has("trees"):
		var scale = remaining/float(maxi(1,n.cover))
		n.trees = floori(n.trees*scale)
		n.grass = floori(n.grass*scale)
		Nature.project_cover(n)
	else: n.cover = remaining


# 风暴先毁农牧，晶簇只转化其余部分。农田、牧场和自然覆盖共用剩余面积。
static func land(result,t,place,defs,region):
	var hits = result.get("hits",{}).get(t,{})
	var row = result.get("ecology",{}).get(t,{})
	if not row and not hits: return
	var room = floori(region.area*(1000-row.get("occupied",0))*.001)
	var farms = 0
	for id in place.items:
		if defs[id].kind=="land": farms+=place.items[id].cells.size()
	var cut = Impact.take(hits.get("农牧损失千分比",[]),farms,true)
	var fields = 0
	for kind in ["land","nature"]:
		for id in place.items.keys():
			var d = defs[id]
			if d.kind!=kind: continue
			var item = place.items[id]
			var n = item.cells.size()
			var left = n
			if kind=="land":
				var destroyed = roundi(cut*n/float(maxi(1,farms)))
				farms -= n
				cut -= destroyed
				left = mini(room,left-destroyed)
				var loss = roundi(left*row.get("rate",0)*.001)
				if loss: row.losses[d.name] = loss
				left -= loss
			else:
				left = mini(left,floori(region.area*place.facts.cover*.001))
			left = mini(room,left)
			room -= left
			if d.driver=="harvest": fields += left
			if n==left: continue
			if left: item.cells = item.cells.slice(0,left)
			else: place.items.erase(id)
			place.events.append({"type":id,"year":result.year,"change":"area","before":n,"after":left})
	place.facts.fields = roundi(fields*1000.0/region.area)


static func settle(surface,result):
	var features = surface.features
	var frame = surface.law_system.current
	var books = {}
	for row in result.get("entity_countries",[]):
		if row.has("realm"): books[row.id] = row
	var changes = []
	for t in result.get("ecology",{}):
		var r = result.ecology[t]
		if not features.sites.has(t): continue
		var link = features.bindings[r.id].link
		var values = frame.state.get(features.sites[t].name,{})
		r.animal_field = Channels.channel(link,"animals")
		var stock_key = "图_"+r.animal_field
		var beasts = int(values.get(stock_key,0))
		var n = roundi(beasts*r.rate*.001)
		if n:
			values[stock_key] -= n
			r.losses[r.animal_field] = r.losses.get(r.animal_field,0)+n
		for flow in r.flows:
			var dst = features.sites.get(flow.dest,{})
			var other = frame.state.get(dst.get("name",""),{})
			var src = "图_"+flow.from
			var key = "图_"+flow.to
			var count = mini(flow.amount,int(values.get(src,0)))
			if not other.has(key): count = 0
			else: count = mini(count,features.LIMIT-int(other[key]))
			flow.actual = count
			if count:
				values[src] -= count
				other[key] += count
			if count<flow.amount: flow.reason = "库存或接收容量不足"
		var record = books.get(r.id)
		var plants = 0
		var animals = 0
		for key in r.losses:
			if key in [r.animal_field,"驼兽"]: animals += r.losses[key]
			else: plants += r.losses[key]
		if plants+animals:
			var plan = surface.realm_plans[r.id]
			var converted = amount(plan.ports,"生态沉积",{"A":{"转化动物":animals,"转化植物":plants},"T":{"日":365*result.year}})
			if converted:
				var request = {"region":t,"feature":link.feature,"field":link.field,"amount":converted,
					"source":r.id,"rule":plan.ports["生态沉积"].id}
				changes.append(features._deposit(frame,request))
			if record and record.realm.collect:
				record.realm.intake.append({"place":t,"year":result.year,"owner":result.tiles[t].economy.owner,"animals":animals,"plants":plants,"counts":r.losses.duplicate()})
	if changes: frame.get_or_add("feature_changes",[]).append_array(changes)
	if result.get("ecology",{}): result.world.ecology = result.ecology
	for row in books.values(): Realm.advance(row,result.year,surface.realm_plans[row.id])
