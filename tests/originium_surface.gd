extends SceneTree
const Records = preload("res://game/history/records.gd")
const Sim = Records.Sim
const Types = Sim.RegionWorld.Types


func _world(base,setup):
	var w = Sim.new(false)
	# 和从工坊载入世界一样，先将配置做一次 JSON 往返。
	var saved = JSON.parse_string(JSON.stringify(setup))
	assert(w.set_world(saved) and w.configure(base.races))
	w.start(base.master)
	return w


# 保留旧版首年风暴和三天转化的逐项回归。新节奏见 crystal_cycle 和 originium_world。
func previous_plan():
	var old = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/originium_previous.json"))
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/无名之地.json")).data
	plan.bundled.originium.entity_rules = old.rules
	plan.wonders.definitions.originium_storm = old.storm
	for d in plan.generator.types.values(): d.features = [old.feature.duplicate(true)]
	return plan


func _initialize():
	var base = Sim.new()
	base.start("云海")
	var home = base.capital_site("tuomatou")
	var setup = base.world_setup.duplicate(true)
	var plan = previous_plan()
	var country = plan.bundled.originium
	assert("originium" not in plan.collection.opening["默认开局"].roster)
	assert(country.entity_rules.contact.delay==3)
	assert(not country.entity_rules.has("birth") and not Sim.Packs.Behavior.entity_trait(Sim.Packs.Behavior.from_country(country)))
	assert(not Sim.Packs.Behavior.library.has("originium_storm"))
	setup.entity_countries = [{"rules":Sim.Packs.Behavior.from_country(country),"place":home,"units":1,"template":country}]
	var single = _world(base,setup)
	assert(not single.has_wonders() and not single.surface_cycle.features.sites)
	single.step()
	assert(not single.entity_countries[0].births and not single.has_wonders() and not single.surface_cycle.features.sites)

	# 直接读取随附世界的地块和奇观定义。开局不放奇观，也不手填晶簇。
	var feature = Types.Features.examples().filter(func(f): return f.id=="originium").front()
	# 随附世界限制每地每年积能，工坊通用预设仍按覆盖率积能。
	feature.rules[0].amount = "30"
	feature.rules[0].when = "min(A.源石数量,max(A.源石覆盖千分比,A.源石粉尘)-299)"
	feature.spawn.when = feature.rules[0].when
	var biomes = setup.regions.biomes
	for d in biomes.types.values():
		d.features = plan.generator.types[d.id].features.duplicate(true)
		assert(d.features==JSON.parse_string(JSON.stringify([feature])))
	Types.bind_initial(setup.tile_laws,Types.initial_fields(biomes,{}))
	var off = _world(base,setup)
	off.step()
	assert(not off.has_wonders() and not off.entity_countries[0].births)
	assert(off.surface_cycle.wonder_readings()[home]["孕育能量"]>=feature.spawn.cost)
	# 在无风暴的试验副本里清空地表。上一年国家快照仍有晶簇，也不能继续接触或补种。
	var cycle = off.surface_cycle
	var page_before = off.history[1].duplicate(true)
	for site in cycle.features.sites.values():
		cycle.law_system.current.state[site.name]["图_源石数量"] = 0
	cycle._forecast()
	off.step()
	assert(off.history[1]==page_before and off.entity_countries[0].pop==0)
	assert(off.entity_countries[0].sites.values().all(func(s): return not s.exposed))
	assert(cycle.wonder_readings().values().all(func(s): return s["源石数量"]==0))
	setup.wonders = plan.wonders
	assert(setup.wonders.definitions.originium_storm==JSON.parse_string(JSON.stringify(Sim.Wonders.examples().originium_storm)))
	var neutral = setup.duplicate(true)
	neutral.erase("entity_countries")
	var blank = _world(base,neutral)
	blank.step()
	assert(not blank.wonders.living and blank.surface_cycle.wonder_readings().values().all(func(s):return s["源石数量"]==0))
	var w = _world(base,setup)
	var opening = w.history[0].duplicate(true)
	assert(not w.wonders.living and w.surface_cycle.wonder_readings()[home]["源石数量"]==1)
	assert(w.entity_countries[0].surface=="originium" and w.entity_countries[0].pop==1)
	var before = w.snapshot()
	var preview = w.Regional.run(w,"tuomatou",w.nations.tuomatou.shares)
	assert(preview.ok and w.snapshot()==before)
	var landed = ""
	var previous_count = 1
	for year in range(1,6):
		w.step()
		var row = w.entity_countries[0]
		assert(not row.entity and not row.births and not row.hits and not row.losses)
		assert(row.sites.values().all(func(s):return not s.activity and not s.strength and not s.energy))
		assert(row.archive.all(func(a):return a.species!="human") and row.inside>0)
		assert(w.wonders.living.values().all(func(s):return s.entity=="originium_storm"))
		var sites = w.surface_cycle.wonder_readings()
		var count = sites.values().reduce(func(total,s): return total+s["源石数量"],0)
		assert(row.pop==count)
		for t in sites:
			assert(row.sites.get(t,{}).get("units",0)==sites[t]["源石数量"])
			assert(row.sites.get(t,{}).get("density",0)==sites[t]["源石覆盖千分比"])
		var page = w.history[year].tile_laws
		var converted = row.conversions.reduce(func(n,f): return n+f.count,0)
		var deposits = page.feature_receipts.reduce(func(n,r): return n+r.actual,0)
		assert(count==previous_count+converted+deposits)
		previous_count = count
		if landed: assert(row.sites[landed].exposed)
		var occupied = sites.values().filter(func(site): return site["源石数量"]>0).size()
		if year==1:
			assert(count==1+row.inside)
			assert(page.feature_changes.all(func(r): return r.actual==r.amount and r.rule=="实体/转化后留下"))
			assert(sites[home]["源石数量"]==row.sites[home].units and sites[home]["源石粉尘"]==300)
			assert(w.history[1].feedback[home].all(func(r):return not r.issue))
			assert(w.wonders.living.w1.region==home and w.history[1].tile_laws.feature_requests[0].actual==1)
		if year==2:
			assert(w.wonders.living.w1.region!=home)
			landed = w.wonders.living.w1.region
			assert(row.sites[landed].units==sites[landed]["源石数量"] and row.sites[landed].units>0)
			assert(w.history[2].tile_laws.feature_receipts.any(func(r): return r.source=="w1" and r.actual>0))
		assert(occupied<w.land.size()/4)
		print(year," sites=",occupied,"/",w.land.size()," storms=",w.wonders.living.size()," inside=",row.inside," total=",count)
	assert(w.history[0]==opening)
	var fork = Records.branch(w,4)
	assert(fork)
	fork.step()
	assert(fork.history==w.history)
	var copy = Records.restore(Records.store(w))
	assert(copy)
	assert(copy.history==w.history)
	print("ORIGINIUM SURFACE PASS")
	quit()
