extends "res://tests/workshop.gd"
const Import = preload("res://game/world/map_upgrade.gd")
const Lib = Import.Library


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	var source = Lib.extract("world",panel.defaults,{})
	source.bundled = {}
	var data = Import.convert(panel,source)
	assert(data.has("data"),str(data.get("error")))
	var plan = data.data
	assert(plan.generator.groups.drawing.pieces.size()==plan.regions)
	var before = panel._build_data(panel._spec(source,source.key))
	var after = panel._build_data(panel._spec(plan,plan.key))
	assert(before.district_ids==after.district_ids)
	assert(after.index==before.index)
	assert(panel.Simulation.RegionWorld.new().restore(after.frozen))
	assert(not Import.needed(plan))
	var local = source.duplicate(true)
	local.collection = {"generator":{"地块分布":Import.Tiles.Generator.natural_recipe()},
		"partition":{"分区方案":{"regions":160,"generator":{},"partition":Import.Plan.Drawing.P.preset("规则六边形")}}}
	assert(not Lib.save("world","迁移测试",local))
	var ids = {}
	Lib.list_entries("world",ids)
	var upgrade = preload("res://game/world/world_upgrade.gd")
	var old = FileAccess.get_sha256(Lib.ROOT+"world/"+"迁移测试".sha256_text()+".json")
	var report = upgrade.convert(menu)
	assert(FileAccess.get_sha256(Lib.ROOT+"originals/world/"+old+".json")==old,str(report))
	assert("已转换" in report,str(report))
	var new_ids = {}
	var migrated = Lib.list_entries("world",new_ids)["迁移测试"]
	assert(new_ids==ids and not Import.needed(migrated) and migrated.collection.map.size()==2)
	assert(migrated.collection.map["分区方案"].generator.groups.total==160)
	assert(not upgrade.convert(menu))
	var worlds = Lib.list_entries("world")
	for file in DirAccess.get_files_at("res://data/worlds"):
		if not file.ends_with(".json"): continue
		var path = "res://data/worlds/"+file
		var row = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert(not upgrade.Library.Openings.unpack(row.data))
		var result = Import.convert(panel,row.data)
		assert(result.has("data"),file+str(result.get("error")))
		row.data = result.data
		print(file," ",row.data.regions," ",row.data.generator.groups.rows.size())
		var issue = panel.presets.world_problem(row.data)
		assert(not issue,str(issue))
		var title = row.title
		assert(worlds.has(title) and worlds[title].generator.has("groups"))
		var existing = panel._build_data(panel._spec(worlds[title],worlds[title].key))
		assert(panel.Simulation.RegionWorld.new().restore(existing.frozen))
		for seed in worlds[title].get("wonders",{}).get("seeds",{}).values(): assert(existing.index.has(seed.region))
	panel.open("edit",panel.presets.world_plan(plan))
	assert(await _ready_map(),panel.hint.text)
	panel.open_generation()
	var ed = panel.group_editor
	assert(ed.visible and ed.draft.rows and ed._groups_match())
	ed._page(3)
	assert(ed.result_view.canvas.visible)
	await _shot("converted")
	ed.quick.pressed.emit()
	assert(await _ready_map() and panel.sample.district_ids!=before.district_ids)
	assert(not panel.tile_editor.recipe.groups.has("drawing"))
	panel.cancel()
	assert(await _ready_map() and panel.sample.district_ids==before.district_ids)
	print("MAP UPGRADE PASS")
	quit()
