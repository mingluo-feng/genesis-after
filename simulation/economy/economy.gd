extends RefCounted
## 河谷试验使用三种地形工艺。地区世界的产业由 production.gd 展开。
## 同一组纯计算用于计划预览、国家结算和河谷国对照，绝不按岗位截断。

const SCALE = 1000000.0
var p: Dictionary
var rules: Dictionary
var farm: Dictionary
var mine: Dictionary
var terrain: Dictionary
var region_params = {}
var valley: Dictionary


func _init(cfg):
	p = cfg.economy
	rules = cfg.rules
	terrain = cfg.terrain
	farm = terrain["平原"]
	mine = terrain["山地"]
	valley = {"farm":p.plains * farm.cap, "industry":p.mountains*mine.cap, "forest":0, "water":0}


static func quant(value):
	return roundf(value * SCALE) / SCALE


static func valid(shares,count=3):
	if not shares is Array or shares.size() != count:
		return false
	var total = 0
	for n in shares:
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n < 0 or n > 100 or n != floorf(n):
			return false
		total += int(n)
	return total == 100


static func format_shares(a):
	return " / ".join(a.map(func(n): return str(int(n))))


func capacity(regions, land):
	var caps = {"farm":0, "industry":0, "forest":0, "water":0}
	for region in regions:
		if region_params.has(region):
			for field in caps: caps[field]+=int(region_params[region][field])
			continue
		var kind = land[region]
		var key = {"平原":"farm","山地":"industry","森林":"forest","水域":"water"}[kind]
		caps[key] += terrain[kind].cap
	return caps


func initial():
	return {
		"turn":0, "pop":p.population, "food":p.population * rules.STARTING_STOCK.foodPerPop,
		"ore":rules.STARTING_STOCK.ore, "research":0, "level":0, "deaths":0, "waste":0,
		"shares":[], "active":[], "idle":0, "harvest":0, "eat":0, "paid":0,
		"mined":0, "farm_cost":0, "study_cost":0, "study":0, "lost":0, "born":0,
		"short":0, "overflow":0, "dry":false, "switched":false,
	}


func produce(state, shares, caps, dry = false, trace = null):
	assert(valid(shares))
	var power = quant(state.pop * state.get("efficiency",p.efficiency))
	var ag = quant(power * shares[0] / 100.0)
	var ind = quant(power * shares[1] / 100.0)
	var sci = quant(power - ag - ind)
	var industry = minf(ind, caps.industry)
	var mined = quant(industry * mine["yield"].ore)
	var stock = quant(state.ore + mined)
	var fields = minf(ag, caps.farm)
	var equipped = minf(fields, stock / farm.orePerUnit)
	var farm_cost = quant(equipped * farm.orePerUnit)
	var active_study = minf(sci, quant(stock - farm_cost) / p.orePerResearch)
	var penalty = p.droughtPenalty if dry else 0
	var output = farm["yield"].food + state.level * p.foodPerDiscovery
	var harvest = equipped * maxf(0, output - penalty)
	harvest += (fields - equipped) * maxf(0, p.manualFood - penalty)
	# 平原以外的农业投入可利用林地和水域，沿用各自的粮食、驼兽与容量。
	var ag_used = fields
	var herd = 0.0
	if trace != null:
		trace.environment = {"capacity":caps,"dry":dry,"penalty":penalty,"use":{}}
		trace.inputs = {"efficiency":state.get("efficiency",p.efficiency),"power":power,
			"assigned":[ag,ind,sci],"fields":fields,"equipped":equipped,"orePerUnit":farm.orePerUnit,
			"yieldPerField":maxf(0,output-penalty),"manualFood":maxf(0,p.manualFood-penalty),
			"foodPerDiscovery":p.foodPerDiscovery,"mineYield":mine["yield"].ore,
			"foodPerPop":rules.foodPerPop,"mineFood":mine.foodPerUnit,
			"orePerResearch":p.orePerResearch,"outputPerResearch":p.outputPerResearch}
	for key in ["forest","water"]:
		var amount = minf(quant(ag - ag_used),caps[key])
		var goods = terrain["森林" if key == "forest" else "水域"]["yield"]
		if trace != null and amount > 0:
			trace.environment.use[key] = {"amount":amount,"food":maxf(0,goods.food-penalty),"beast":goods.beast}
		harvest += amount * maxf(0,goods.food - penalty)
		herd += amount * goods.beast
		ag_used += amount
	var limits = []
	if quant(ag - ag_used) > 0:
		limits.append("农业用地不足")
	if ind > industry:
		limits.append("山地不足")
	if fields > equipped:
		limits.append("缺矿，部分农业低产")
	if sci > active_study:
		limits.append("科研缺矿")
	return {
		"shares":shares.duplicate(), "power":power, "active":[quant(ag_used),industry,active_study],
		"idle":quant(power - ag_used - industry - active_study), "limits":limits, "dry":dry,
		"harvest":quant(harvest), "herd":quant(herd), "eat":quant(state.pop * rules.foodPerPop + industry * mine.foodPerUnit),
		"mined":mined, "farm_cost":farm_cost, "study_cost":quant(active_study * p.orePerResearch),
		"study":quant(active_study * p.outputPerResearch), "switched":false,
	}


