extends "res://tests/workshop.gd"
const Plan = preload("res://map/group_plan.gd")
const Package = preload("res://game/world/world_package.gd")


func _wait_trial(page):
	for i in 900:
		await process_frame
		if not page.worker.is_started() and page.timer.is_stopped(): return
	assert(false,"试排超时")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	_add_natural_tiles()
	var ed = panel.group_editor
	panel.watch.pressed.emit()
	for title in ["平原地块","森林地块","山地地块","近海地块"]:
		ed._add(panel.world_tiles[Plan.Types.identity(title)])
	ed.field_controls.total.value = 80
	ed._page(1)
	ed._page(2)
	var page = ed.distribution_editor
	page.add_rule()
	page._set_mode("左侧")
	page.selected.name = "平原偏西"
	page._trial()
	await _wait_trial(page)
	assert(page.diagram.space.checks.score>60)
	await _shot("rules")
	page._store()
	assert(panel.collection.distribution.has("平原偏西"))
	page.export_mode = true
	page._transfer("user://rule.json")
	page.export_mode = false
	page._transfer("user://rule.json")
	assert(ed.draft.distribution.size()==2)
	page._remove()
	page._copy()
	page._set_mode("涂抹范围")
	assert(ed.next.disabled)
	var input = InputEventMouseButton.new()
	input.position = page.diagram.size/2
	input.button_index = MOUSE_BUTTON_LEFT
	input.button_mask = MOUSE_BUTTON_MASK_LEFT
	input.pressed = true
	page.diagram._gui_input(input)
	input.pressed = false
	page.diagram._gui_input(input)
	assert(page.selected.paint.size()==1 and not ed.next.disabled)
	page._remove()
	page._source(2)
	page.add_rule()
	page._set_mode("靠近")
	page.selected.targets = ["g/"+ed.draft.rows[0].id]
	page.selected.name = "森林靠近平原"
	page._detail()
	page._changed()
	page._trial()
	await _wait_trial(page)
	await _shot("near")
	var pixels = page.diagram.space.ids
	ed._page(3)
	ed.next.pressed.emit()
	assert(await _ready_map(),panel.hint.text)
	assert(panel.sample.district_ids==pixels)
	await _shot("checks")
	var result = ed.result_view.inspection
	assert(result.current.audit.checks.rows.size()==2)
	result._highlight(result.current.audit.checks.rows[0])
	assert(result.diagram.visible and result.diagram.focused)
	await _shot("locate")
	result._mode(4)
	result.toggle_full()
	await _shot("graph")
	menu.back()
	assert(ed.visible and not result.fullscreen)
	result._mode(0)
	var first = ed.records[0]
	var old_name = ed.draft.rows[0].name
	ed.draft.rows[0].name = "调整分组名称"
	assert(first.slots.all(func(item):return item.row.name!="调整分组名称"))
	ed.draft.rows[0].name = old_name
	ed.seed_field.text_changed.emit("待生成的新种子")
	assert(not result.current)
	result._compare(first)
	assert(result.comparison.visible and ed.seed_text=="待生成的新种子" and not panel.generating.is_started())
	ed.seed_field.text_changed.emit(first.key)
	assert(result.current and not result.comparison.visible)
	ed.quick.pressed.emit()
	assert(await _ready_map())
	assert(ed.records.size()==2)
	result._tab(2)
	result._compare(first)
	await _shot("history")
	result._favorite(first)
	assert(first.has("favorite"))
	result._restore(first)
	assert(await _ready_map() and panel.sample.district_ids==pixels)
	ed._page(2)
	ed.draft.distribution[0].hard=true
	ed.draft.distribution[0].threshold=100
	ed.quick.pressed.emit()
	while panel.generating.is_started(): await process_frame
	assert(not panel.map_ready and ed.result_view.inspection.failed)
	assert(ed.result_view.inspection.diagram.visible)
	assert(not ed.next.text.begins_with("应用"))
	await _shot("failed")
	ed.result_view.inspection._restore(first)
	assert(await _ready_map())
	ed.next.pressed.emit()
	assert(not ed.visible and panel.sample.district_ids==pixels)
	assert(not Package.export_world("user://rules.world",panel))
	var loaded = Package.read("user://rules.world",panel)
	assert(loaded.has("data"),str(loaded.get("error")))
	assert(loaded.data.collection.distribution.has("平原偏西"))
	assert(loaded.data.collection.map.has(first.favorite))
	var rebuilt = panel._build_data(panel._spec(loaded.data,loaded.data.key))
	assert(rebuilt.district_ids==pixels and rebuilt.partition_space.checks.rows.size()==2)
	panel.desk.buttons["世界内容库"].pressed.emit()
	menu.contents.select("map")
	menu.contents.list.select(menu.contents.entries.find_custom(func(row):return row.part=="distribution"))
	menu.contents.action.pressed.emit()
	assert(ed.stage==2 and ed.visible and ed.draft.distribution.size()==3)
	menu.back()
	assert(not ed.visible and panel.tile_editor.recipe.groups.distribution.size()==2)
	assert(panel.sample.district_ids==pixels)
	print("DISTRIBUTION EDITOR PASS")
	quit()
