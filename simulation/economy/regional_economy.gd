extends RefCounted
## 地区用真实地名作键。国家持有决策、矿石和研究，地方持有人口、粮仓和工程。
const RATION = "food"
const Packs = preload("res://simulation/countries/civilizations.gd")
const World = preload("res://simulation/core/world.gd")
const Growth = World.Growth
const Population = World.Population
const Nutrition = Population.Nutrition
const Scenarios = World.Founding.Scenarios
const Tiles = World.Tiles
const Economy = preload("res://simulation/economy/economy.gd")
const Residents = preload("res://simulation/populations/founding_population.gd")
const Evolution = preload("res://simulation/evolution/live.gd")
const Impact = preload("../entities/impact.gd")
const Ecology = preload("../entities/ecology.gd")


static func found(w, capitals, stock):
	var pack = Scenarios.population_pack()
	var skills = JSON.parse_string(FileAccess.get_file_as_string(World.Founding.SKILL_FILE))
	# 只装配本局国家明确选择的技能。目录中的示例组合供独立试算使用。
	skills.countries = {}
	skills.initial_stats = {}
	var scale = int(pack.people_per_point)
	var district = w.geography.tile_layout(scale,24)
	var templates = district.templates
	var layout = {"year":1,"birth_skills":true,"seed":w.master,"reserve_years":int(w.basis.stores.food.reserve),"pair_growth_per_1000":150,
		"tiles":district.tiles,"experiment":{"version":1,"mode":"points","auto_migrate":true,
		"priority":{},"vitals":true}}
	for i in w.order.size():
		var cid = w.order[i]
		var race = w.races[cid]
		var base = w.country_plans.get(cid,{})
		var selection = Packs.Base.Institutions.attach(base,cid)
		if race.get("national_pen",""): selection.append(race.national_pen)
		for id in race.get("entity_rules",{}).get("traits",[]):
			if id in Packs.Behavior.STYLES: selection.append(id)
		if selection: skills.countries[cid] = selection
		var n = int(race.stats.pop)*scale
		var custom = Residents.profiles(race)
		for sid in custom:
			var profile = custom[sid]
			pack.species[sid] = {"name":profile.name,"description":profile.description}
			skills.species[sid] = Residents.Species.skills(profile)
		var nation = {"name":race.name,"pen":cid}
		if race.has("required_primary"): nation.required_primary = race.required_primary
		pack.countries[cid] = nation
		pack.origins[cid] = {"name":race.name+"初始居民","people":Residents.weights(race)}
		for stat in ["rule","tech","culture","ap"]:
			nation[stat] = int(race.stats[stat])
		var origin = pack.origins[cid]
		origin.people = Scenarios._allocate(origin.people,n,pack.species)
		# 稀生的开局配对取决于族群特性，混居时各族分别分组。
		for sid in origin.people:
			var pair = Growth.Traits.pairing(skills.species.get(sid,[]),skills.catalog.species)
			if pair:
				var males = floori(origin.people[sid]/2.0)
				origin.get_or_add("mix",{})[sid] = {pair[0]:males,pair[1]:origin.people[sid]-males}
		var tile = layout.tiles[capitals[i]]
		# 建都所需的基础住地不能小于本局的初始居民数，易主后仍留在当地。
		var local = tile.get_or_add("land",{})
		local.habitat = maxi(n,local.get("habitat",templates[tile.land_template].habitat))
		tile.merge({"owner":cid,"origin":cid,"food":n*int(stock.foodPerPop)},true)
		layout.experiment.priority[cid] = "farm"
	var built = Population.create_from_packs(layout,[pack],w.order.is_empty() and w.has_wonders())
	assert(built.ok,str(built.get("error","")))
	var expanded = Tiles.create({"state":built.state,"land_templates":templates})
	assert(expanded.ok,str(expanded.get("error","")))
	var state = Growth.Traits.attach(expanded.state,skills)
	if w.world_setup.has("nutrition"): state.experiment.nutrition = w.world_setup.nutrition
	if w.basis.programs: state.experiment.ability_effects = w.basis.programs.duplicate(true)
	var grain = w.basis.stores.food
	if grain.ration!=100: state.experiment.ration = int(grain.ration)
	if grain.old_loss!=20 or grain.fresh_loss!=5:
		state.experiment.spoilage = [int(grain.old_loss),int(grain.fresh_loss)]
	for cid in w.order:
		var nation = state.countries[cid]
		nation.get_or_add("housing",0)
		if w.country_plans.get(cid,{}).get("core",false):
			var housing = int(w.races[cid].country_base["属性"]["住房"]["初值"])
			if nation.housing!=housing: nation.housing = housing
		# 旧地区账保留原字段供国家特性读取。移除能力后，对应读数恒为零。
		for id in w.WorldBasis.SKILLS:
			var field = "housing" if id=="pop" else id
			var cap = int(w.basis.skills.get(id,{}).get("cap",0))
			if w.basis.custom_growth or nation[field]>cap: nation[field] = mini(nation[field],cap)
		if w.races[cid].get("initial_skills",{}).has("pop") and w.basis.skills.has("pop"):
			nation.housing = w.basis.initial(w.races[cid],"pop")
		if w.basis.programs:
			for id in w.basis.skills:
				if id not in w.WorldBasis.SKILLS: nation.get_or_add("abilities",{})[id] = w.basis.initial(w.races[cid],id)
		var points = w.basis.stores.points
		Growth.issue(state,cid,int(points.start),int(points.cap))
	if w.order and w.basis.custom_growth:
		for id in w.WorldBasis.SKILLS:
			if not w.basis.skills.has(id): continue
			var cap = int(w.basis.skills[id].cap)
			if cap>Growth.LIMIT: state.growth.get_or_add("caps",{})["housing" if id=="pop" else id] = cap
			var price = int(w.basis.skills[id].cost)
			if price!=1: state.growth.get_or_add("prices",{})["housing" if id=="pop" else id] = price
	return state


