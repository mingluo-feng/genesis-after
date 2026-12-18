extends RefCounted
## 临时副本只写本国受影响的地块。行动结算、用工、调粮与正式入口共用函数。
const T = preload("../core/action_templates.gd")
const Relief = preload("../tiles/relief.gd")


static func branch(w,c,id,t,success):
	var a = w.basis.templates[id]
	var sea = w.voyage(c,t,null,null,null,a) if t and w.geography.is_water(t) else {}
	var state = w.local_state.duplicate()
	state.tiles = w.local_state.tiles.duplicate()
	var nation = c.duplicate(true)
	for place in c.land:
		state.tiles[place] = state.tiles[place].duplicate(true)
	if t: state.tiles[t] = state.tiles[t].duplicate(true)
	state.growth = state.growth.duplicate()
	state.growth.accounts = state.growth.accounts.duplicate()
	state.growth.accounts[c.id] = state.growth.accounts[c.id].duplicate(true)
	var bill = T.cost(a,sea)
	var receipt = {"bill":bill,"ap":a.ap,"success":success,"party":{}}
	nation.moves -= int(a.ap)
	T.settle(w,nation,bill,a.gains if success else {},state)
	if success: T.apply_success(w,state,nation,id,t,receipt.party,sea,receipt)
	elif a.type=="explore" and a.loss and a.mode!="always":
		w.Regional.expedition(state,nation,"",receipt.party)
	w.Regional.sync(state,nation,w)
	return {"state":state,"country":nation,"receipt":receipt}


static func chances(w,c,a,t):
	if a.mode=="always": return [1,1]
	if a.mode=="chance": return [int(a.chance),100]
	var dice = int(w.rules.die)
	var wins = 0
	var modifier = w._support(c.id,t) if a.type=="expand" else 0
	for roll in range(1,dice+1):
		wins += int(T.verdict(w,c,a,modifier,0,roll).success)
	return [wins,dice]


static func project(w,c,state):
	return {"country":c,"state":state,"local":w.Regional.sites(state,c,w)}


static func estimate(w,view,shares):
	var c = view.country
	var rows = {}
	var b = w.Regional.industry(w,c,shares,view.local,true,view.state,false,null,rows)
	var ordered = {}
	var tiles = {}
	var keys = rows.keys()
	keys.sort()
	for t in keys:
		ordered[t] = rows[t]
		var tile = view.state.tiles[t]
		tiles[t] = {"near":tile.near.filter(func(n):return rows.has(n)),"land_state":tile.land_state}
	var shipments = Relief.plan(tiles,ordered,{"distance_percent":w.Regional.World.RELIEF_DISTANCE,"loss_percent":0},w.Regional.World.RELIEF_HOPS)
	for shipment in shipments:
		rows[shipment.from].sent += shipment.sent
		rows[shipment.to].received += shipment.received
	var demand = {"need":b.eat,"gap":0,"people":0,"reserve_gap":0}
	for t in ordered:
		var row = rows[t]
		var net = row.food_before+row.harvest+row.received-row.sent-row.need
		row.gap = maxi(0,-net)
		demand.gap += row.gap
		demand.reserve_gap += maxi(0,row.reserve-maxi(0,net))
		if row.gap: demand.people += row.people
	var needs = {w.Regional.RATION:demand}
	if b.has("supply"): needs.merge(b.supply.consumed)
	return {"needs":needs,"shares":shares,"rows":ordered,"routes":shipments,"supply":b.get("supply",{}),
		"harvest":b.harvest,"study":b.study,"ore":b.ore,"idle":b.idle,"limits":b.limits}
