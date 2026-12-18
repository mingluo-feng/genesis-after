extends "res://tests/workshop.gd"
const Package = preload("res://game/world/world_package.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(_select("world","无名之地") and await _ready_map())
	preload("res://tests/roster.gd").select_settled(panel)
	panel.checks.originium.button_pressed = true
	while panel.watch.disabled: await process_frame
	assert(await _ready_map() and not panel.watch.disabled,panel.hint.text)
	assert("originium" in panel.frozen_draft().roster)
	assert(not Package.export_world("user://源石试验.world",panel))
	assert(not Package.read("user://源石试验.world",panel).get("error",""))
	panel.watch.pressed.emit()
	var w = screen.sim
	var hud = screen.game_view
	assert(hud.rail.get_children().map(func(button):return button.text)==["史书","产业","实体录"])
	assert(hud.wonder_button.is_visible_in_tree())
	var features = hud.quick_layers.features
	var chart = screen.map.chart
	assert(features.button_pressed and chart.display.level("features")==100)
	assert(chart.shader.get_shader_parameter("use_features") and not chart.entity_layer.visible)
	var tools = screen.terrain_tools
	var initial_view = tools.snapshot()
	features.button_pressed = false
	assert(not chart.shader.get_shader_parameter("use_features"))
	tools.apply_view(initial_view)
	assert(features.button_pressed and chart.display.level("features")==100)
	assert(w.entity_countries.size()==1 and w.entity_countries[0].id=="originium")
	assert(not w.wonders.living and w.surface_cycle.features.sites.size()==w.land.size())
	var home = w.world_setup.entity_countries[0].place
	var humans = w.Packs.Species.key(w.Packs.Species.builtin("human","人类"))
	var entry = w.world_setup.entity_countries[0]
	var signs = w.Packs.builtin("mingmingming").species
	assert("sign" in entry.bodiless and signs in entry.bodiless)
	assert(not entry.rules.contact.get("affects_bodiless",false))
	assert(humans in entry.rules.contact.immune and not entry.has("immune_profiles"))
	assert(not menu.defaults.has("originium"))
	assert(w.entity_countries[0].surface=="originium" and not chart.entity_layer.combined)
	assert(w.surface_cycle.wonder_readings()[home]["源石数量"]==1)
	await _shot("crystals")
	chart.zoom_at(chart.size*.5,4)
	chart.center_region(w.geography.index[home])
	await _shot("opening-close")
	chart.reset()
	for year in range(1,6):
		screen._step()
		var row = w.entity_countries[0]
		assert(not row.births and not row.entity and not row.hits)
		assert(row.sites.values().all(func(s):return not s.activity and not s.energy))
		var readings = w.surface_cycle.wonder_readings()
		var sites = readings.values().filter(func(s):return s["源石数量"]>0).size()
		assert(sites==1 and not w.wonders.living and not row.inside)
		assert(readings[home]["源石数量"]==[1,1,1,3,4][year-1])
		assert(readings[home]["源石粉尘"]==(9 if year<5 else 27))
		if year>=2: assert(readings[home]["水中沉尘"]>0)
		if year>=4: assert(row.realm.ecology["林草"]>0)
		assert(row.sites[home].exposed==(year>=3) and not readings[home]["孕育能量"])
		print("year=",year," sites=",sites,"/",w.land.size()," wonders=",w.wonders.living.size())
	await _shot("year-five")
	chart.zoom_at(chart.size*.5,4)
	chart.center_region(w.geography.index[home])
	await _shot("crystals-close")
	tools.apply_view(tools.Views.presets()["地表要素"])
	assert(not chart.entity_layer.visible and chart.shader.get_shader_parameter("use_features"))
	var brush = chart.paint.last_layers[w.geography.index[home]][0][1]
	assert(brush.r==4. and brush.g>0)
	await _shot("surface-close")
	for year in range(6,11):
		screen._step()
		var row = w.entity_countries[0]
		assert(row.pop==[5,6,9,10,12][year-6])
		assert(not w.wonders.living and not row.inside)
		var occupied = row.sites.keys().filter(func(t): return row.sites[t].units>0 and t!=home)
		if year<8: assert(not occupied)
		else:
			assert(occupied.size()==1 and occupied.front() in w.near[home])
			assert(row.sites[occupied.front()].units==1)
		if year==8:
			assert(w.history[year].tile_laws.feature_changes.any(func(r):return r.rule=="实体/邻地萌发" and r.actual==1 and r.origins.get(home)==1))
			screen.map.picked.emit(occupied.front())
			screen.game_view.region.open(true)
			await _shot("year-eight")
			assert("邻地萌发" in screen.game_view.region.details.get_parsed_text())
		print(year," storms=",w.wonders.living.size()," exposed=",row.sites.values().filter(func(s):return s.exposed).size()," inside=",row.inside)
	var fork = Records.branch(w,7)
	assert(fork)
	for i in 3: fork.step()
	assert(fork.history==w.history)
	assert(Records.restore(Records.store(w)).history==w.history)
	for year in range(11,41):
		w.step()
		if year==14:
			assert(w.wonders.audit.any(func(e):return e.target=="地块沉积" and e.field=="源石粉尘" and e.actual>0 and e.region==home))
	screen._refresh()
	var stamp = Records.fingerprint(w)
	var book = hud.wonder_history
	book.open()
	var index = 0
	book.list.select(index)
	book._read(index)
	assert("居民收纳记录" in book.text.get_parsed_text() and w.entity_countries.front().inside>0)
	await _shot("realm")
	assert(stamp==Records.fingerprint(w))
	hud.close()
	print("ORIGINIUM WORLD PASS")
	quit()