static func project(state,t):
	# 行动期可见上年投入的等级，本年新投入只在下年生产时生效。
	var tile = state.tiles[t]
	var view = state.duplicate()
	view.countries = state.countries.duplicate()
	if tile.owner:
		var profile = state.countries[tile.owner].duplicate()
		for gain in state.growth.pending:
			if gain.country == tile.owner: profile[gain.stat] = gain.to
		view.countries[tile.owner] = profile
	return Growth.Traits.project(view,t)


static func totals(state, regions, w=null):
	var row = {"pop":0,"food":0,"materials":0,"people":{},"capacity":0,"need":0}
	var local = sites(state,{"land":regions},w)
	for t in regions:
		var tile = state.tiles[t]
		var site = local[t]
		row.food += tile.food
		row.materials += tile.materials
		row.capacity += site.capacity
		row.need += site.food_need
		row.pop += site.people
		for sid in site.groups:
			row.people[sid] = row.people.get(sid,0) + site.groups[sid].count
	return row


static func sync(state,c,w=null):
	c.merge(totals(state,c.land,w),true)


static func census_snapshot(state):
	var places = {}
	for t in state.tiles:
		var a = state.tiles[t]
		places[t] = {"owner":a.owner,"people":a.people.duplicate(),"food":a.food,"materials":a.materials,
			"land_state":a.land_state.duplicate(),"harvest":a.get("harvest",0),
			"consumed":a.get("consumed",0),"shortage":a.get("shortage",0)}
		if a.has("rations") and a.owner:
			places[t].rations = a.rations.duplicate()
	return places


static func food(state,c,delta):
	if delta >= 0:
		state.tiles[c.land.front()].food += delta
		return
	for t in c.land:
		var local = state.tiles[t]
		var take = mini(local.food,-delta)
		local.food -= take
		delta += take
		if not delta: return
	assert(delta == 0)


static func transfer(state,t,target):
	var change = {"kind":"ownership","tile":t,"from":state.tiles[t].owner,"to":target}
	var error = Population._change(state,[],change,0)
	assert(error == "",error)


static func expedition_source(tiles,c,destination,neighbors=null):
	var source = ""
	var largest = 0
	for t in c.land:
		if destination and t not in (neighbors if neighbors!=null else tiles[destination].near): continue
		var n = Growth._population(tiles[t])
		if n > largest:
			source = t
			largest = n
	return source


