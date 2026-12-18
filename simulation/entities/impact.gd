extends RefCounted
## 奇观提交伤亡、损毁和库存损失申请。试算持有自己的奇观副本，只有正式年结接收它。
const Bridge = preload("wonder_bridge.gd")
const Wonders = Bridge.Wonders


static func preview(w,opening,state):
	if not w.wonders: return {}
	var engine = Wonders.new(w.world_setup.wonders)
	if not opening:
		engine.living = w.wonders.living.duplicate(true)
		engine.year = w.wonders.year
		engine.serial = w.wonders.serial
	var inputs = {}
	if opening:
		var first = w.history[0]
		var obs = w.surface_cycle.features.readings(first.tile_laws,0) if first.has("tile_laws") else {}
		engine.advance(Bridge.board(w.geography,first.get("surface",{}),obs,state.tiles))
		inputs.wonder_inputs = engine.inputs.duplicate(true)
	else:
		Bridge.prepare(engine,w.geography,w.surface_cycle,state.tiles,inputs)
	inputs.engine = engine
	inputs.hits = {}
	for r in engine.audit:
		if r.target not in Wonders.IMPACT or r.amount<=0: continue
		var site = inputs.hits.get_or_add(r.region,{})
		site.get_or_add(r.target,[]).append(r)
		r.reason = "当地无可用目标"
	return inputs


# 同区同类请求共享期初存量。按累计申请占比分摊整数余量。
static func take(rows,stock,ratio=false):
	if not rows or stock<=0: return 0
	var asked = 0
	for row in rows:
		row.request = roundi(stock*clampi(row.amount,0,1000)*.001) if ratio else row.amount
		asked += row.request
	var total = mini(asked,stock)
	var seen = 0
	var used = 0
	for row in rows:
		seen += row.request
		row.actual = roundi(float(total)*seen/maxi(1,asked))-used
		used += row.actual
		row.reason = "同区申请超过存量" if row.actual<row.request else ""
	return used


static func casualties(state,annual,hits,follow):
	var counts = {}
	for t in hits:
		if hits[t].has("灾害死亡"): counts[t] = state.tiles[t].people.duplicate()
	for e in annual:
		if not counts.has(e.tile): continue
		var groups = counts[e.tile]
		groups[e.species] = groups.get(e.species,0)+(e.count if e.kind=="birth" else -e.count)
	for t in counts:
		var groups = counts[t]
		var size = groups.values().reduce(func(n,v):return n+v,0)
		var rows = hits[t]["灾害死亡"]
		var lost = take(rows,size)
		if not lost: continue
		var ids = groups.keys()
		ids.sort()
		var seen = 0
		var paid = 0
		var sources = rows.filter(func(r):return r.actual>0).map(func(r):return r.id)
		for sid in ids:
			seen += groups[sid]
			var amount = roundi(float(lost)*seen/size)-paid
			if not amount: continue
			paid += amount
			annual.append({"tile":t,"species":sid,"kind":"death","reason":"wonder","source_id":",".join(sources),"count":amount})
	if follow.is_valid(): follow.call(state,annual)


static func stores(result,state,hits,entities,opening):
	if not entities: return
	var places = entities.opening if opening else entities.places
	for t in hits:
		if not hits[t].has("仓损千分比"): continue
		var active = places.get(t,{}).get("active",{})
		if not active.keys().any(func(id):return id=="granary" or "granary" in entities.defs[id].get("tags",[])): continue
		var tile = result.state.tiles[t]
		var loss = take(hits[t]["仓损千分比"],tile.food,true)
		if not loss: continue
		tile.food -= loss
		var a = result.world
		a.food_after -= loss
		a.food_delta -= loss
		a.storm_loss = a.get("storm_loss",0)+loss
		var cid = state.tiles[t].owner
		if result.budgets.has(cid):
			var b = result.budgets[cid]
			b.storm_loss = b.get("storm_loss",0)+loss


static func buildings(hits,defs,place,tile,year):
	var targets = []
	for id in place.items:
		var item = place.items[id]
		if defs[id].kind in ["settlement","facility"] and item.status!="ruin": targets.append(id)
	if tile.land_state.road: targets.append("")
	targets.sort()
	var count = take(hits.get("建筑损毁",[]),targets.size())
	for id in targets.slice(0,count):
		if not id:
			tile.land_state.road = 0
			tile.land_state.road_age = 0
			continue
		var item = place.items[id]
		item.status = "ruin"
		item.idle = 0
		item.changed = year
		if defs[id].kind=="settlement":
			item.level = 0
			item.tier = "遗址"
		else: item.progress = 0
		place.events.append({"type":id,"year":year,"change":"ruin","cause":"wonder"})
	return count
