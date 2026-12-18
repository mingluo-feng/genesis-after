extends "res://tests/originium_surface.gd"
## 同一开局切换风灾开关、交换规律顺序，核对灾害与净土的独立账目。
func _initialize():
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/无名之地.json")).data
	var base = Sim.new()
	base.start("云海")
	var home = base.capital_site("tuomatou")
	var setup = base.world_setup.duplicate(true)
	var country = plan.bundled.originium
	var frozen = Sim.Packs.Behavior.freeze(Sim.Packs.Behavior.from_country(country),base.races)
	setup.entity_countries = [{"rules":frozen.rules,"place":home,"units":1,"template":country,"bodiless":frozen.bodiless}]
	setup.wonders = plan.wonders
	setup.entities = plan.entities
	Sim.Wonders.place(setup.wonders,"originium_storm",home)
	var biomes = setup.regions.biomes
	for d in biomes.types.values(): d.features = plan.generator.types[d.id].features.duplicate(true)
	Types.bind_initial(setup.tile_laws,Types.initial_fields(biomes,{}))
	var w = _world(base,setup)
	var stamp = Records.fingerprint(w)
	var forecast = w.Regional.run(w,"tuomatou",w.nations.tuomatou.shares)
	assert(forecast.ok and Records.fingerprint(w)==stamp)
	w.step()
	var storm = w.wonders.audit
	assert(storm.any(func(e):return e.target=="建筑损毁" and e.actual>0 and e.region==home))
	assert(storm.any(func(e):return e.target=="灾害死亡" and e.actual>0 and e.region==home))
	assert(w.surface_cycle.entities.places[home].items.village.status=="ruin")
	assert(w.entity_countries[0].inside==0 and w.entity_countries[0].realm.people==0)
	assert(forecast.budgets.tuomatou.storm_deaths>0)
	var copy = setup.duplicate(true)
	var def = copy.wonders.definitions.originium_storm
	var keys = def["规律"].keys()
	keys.reverse()
	var laws = {}
	for key in keys: laws[key]=def["规律"][key]
	def["规律"] = laws
	var swapped = _world(base,copy)
	swapped.step()
	assert(w.wonders.audit==swapped.wonders.audit and w.nations==swapped.nations)
	def["特性"]["破坏"] = false
	var quiet = _world(base,copy)
	quiet.step()
	assert(quiet.nations.tuomatou.pop>w.nations.tuomatou.pop)
	assert(quiet.surface_cycle.entities.places[home].items.village.status!="ruin")
	# 自选世界可以只导入国家与地块。即使没有奇观库也要结算净土。
	copy.erase("wonders")
	var isolated = _world(base,copy)
	for i in 5: isolated.step()
	assert(not isolated.has_wonders() and isolated.entity_countries.front().realm.people>0)
	var old_base = country.entity_rules.entity_base.duplicate(true)
	old_base["属性"]["文化"] = {"初值":2,"上限":100}
	assert(preload("res://simulation/entities/base.gd").compile_pack(old_base).ok)
	for i in 5: w.step()
	var row = w.entity_countries.front()
	assert(row.inside>0 and row.inside==row.archive.reduce(func(n,f):return n+f.count,0))
	assert(row.archive.all(func(f):return f.species not in frozen.rules.contact.immune and f.species not in frozen.bodiless))
	var fork = Records.branch(w,3)
	assert(fork)
	for i in 3: fork.step()
	assert(fork.history==w.history)
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.history==w.history)
	print("ORIGINIUM DISASTER PASS")
	quit()