static func expedition(state,c,destination="",party=null,habitat=null,voyage={},maximum=100,neighbors=null):
	# 从人口最多的相邻地区迁出至多四分之一居民。探索失败只损失一名探员。
	var source = voyage.origin if voyage.get("deep",false) else expedition_source(state.tiles,c,destination,neighbors)
	if not source: return 0
	var largest = Growth._population(state.tiles[source])
	var people = state.tiles[source].people
	if party != null: party.origin = source
	var error = ""
	if destination:
		if voyage.get("deep",false):
			people = voyage.groups
			largest = voyage.available
		elif habitat:
			people = habitat.eligible(state,c.id,destination,people)
			largest = people.values().reduce(func(a,b):return a+b,0)
		var count = mini(maximum,floori(largest/4.0))
		var settlers = Population.Composition.share(people,count,largest)
		if party != null: party.people = settlers
		for sid in settlers:
			error = Population._move(state,[],{"from":source,"to":destination,"species":sid,"count":settlers[sid]})
			assert(error == "",error)
		return count
	var sid = people.find_key(people.values().max())
	if party != null: party.people = {sid:1}
	error = Population._change(state,[],{"kind":"death","species":sid,"tile":source,"count":1},c.pop)
	assert(error == "",error)
	return 1


static func sites(state,c,w=null):
	var result = {}
	for t in c.land:
		result[t] = project(state,t)
	var cid = c.get("id",state.tiles[c.land.front()].owner if c.land else "")
	if w and (w.evolution_plan or w.foundation_plan or w.country_plans.has(cid)):
		var supply = {}
		if w.foundation_plan:
			var civil = w.Foundation.new(w,state)
			if w.foundation_decision.get("ok",false): civil._accept("决策",w.foundation_decision)
			supply = civil.supply(state,c.land,project)
		if w.country_plans.has(cid) and w.history:
			w.Packs.Base.project_year(w,false,supply,cid)
		Evolution.estimate(result,state,w.evolution_plan,w.surface_cycle.effects if w.surface_cycle else {},supply)
	return result


static func _granary(entities,t,opening):
	if not entities: return false
	var view = entities.opening if opening else entities.places
	if not view.has(t): return false
	for id in view[t].active:
		var d = entities.defs[id]
		if d.kind == "facility" and (id == "granary" or "granary" in d.get("tags",[])): return true
	return false


