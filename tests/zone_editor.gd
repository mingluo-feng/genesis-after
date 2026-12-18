extends "res://tests/workshop.gd"
const Plan = preload("res://map/group_plan.gd")
const Package = preload("res://game/world/world_package.gd")


func _drag(preview,start,finish):
	var mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = preview.global_position+preview.transform_map*start
	root.push_input(mouse,true)
	var motion = InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = preview.global_position+preview.transform_map*finish
	root.push_input(motion,true)
	mouse = mouse.duplicate()
	mouse.position = motion.position
	mouse.pressed = false
	root.push_input(mouse,true)
	await process_frame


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
	ed._page(1)
	await process_frame
	assert(ed.next.disabled)
	ed._page(0)
	for title in ["平原地块","森林地块","山地地块","近海地块"]:
		var id = Plan.Types.identity(title)
		if panel.world_tiles.has(id): ed._add(panel.world_tiles[id])
	ed.quick.pressed.emit()
	assert(ed.visible and ed.stage==3 and ed.next.disabled)
	menu.back()
	while panel.generating.is_started(): await process_frame
	assert(panel.map_pending and not panel.preview.visible and not panel.sample and panel.section==0)
	panel.watch.pressed.emit()
	for title in ["平原地块","森林地块","山地地块","近海地块"]:
		var id = Plan.Types.identity(title)
		if panel.world_tiles.has(id): ed._add(panel.world_tiles[id])
	ed.next.pressed.emit()
	var zones = ed.zone_editor
	zones.add_zone()
	zones._remove()
	assert(zones.layout.zones.size()==1)
	zones.add_zone()
	zones.add_zone()
	var layout = ed.draft.layout
	var id = ed.draft.rows[0].id
	layout.zones[0].name = "西部平原"
	layout.zones[1].name = "北岛"
	layout.zones[2].name = "东部丘陵"
	layout.zones[1].shape = 1
	layout.zones[2].shape = 4
	zones.numbers[id][0].value = 30
	assert(layout.counts[id][0]==30)
	ed._page(0)
	ed.field_controls.total.value = 160
	assert(ed.quick.disabled and not ed.next.disabled)
	ed._page(1)
	assert(ed.next.disabled and layout.counts[id][0]==30)
	ed.zone_editor.balances[id].pressed.emit()
	assert(not ed.next.disabled)
	ed._page(0)
	ed.field_controls.total.value = 200
	ed._page(1)
	zones = ed.zone_editor
	zones.numbers[id][0].value = 30
	zones.select(2)
	await _shot("layout")
	var frame = zones.allocation.frames[2]
	var pos = frame.poly[0]
	await _drag(zones.preview,pos,pos.lerp(frame.box.get_center(),0.35))
	assert(layout.zones[2].radii[0]<0.9)
	pos = zones.allocation.frames[0].box.get_center()
	await _drag(zones.preview,pos,pos-Vector2(5,5))
	assert(layout.centers and not ed.quick.disabled,ed.message.text)
	await _shot("layout-edited")
	ed.quick.pressed.emit()
	assert(ed.visible and ed.stage==3 and panel.section==0,ed.message.text)
	var ok = await _ready_map()
	assert(ok,str([panel.map_label.text,panel.hint.text,panel.generating.is_alive()]))
	var chart = panel.preview.chart
	assert(not chart.canvas_choice.visible and not chart.at(chart.root_map.position+Vector2(1,1)))
	await _shot("shared")
	assert(ed.result_view.canvas.is_visible_in_tree())
	ed._page(1)
	zones = ed.zone_editor
	assert(zones.layout.counts[id][0]==30 and zones.layout.centers)
	zones._separate(1)
	zones.select(2)
	await _shot("separate-layout")
	ed.tabs[3].pressed.emit()
	assert(not ed.result_view.canvas.visible and ed.next.text.begins_with("重新生成"))
	ed.next.pressed.emit()
	ok = await _ready_map()
	assert(ok,str([panel.map_label.text,panel.hint.text]))
	assert(chart.canvas_choice.visible and chart.canvas_choice.item_count==3)
	var state = panel.sample.frozen.duplicate(true)
	for i in 3:
		chart.canvas_choice.item_selected.emit(i)
		await _shot("canvas-%d" % i)
		for t in panel.sample.cells:
			var cell = panel.sample.cells[t]
			var p = chart.root_map.position+cell.center*chart.root_map.scale
			assert(chart.at(p)==(cell.id if cell.zone_id==layout.zones[i].id else 0))
	assert(state==panel.sample.frozen)
	ed.next.pressed.emit()
	assert(not ed.visible and panel.section==0 and panel.preview.get_parent()==panel)
	assert(not Package.export_world("user://zones.world",panel))
	var checked = Package.read("user://zones.world",panel)
	assert(checked.has("data"),str(checked.get("error")))
	print("ZONE EDITOR PASS")
	quit()
