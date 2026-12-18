extends "res://tests/originium_surface.gd"
## 同一份规则验证空地、混居、条件中断、年度结算与随附世界的源石配置。
const Scenario = preload("res://labs/civilization/originium/scenario.gd")


func _initialize():
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/无名之地.json")).data
	var country = plan.bundled.originium
	assert(not plan.collection.opening["默认开局"].roster and not plan.wonders.seeds)
	var legacy = Sim.Packs.with_entities().originium.entity_rules.contact
	assert(legacy.delay==3 and legacy.affects_bodiless)
	assert(Sim.Wonders.examples().originium_storm["属性"]["强度"]["初值"]==12)
	assert(plan.wonders.definitions.originium_storm["属性"]["强度"]["初值"]==3)
	_hosts(country)
	_batch(country)
	# 比例版与新开局共用执行器，旧快照继续按封存的 365 天延迟重演。
	var old = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/originium_proportional.json"))
	country.entity_rules = old.rules
	plan.wonders.definitions.originium_storm = old.storm
	for d in plan.generator.types.values(): d.features = [old.feature.duplicate(true)]
	_infection_rate(country)
	_pace(country)
	_gate(plan.generator.types.values().front().features.front())
	_capital(plan,country)
	print("CRYSTAL CYCLE PASS")
	quit()


func _batch(country):
	var rules = Sim.Packs.Behavior.from_country(country)
	var tile = {"area":400,"center":Vector2.ZERO,"near":[],"wind":0,"terrain":"平原",
		"owner":"chong","people":{"human":50,"swarm":100,"elf":100,"sign":50},"buildings":{}}
	var model = Scenario.begin(rules,{"甲":tile},"甲",0,"晶尘").trial
	var site = model.sites["甲"]
	site.dust = 100
	for i in 365: model.advance()
	assert(site.units==0 and site.pending=={"elf":10,"swarm":10} and site.due==370)
	for i in 4: model.advance()
	assert(not model.deaths)
	model.advance()
	assert(model.deaths==20 and site.units==20 and model.totals().inside==20)
	assert(site.people.human==50 and site.people.sign==50)
	assert(model.archive.all(func(f):return f.owner=="chong" and f.day==370))
	var row = {"sites":{"甲":{"due":370,"pending":{"swarm":10}}}}
	Sim.BehaviorYear.migrate([row],[{"kind":"migration","data":{"from":"甲","to":"乙","species":"swarm","count":30,"from_before":100}}],
		{"甲":{"people":{"swarm":70}},"乙":{"people":{"swarm":30}}})
	assert(row.sites["甲"].pending.swarm==7 and row.sites["乙"].pending.swarm==3 and row.sites["乙"].due==370)
	var ecology = preload("res://simulation/entities/ecology.gd")
	assert(ecology.downstream({"nature":{"channels":{0:{"to":"乙","weight":42}}}},{"乙":true})=="乙")
	assert(ecology.downstream({"basin":{"requests":[{"to":"乙","amount":0}]}},{"乙":true})=="")
	print("CRYSTAL BATCH PASS")


func _hosts(country):
	var rules = Sim.Packs.Behavior.from_country(country)
	var human = Sim.Packs.Species.builtin("human","人类")
	var sign = Sim.Packs.Species.builtin("sign","颜文字")
	var echo = {"name":"回声","description":"","traits":["concept"]}
	var profiles = {}
	var people = {"human":2,"sign":2,"elf":1}
	for profile in [human,sign,echo]:
		var id = Sim.Packs.Species.key(profile)
		profiles[id] = profile
		people[id] = 2
	var board = {"甲":{"area":400,"center":Vector2.ZERO,"near":[],"wind":0,"terrain":"平原","owner":"","people":people,"buildings":{}}}
	var frozen = Sim.Packs.Behavior.freeze(rules,{"本地":{"species_profiles":profiles}})
	assert(frozen.ok)
	var model = Scenario.Trial.new(frozen,board,"甲",1,"混居")
	for i in 365*6: model.advance()
	assert(model.deaths==1 and model.archive.size()==1 and model.archive[0].species=="elf")
	var immune = people.duplicate()
	immune.erase("elf")
	assert(model.sites["甲"].people==immune and not model.sites["甲"].due)
	assert(model.sites["甲"].units==3 and model.totals().inside==1)
	print("CRYSTAL HOSTS PASS")


# 固定接触到期日，只改变当地易感人口、晶簇数和面积。每簇占 4 单位面积。
func _infection_rate(country):
	var rules = Sim.Packs.Behavior.from_country(country)
	# 易感人数、晶簇数、地区面积、预期转化数
	for sample in [[200,0,400,10],[200,50,400,55],[200,50,200,100],
			[200,120,400,100],[100,50,400,28],[1,0,400,1],[0,100,400,0]]:
		var people = {"human":100,"sign":100,"swarm":sample[0]}
		var board = {"甲":{"area":sample[2],"center":Vector2.ZERO,"near":[],"wind":0,
			"terrain":"平原","owner":"","people":people,"buildings":{}}}
		var model = Scenario.begin(rules,board,"甲",sample[1],"感染率").trial
		model.sites["甲"].due = 1
		model.advance()
		var site = model.sites["甲"]
		assert(model.deaths==sample[3] and site.units==sample[1]+sample[3])
		assert(site.people.get("swarm",0)==sample[0]-sample[3])
		assert(site.people.human==100 and site.people.sign==100)
	print("CRYSTAL INFECTION RATE PASS")