# 先按地区分配同一批居民，再统一结算工艺与定额产出。
static func industry(w,c,shares,local,estimate=false,state=null,opening=false,unmade=null,forecast=null):
	if state == null: state = w.local_state
	var effects = {}
	if w.surface_cycle:
		effects = w.surface_cycle.opening_effects if opening else w.surface_cycle.effects
	var p = w.economy.p
	var independent = w.geography.independent()
	var tool_cost = w.basis.stores.ore.tools
	var study_cost = w.basis.stores.ore.study
	var active = [0,0,0]
	var b = {"shares":shares.duplicate(),"power":c.pop,"active":active,"limits":[],"dry":false,
		"paid":0,"overflow":0,"switched":false,"harvest":0,"eat":0,"herd":0.0,"study":0.0,
		"materials_made":0,"reserved":{},"mods":{},"tools":{}}
	if estimate: b.local_gap = 0
	var catalog = w.production
	b.crew = shares.map(func(_n):return 0)
	b.receipts = {}
	b.products = {}
	b.extra_food = {}
	b.extra_materials = {}
	for id in catalog.ids: b.receipts[id] = {}
	var levies = {}
	if c.has("mobilization"):
		var bill = w.Actions.cost(c,c.mobilization,w.world_setup.action_rules)
		levies = w.Actions.distribute(c,local,bill.workers)
		b.power -= bill.workers
		b.mobilization = bill.merged({"level":c.mobilization,"levies":levies.duplicate(),"paid":{}})
	if w.basis.decision and (w.basis.decision.needs or w.basis.decision.recipes):
		w.basis.Supply.reserve(w,c,local,levies,b)
	var workers = {}
	var mines = 0
	var mine_work = {}
	var ore_output = 0
	var fields = 0
	var farmers = {}
	var labs = 0
	for t in c.land:
		var n = local[t].people-levies.get(t,0)
		var tasks = catalog.allocate(n,shares,b,t)
		var ag = tasks[0]
		var ind = tasks[1]
		var sci = tasks[2]
		workers[t] = tasks
		b.reserved[t] = local[t].people-ag
		active[0] += ag
		var params = w.geography.parameters(t)
		var limit = int(params.industry) if params else (int(w.economy.mine.cap) if w.land[t]=="山地" else 0)
		var basin = effects.get(t,{}).get("basin",{})
		if basin and basin.closed: limit = 0
		mine_work[t] = mini(ind,limit*100)
		mines+=mine_work[t]
		ore_output+=mine_work[t]*(int(params.ore) if params else w.economy.mine["yield"].ore)
		if w.geography.supports(t,"平原"):
			farmers[t] = floori(ag*basin.arable/100.0) if basin else ag
			fields+=farmers[t]
		labs += sci
		b.eat += local[t].food_need
	active[1] = mines
	b.mined = Economy.quant(ore_output/100.0+b.products.get("矿产",0))
	var stock = Economy.quant(c.ore + b.mined)
	var equipped = mini(fields,floori(stock*100/tool_cost+0.00001)) if tool_cost else fields
	b.farm_cost = Economy.quant(equipped*tool_cost/100.0)
	var researchers = mini(labs,floori((stock-b.farm_cost)*100/study_cost+0.00001)) if study_cost else labs
	active[2] = researchers
	b.study_cost = Economy.quant(researchers*study_cost/100.0)
	b.ore = Economy.quant(stock-b.farm_cost-b.study_cost)
	if fields > equipped: b.limits.append("农具不足")
	if labs > researchers: b.limits.append("科研缺矿")
	var discovery = c.level*p.foodPerDiscovery
	var tool_gain = 0.0
	for t in c.land:
		var a = workers[t]
		var site = local[t]
		var tile = state.tiles[t]
		var study = mini(researchers,a[2])
		researchers -= study
		b.study += study * p.outputPerResearch * site.study_yield / 100.0
		var kind = w.land[t]
		if effects.get(t,{}).get("basin",{}).get("closed",false):
			pass # 积水断路期间不放牧。
		elif w.geography.independent():
			b.herd+=a[0]*int(w.geography.parameters(t).beast)/100.0
		elif kind in ["森林","水域"]:
			b.herd += a[0]*w.terrain[kind]["yield"].beast/100.0
		# 非矿山的工业用于本区制作工程物料，不可重复投入田间。
		var crew = a[1] - mine_work[t]
		var made = floori(crew/20.0)
		var effect = effects.get(t,{})
		if effect and made > effect.stock:
			if unmade != null: unmade[t] = made-effect.stock
			made = effect.stock
			var limit = "积水断路" if effect.get("basin",{}).get("closed",false) else "植被不足"
			if effect.has("canopy"): limit = "禁止制材" if effect.get("banned",false) else "林木不足"
			if limit not in b.limits: b.limits.append(limit)
		b.tools[t] = made
		b.materials_made += made+b.extra_materials.get(t,0)
		active[1] += made*20
		var bonus = 0
		if farmers.has(t) and fields:
			var gain = w.geography.parameters(t).tool_bonus+discovery*100 if independent else (w.economy.farm["yield"].food+discovery-p.manualFood)*100
			tool_gain += gain*farmers[t]
			bonus = floori(gain*equipped/fields) if farmers[t] or not effect.has("basin") else 0
			if bonus: b.mods["tools/"+t] = {"tile":t,"add":{"yield_percent":bonus}}
		if estimate:
			var labor = 0
			var extra = site.get("extra",{})
			var land = extra.get("land",{})
			var fit = w.habitat.ratings(state,t,tile.people,w.habitat.current,w.surface_cycle.entities) if w.habitat else {}
			for sid in site.groups:
				var group = site.groups[sid]
				labor += group.count*maxi(0,group.work_pct+fit.get(sid,{}).get("work",0)+extra.get("work_percent",{}).get(sid,0))
			var rate = floori(tile.land.yield_percent * site.production_pct / 100.0)+bonus
			rate = maxi(0,rate+land.get("yield_percent",0))
			var soil = effect.get("soil",tile.land_state.soil)
			var potential = floori(labor*a[0]/float(maxi(site.people,1))*rate*soil/1000000.0)
			var cap = maxi(0,tile.land.food_capacity+land.get("food_capacity",0)) + tile.land_state.cleared*tile.land.development.food_unit
			var crop = Tiles.weather_yield(mini(cap,potential),effect.get("percent",100))
			crop += b.extra_food.get(t,0)
			var storage = tile
			if state.experiment.has("nutrition"): storage = {"granary":_granary(w.surface_cycle.entities,t,opening)}
			var reserve = Nutrition.reserve(storage,site.food_need,state.reserve_years)
			b.local_gap += maxi(0,site.food_need-tile.food-crop)
			var harvest = mini(crop,maxi(0,site.food_need+reserve-tile.food))
			b.harvest += harvest
			if forecast!=null:
				forecast[t] = {"owner":c.id,"transport":true,"allocation":"proportional","food_before":tile.food,
					"need":site.food_need,"harvest":harvest,"reserve":reserve,"people":site.people,"tasks":a,
					"potential":potential,"cap":cap,"sent":0,"received":0}
	b.study = Economy.quant(b.study+b.products.get("研究",0))
	b.herd = Economy.quant(b.herd+b.products.get("驼兽",0))
	catalog.complete(b,c,w.basis.product_ids)
	if b.has("supply"): w.basis.Supply.deliver(w.basis,c,b)
	if catalog.standard and not w.basis.custom_goods:
		for field in ["crew","receipts","products","goods"]: b.erase(field)
	if estimate:
		b.erase("extra_food")
		b.erase("extra_materials")
	b.research = Economy.quant(c.research+b.study)
	b.level = p.discoveries.filter(func(n): return b.research >= n).size()
	b.yieldPerField = Economy.quant(p.manualFood+tool_gain/(100.0*maxi(1,fields))) if independent else w.economy.farm["yield"].food+discovery
	b.equipped = equipped
	var power = b.power
	b.assigned = shares.map(func(n): return Economy.quant(power*n/100.0))
	return b


