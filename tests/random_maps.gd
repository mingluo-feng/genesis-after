extends "res://tests/workshop.gd"
const Generator = preload("res://map/tile_generator.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	_add_natural_tiles()
	_open_legacy_map()
	panel.watch.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var original = panel.sample
	var shape = panel.relief_editor
	shape.open()
	shape.preset.select(3)
	shape.preset.item_selected.emit(3)
	shape.sliders.rain.value = 68
	shape._preview()
	assert(shape.picture.texture)
	shape.mode.select(1)
	shape.mode.item_selected.emit(1)
	assert("干燥" in shape.caption.text)
	shape.mode.select(0)
	shape.mode.item_selected.emit(0)
	var title = "多雨群岛" if not shape.Library.list_entries("relief") else "多雨群岛"+tag
	shape.name_field.text = title
	shape._save()
	await _shot("relief")
	assert(shape.visible and not panel.relief and panel.sample==original)
	menu.back()
	assert(not shape.visible and not panel.relief)
	shape.open()
	for i in shape.preset.item_count:
		if shape.preset.get_item_text(i)==title:
			shape.preset.select(i)
			shape.preset.item_selected.emit(i)
	assert(shape.draft().rain==68)
	shape._apply()
	assert(await _ready_map(),panel.hint.text)
	var islands = panel.sample
	assert(islands.frozen.locations.size()==160 and islands.frozen.pixels!=original.frozen.pixels)
	assert(islands.key==original.key)
	await _shot("islands")
	var preview = panel.prepare_world(panel.frozen_draft())
	assert(preview and Records.restore(Records.store(preview)))
	var tiles = panel.tile_editor
	var gen = tiles.generator
	gen.open()
	gen.scope.select(1)
	gen.scope.item_selected.emit(1)
	gen.method.select(1)
	gen.method.item_selected.emit(1)
	var forest = Generator.Types.identity("森林地块")
	var ridge = Generator.Types.identity("山地地块")
	var plain = Generator.Types.identity("平原地块")
	gen._check(false)
	for id in [plain,forest,ridge]: gen.options[id].check.button_pressed = true
	gen._focus(forest)
	gen.switch_view.pressed.emit()
	gen.controls["湿度"][0].value = 62
	gen.controls["沿海"].select(1)
	gen.controls["沿海"].item_selected.emit(1)
	gen.doubling.value = 40
	gen._bonus(55,ridge)
	gen._show_limits()
	gen._trial()
	await _shot("tile-conditions")
	var recipe = gen.draft()
	var first = Generator.generate(islands,recipe)
	assert(not first.has("error"),first.get("error",""))
	assert(first.counts[forest]>0 and gen.options[forest].count.text.begins_with(str(first.counts[forest])+" 区"))
	for t in first.terrain:
		if first.terrain[t]=="森林":
			var r = islands.regions[islands.index[t]]
			assert(r.coast and r.wet/r.area>=0.62)
	var changed = recipe.duplicate(true)
	changed.choices[forest].neighbors[ridge] = -200
	assert(Generator.generate(islands,changed).terrain!=first.terrain)
	gen.controls["湿度"][1].value = 10
	gen._apply()
	assert(gen.visible and "范围" in gen.status.text)
	gen.controls["湿度"][1].value = 100
	gen.options[ridge].check.button_pressed = false
	gen.options[plain].check.button_pressed = false
	gen._apply()
	assert(gen.visible and "没有符合" in gen.status.text,gen.status.text)
	gen._load(recipe)
	gen._focus(forest)
	gen.name_field.text = "湿润海岸"+tag
	gen._save()
	assert("另存" in gen.status.text)
	gen._load({})
	gen._select_saved(gen.preset.selected)
	assert(gen.draft().version==2,gen.status.text)
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	assert(panel.active_counts==first.counts)
	assert(panel.sample.frozen.pixels==islands.frozen.pixels)
	for t in first.terrain: assert(panel.sample.land[t]==first.terrain[t])
	tiles.reroll.pressed.emit()
	assert(panel.sample.frozen.pixels==islands.frozen.pixels and panel.sample.land!=islands.land)
	assert(panel.active_counts!=first.counts)
	var actual = panel.sample.land.duplicate()
	_save("map","群岛试验"+tag)
	panel._fill(panel.defaults.merged({"collection":panel.collection}))
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map() and panel.sample.frozen.pixels==original.frozen.pixels)
	assert(_select("map","群岛试验"+tag))
	assert(await _ready_map() and panel.sample.land==actual and panel.sample.frozen.pixels==islands.frozen.pixels)
	var live = panel.prepare_world(panel.frozen_draft())
	live.step()
	assert(Records.fingerprint(Records.restore(Records.store(live)))==Records.fingerprint(live))
	assert(Records.branch(live,1).history[1]==live.history[1])
	_save("world","群岛世界"+tag)
	menu.tools["创造世界"].pressed.emit()
	assert(panel.map_pending and not panel.preview.visible)
	menu.back()
	assert(_select("world","群岛世界"+tag))
	assert(await _ready_map() and panel.sample.land==actual and panel.relief.rain==68)
	shape.open()
	shape._select(1)
	shape._apply()
	assert(await _ready_map() and not panel.relief and panel.sample.frozen.pixels==original.frozen.pixels)
	assert(tiles.recipe.version==2)
	print("RANDOM MAPS PASS")
	quit()
