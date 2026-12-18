extends "res://tests/workshop.gd"
const Plan = preload("res://map/group_plan.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Package = preload("res://game/world/world_package.gd")


func _click_group_control(control):
	for frame in 3: await process_frame
	await _click_point(control.get_global_rect().get_center())


func _click_point(pos):
	var motion = InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion,true)
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)
	await process_frame


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	var ed = panel.group_editor
	panel.watch.pressed.emit()
	assert(ed.visible and ed.next.disabled and not panel.sample)
	await _shot("groups-empty")
	ed._new_tile()
	assert(menu.tile_studio.is_visible_in_tree())
	menu.back()
	assert(ed.visible and ed.draft.rows.is_empty())
	var natural = Plan.Types.natural()
	var first = natural.front()
	if not Library.list_entries("tile").has(first.name):
		assert(not Library.save("tile",first.name,first))
	ed._import_tiles()
	var picker = menu.pick_stack.back()
	assert(picker.visible)
	var pick_index = picker._find(first.name)
	picker.list.select(pick_index)
	picker._select(pick_index)
	picker._apply()
	assert(not picker.visible and panel.world_tiles.has(first.id))
	assert(not panel.WorldTiles.add_many(panel,natural.slice(1)))
	ed._catalog()
	assert(ed.catalog.get_child_count()==panel.world_tiles.size())
	var tiles = panel.world_tiles
	var forest = tiles[Plan.Types.identity("森林地块")]
	var ocean = tiles[Plan.Types.identity("近海地块")]
	var plain = tiles[Plan.Types.identity("平原地块")]
	await _click_group_control(ed.catalog.get_child(tiles.keys().find(forest.id)).get_child(1))
	assert(ed.selected.tile==forest.id)
	await _click_group_control(ed.table.get_child(1).get_child(-1))
	assert(ed.context.visible)
	ed.context.hide()
	ed.context.id_pressed.emit(0)
	assert(ed.draft.rows[1].id!=ed.draft.rows[0].id)
	ed._add(ocean)
	ed._add(plain)
	var groups = ed.draft.rows
	var sea_group = groups[2].id
	groups[0].name = "原始森林"
	groups[1].name = "零散树林"
	ed._shape(groups[1],2)
	ed._select(groups[2])
	ed.field_controls.limits.pressed.emit()
	assert(ed.field_controls.minimum.is_visible_in_tree())
	ed.field_controls.limits.pressed.emit()
	ed.field_controls.mode.item_selected.emit(1)
	ed.field_controls.count.value = 10
	ed.field_controls.area_mode.item_selected.emit(1)
	ed.field_controls.share.value = 60
	ed._shape(groups[2],4)
	ed.field_controls.share.value = 100
	assert(ed.quick.disabled and ed.next.disabled)
	ed.field_controls.share.value = 60
	assert(ed.result.counts[groups[2].id]==10)
	assert(ed.result.areas[groups[2].id]==6000)
	await _shot("groups")
	ed._context_action(1)
	assert(not ed.result.counts.has(groups[2].id))
	ed._context_action(1)
	ed._ask_save()
	ed.save_name.text = "群岛"
	ed.save_dialog.hide()
	ed.save_dialog.confirmed.emit()
	ed._context_action(2)
	ed._load_saved(1)
	assert(ed.draft.rows.size()==4)
	for i in [1,2,3]:
		ed.next.pressed.emit()
		assert(ed.stage==i and not panel.sample)
	await _shot("groups-review")
	ed.next.pressed.emit()
	assert(ed.visible and ed.stage==3 and panel.section==0,ed.message.text)
	var ready = await _ready_map()
	assert(ready,str([panel.hint.text,panel.map_label.text,panel.generating.is_alive(),panel.sample_spec==panel.current_spec(),panel.map_pending]))
	assert(panel.sample.cells.size()==200 and panel.preview.visible)
	var sum = 0.0
	var waters = 0
	for cell in panel.sample.cells.values():
		sum+=cell.world_area
		if cell.group_id==sea_group: waters+=cell.area
	assert(is_equal_approx(sum,10000) and waters==86400)
	var frozen = panel.sample.frozen.duplicate(true)
	assert(ed.result_view.canvas.is_visible_in_tree() and ed.next.text.begins_with("应用"))
	assert(panel.preview.get_parent()==ed.result_view.canvas)
	for frame in 4: await process_frame
	var chart = panel.preview.chart
	var pt = chart.root_map.to_global(panel.sample.cells["区001"].center)
	await _click_point(pt)
	assert(panel.tile_editor.region=="区001")
	assert("平方公里" in panel.tile_editor.place.text)
	await _shot("groups-map")
	await _click_group_control(panel.tile_editor.search)
	assert(panel.tile_editor.dropdown.is_visible_in_tree())
	panel.tile_editor._select_result(0)
	assert(chart.zoom>1)
	chart.reset()
	await _click_group_control(ed.tabs[1])
	assert(ed.stage==1 and panel.preview.get_parent()==panel)
	await _click_group_control(ed.tabs[3])
	assert(ed.result_view.canvas.is_visible_in_tree() and panel.sample.frozen==frozen)
	await _click_group_control(ed.next)
	assert(not ed.visible and panel.section==0 and not panel.map_pending and panel.preview.get_parent()==panel)
	await _shot("applied")
	_save("map","三种地块")
	for part in ["","map"]:
		panel.desk.buttons["世界内容库"].pressed.emit()
		menu.contents.select("map")
		var i = menu.contents.entries.find_custom(func(row):return row.part==part)
		assert(i>=0)
		menu.contents.list.select(i)
		menu.contents.action.pressed.emit()
		assert(ed.visible and ed.stage==3 and panel.section==0)
		assert(await _ready_map() and ed.result_view.canvas.visible)
		menu.back()
		assert(not ed.visible and panel.section==0 and await _ready_map())
	assert(not Package.export_world("user://groups.world",panel))
	var check = Package.read("user://groups.world",panel)
	assert(check.has("data"),str(check.get("error")))
	_save("world","分组世界")
	var saved = Library.list_entries("world")["分组世界"]
	assert(not panel.presets.world_problem(saved))
	panel.open("edit",panel.presets.world_plan(saved))
	assert(await _ready_map() and panel.sample.frozen==frozen)
	panel.desk.buttons["地图生成"].pressed.emit()
	assert(ed.visible and ed.draft.rows.size()==4)
	ed.inspect_map.pressed.emit()
	assert(ed.stage==3 and ed.result_view.canvas.visible)
	ed.seed_field.text = "试换种子"
	ed.seed_field.text_changed.emit(ed.seed_field.text)
	assert(not ed.result_view.canvas.visible and ed.next.text.begins_with("重新生成"))
	ed.next.pressed.emit()
	assert(ed.next.disabled and ed.visible and ed.stage==3)
	assert(await _ready_map() and panel.sample.key=="试换种子")
	ed.quick.pressed.emit()
	assert(await _ready_map() and panel.sample.key!="试换种子" and ed.stage==3)
	ed._page(0)
	ed._context_action(2)
	menu.back()
	assert(not ed.visible and panel.tile_editor.recipe.groups.rows.size()==4)
	assert(await _ready_map() and panel.sample.frozen==frozen)
	panel.desk.buttons["世界内容库"].pressed.emit()
	menu.contents.select("map")
	menu.contents.list.select(menu.contents.entries.find_custom(func(row):return row.part=="groups"))
	menu.contents.action.pressed.emit()
	assert(ed.visible and ed.draft.rows.size()==4)
	ed.field_controls.total.value = 73
	ed.quick.pressed.emit()
	assert(await _ready_map() and panel.sample.cells.size()==73)
	assert(ed.visible and ed.stage==3 and ed.result_view.canvas.visible)
	assert(not Package.export_world("user://odd.world",panel))
	assert(Package.read("user://odd.world",panel).has("data"))
	panel.cancel()
	assert(await _ready_map() and panel.sample.frozen==frozen)
	print("GROUP EDITOR PASS")
	quit()
