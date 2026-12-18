extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Scene = preload("res://world.tscn")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image = root.get_texture().get_image()
	assert(image.save_png("user://"+label+".png") == OK)


func _run():
	var w = Sim.new()
	w.start("云海")
	for i in 35: w.step()
	var stamp = Records.fingerprint(w)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	var hud = screen.game_view
	var chart = screen.map.chart
	var view = chart.ground
	assert(hud.ground_row.visible and chart.shader.get_shader_parameter("annual_surface"))
	assert(view.places.size() >= 5)
	# 只改变副本中的道路等级，年度地表的聚落标注应保持不变。
	var places = view.places.duplicate(true)
	var changed = screen.frame.duplicate()
	changed.tiles = screen.frame.tiles.duplicate(true)
	for tile in changed.tiles.values():
		tile.land_state.road = 0 if tile.land_state.road else 1
	view.present(chart,changed)
	assert(view.places == places)
	view.present(chart,screen.frame)
	var current = view.terrain_texture.get_image().get_data()
	await _shot("annual")
	screen._scrub(0)
	assert(current != view.terrain_texture.get_image().get_data())
	assert(view.last_surface == w.history[0].surface)
	await _shot("opening")
	screen.latest.pressed.emit()
	assert(current == view.terrain_texture.get_image().get_data())
	hud.layers_button.pressed.emit()
	for i in view.MODES.size():
		hud.ground_mode.select(i)
		hud.ground_mode.item_selected.emit(i)
		assert(chart.shader.get_shader_parameter("annual_surface") == (i == 0))
		var expected = i>1 and not view.columns[view.rows()[0].source].is_empty()
		assert(chart.shader.get_shader_parameter("show_tiles") == expected)
		if i>1 and not expected: assert("本年无记录" in hud.ground_hint.text)
		if view.MODES[i] == "道路":
			assert(view.rows()[0].source == "road" and view.places.is_empty())
			await _shot("road-levels")
		if i == 2: await _shot("vegetation")
		if i == 1: await _shot("original")
	hud.close()
	hud.ground_mode.select(0)
	hud.ground_mode.item_selected.emit(0)
	var t = w.capital_site(w.order[0])
	screen.terrain_tools.set_view(false,55)
	screen.map.zoom_at(screen.map.size/2,2.7)
	screen.map.center(t)
	await _shot("settlements")
	screen._pick(t)
	hud.region.button.pressed.emit()
	assert("年降雨" in hud.region.details.get_parsed_text())
	await process_frame
	var text = hud.region.details
	var paragraph = text.get_parsed_text().split("地表 · ")[0].count("\n")
	text.scroll_to_paragraph(paragraph)
	await _shot("details")
	var found = false
	for frame in w.history.slice(1):
		for site in frame.surface:
			var loss = frame.surface[site].grain_lost
			if not loss: continue
			screen._scrub(frame.round)
			screen.map.center(site)
			screen._pick(site)
			if not text.visible: hud.region.button.pressed.emit()
			assert(("少收 %d 粮" % loss) in text.get_parsed_text())
			await process_frame
			text.scroll_to_paragraph(text.get_parsed_text().split("地表 · ")[0].count("\n"))
			await _shot("weather")
			found = true
			break
		if found: break
	assert(found)
	screen.latest.pressed.emit()
	for coast in w.land:
		if w.land[coast] == "水域":
			screen._pick(coast)
			if not text.visible: hud.region.button.pressed.emit()
			assert("近海据点" in text.get_parsed_text() and "年降雨" not in text.get_parsed_text())
			break
	assert(stamp == Records.fingerprint(w))
	var old = Sim.new(false)
	var setup = w.world_setup.duplicate(true)
	setup.erase("surface_cycle")
	setup.erase("tile_laws")
	setup.erase("nutrition")
	assert(old.set_world(setup) and old.configure(w.races,w.order))
	old.start_recorded(w.master)
	screen._install(old)
	assert(not hud.ground_row.visible and not chart.shader.get_shader_parameter("annual_surface"))
	assert(view.places.is_empty())
	await _drought(screen,hud)
	print("SURFACE UI PASS annual / layers / history / zoom / legacy / drought")
	quit()


func _drought(screen,hud):
	var trial = Sim.new()
	trial.start("云海")
	for year in range(1,17):
		if year >= 11 and year <= 15: trial.surface_cycle._forecast(0)
		trial.step()
	screen._install(trial)
	var site = ""
	for t in trial.history[15].surface:
		var s = trial.history[15].surface[t]
		var next = trial.history[16].surface[t]
		if s.percent == 0 and s.grain_lost and next.damage and not next.dry_years:
			site = t
			break
	assert(site)
	for year in [15,16]:
		screen._scrub(year)
		screen.map.center(site)
		if year == 15: screen._pick(site)
		var text = hud.region.details
		if not text.visible: hud.region.button.pressed.emit()
		await process_frame
		assert(("旱灾绝收" if year == 15 else "旱后恢复中") in text.get_parsed_text())
		text.scroll_to_paragraph(text.get_parsed_text().split("地表 · ")[0].count("\n"))
		await _shot("drought" if year == 15 else "recovery")
	var affected = ""
	for t in trial.history[15].tiles:
		var r = trial.history[15].tiles[t].get("rations",{})
		var later = trial.history[16].tiles[t].get("rations",{})
		if r.get("hungry",0) and later.get("recovering",0):
			affected = t
			break
	assert(affected)
	for year in [15,16]:
		screen._scrub(year)
		screen.map.center(affected)
		if year == 15: screen._pick(affected)
		var text = hud.region.details
		if not text.visible: hud.region.button.pressed.emit()
		await process_frame
		assert(("连续挨饿" if year == 15 else "仍在休养") in text.get_parsed_text())
		text.scroll_to_paragraph(text.get_parsed_text().split("粮食收支")[0].count("\n"))
		await _shot("hunger" if year == 15 else "rest")
