extends "res://tests/workshop.gd"
const Rules = preload("res://map/landmark_rules.gd")
const Features = preload("res://map/landmarks.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const Library = preload("res://game/world/workshop_library.gd")


func _check(map):
	var names = Features.new()
	var preset = Rules.defaults()
	assert(not Rules.validate(preset))
	var rng = map.rng.state
	names.build(map)
	var original = names.features.duplicate(true)
	assert(original.any(func(f):return f.name=="鸣岩山脉"))
	assert(original.any(func(f):return f.name=="玉岚洋"))
	for f in original:
		f.erase("shape")
	assert(JSON.stringify(original).sha256_text()=="f87ecc94df3c06fdd8f7e3ef6ddfc791df6ac354f280d538cab771df4eed73e7")
	for invalid in [{"title":"湖"},{"shape":"abc"},{"pattern":"{未知}"},{"first":""},{"conditions":[{}]},{"limit":200},{"sizes":[]},{"code":1}]:
		var bad = preset.duplicate(true)
		bad.rules[3].merge(invalid,true)
		assert(Rules.validate(bad))
	var area = preset.rules[3]
	area.first = "灵"
	area.last = "灵"
	area.pattern = "{甲}"
	names.build(map,preset)
	var used = {}
	for f in names.features:
		assert(not used.has(f.name))
		used[f.name] = true
	assert(used.has("灵") and used.has("灵2"))
	var forest = Types.examples()[0]
	var biomes = {"types":{forest.id:forest},"sites":{}}
	for t in map.land:
		if map.land[t]=="森林": biomes.sites[t]=forest.id
	var copy = map.with_distribution({"biomes":biomes,"terrain":{}})
	var test = Rules.condition("attribute",">=",500)
	test.key = "魔力"
	var terrain = Rules.condition("terrain","=",0)
	terrain.key = Types.display_name(forest) if copy.independent() else "森林"
	var tile = Rules.condition("tile","=",0)
	tile.key = forest.name
	area.conditions = [test,terrain,tile,Rules.condition("rain",">=",.25)]
	area.pattern = "{甲}之森"
	area.first = "星月、霜雪"
	preset.rules = [area]
	assert(not Rules.validate(preset))
	names.build(copy,preset)
	assert(names.features)
	for f in names.features:
		for p in f.path:
			var t = copy.regions[copy.district_ids[p]].name
			assert(biomes.sites.get(t)==forest.id and Types.terrain(copy,t)==terrain.key and copy.rain[p]>=.25)
	var values = {}
	for t in biomes.sites: values[t] = 0
	names.build(copy,preset,{"魔力":values})
	assert(names.features.is_empty() and rng==map.rng.state)


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	panel.open("edit",panel.defaults.merged({"bundled":menu.defaults.duplicate(true)}))
	preload("res://tests/roster.gd").select_settled(panel)
	panel.key_field.text = "云海"
	panel.key_field.text_changed.emit("云海")
	panel.hills.value = 58
	panel.region_count.value = 160
	panel.sea.value = 0
	panel._refresh()
	assert(await _ready_map())
	panel._open_section(3)
	var chart = panel.preview.chart
	_check(chart.world)
	var before = chart.landmarks.features.duplicate(true)
	await _shot("names-entry")
	assert(panel.naming_button.is_visible_in_tree())
	panel.naming_button.pressed.emit()
	await process_frame
	var ui = chart.name_editor
	assert(ui.visible)
	ui.picker.select(3)
	ui.picker.item_selected.emit(3)
	ui.copy_button.pressed.emit()
	ui.inputs.title.text = "高岭"
	ui.inputs.title.text_changed.emit("高岭")
	ui.inputs.pattern.text = "{甲}之巅"
	ui.inputs.pattern.text_changed.emit("{甲}之巅")
	ui.inputs.first.text = "黎明、暮光、白银、云海、残雪、冰川、星辰、长风、天穹、苍鹰、流火、雷鸣"
	ui.inputs.first.text_changed.emit(ui.inputs.first.text)
	ui.inputs.value.value = .55
	ui.inputs.add_test.pressed.emit()
	ui.inputs.field1.select(1)
	ui.inputs.field1.item_selected.emit(1)
	ui.inputs.value.value = .05
	ui.up.pressed.emit()
	assert(ui.draft.rules[3].title=="高岭")
	ui.preview_button.pressed.emit()
	assert(chart.landmarks.features.any(func(f):return f.name.ends_with("之巅")),ui.report.text)
	assert(not chart.name_recipe)
	await _shot("names-editor")
	var path = "user://rules-"+tag+".json"
	ui.files.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	ui._file(path)
	ui.cancel_button.pressed.emit()
	assert(not ui.visible and before==chart.landmarks.features)
	panel.naming_button.pressed.emit()
	ui.files.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	ui._file(path)
	assert(ui.draft.rules.size()==6)
	var copy = ui.draft.duplicate(true)
	var invalid = "user://invalid-"+tag+".json"
	var file = FileAccess.open(invalid,FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	ui._file(invalid)
	assert(ui.draft==copy and ui.report.text.contains("landmark-1"))
	ui.apply_button.pressed.emit()
	var plan = panel.frozen_draft()
	assert(plan.naming==copy)
	var saved = Library.extract("map",plan,{})
	assert(not Library.problem("map",JSON.parse_string(JSON.stringify(saved)),panel))
	var world = panel.new_world()
	assert(world and world.creation.data.naming==copy)
	var package = panel.transfer.Package.snapshot(panel,plan,world.journal.world)
	var imported = panel.transfer.Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(imported.get("data",{}).get("naming")==copy,str(imported.get("error")))
	var key = Records.fingerprint(world)
	var restored = Records.restore(Records.store(world))
	assert(restored and Records.fingerprint(restored)==key)
	screen._install(restored)
	var atlas = screen.map.chart
	assert(atlas.name_recipe==copy)
	assert(atlas.landmarks.features==chart.landmarks.features)
	screen.game_view.layers_button.pressed.emit()
	await _shot("names-play")
	atlas.edit_names(screen.timer)
	assert(screen.timer.paused)
	atlas.name_editor._reset()
	atlas.name_editor._close(true)
	assert(not atlas.name_recipe and restored.creation.data.naming==copy and Records.fingerprint(restored)==key)
	assert(Records.branch(restored,0).creation.data.naming==copy)
	print("LANDMARK RULES PASS")
	quit()
