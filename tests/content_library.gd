extends "res://tests/workshop.gd"
## 同一份世界经创作、试验、正式开局、分支和重新分享，未启用内容也应完整。
const Library = preload("res://game/world/workshop_library.gd")
const Package = preload("res://game/world/world_package.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const Fields = preload("res://game/editors/species/species_catalog.gd")


func _run():
	if Library.list_entries("world") or Library.list_entries("species") or Records.slots():
		push_error("请在空白隔离目录运行")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var gallery = menu.worlds
	menu.worlds_button.pressed.emit()
	gallery.create_button.pressed.emit()
	await _generate_default_map()
	assert(await _ready_map())
	var draft = panel.frozen_draft()
	assert(draft.bundled.is_empty() and Fields.new(draft).entries.is_empty())
	draft.bundled = menu.defaults.duplicate(true)
	var partial = draft.duplicate(true)
	partial.bundled.originium = menu.Packs.with_entities().originium
	partial.roster = ["originium"]
	panel._fill(partial)
	assert(await _ready_map() and panel.trial_button.disabled and not panel.transfer.export_button.disabled)
	var export_issue = Package.export_world("user://partial.world",panel)
	assert(not export_issue,str(export_issue))
	var unfinished = Package.read("user://partial.world",panel)
	assert(unfinished.has("data") and not unfinished.ready and unfinished.data.roster==partial.roster,str(unfinished.get("error")))
	var private = {"name":"远客","description":"星野","traits":[]}
	var folk = Library.WorldSpecies.put(draft,"",private).id
	var nation = panel.Packs.builtin("tuomatou").duplicate(true)
	nation.id = panel.Packs.new_id()
	nation.name = "星城"
	var sid = Library.Species.key(private)
	nation.species_profiles = {sid:private}
	nation.population_mix = {sid:10000}
	draft.bundled[nation.id] = nation
	var unused = Types.examples().front().duplicate(true)
	unused.attributes["星砂"] = 93
	draft.world_tiles = {unused.id:unused}
	var tile = Types.tidal_example()
	draft.generator = {"version":1,"seed":1,"choices":{tile.id:panel.tile_editor.Generator.defaults(tile)},"types":{tile.id:tile}}
	draft.roster = [nation.id]
	draft.collection.opening["默认开局"].roster = draft.roster.duplicate()
	draft.resource_links = {"魔力":{"source":"灵气","ratio":.8}}
	draft.resource_mode = "seed"
	draft.auto_policy = panel.Simulation.Automatic.defaults().duplicate(true)
	draft.auto_policy.stress = 66
	draft.view_layers = panel.layers.Views.defaults()
	draft.view_layers.places = not draft.view_layers.places
	panel._fill(draft)
	assert(await _ready_map() and not panel.trial_button.disabled,panel.hint.text)
	assert(Fields.new(panel.frozen_draft()).entries.has("星砂"))
	_save("map","星河图")
	assert(not panel.collection.has("rules") and not panel.collection.map["星河图"].has("resource_links"))
	assert(panel.collection.map["星河图"].generator.types.has(tile.id))
	await _shot("complete-world")
	panel.watch.pressed.emit()
	panel.presets.name_field.text = "星河"
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	assert(gallery.selected=="星河")
	assert(not Fields.new(panel.defaults).entries.has("星砂"))
	var original = gallery.worlds["星河"].duplicate(true)
	assert(original.resource_links==draft.resource_links)
	var old_plan = original.duplicate(true)
	old_plan.erase("bundled")
	old_plan.erase("world_species")
	old_plan.roster = ["tuomatou","不存在的国家"]
	assert(Library.save("world","无定义名单",old_plan))
	var cid = menu.catalog.initial.front()
	assert(original.bundled.has(cid) and not original.roster.has(cid))
	menu.races.erase(cid)
	menu.new_game.pressed.emit()
	assert(await _ready_map() and panel.checks.has(cid) and not panel.checks[cid].button_pressed)
	panel.watch.pressed.emit()
	assert(screen.sim.order==[nation.id],panel.hint.text)
	var slot = Records.store(screen.sim)
	var restored = Records.restore(slot)
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(screen.sim))
	assert(Records.branch(restored,0).creation.data.world_tiles.has(unused.id))
	var copies = screen.saved_collection
	copies.from_save(Records.read_slot(slot))
	assert(copies.entries.any(func(e):return e.kind=="tile" and e.value.id==unused.id))
	assert(not copies.entries.any(func(e):return e.kind in ["country","species"]))
	copies._export("user://full.world")
	copies.hide()
	var imported = Package.read("user://full.world",panel)
	assert(imported.has("data"),str(imported.get("error")))
	var data = imported.data
	assert(data.world_species[folk].profile==private and data.bundled.has(cid) and data.roster==[nation.id])
	assert(data.world_tiles.has(unused.id) and data.view_layers==draft.view_layers and data.auto_policy.stress==66)
	screen._home()
	menu.workshop_button.pressed.emit()
	assert(not menu.tools.has("世界预设"))
	menu.tools["我的世界"].pressed.emit()
	gallery.existing_button.pressed.emit()
	assert(await _ready_map() and panel.world_id and panel.world_species.has(folk))
	panel.stock.ore = 35
	panel.desk.buttons["试跑三年"].pressed.emit()
	assert(panel.presets.trial_report.visible and Library.list_entries("world")["星河"]==original)
	panel.presets.trial_report.hide()
	var contents = menu.contents
	panel.desk.buttons["世界内容库"].pressed.emit()
	assert(not contents.sections.has("rules"))
	contents.sections.map.pressed.emit()
	contents.filter.text = "星河"
	contents.filter.text_changed.emit("星河")
	assert(contents.list.item_count==1)
	var deadline = Time.get_ticks_msec()+15000
	while contents.map_preview.is_processing() and Time.get_ticks_msec()<deadline: await process_frame
	assert(contents.map_preview.chart.is_visible_in_tree(),contents.map_preview.caption.text)
	assert(contents.map_preview.chart.world.key==panel.collection.map["星河图"].key)
	await _shot("content-library-map")
	contents.action.pressed.emit()
	assert(await _ready_map())
	assert(panel.tile_editor.recipe.types.has(tile.id) and panel.auto_policy.stress==66)
	menu.back()
	menu.back()
	assert(Library.save("species","星民",private.merged({"name":"星民"},true)))
	# 潮光藻已随工坊安装，另存自建地块并通过名称定位，不依赖素材的排列顺序。
	var custom = tile.duplicate(true)
	custom.name = "星河潮光藻"
	custom.id = Types.identity(custom.name)
	custom.features = [Types.Features.upgraded(Types.Features.examples()[1])]
	assert(not Library.save("tile",custom.name,custom))
	assert(not Library.save("surface_feature","星河雨苔",custom.features[0]))
	for kind in ["tile","surface_feature"]:
		contents.open(kind)
		assert(not contents.sections.has("species") and not contents.sections.has("rules"))
		contents.sections[kind].pressed.emit()
		if kind in ["tile","surface_feature"]:
			contents.filter.text = "星河"
			contents.filter.text_changed.emit("星河")
			assert(contents.list.item_count==1)
		assert(contents.list.item_count,kind)
		contents.action.pressed.emit()
		assert(not contents.visible)
		match kind:
			"tile":
				assert(menu.tile_studio.title.text==custom.name)
				assert(menu.tile_studio.features.items.front().id=="moss")
				menu.back()
			"surface_feature":
				assert(menu.tile_studio.features.visible and menu.tile_studio.features.items.front().id=="moss")
				menu.back()
				assert(menu.tile_studio.discard.visible)
				menu.tile_studio.discard.hide()
				menu.tile_studio.discard.confirmed.emit()
		menu.back()
		assert(menu.workshop.visible,kind)
	menu.tools["基础地块库"].pressed.emit()
	assert(menu.shelf.visible and menu.shelf.kind=="tile")
	menu.shelf.samples.pressed.emit()
	contents.open("surface_feature")
	contents.create.pressed.emit()
	assert(menu.tile_studio.features.is_visible_in_tree() and menu.tile_studio.features.save_dialog.visible)
	menu.tile_studio.features.save_dialog.hide()
	menu.back()
	assert(Library.list_entries("world")["星河"]==original)
	print("CONTENT LIBRARY PASS")
	quit()
