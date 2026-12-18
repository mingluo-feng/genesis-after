extends "res://tests/workshop.gd"
const W = preload("res://game/world/works.gd")
var shelf


func _wait_for_map(view):
	var deadline = Time.get_ticks_msec()+15000
	while view.is_processing() and Time.get_ticks_msec()<deadline:
		await process_frame
	assert(view.chart.is_visible_in_tree() and view.chart.world,view.caption.text)
	return view.chart.world


func _kind(kind):
	var i = W.CATEGORIES["地图库"].keys().find(kind)
	shelf.subtype.select(i)
	shelf.subtype.item_selected.emit(i)


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.open_workshop()
	shelf = menu.shelf
	shelf.open("地图库")
	var view = shelf.map_preview
	var complete = await _wait_for_map(view)
	assert(shelf.selected_name=="无名之地" and not view.chart.show_districts)
	assert(complete.frozen.biomes==shelf.original.fixed_map.biomes)
	assert(not shelf.original.has("surface"))
	await _shot("complete")
	_kind("space")
	var space = await _wait_for_map(view)
	assert(complete.district_ids==space.district_ids and view.chart.show_districts)
	assert(JSON.parse_string(JSON.stringify(space.space_copy(),"",false,true))==shelf.original.fixed_map)
	await _shot("space")
	shelf.map_toggle.pressed.emit()
	assert(shelf.preview.visible and not view.visible)
	shelf.toggle.pressed.emit()
	assert(shelf.source.visible and not view.visible)
	shelf.toggle.pressed.emit()
	_kind("partition_plan")
	var plan = shelf._parse()
	plan.outline = [[0.2,0.2],[0.8,0.2],[0.5,0.9]]
	shelf._present("",plan)
	var outline = await _wait_for_map(view)
	assert(outline.district_ids[0]==0 and outline.district_ids.has(1))
	await _shot("outline")
	_kind("fill")
	assert(shelf.unsaved.visible)
	shelf.unsaved.custom_action.emit("discard")
	var example = await _wait_for_map(view)
	assert(example.frozen.biomes.sites and view.summary.contains("示例母图"),str([example.frozen.biomes.sites.size(),view.summary,shelf.kind,shelf.unsaved.visible]))
	await _shot("fill")
	_kind("partition_plan")
	await process_frame
	await process_frame
	_kind("complete")
	var latest = await _wait_for_map(view)
	assert(latest.frozen.biomes==complete.frozen.biomes)
	shelf.works["损坏"] = {}
	shelf._select(shelf.list.add_item("损坏"))
	assert(shelf.source.visible and not view.visible)
	shelf.close()
	menu.contents.open("base")
	var sample = await _wait_for_map(menu.contents.map_preview)
	assert(sample.key==menu.contents.heading.text)
	await _shot("base")
	menu.contents.hide()
	panel.open("create",panel.presets.world_plan(W.L.list_entries("world")["无名之地"]))
	assert(await _ready_map())
	var before = panel.frozen_draft()
	var pixels = panel.sample.district_ids.duplicate()
	shelf.open("地图库",panel)
	_kind("fill")
	var filled = await _wait_for_map(view)
	assert(view.summary.contains("当前母图") and filled.district_ids==pixels)
	assert(panel.frozen_draft()==before and panel.sample.district_ids==pixels)
	await _shot("refill")
	shelf.open("种族库")
	assert(not view.visible and shelf.preview.visible and not shelf.map_toggle.visible)
	shelf.close()
	menu.contents.open("map",panel)
	var current = await _wait_for_map(menu.contents.map_preview)
	assert(current.district_ids==pixels and panel.frozen_draft()==before)
	print("WORKSHOP MAP PREVIEW PASS")
	quit()
