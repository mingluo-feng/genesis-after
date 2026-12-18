extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")
const Generator = preload("res://map/tile_generator.gd")
const Package = preload("res://game/world/world_package.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	await _generate_default_map()
	assert(await _ready_map())
	panel.desk.buttons["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio.batch_button.pressed.emit()
	studio.batch.select_all.pressed.emit()
	studio.batch.confirmed.emit()
	assert(_tile_cards(studio).size()==studio.source.item_count-1)
	assert(studio.entity_bar.get_child_count()==panel.entity_pack.get("definitions",panel.entity_editor.Catalog.DEFAULTS).size())
	assert(studio.tile_grid.is_visible_in_tree() and not studio.law_bar.is_visible_in_tree())
	await _shot("tile-bases")
	for key in studio.shelf_tabs:
		studio.shelf_tabs[key].pressed.emit()
		var visible_groups = studio.shelves.values().filter(func(item): return item[0].is_visible_in_tree())
		assert(visible_groups.size()==1 and visible_groups[0][0]==studio.shelves[key][0])
		assert(studio.tile_grid.is_visible_in_tree()==(key=="地块库"))
	studio.shelf_tabs["地块库"].pressed.emit()
	assert(_tile_cards(studio).size()==Types.Profile.PRESETS.size()+Types.examples().size())
	var natural = Types.natural()
	for i in natural.size():
		var d = natural[i]
		assert(not Types.problem(d),str(Types.problem(d)))
		assert(panel.world_tiles[d.id]==JSON.parse_string(JSON.stringify(d,"",false,true)) and not is_same(panel.world_tiles[d.id].params,d.params))
		assert(studio.overview.visible and _tile_cards(studio).size()==natural.size()+Types.examples().size())
		_tile_cards(studio).filter(func(card):return card.get_meta("tile_id")==d.id).front().pressed.emit()
		assert(studio.parameter_editor.visible,d.name)
		for key in d: assert(studio.draft().get(key)==d[key],d.name+" · "+key)
		assert(studio._test(),studio.report.text)
		if d.params.pressure>0: await _shot("tile-ocean")
		menu.back()
	var invalid = natural.front().duplicate(true)
	invalid.params.limits["温度"] = [60,20]
	assert(Types.problem(invalid))
	invalid = natural.back().duplicate(true)
	invalid.params["地力"] = 101
	assert(Types.problem(invalid))
	studio.shelf_tabs["自然法则"].pressed.emit()
	await _shot("tile-laws-menu")
	studio.law_bar.get_children().filter(func(b):return b.text=="水循环").front().pressed.emit()
	assert(await _ready_map(),panel.hint.text)
	var law = panel.law_editor
	assert(law.visible and law.category=="groups" and law.pack.groups[law.selected].name=="水循环")
	await _shot("tile-water-rules")
	menu.back()
	assert(studio.overview.is_visible_in_tree() and panel.visible and not law.visible)
	studio.law_bar.get_children().filter(func(b):return b.text=="全部法则 →").front().pressed.emit()
	assert(await _ready_map(),panel.hint.text)
	assert(law.is_visible_in_tree())
	var original = panel.law_pack.duplicate(true)
	law.pack.groups[0].enabled = not law.pack.groups[0].enabled
	var cancel = law.find_children("*","Button",true,false).filter(func(b):return b.text=="取消编辑").front()
	cancel.pressed.emit()
	assert(studio.overview.is_visible_in_tree() and panel.visible and not law.visible)
	assert(panel.law_pack==original)
	await _shot("tile-law-cancel")
	menu.back()
	assert(panel.visible and not studio.visible)
	assert(await _ready_map(),panel.hint.text)
	panel.desk.buttons["地块法则"].pressed.emit()
	assert(law.is_visible_in_tree())
	cancel.pressed.emit()
	assert(panel.visible and panel.section==0 and not studio.visible and not law.visible)
	menu.edit_tile()
	studio.shelf_tabs["用地与设施"].pressed.emit()
	await _shot("tile-facilities-menu")
	studio.entity_bar.get_children().filter(func(b):return b.text=="自然林").front().pressed.emit()
	var editor = panel.entity_editor
	assert(editor.visible and editor.draft.definitions[editor.selected].id=="grove")
	var grove = editor.draft.definitions[editor.selected].duplicate(true)
	grove.pace = 17
	editor.code.text = JSON.stringify(grove)
	editor._apply()
	assert(panel.entity_pack.definitions[editor.selected].pace==17)
	menu.edit_tile()
	_tile_cards(studio).filter(func(card):return card.get_meta("tile_id")==Types.identity("森林地块")).front().pressed.emit()
	var base = studio.parameter_editor
	studio.title.text = "水杉"+tag.right(4)
	var changes = {"cover_gain":0,"植被":0,"土壤水":33,"地下水":6,"地表水":2,"地力":81,"food_capacity":321,"yield_percent":121,"road_limit":2}
	for key in changes:
		base.rows[key].value = changes[key]
	await _shot("tile-forest")
	var forest = studio.draft()
	studio._use_texture(_tile_index(studio,"近海地块"))
	assert(studio.draft().params==forest.params and studio.picture!=forest.image)
	studio._use_texture(studio.current)
	assert(studio.draft()==forest)
	studio.save_button.pressed.emit()
	assert(studio.overview.visible and panel.world_tiles.has(forest.id),studio.notice.text)
	menu.back()
	panel.tile_editor.generator.open(forest)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var gen = panel.tile_editor.generator
	assert(gen.scope.text=="陆地" and gen.options[forest.id].check.button_pressed)
	gen.scope.select(Generator.ZONES.find("森林"))
	gen.scope.item_selected.emit(gen.scope.selected)
	for d in panel.world_tiles.values(): assert(gen.templates[d.id]==d)
	gen._check(false)
	gen.options[forest.id].check.button_pressed = true
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	var w = panel.prepare_world(panel.frozen_draft())
	assert(w and w.surface_cycle.entities.defs.grove.pace==17)
	var targets = Generator.targets(panel.base_sample,"森林")
	assert(targets and w.geography.frozen.biomes.sites.size()==w.geography.index.size())
	assert(w.geography.frozen.biomes.sites.values().count(forest.id)==targets.size())
	for t in targets:
		var tile = w.local_state.tiles[t]
		var n = w.surface_cycle.state.tiles[t].nature
		assert(tile.land.food_capacity==321 and tile.land.yield_percent==121 and tile.land.development.road_limit==2)
		assert(tile.land_state.soil==81 and n.cover==0 and n.water==33*n.area and n.pool==2*n.area)
		assert(w.surface_cycle.state.tiles[t].groundwater==6*n.area)
		assert(not w.surface_cycle.entities.opening[t].active.has("grove"))
		assert(Types.inspect(w,w.history[0],t).params==JSON.parse_string(JSON.stringify(forest.params)))
	await _shot("tile-forest-map")
	for i in 2: w.step()
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(w))
	assert(Records.branch(w,1).history[1]==w.history[1])
	var ocean = natural[1].duplicate(true)
	ocean.params.pressure = 0
	ocean.params.food_capacity = 0
	ocean.params.habitat = 504
	var plan = {"version":1,"seed":0,"scope":"深海","types":{ocean.id:ocean},"choices":{ocean.id:Generator.defaults(ocean)}}
	var m = panel.base_sample.with_distribution(Generator.generate(panel.base_sample,plan))
	var layout = m.tile_layout(100,24)
	for t in m.deep:
		var land = layout.tiles[t].land
		assert(land.food_capacity==0 and land.habitat==504 and land.attributes.water_pressure==m.deep[t].water_pressure)
	assert(panel.base_sample.frozen.biomes.sites.has_all(panel.base_sample.index.keys()))
	assert(Types.natural()[1].params.pressure==1)
	gen.open()
	gen.scope.select(0)
	gen.scope.item_selected.emit(0)
	gen.method.select(2)
	gen.method.item_selected.emit(2)
	gen._check(true)
	gen.options[natural[4].id].check.button_pressed = false
	gen._trial()
	await _shot("tile-match")
	var all = gen.draft()
	assert(all.version==3 and all.types.size()==Types.Profile.PRESETS.size()+Types.examples().size() and not Generator.problem(all))
	gen._load(JSON.parse_string(JSON.stringify(all)))
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	var world_map = panel.sample
	assert(world_map.cells==panel.base_sample.cells)
	for t in world_map.land:
		var d = Types.definition(world_map,t)
		assert(d and d.has("params") and not d.has("foundation"))
		if panel.base_sample.land[t]=="森林": assert(d.id==forest.id and world_map.land[t]==forest.name)
	var second = panel.prepare_world(panel.frozen_draft())
	var package = Package.snapshot(panel,panel.frozen_draft(),second.journal.world)
	var result = Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(result.has("data"),str(result.get("error")))
	assert(result.data.generator.types[forest.id].params["植被"]==0)
	second.step()
	assert(Records.fingerprint(Records.restore(Records.store(second)))==Records.fingerprint(second))
	all.types.erase(natural[0].id)
	all.choices.erase(natural[0].id)
	var partial = Generator.generate(panel.base_sample,all)
	for t in Generator.targets(world_map,"近海"): assert(partial.biomes.sites[t]!=natural[0].id)
	print("TILE BASES PASS")
	quit()
