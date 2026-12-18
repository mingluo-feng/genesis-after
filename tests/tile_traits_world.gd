extends "res://tests/originium_surface.gd"
## 同一份世界，不更改随附数据文件。对照旧预设、特性挂载和地块自身三种来源。


func _initialize():
	var base = Sim.new()
	base.start("云海")
	var home = base.capital_site("tuomatou")
	var setup = base.world_setup.duplicate(true)
	var data = previous_plan()
	var country = data.bundled.originium
	setup.entity_countries = [{"rules":Sim.Packs.Behavior.from_country(country),"place":home,"units":1,"template":country}]
	setup.wonders = data.wonders
	var biomes = setup.regions.biomes
	for d in biomes.types.values():
		d.features = data.generator.types[d.id].features.duplicate(true)
		d.features.append(Types.Features.examples()[1])
	Types.bind_initial(setup.tile_laws,Types.initial_fields(biomes,{}))
	var legacy = _world(base,setup)
	for d in biomes.types.values(): d.features = d.features.map(Types.Features.upgraded)
	var attached = _world(base,setup)
	for d in biomes.types.values(): d.features = d.features.map(Types.Features.switch_kind)
	var native = _world(base,setup)
	for year in range(1,4):
		for w in [legacy,attached,native]: w.step()
		for w in [attached,native]:
			assert(w.history[year].tile_laws==legacy.history[year].tile_laws)
			assert(w.history[year].wonders==legacy.history[year].wonders)
			assert(w.surface_cycle.wonder_readings()==legacy.surface_cycle.wonder_readings())
	assert(attached.history[1].tile_laws.feature_requests.front().actual==1)
	assert(attached.history[2].tile_laws.feature_receipts.any(func(r):return r.actual>0))
	var restored = Records.restore(Records.store(attached))
	assert(restored and restored.history==attached.history)
	var fork = Records.branch(native,2)
	assert(fork)
	fork.step()
	assert(fork.history==native.history)
	print("TILE TRAIT WORLD / REPLAY / BRANCH PASS")
	quit()