func _pace(country):
	var board = {}
	for key in ["甲","乙","丙"]:
		board[key] = {"area":400,"center":Vector2.ZERO,"near":[],"wind":0,"terrain":"平原","owner":"","people":{},"buildings":{}}
	board["甲"].near = ["乙"]
	board["乙"].near = ["甲","丙"]
	board["丙"].near = ["乙"]
	var pack = Sim.Packs.Behavior.from_country(country)
	var dry = Scenario.begin(pack,board,"甲",1,"对照").trial
	board["乙"].people = {"human":10,"elf":100}
	board["丙"].people = {"elf":20}
	var wet = Scenario.begin(pack,board,"甲",1,"对照").trial
	for year in range(1,9):
		for i in 365:
			dry.advance()
			wet.advance()
		assert(dry.sites["甲"].units==1+floori(year/4.))
		assert(dry.sites["乙"].units==int(year==8) and not dry.sites["丙"].units)
		assert(wet.sites["乙"].people.human==10)
		assert(wet.sites["乙"].people.elf==[100,100,100,95,88,79,68,55][year-1])
		if year<8: assert(wet.sites["丙"].people.elf==20)
		if year==3: assert(wet.sites["乙"].due==4*365)
		if year==4: assert(wet.sites["乙"].units==5 and wet.deaths==5)
	assert(wet.sites["丙"].people.elf==19 and wet.totals().inside==46)
	print("CRYSTAL TWO ROUTES PASS")


func _gate(f):
	var plans = Types.Features.prepare([f]).plans
	var values = {"图_源石数量":9,"图_源石粉尘":300,"图_单位面积":4,"图_孕育能量":0,"图_高尘年数":0}
	for year in range(1,13):
		if year==2: values["图_源石数量"]=10
		if year==4: values["图_源石粉尘"]=99
		if year==5: values["图_源石粉尘"]=100
		if year==9: values["图_源石数量"]=9
		if year==10: values["图_源石数量"]=10
		var step = Types.Features.advance(plans,values,{"面积":100},year,"甲",Types.Features.schedule(plans,year))
		assert(not step.error,step.error)
		values.merge(step.updates,true)
		assert(values["图_孕育能量"]==[0,1,2,0,1,2,3,0,0,1,2,3][year-1])
		assert(step.requests.size()==int(year in [7,12]))
		if step.requests:
			assert(step.requests[0].amount==1)
			values["图_孕育能量"]-=f.spawn.cost
	print("CRYSTAL STORM GATES PASS")


func _capital(plan,country):
	var base = Sim.new()
	base.start("云海")
	var home = base.capital_site("tuomatou")
	var setup = base.world_setup.duplicate(true)
	setup.entity_countries = [{"rules":Sim.Packs.Behavior.from_country(country),"place":home,"units":1,"template":country}]
	setup.wonders = plan.wonders
	var biomes = setup.regions.biomes
	for d in biomes.types.values(): d.features = plan.generator.types[d.id].features.duplicate(true)
	Types.bind_initial(setup.tile_laws,Types.initial_fields(biomes,{}))
	var w = _world(base,setup)
	var first = 0
	for year in range(1,18):
		var previous = w.entity_countries[0].pop
		if year==4:
			var stamp = Records.fingerprint(w)
			var forecast = w.Regional.run(w,"tuomatou",w.nations.tuomatou.shares)
			assert(forecast.ok and Records.fingerprint(w)==stamp)
		w.step()
		var row = w.entity_countries[0]
		var page = w.history[year].tile_laws
		var converted = {}
		for entry in row.conversions:
			assert(entry.species!="human")
			converted[entry.place] = converted.get(entry.place,0)+entry.count
		for place in converted:
			assert(converted[place]==row.entity_log[place]["到期结算"].actual)
		var added = page.get("feature_changes",[]).reduce(func(n,r):return n+r.actual,0)
		var settled = page.feature_receipts.reduce(func(n,r):return n+r.actual,0)
		assert(row.pop==previous+added+settled)
		var sites = w.surface_cycle.wonder_readings()
		assert(row.pop==sites.values().reduce(func(n,s):return n+s["源石数量"],0))
		if year<4: assert(not row.inside)
		if year==4: assert(converted[home]==1)
		if not first and w.wonders.living:
			first = year
			assert(sites[home]["源石数量"]>=10 and sites[home]["源石粉尘"]>=100 and sites[home]["孕育能量"]==0)
			assert(w.wonders.living.w1.region==home and page.feature_requests[0].actual==1)
		if first and year==first+1: assert(page.feature_receipts.any(func(r):return r.source=="w1" and r.actual==1))
		if first and year>first: assert(page.feature_requests.all(func(r):return r.region!=home))
		if first and year==first+3: assert(not w.wonders.living.has("w1"))
		print(year," home=",sites[home]["源石数量"]," dust=",sites[home]["源石粉尘"]," charge=",sites[home]["孕育能量"]," storms=",w.wonders.living.size()," inside=",row.inside)
	assert(first>=10 and first<=14)
	var fork = Records.branch(w,first-1)
	assert(fork)
	for i in range(first,18): fork.step()
	assert(fork.history==w.history)
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.history==w.history)
