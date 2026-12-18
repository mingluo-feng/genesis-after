extends SceneTree

const Lab = preload("res://labs/map/lab.tscn")
var lab


func _initialize():
	call_deferred("_run")


func _shot(tag):
	await process_frame
	await RenderingServer.frame_post_draw
	var path = "user://"+tag+".png"
	assert(root.get_texture().get_image().save_png(path) == OK)
	print(ProjectSettings.globalize_path(path))


func _run():
	lab = Lab.instantiate()
	root.add_child(lab)
	while lab.busy:
		await process_frame
	var chart = lab.chart
	assert(not chart.show_nations)
	assert(chart.world.capitals.size() == mini(chart.roster_size,160))
	var data = chart.world
	var ids = data.ids.duplicate()
	assert(chart.world.regions.size()-1 == 160 and lab.count.max_value == 240)
	await _shot("atlas")
	var names = chart.landmarks.features.duplicate(true)
	assert(chart.show_landmarks and chart.landmarks.visible_names.size() >= 4)
	await _click(lab.landmark_toggle.get_global_rect().get_center())
	assert(not chart.show_landmarks)
	await _click(lab.landmark_toggle.get_global_rect().get_center())
	assert(chart.show_landmarks)
	var nature = lab.nature
	assert(nature.visible and nature.frame.state.year == 1)
	var first = nature.frame.duplicate(true)
	chart.select(data.index["金丘"])
	assert("霜丘" in lab.details.text and "金湾" in lab.details.text)
	for k in range(1,6):
		nature.layer.select(k)
		nature.layer.item_selected.emit(k)
		assert(chart.shader.get_shader_parameter("show_tiles") and nature.frame == first)
	nature.layer.select(1)
	nature.layer.item_selected.emit(1)
	nature.rain.value = 50
	await _click(nature.steps[1].get_global_rect().get_center())
	while nature.remaining:
		await process_frame
	assert(nature.frame.state.year == 11 and chart.world == data and chart.selected == data.index["金丘"])
	assert(nature.frame.local["金丘"].rain_percent == 50 and data.ids == ids)
	await _shot("tile-rain")
	await _click(nature.steps[2].get_global_rect().get_center())
	while nature.remaining:
		await process_frame
	assert(nature.frame.state.year == 111 and nature.frame.world.rain > 0)
	await _click(lab.tab_demo.get_global_rect().get_center())
	assert(not nature.visible and not chart.shader.get_shader_parameter("show_tiles"))
	await _click(lab.tab_nature.get_global_rect().get_center())
	assert(nature.visible and nature.frame.state.year == 111)
	await _click(nature.restart.get_global_rect().get_center())
	assert(nature.frame == first)
	nature.layer.select(0)
	nature.layer.item_selected.emit(0)
	chart.select(0)
	lab._tab(false)
	var crop = lab.map_image()
	assert(absf(float(crop.get_width())/crop.get_height()-1.6) < 0.01)
	assert(crop.save_png("user://map-export.png") == OK)
	lab.nation_count.value = 8
	assert(chart.world.capitals.size() == 8 and lab.counters.size() == 8)
	var capital = chart.world.capitals[0]
	var pos = chart.root_map.position+chart.root_map.scale*chart.world.regions[capital].center
	assert(chart.at(pos) == capital)
	await _click(lab.mask_toggle.get_global_rect().get_center())
	assert(chart.show_nations and lab.opacity.editable)
	assert(chart.annotation.visible)
	await _shot("overlay")
	var claims = chart.owners.duplicate()
	lab.opacity.value = 0
	assert(chart.shader.get_shader_parameter("tint_strength") == 0.0)
	lab.opacity.value = 55
	assert(chart.world == data and chart.owners == claims and chart.landmarks.features == names)
	chart.zoom_at(pos,2.5)
	assert(chart.at(pos) == capital and chart.show_nations)
	await _shot("zoom")
	await _click(chart.global_position+pos)
	assert(chart.selected == capital)
	await _shot("regions")
	await _click(lab.mask_toggle.get_global_rect().get_center())
	assert(not chart.show_nations and chart.selected == capital)
	assert(chart.zoom == 2.5 and chart.at(pos) == capital and not chart.show_nations)
	await _click(chart.global_position+pos)
	assert(chart.selected == 0)
	lab.expansion.value = 0
	assert(not chart.show_nations and chart.owners.size() == 8)
	for n in [0,1,60,3]:
		lab.nation_count.value = n
		assert(chart.owners.size() == n and lab.counters.size() == n)
	assert(chart.world.ids == ids)
	lab.expansion.value = 100
	assert(chart.owners.size() == chart.world.claims.size())
	lab.sea.value = 9
	lab.seed_field.text = "烟波"
	lab.make_button.pressed.emit()
	while lab.busy:
		await process_frame
	assert(chart.landmarks.features != names)
	assert(chart.world.key == "烟波" and chart.selected == 0)
	assert(nature.frame.state.seed == "烟波" and nature.frame.state.year == 1)
	assert(not chart.show_nations and chart.world.capitals.size() == 3)
	await _shot("terrain")
	print("MAP LAB UI PASS")
	quit()


func _click(pos):
	for down in [true,false]:
		var click = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = pos
		click.pressed = down
		root.push_input(click,true)
	await process_frame
