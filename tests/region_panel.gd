extends SceneTree
const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
var screen


func _initialize():
	call_deferred("_run")


func _shot(tag):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+tag+".png") == OK)


func _click(point):
	for down in [true,false]:
		var e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = point
		e.pressed = down
		root.push_input(e,true)
	await process_frame


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	await _click(screen.menu.worlds_button.get_global_rect().get_center())
	await _click(screen.menu.new_game.get_global_rect().get_center())
	var settings = screen.menu.settings
	var plan = settings.defaults.duplicate(true)
	plan.key = "云海"
	settings._fill(plan)
	preload("res://tests/roster.gd").select_settled(settings)
	while settings.watch.disabled: await process_frame
	await _click(settings.watch.get_global_rect().get_center())
	await process_frame
	var w = screen.sim
	assert(w.local_state and not screen.menu.visible)
	var hud = screen.game_view
	var panel = hud.region
	var t = w.capital_site("tuomatou")
	var chart = screen.map.chart
	var p = chart.root_map.position+chart.root_map.scale*w.geography.regions[w.geography.index[t]].center
	var stamp = Records.fingerprint(w)
	var map = screen.map
	assert(not map.show_places)
	await _shot("landmarks")
	var names = chart.landmarks.features.duplicate(true)
	assert(chart.landmarks.visible_names.any(func(n): return n.ends_with("洋")))
	assert(chart.landmarks.visible_names.any(func(n): return n.ends_with("山脉")))
	await _click(hud.layers_button.get_global_rect().get_center())
	await process_frame
	await _click(hud.landmark_button.get_global_rect().get_center())
	await process_frame
	assert(not chart.show_landmarks and chart.landmarks.visible_names.is_empty())
	await _click(hud.landmark_button.get_global_rect().get_center())
	assert(chart.show_landmarks and not map.show_places)
	await _click(hud.place_button.get_global_rect().get_center())
	assert(map.show_places and map.labels and hud.place_button.button_pressed)
	await _shot("places")
	await _click(screen.legend.get_global_rect().get_center())
	assert(map.show_places and not chart.show_names)
	screen.terrain_tools.set_view(false,55)
	assert(map.show_places and not chart.show_nations)
	hud.close()
	map.zoom_at(map.size/2,2)
	await _shot("places-zoom")
	var middle = map.size/2
	var target = map.region_at(middle)
	assert(target != "")
	var label_pos = chart.root_map.global_position+chart.root_map.scale*w.geography.regions[w.geography.index[target]].center
	await _click(label_pos)
	assert(panel.is_visible_in_tree() and panel.title.text == w.geography.place_name(target) and not map.political)
	hud.close()
	map.reset()
	screen.terrain_tools.set_view(true,55)
	screen._labels()
	assert(Records.fingerprint(w) == stamp)
	# 从首页进入后首击鹭溪，检查地名之外的字段和详情切换。
	var site = "鹭溪"
	var center = w.geography.regions[w.geography.index[site]].center
	await _click(chart.root_map.global_position+chart.root_map.scale*center)
	assert(panel.title.text == w.geography.place_name(site) and panel.date.text == "第0年")
	await _shot("luxi")
	var tile = screen.frame.tiles[site]
	assert(panel.total.text == "%d 人" % w.Regional.Growth._population(tile))
	assert(panel.metrics["物料"].text == str(tile.materials))
	assert(w.land[site] in panel.location.text and panel.overview.is_visible_in_tree())
	await _click(panel.button.get_global_rect().get_center())
	assert(panel.details.is_visible_in_tree() and "土地与工程" in panel.details.get_parsed_text())
	assert("首都提供基础 2 点" in panel.details.get_parsed_text())
	await _shot("luxi-detail")
	hud.close()
	await _click(chart.global_position+p)
	assert(hud.opened == hud.region_card and not screen.country_panel.is_visible_in_tree())
	assert(panel.date.text == "第0年" and w.land[t] in panel.location.text)
	assert(panel.metrics.values().all(func(label): return not label.text.is_empty()))
	assert(panel.total.text == "300 人" and panel.groups.size() == 4 and panel.metrics["存粮"].text == "600")
	assert(panel.button.text == "详情" and panel.button.icon == null)
	await _shot("land-card")
	await _click(panel.button.get_global_rect().get_center())
	assert(panel.expanded and "人类　255 人" in panel.details.get_parsed_text())
	assert("族群志" not in panel.details.get_parsed_text() and "国家志" not in panel.details.get_parsed_text())
	assert(panel.button.text == "返回概览" and panel.button.icon == null)
	await _shot("land-opening")
	await _click(panel.button.get_global_rect().get_center())
	assert(panel.overview.is_visible_in_tree() and stamp == Records.fingerprint(w))
	for i in 8: screen._step()
	stamp = Records.fingerprint(w)
	assert(panel.title.text == w.geography.place_name(t) and panel.total.text == "%d 人" % w.Regional.Growth._population(screen.frame.tiles[t]))
	await _shot("land-year")
	assert(panel.date.text == "第8年")
	await _click(panel.button.get_global_rect().get_center())
	assert("年初" in panel.details.get_parsed_text() and "相邻地区" in panel.details.get_parsed_text())
	assert("本区战报" in panel.details.get_parsed_text() and "人类天赋" in panel.details.get_parsed_text())
	await _shot("land-detail")
	screen._scrub(0)
	assert(chart.landmarks.features == names and chart.show_landmarks)
	assert("尚未开始年度生产" in panel.details.get_parsed_text())
	var empty = w.land.keys().filter(func(key): return not screen.frame.owners.has(key))[0]
	screen._pick(empty)
	assert(hud.opened == hud.region_card and "无主地" in panel.location.text and panel.total.text == "0 人")
	await _shot("empty-land")
	await _click(panel.button.get_global_rect().get_center())
	assert(panel.details.is_visible_in_tree() and "无人定居" in panel.details.get_parsed_text())
	assert("相邻地区" in panel.details.get_parsed_text())
	await _shot("empty-detail")
	await _click(hud.layers_button.get_global_rect().get_center())
	await _click(hud.place_button.get_global_rect().get_center())
	assert(not map.show_places and map.labels and not hud.place_button.button_pressed)
	screen._country_clicked("tuomatou")
	assert(screen.country_panel.is_visible_in_tree() and not panel.is_visible_in_tree())
	assert(Records.fingerprint(w) == stamp)
	screen.latest.pressed.emit()
	var aided = ""
	for i in 20:
		for cid in w.order:
			if w.nations[cid].ap > 2:
				aided = cid
				break
		if aided: break
		screen._step()
	assert(aided)
	screen._country_clicked(aided)
	var aid = w.nations[aided].balance.actions
	assert("行政" in screen.info.text and w.geography.place_name(aid.sites.front()) in screen.info.tooltip_text)
	await _shot("action-country")
	screen._pick(aid.sites.front())
	await _click(panel.button.get_global_rect().get_center())
	assert("本区行政贡献 %.2f" % (aid.contributions[aid.sites.front()]/100.0) in panel.details.get_parsed_text())
	await process_frame
	var action_line = panel.details.get_parsed_text().split("国家行动力")[0].count("\n")
	panel.details.scroll_to_line(action_line)
	await _shot("action-site")
	hud.close()
	assert(w.take(aided))
	screen._refresh()
	assert("预计次年行动力" in screen.console_panel.forecast.text)
	assert("行动力 %d/%d" % [aid.limit,aid.limit] in screen.console_panel.points.text)
	await _shot("action-hand")
	var targets = screen.console_panel.projection.actions.contributions
	assert(targets)
	screen._pick(targets.keys().front())
	screen.console_panel.region_button.pressed.emit()
	assert("预计行政贡献 %.2f" % (targets.values().front()/100.0) in panel.details.get_parsed_text())
	var old = Sim.new()
	old.start_history_demo()
	screen._install(old)
	screen._pick(old.capital_site(old.order[0]))
	assert("旧版记录" in panel.details.get_parsed_text())
	assert("地块信息" in panel.details.get_parsed_text())
	await process_frame
	await _click(panel.button.get_global_rect().get_center())
	assert(panel.expanded and "地块信息" not in panel.details.get_parsed_text())
	assert("相邻地区" in panel.details.get_parsed_text())
	print("REGION PANEL PASS")
	quit()
