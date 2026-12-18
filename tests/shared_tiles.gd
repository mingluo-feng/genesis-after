extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")
const Gen = preload("res://map/tile_generator.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	assert(not panel.WorldTiles.add_many(panel,Types.examples()))
	_open_legacy_map()
	panel.watch.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var tiles = panel.tile_editor
	var gen = tiles.generator
	menu.edit_tile()
	var studio = menu.tile_studio
	studio._load(_tile_index(studio,studio.Types.examples()[1].name))
	assert(studio._test() and "23" in studio.report.text,studio.report.text)
	var glow = studio.draft()
	await _shot("tidal-editor")
	studio._load(_tile_index(studio,studio.Types.examples()[0].name))
	studio.title.text = "星砂"
	studio.tint.color = Color("22acb5")
	studio._pattern(false)
	studio._add_rule({"when":"环境·水面","sign":"=","threshold":100,"target":"灵性","amount":7})
	studio.sample.select(2)
	studio.sample.item_selected.emit(2)
	assert(studio._test() and "37" in studio.report.text,studio.report.text)
	var d = studio.draft()
	assert(Types.trial(d,1).rows[1]["图_灵性"]==30)
	assert(not d.has("base") and not Types.problem(d))
	await _shot("shared-editor")
	studio._finish(d)
	assert(gen.visible and gen.scope.text=="全图")
	gen._check(false)
	gen.options[d.id].check.button_pressed = true
	gen.method.select(1)
	gen.method.item_selected.emit(1)
	gen._switch()
	gen._trial()
	await _shot("shared-limits")
	var map = panel.base_sample
	var plan = gen.draft()
	var natural = map.land.duplicate()
	for scope in Gen.ZONES:
		var config = plan.duplicate(true)
		config.scope = scope
		var sample = Gen.generate(map,config)
		var expected = Gen.targets(map,scope)
		if not expected:
			assert(sample.has("error"))
			continue
		assert(not sample.has("error") and sample.counts[d.id]==expected.size())
		assert(sample.biomes.sites.has_all(expected) and map.land==natural)
	var only_water = plan.duplicate(true)
	only_water.choices[d.id].limits["水面"] = [100,100]
	assert(Gen.generate(map,only_water).has("error"))
	gen._switch()
	gen.method.select(0)
	gen.method.item_selected.emit(0)
	await _shot("shared-generator")
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	assert(panel.sample.frozen.biomes.sites.size()==map.cells.size() and map.cells==panel.sample.cells and panel.sample.land.values().all(func(label):return label in [d.name,"水域"]))
	var places = [map.land.keys()[0],Gen.targets(map,"近海")[0],map.deep.keys()[0],map.lakes.keys()[0]]
	for t in places:
		var point = panel.preview.chart.root_map.position+panel.preview.chart.root_map.scale*map.regions[map.index[t]].center
		assert(panel.preview.region_at(point)==t)
		panel.preview.picked.emit(t)
		assert(tiles.region==t and tiles.form.visible and d.name in tiles.place.text)
		tiles.field.text = "魔力"
		tiles.amount.value = 100+map.index[t]
		tiles._assign()
		assert(not panel.watch.disabled,panel.hint.text)
		if t==places[2]: await _shot("shared-deep")
	_save("map","全域"+tag)
	panel._fill(panel.defaults.merged({"collection":panel.collection}))
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	assert(_select("map","全域"+tag) and await _ready_map())
	var world = panel.prepare_world(panel.frozen_draft())
	assert(world)
	assert(world.world_setup.tile_laws.objects.filter(func(o):return o.kind=="地块").size()==map.cells.size())
	world.step()
	var stamp = Records.fingerprint(world)
	for t in places:
		var before = Types.inspect(world,world.history[0],t)
		var after = Types.inspect(world,world.history[1],t)
		assert(before.attributes["魔力"]==100+map.index[t] and after.attributes["魔力"]==110+map.index[t])
		assert(after.attributes["灵性"]==(30 if t==places[0] else 37))
		assert(before.type==d.id and before.area==map.cells[t].area)
		assert(world.history[0].tile_laws.state[t]["水面"]==before.environment["水面"])
		after.near.clear()
		after.environment.clear()
		assert(map.cells[t].environment and world.geography.cells[t].environment)
	assert(stamp==Records.fingerprint(world))
	var loaded = Records.restore(Records.store(world))
	assert(loaded and stamp==Records.fingerprint(loaded))
	assert(Records.branch(world,1).history[1]==world.history[1])
	# 同一配方可直接复用在水域；范围外保留原先分配的地块。
	assert(not panel.world_tiles.has(glow.id))
	assert(not panel.WorldTiles.put(panel,glow))
	gen.open()
	gen.scope.select(2)
	gen.scope.item_selected.emit(2)
	gen._check(false)
	gen.options[glow.id].check.button_pressed = true
	gen._apply()
	assert(not panel.watch.disabled,panel.hint.text)
	assert(panel.sample.frozen.biomes.sites.values().count(glow.id)==Gen.targets(map,"水域").size())
	assert(Types.definition(panel.sample,places[0])==Types.definition(map,places[0]))
	panel.preview.picked.emit(places[1])
	await _shot("tidal-map")
	var water_world = panel.prepare_world(panel.frozen_draft())
	water_world.step()
	assert(Types.inspect(water_world,water_world.history[1],places[1]).attributes["荧光"]==23)
	assert(Types.inspect(water_world,water_world.history[1],places[0]).attributes["魔力"]==100+map.index[places[0]])
	print("SHARED TILES PASS")
	quit()
