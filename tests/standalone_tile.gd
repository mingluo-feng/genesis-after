extends "res://tests/workshop.gd"
## 从空白作品开始，覆盖不同自然环境，检查生产、工程、地表要素与回放。
const Sim = preload("res://simulation/core/simulation.gd")
const Map = Sim.RegionWorld
const Types = Map.Types
const Gen = Map.Generator


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio.new_button.pressed.emit()
	studio.title.text = "源石荒原"
	assert(studio.draft().params==Types.Profile.blank())
	studio._add_field("晶体",2)
	studio._add_rule({"target":"晶体","op":"增加","amount":3,"every":1})
	studio.feature_tab.pressed.emit()
	studio.features.picker.select(0)
	studio.features._add()
	studio.parameter_tab.pressed.emit()
	var edit = studio.parameter_editor
	for pair in [["food_capacity",137],["industry",2],["ore",3],["farm",1],["road_limit",6],["road_materials",7],["植被",4]]:
		edit.rows[pair[0]].value = pair[1]
	edit.suffix.text = "原荒岭"
	edit.tabs["分布条件"].pressed.emit()
	edit.surface.select(1)
	edit.priority.value = 60
	edit.limits["湿度"][1].value = 90
	assert(studio._test(),studio.report.text)
	await _shot("tile-independent")
	var d = studio.draft()
	assert(not d.has("foundation") and not d.has("base") and d.features[0].attributes.has("源石数量"))
	var w = Sim.new(false)
	var base = Map.new()
	base.build_tiles("云海",0,58,80,w.cfg.world_maps.regional)
	var recipe = {"version":3,"seed":1,"scope":"全图","types":{d.id:d},"choices":{d.id:{"weight":1}}}
	var layout = Gen.generate(base,recipe)
	assert(not layout.has("error"),str(layout.get("error")))
	var map = base.with_distribution(layout)
	assert(map.frozen.biomes.types.values().all(func(item): return item.has("params") and not item.has("foundation") and not item.has("base")))
	assert(w.set_world({"regions":map}) and w.configure_templates(w.catalog.initial))
	w.start(map.key)
	var replaced = {}
	for t in map.land:
		if base.land[t]=="水域" or Gen.environment(base,t)["湿度"]>90:
			assert(Types.definition(map,t)==Types.definition(base,t))
			continue
		replaced[base.land[t]] = true
		var tile = w.local_state.tiles[t]
		assert(tile.land_template==d.id and tile.land.terrain==d.id and map.land[t]==d.name)
		assert(tile.land.food_capacity==137 and tile.land.development.costs.road.materials==7)
		assert(w.surface_cycle.state.tiles[t].nature.cover==40)
		assert(w.economy.capacity([t],w.land)=={"farm":1,"industry":2,"forest":0,"water":0})
	assert(replaced.size()>=2)
	w.step()
	var site = map.frozen.biomes.sites.find_key(d.id)
	var facts = Types.inspect(w,w.history[1],site)
	assert(facts.attributes["晶体"]==5 and facts.surface=="陆地")
	assert(not facts.has("base") and not facts.has("foundation"))
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(w))
	var old = d.duplicate(true)
	old.erase("params")
	old.foundation = {"id":"forest","values":{"food_capacity":123}}
	var converted = Types.independent(old)
	assert(converted.params.food_capacity==123 and not converted.has("foundation") and old.has("foundation"))
	assert(not Types.problem(converted))
	print("STANDALONE TILE PASS")
	quit()