func settle(state, budget, limit, trace = null):
	var r = budget.duplicate()
	r.turn = state.get("turn",0) + 1
	r.ore = quant(state.ore + r.mined - r.farm_cost - r.study_cost)
	r.research = quant(state.research + r.study)
	r.level = 0
	for threshold in p.discoveries:
		r.level += int(r.research >= threshold)
	var food = quant(state.food + r.harvest - r.eat)
	r.short = maxf(0, -food)
	r.lost = mini(state.pop, ceili(r.short / rules.faminePerPopLoss))
	var price = p.growthPerPerson * state.pop
	var reserve = (state.pop + 1) * rules.foodPerPop * p.reserveTurns
	r.born = int(state.pop > 0 and state.pop < limit and r.harvest >= r.eat and food >= price + reserve)
	r.paid = r.born * price
	r.pop = state.pop + r.born - r.lost
	r.overflow = quant(maxf(0, food - r.paid - r.pop * p.storagePerPerson))
	r.food = quant(maxf(0, food - r.paid - r.overflow))
	r.deaths = state.deaths + r.lost
	r.waste = quant(state.waste + r.overflow)
	if trace != null:
		trace.inputs.merge({"active":r.active,"limit":limit,"available":food,
			"faminePerPopLoss":rules.faminePerPopLoss,"growthPrice":price,"reserve":reserve,
			"storage":r.pop*p.storagePerPerson,"discoveries":p.discoveries})
	return r


func step(state, route, stress):
	var turn = state.turn + 1
	var dry = stress and turn >= p.droughtStart and turn < p.droughtStart + p.droughtLength
	var shares = route.shares.duplicate()
	if state.pop < p.limit:
		shares = p.recovery.duplicate() if state.ore < state.pop * farm.orePerUnit and state.pop > 1 else [100,0,0]
	var budget = produce(state,shares,valley,dry)
	if state.pop == p.limit and route.get("adapt", false):
		var reserve = state.pop * rules.foodPerPop * p.reserveTurns
		while shares[1] > 0 and state.food + budget.harvest - budget.eat < reserve:
			var change = mini(p.transfer,shares[1])
			shares = [shares[0]+change, shares[1]-change, shares[2]]
			var alt = produce(state,shares,valley,dry)
			if alt.harvest - alt.eat <= budget.harvest - budget.eat:
				break
			budget = alt
			budget.switched = true
	budget.target = route.shares.duplicate()
	return settle(state,budget,p.limit)


func run(stress = false):
	var results = []
	for route in p.routes:
		var timeline = [initial()]
		for i in int(p.turns):
			timeline.append(step(timeline[-1], route, stress))
		results.append(timeline)
	return results