static func _vitals(state,annual,base,entities):
	Packs.Base.Core.population(state,annual,base)
	if entities.is_valid(): entities.call(state,annual)


static func run(w,focus="",shares=[],opening=false,normal=false,trial_plan=null):
	var state = (w.opening_state if opening else w.local_state).duplicate(true)
	var countries = w.history[0].nations if opening else w.nations
	state.seed = w.master if opening or not w.roll_stream else w.master+"|"+w.roll_stream
	var budgets = {}
	var fabricated = {}
	var unmade = {}
	var orders = []
	var options = {"industry_workers":{},"modifiers":{},"priority_by_country":{}}
	var storm = Impact.preview(w,opening,state)
	var ecology = Ecology.requests(w,opening,state)
	if state.experiment.has("nutrition"):
		for t in state.tiles:
			state.tiles[t].granary = _granary(w.surface_cycle.entities,t,opening)
	if w.surface_cycle and w.surface_cycle.effects:
		var effects = w.surface_cycle.opening_effects if opening else w.surface_cycle.effects
		options.weather_percent = {}
		for t in effects:
			state.tiles[t].land_state.soil = effects[t].soil
			options.weather_percent[t] = effects[t].percent
			var occupation = ecology.get(t,{}).get("occupied",0)
			if occupation: options.weather_percent[t] = roundi(effects[t].percent*(1000-occupation)*.001)
			if effects[t].has("basin"):
				state.tiles[t].inundated = effects[t].basin.closed
			if effects[t].has("canopy"):
				var tags = state.tiles[t].land.get_or_add("skills",[])
				tags.erase("forest")
				if effects[t].canopy>=500: tags.append("forest")
	var batch = {}
	var denials = []
	var errors = []
	var population = {}
	var genesis = {}
	if w.genesis:
		var surface = {}
		if w.surface_cycle: surface = w.surface_cycle.opening_effects if opening else w.surface_cycle.effects
		genesis = w.genesis.project_year(state,w.geography,surface,w.history[0].genesis if opening else {})
		options.modifiers.merge(genesis.modifiers)
	var active_plan = w.opening_evolution if opening else w.evolution_plan
	if trial_plan!=null: active_plan = trial_plan
	if active_plan:
		var terrain = {}
		if w.surface_cycle: terrain = w.surface_cycle.opening_effects if opening else w.surface_cycle.effects
		batch = Evolution.stage(state,active_plan,terrain)
		options.modifiers.merge(batch.modifiers)
		if not batch.report.error:
			population.entry_filter = Evolution.District.entry_filter(state,active_plan,denials,errors)
	var civil = null
	var adjustments = batch
	if w.foundation_plan:
		civil = w.Foundation.new(w,state,opening)
		civil.extra = active_plan
		civil._accept("决策",civil.decide(state) if opening or not w.foundation_decision else w.foundation_decision)
		options.modifiers.merge(civil.supply(state,state.tiles,project))
	var country_base = {}
	if w.country_plans:
		country_base = w.Packs.Base.project_year(w,opening,options.modifiers)
	if civil or country_base or genesis:
		adjustments = {"modifiers":options.modifiers.duplicate(),"index":Tiles.Modifiers.index_by_tile(options.modifiers)}
	for cid in w.order:
		var c = countries[cid]
		if c.has("fell") or c.has("awaiting"): continue
		if normal and cid == focus:
			c = c.duplicate()
			c.erase("mobilization")
		var plan = shares if cid == focus else c.shares
		var local = sites(state,c)
		if adjustments: Evolution.adjust(local,state,adjustments)
		var b = industry(w,c,plan,local,false,state,opening,unmade)
		budgets[cid] = b
		options.industry_workers.merge(b.reserved)
		options.modifiers.merge(b.mods)
		options.priority_by_country[cid] = "road" if w.production.grouped(plan)[1] >= 30 else "farm"
		if b.extra_food: options.get_or_add("industry_food",{}).merge(b.extra_food)
		# 只在本次模拟副本上从原有库存扣费，不能用本年新产物料抵付。
		if b.has("mobilization"):
			var left = b.mobilization.materials
			for t in c.land:
				if not left: break
				var take = mini(left,state.tiles[t].materials)
				state.tiles[t].materials -= take
				b.mobilization.paid[t] = take
				left -= take
			assert(left == 0)
		var home = c.land.front()
		for t in c.land:
			if local[t].people > local[home].people: home = t
			state.tiles[t].materials += b.tools[t]+b.extra_materials.get(t,0)
			if b.tools[t]: fabricated[t] = b.tools[t]
		for action in c.investments:
			if action not in Growth.JOBS:
				state.growth.accounts[cid].points -= int(w.basis.skills[action].cost)
				continue
			orders.append({"country":cid,"tile":home,"action":action})
		for key in ["tools","reserved","mods","extra_food","extra_materials"]: b.erase(key)
	var policy = {"orders":orders}
	if w.surface_cycle and w.surface_cycle.entities:
		w.surface_cycle.entities.prepare(state,options,opening)
	# 派遣、撤守可能改变当地人数。按本轮实际居民重新归集，不沿用开局或上轮预估。
	var bill = w.habitat.settle(state,opening) if w.habitat else {}
	var decision = w.Automatic.active(w,opening) if w.habitat and w.genesis and not w.foundation_plan else null
	var adaptation = w.habitat.prepare(state,options,w.surface_cycle.entities,opening,bill,decision) if w.habitat else {}
	if genesis: w.Genesis.vital_requests(adaptation,genesis,state)
	if w.hand: policy.player = w.player
	var next_countries = []
	var feature_changes = {}
	var traces = {}
	var evolve = Callable()
	if w.entity_countries:
		evolve = w.BehaviorYear.evolve.bind(w,opening,next_countries,traces,country_base,feature_changes)
	if storm.get("hits",{}): evolve = Impact.casualties.bind(storm.hits,evolve)
	if country_base.values().any(func(row): return row.get("requests",{}).has("人口")):
		evolve = _vitals.bind(country_base,evolve)
	var result = World.run(state,{"growth":policy,"tiles":options,"population":population},adaptation,evolve,civil)
	if country_base: result.country_base = country_base
	if feature_changes: result.feature_changes = feature_changes
	if next_countries:
		result.entity_countries = next_countries
		result.entity_traces = traces
	if not result.ok:
		push_error(result.stage+" / "+result.error)
		return result
	if storm:
		result.wonder_inputs = storm.wonder_inputs
		result.wonder_engine = storm.engine
		result.hits = storm.hits
	if ecology: result.ecology = ecology
	if next_countries: w.BehaviorYear.migrate(next_countries,result.events,result.state.tiles)
	if genesis: w.Genesis.finish(genesis,result)
	if batch: result.evolution = Evolution.finish(batch,result,denials,errors)
	if civil:
		civil.finish(result)
		w.Changes.resolve_year(w,civil,result)
	# 预估和实际结算共用地块收支，预估仅写入本轮的模拟副本。
	for t in result.state.tiles:
		var row = result.tiles[t].economy
		result.state.tiles[t].consumed = row.consumed
		result.state.tiles[t].shortage = row.shortage
	result.budgets = budgets
	result.fabricated = fabricated
	result.unmade = unmade
	if w.habitat: result.habitat = adaptation
	if bill: result.resource_bill = bill
	result.world.materials_made = 0
	result.world.overflow = 0
	if state.experiment.has("nutrition"):
		var a = result.world
		a.merge({"hungry":0,"recovering":0,"exempt":0,"hunger_deaths":0,"refugees":0,"spoilage":0})
		for t in result.state.tiles:
			var tile = result.state.tiles[t]
			var r = tile.rations
			for key in ["hungry","recovering","exempt","spoilage"]: a[key] += r[key]
			tile.food -= r.spoilage
			var owner = state.tiles[t].owner
			if budgets.has(owner):
				var budget = budgets[owner]
				budget.spoilage = budget.get("spoilage",0)+r.spoilage
		a.food_after -= a.spoilage
		a.food_delta -= a.spoilage
		for event in result.events:
			if event.kind == "death" and event.data.get("reason") == "shortage":
				a.hunger_deaths += event.data.count
			if event.kind == "migration" and event.data.get("decision",{}).get("refugee",false):
				a.refugees += event.data.count
	if storm.get("hits",{}): Impact.stores(result,state,storm.hits,w.surface_cycle.entities if w.surface_cycle else null,opening)
	if ecology: Ecology.herds(result,countries)
	for cid in budgets:
		var c = countries[cid]
		var b = budgets[cid]
		var report = result.countries[cid]
		var e = report.economy
		var pop = report.population
		var f = pop.flows
		var fallen = result.state.countries[cid].has("fallen_year")
		var base_row = country_base.get(cid,{})
		if not fallen: Packs.Base.Core.levels(result.state,cid,base_row,w.basis.skills)
		var end = totals(result.state,[] if fallen else c.land)
		assert(end.pop == pop.after.total)
		assert(end.pop == c.pop + f.births - f.deaths + f.arrivals - f.departures - f.released)
		assert(e.food_before == c.food and e.need == b.eat)
		b.merge(end,true)
		if w.world_setup.has("action_rules"):
			var gaps = {} if cid == focus else null
			var base_ap = int(w.races[cid].stats.ap)
			var amount = base_row.get("requests",{}).get("行动力",0)
			if amount and not fallen:
				var next = clampi(base_ap+amount,1,10)
				Packs.Base.Core.record(base_row,"行动力",base_ap,next-base_ap)
				base_ap = next
			b.actions = w.Actions.calculate(c,result.state.tiles,base_ap,
				w.world_setup.action_rules,not fallen and b.pop > 0,gaps,w.basis.programs)
			if gaps != null: b.action_gaps = gaps
		b.turn = state.year
		b.harvest = e.harvest
		b.short = e.shortage
		b.loss = e.loss
		b.released_food = e.food_after - b.food - b.get("spoilage",0)-b.get("storm_loss",0)
		b.overflow = maxi(0,b.food-int(w.economy.p.storagePerPerson)*b.pop)
		if b.overflow:
			food(result.state,c,-b.overflow)
			b.food -= b.overflow
			result.world.overflow += b.overflow
			result.world.food_after -= b.overflow
			result.world.food_delta -= b.overflow
		b.materials_used = e.materials_used
		if b.has("mobilization"):
			var fee = b.mobilization.materials
			b.materials_used += fee
			result.world.materials_before += fee
			result.world.materials_used += fee
		result.world.materials_made += b.materials_made
		b.born = f.births
		b.lost = 0
		var converted = 0
		for event in result.events:
			if event.kind!="death" or cid not in event.countries: continue
			match event.data.get("reason"):
				"shortage": b.lost += event.data.count
				"entity_country": converted += event.data.count
				"wonder": b.storm_deaths = b.get("storm_deaths",0)+event.data.count
		if converted: b.entity_conversions = converted
		b.natural_deaths = f.deaths - b.lost - converted-b.get("storm_deaths",0)
		b.flows = f
		b.deaths = c.deaths + f.deaths
		b.waste = c.waste + b.overflow + b.loss + b.get("spoilage",0)+b.get("storm_loss",0)
		if fallen: b.upgrade = {"total":0}
		elif w.basis.standard: b.upgrade = Growth.issue(result.state,cid)
		else: b.upgrade = w.basis.close(w,c,b,result,base_row)
	return result
