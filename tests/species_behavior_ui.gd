extends SceneTree
const Lab = preload("res://labs/map/lab.tscn")


func _initialize():
	call_deferred("_run")


func _shot(title):
	await process_frame
	await RenderingServer.frame_post_draw
	var error = root.get_texture().get_image().save_png("user://"+title+".png")
	assert(error == OK)


func _run():
	var lab = Lab.instantiate()
	root.add_child(lab)
	while lab.busy: await process_frame
	var map = lab.chart.world
	var nature = lab.nature.frame.duplicate(true)
	lab.mask_toggle.button_pressed = true
	lab.tab_behavior.pressed.emit()
	var pane = lab.behavior
	assert(pane.visible and not lab.chart.show_nations and not pane.model.totals().active)
	assert(pane.overlay.visible and pane.overlay.marked_count == 1 and pane.layer.item_count == 2)
	assert(pane.overlay.material.get_shader_parameter("crystal"))
	assert(pane.model.day == 0 and pane.origin == "月渡")
	var mask = pane.overlay.texture.get_image()
	var origin_id = map.index[pane.origin]
	for i in map.ids.size():
		assert((mask.get_pixel(i%map.W,i/map.W).r > 0) == (map.ids[i] == origin_id))
	await _shot("opening")
	for i in 2: pane.buttons[2].pressed.emit()
	pane.buttons[1].pressed.emit()
	assert(pane.model.day == 21 and pane.model.totals().inside == 45 and not pane.model.totals().active and not pane.model.births)
	var initial = pane.model.sites.duplicate(true)
	var ids = map.ids.duplicate()
	pane.layer.select(1)
	pane.layer.item_selected.emit(1)
	assert(not pane.overlay.material.get_shader_parameter("crystal"))
	assert(pane.overlay.visible and pane.overlay.marked_count==1+pane.terrain[pane.origin].near.size())
	await _shot("first")
	lab.chart.zoom_at(lab.chart.size*0.5,2)
	lab.chart.center_region(map.index[pane.origin])
	await _shot("zoom")
	pane.layer.select(0)
	pane.layer.item_selected.emit(0)
	await _shot("mineral")
	lab.chart.zoom_at(lab.chart.size*0.5,2.5)
	await _shot("facets")
	lab.chart.reset()
	pane.toggle.button_pressed = false
	assert(not pane.overlay.visible and pane.layer.disabled)
	await _shot("hidden")
	pane.toggle.button_pressed = true
	assert(pane.overlay.visible and pane.model.sites == initial and map.ids == ids)
	pane.toggle.button_pressed = false
	pane.advance(6)
	assert(not pane.overlay.visible)
	pane.layer.select(0)
	pane.toggle.button_pressed = true
	assert(pane.overlay.marked_count == 1 and pane.model.day == 27)
	await _shot("distribution")
	var state = pane.model.totals()
	lab.chart.select(map.index["金丘"])
	assert(pane.focus == "金丘" and pane.model.day == 27 and pane.model.totals() == state)
	lab.tab_nature.pressed.emit()
	assert(lab.nature.visible and lab.chart.show_nations and lab.nature.frame == nature and not pane.overlay.visible)
	lab.tab_behavior.pressed.emit()
	assert(pane.model.totals() == state and pane.model.day == 27 and map == lab.chart.world and pane.overlay.visible)
	pane.amount.value = 0
	pane.buttons[0].pressed.emit()
	assert(pane.origin == "金丘" and pane.model.day == 0 and not pane.model.totals().present)
	assert(not pane.overlay.marked_count)
	pane.picker.select(1)
	pane.picker.item_selected.emit(1)
	for i in 3: pane.buttons[3].pressed.emit()
	assert(pane.model.births.size() and pane.model.rules.profile.name == "霜眠" and pane.layer.item_count == 3)
	await _shot("frost")
	assert(not pane.overlay.material.get_shader_parameter("crystal"))
	lab.count.value = 40
	lab._generate()
	while lab.busy: await process_frame
	assert(pane.model.day == 0 and lab.chart.world != map and lab.chart.world.index.size() == 40)
	print("SPECIES BEHAVIOR UI PASS")
	quit()
