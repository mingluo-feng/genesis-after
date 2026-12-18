extends SceneTree

const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
var screen


func _initialize():
	call_deferred("_run")


func _shot(tag):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+tag+".png") == OK)


func _click(pos):
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = pos
		root.push_input(event,true)
	await process_frame


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	var menu = screen.menu
	var settings = menu.settings
	await _shot("region-menu")
	await _click(menu.worlds_button.get_global_rect().get_center())
	await _click(menu.new_game.get_global_rect().get_center())
	# 动态修改海平面和地区数使用可重新生成的地图。
	var classic = settings.defaults.merged({"bundled":menu.defaults})
	settings.open("play",classic)
	preload("res://tests/roster.gd").select_settled(settings)
	assert(settings.visible and settings.layers.visible)
	while settings.watch.disabled:
		await process_frame
	assert(settings.preview.sim.geography and settings.preview.sim.history.is_empty())
	assert(settings.preview.chart.owners.size() == menu.catalog.initial.size())
	await _shot("region-settings")
	settings.sea.value = 7
	settings.hills.value = 47
	settings.region_count.value = 80
	assert(settings.watch.disabled)
	while settings.watch.disabled:
		await process_frame
	assert(settings.preview.sim.capacity == 80)
	settings.checks[menu.catalog.initial.back()].button_pressed = false
	settings.layers.set_view(true,72)
	var seats = settings.preview.frame.owners.duplicate()
	var data = settings.preview.sim.geography
	await _shot("region-borders")
	settings.watch.pressed.emit()
	await process_frame
	var world = screen.sim
	var map = screen.map
	assert(world.geography == data and world.owners == seats)
	assert(screen.terrain_tools.visible and map.strength == 72)
	assert(map.chart.owners.size() == seats.size())
	for i in 12:
		screen._step()
	var saved = Records.fingerprint(world)
	screen.terrain_tools.set_view(true,75)
	await _shot("region-live")
	screen.sector_button.pressed.emit()
	assert(not screen.sectors.totals.text.contains("闲置 -0"))
	await _shot("region-industries")
	var dock = screen.game_view.dock
	screen.book_button.pressed.emit()
	await _shot("region-book")
	assert(dock.mode == "book" and not screen.book.visible and dock.reader.banner.texture == screen.menu.pack_picture(world.races[screen.focus]))
	assert(map.get_global_rect().end.x <= dock.global_position.x)
	var bar = dock.reader.narrative.get_v_scroll_bar()
	bar.value = (bar.max_value-bar.page)*.5
	var reading = bar.value
	dock.expand.pressed.emit()
	await _shot("region-details")
	assert(screen.book.visible and screen.book.title.text == dock.reader.heading.text)
	screen.book.back()
	await process_frame
	assert(not screen.book.visible and dock.reader.visible)
	assert(absf(bar.value-reading) <= 2)
	var width = dock.size.x
	dock.requested_width = width+120
	dock._layout()
	await process_frame
	assert(dock.size.x > width and map.size.x >= 930)
	dock.collapse.pressed.emit()
	screen.slider.value = 4
	await _shot("region-history")
	screen.slider.value = 0
	assert(map.chart.owners.size() == seats.size())
	screen.terrain_tools.mask_toggle.button_pressed = false
	assert(not map.chart.show_nations)
	screen.terrain_tools.mask_toggle.button_pressed = true
	assert(Records.fingerprint(world) == saved)
	screen.branch_button.pressed.emit()
	screen.branch_prompt.get_ok_button().pressed.emit()
	assert(screen.sim != world and screen.sim.commands.size() == 1 and Records.fingerprint(world) == saved)
	var fork = screen.sim
	var target = fork.land.keys().filter(func(t): return not fork.owners.has(t))[0]
	var point = map.chart.root_map.position + map.chart.root_map.scale*data.regions[data.index[target]].center
	assert(map.region_at(point) == target)
	await _click(map.global_position+point)
	assert(screen.selected == target)
	assert(fork.history == world.history.slice(0,1) and not fork.owners.has(target))
	map.zoom_at(point,1.5)
	map.center(target)
	await _shot("region-detail")
	screen._save()
	screen._choose()
	screen.dialog.hide()
	screen._proceed("load")
	assert(screen.sim.journal.line == fork.journal.line and screen.sim.near == fork.near)
	assert(map.chart.world.ids == data.ids)
	screen._home()
	menu.new_game.pressed.emit()
	settings.open("play",classic)
	preload("res://tests/roster.gd").select_settled(settings)
	while settings.watch.disabled:
		await process_frame
	assert(settings.key_field.text == "云海" and settings.preview.chart)
	settings.watch.pressed.emit()
	assert(screen.sim.commands.is_empty() and screen.map.chart and screen.sim.capacity == settings.defaults.regions)
	assert(screen.terrain_tools.visible and screen.map.chart.world == screen.sim.geography)
	var w = screen.sim
	for i in 100: w.step()
	screen._install(w)
	await _shot("frontier-century")
	var sea = w.owners.keys().filter(func(t): return w.land[t] == "水域").front()
	assert(sea)
	var center = w.geography.regions[w.geography.index[sea]].center
	map.zoom_at(map.size/2,2.5)
	map.center(sea)
	var sea_point = map.chart.root_map.position+map.chart.root_map.scale*center
	assert(map.region_at(sea_point) == sea)
	await _click(map.global_position+sea_point)
	assert(screen.selected == sea)
	screen.game_view.region.button.pressed.emit()
	assert("近海据点" in screen.game_view.region.details.get_parsed_text())
	await _shot("coastal-district")
	screen.game_view.close()
	map.reset()
	var retreat = {}
	for year in range(100,0,-1):
		for cid in w.order:
			for e in w.journal.pages[year][cid]:
				if e.kind == "retreat": retreat = e
		if retreat: break
	assert(retreat)
	screen._select(retreat.country)
	screen._open_book()
	screen.book.show_round(retreat.round)
	screen.book.report.meta_clicked.emit("check/"+preload("res://game/history/chronicle.gd").ref_no(retreat))
	var details = screen.book.field_details
	assert(details.visible and details.details.get_parsed_text().contains(w.geography.place_name(retreat.data.region)))
	await _shot("frontier-report")
	details.hide()
	screen.book.back()
	screen._home()
	menu.new_game.pressed.emit()
	settings.open("play",classic)
	settings.key_field.clear()
	preload("res://tests/roster.gd").select_settled(settings)
	settings.key_field.text_changed.emit("")
	while settings.watch.disabled:
		await process_frame
	var random_key = settings.sample_key
	var random_data = settings.preview.sim.geography
	settings.watch.pressed.emit()
	assert(screen.sim.master == random_key and screen.sim.geography == random_data)
	print("REGION UI PASS")
	quit()
