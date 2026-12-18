extends SceneTree

const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
var screen


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(name+".png")
		var error = root.get_texture().get_image().save_png(path)
		assert(error == OK)


func _key(code):
	var event = InputEventKey.new()
	event.pressed = true
	event.keycode = code
	screen._unhandled_key_input(event)


func _click_at(pos):
	var motion = InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion,true)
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
	await process_frame
	var w = screen.sim
	assert(w.turn == 19)
	await _shot("world")
	var hud = screen.game_view
	assert(screen.map.get_global_rect() == screen.get_global_rect())
	assert(not hud.opened and not screen.article.is_visible_in_tree())
	await _click_at(hud.layers_button.get_global_rect().get_center())
	assert(screen.terrain_tools.is_visible_in_tree())
	await _shot("layers")
	await _click_at(hud.settings_button.get_global_rect().get_center())
	assert(screen.save_button.is_visible_in_tree() and not hud.layers.visible)
	# 海区也能点选。点地图应收起设置、打开所选地区，Esc 再收起地区卡。
	var point = screen.map.size/2
	var region = screen.map.region_at(point)
	assert(region in w.land)
	await _click_at(screen.map.global_position+point)
	assert(not hud.settings.visible and hud.opened == hud.region_card and screen.selected == region)
	_key(KEY_ESCAPE)
	assert(not hud.opened and not screen.menu.visible)
	var track = screen.slider.get_global_rect()
	assert(screen.next_year.disabled and screen.latest.disabled and not screen.branch_button.visible)
	var before = Records.fingerprint(w)
	screen._open_trial()
	var lab = screen.trial
	await _shot("economy")
	lab.weather.pressed.emit()
	lab.slider.value = w.cfg.economy.droughtStart
	assert(lab.rows.front()[int(lab.slider.value)].dry)
	lab.buttons.ore.pressed.emit()
	await _shot("drought")
	lab.hide()
	assert(Records.fingerprint(w) == before)
	assert(screen.rates.keys()==[1,2,4])
	for legacy in [8,16]:
		screen._set_speed(legacy)
		assert(screen.rate==4 and hud.speed_button.text=="4×" and is_equal_approx(screen.timer.wait_time,.25))
	screen._set_speed(1)
	await _click_at(hud.speed_button.get_global_rect().get_center())
	assert(screen.rates[4].is_visible_in_tree())
	await _shot("speed-options")
	await _click_at(screen.rates[2].get_global_rect().get_center())
	assert(screen.rate==2 and is_equal_approx(screen.timer.wait_time,.5))
	screen.play.pressed.emit()
	assert(not screen.timer.is_stopped())
	await _click_at(hud.speed_button.get_global_rect().get_center())
	await _click_at(screen.rates[4].get_global_rect().get_center())
	assert(screen.rate==4 and is_equal_approx(screen.timer.wait_time,0.25))
	screen.slider.value = 4
	assert(screen.timer.is_stopped() and screen.frame.round == 4 and screen.advance.disabled and screen.save_button.disabled)
	await _shot("past")
	assert(screen.slider.get_global_rect() == track and not screen.play.visible)
	assert(screen.viewed_year.text.contains("4") and screen.latest.text.contains("18"))
	screen.previous_year.pressed.emit()
	assert(screen.frame.round == 3)
	screen.next_year.pressed.emit()
	assert(screen.frame.round == 4)
	await process_frame
	var article = screen.article
	await _click_at(hud.news_button.get_global_rect().get_center())
	await _shot("world-report")
	assert(article.is_visible_in_tree() and not screen.local_news)
	assert(not screen.report_seal.visible and "人口" in article.get_parsed_text())
	assert(hud.reports.get_global_rect().end.y < screen.slider.global_position.y)
	await _click_at(screen.archive_button.get_global_rect().get_center())
	assert(screen.book.archive_panel.visible and screen.book.cutoff == 4 and not screen.book.visible)
	screen.book.archive_panel.hide()
	await process_frame
	await _click_at(article.global_position+Vector2(20,article.get_content_height()/2.0))
	assert(screen.focus == "chong" and screen.local_news and screen.frame.round == 4)
	assert(screen.overview.text.contains("牛牛冲族"))
	assert(screen.report_seal.texture == screen.map.seals.chong)
	await _shot("national-report")
	var ref = screen.C.ref_no(w.journal.pages[4].chong[0])
	var lines = Array(article.get_parsed_text().split("\n"))
	var row = lines.find_custom(func(line): return line.begins_with("〔"+ref+"〕"))
	assert(row >= 0)
	await _click_at(article.global_position+Vector2(20,article.get_line_offset(row)+10))
	assert(screen.book.visible and screen.book.reports.visible and screen.book.active_ref == ref)
	screen.book.hide()
	screen.national.pressed.emit()
	assert(screen.local_news)
	screen.global_news.pressed.emit()
	assert(not screen.local_news)
	screen.sector_button.pressed.emit()
	assert(screen.sectors.result == screen.frame.nations[screen.focus].balance)
	hud.dock.collapse.pressed.emit()
	assert(Records.fingerprint(w) == before)
	screen.latest.pressed.emit()
	_key(KEY_LEFT)
	assert(screen.past == 17)
	_key(KEY_RIGHT)
	assert(screen.past == -1 and w.turn == 19)
	_key(KEY_LEFT)
	_key(KEY_ESCAPE)
	assert(not screen.menu.visible and screen.past == -1 and screen.timer.is_stopped())
	await _click_at(screen.cards["leviathan"][0].get_global_rect().get_center())
	assert(screen.country_panel.is_visible_in_tree() and screen.focus == "leviathan")
	await _shot("country-details")
	var c = w.nations[screen.focus]
	await _click_at(hud.industry_button.get_global_rect().get_center())
	var panel = screen.sectors
	assert(panel.result == c.balance and panel.bars.size() == 3)
	assert(panel.find_children("*","HSlider",true,false).is_empty())
	for i in 3:
		assert(panel.bars[i].value == c.shares[i])
		assert(panel.goals[i].text == "%d%%" % c.target[i])
	await _shot("industries")
	assert(hud.dock.badge.texture == screen.map.seals[screen.focus])
	assert(screen.get_global_rect().encloses(hud.dock.collapse.get_global_rect()))
	await _click_at(screen.book_button.get_global_rect().get_center())
	var dock = hud.dock
	assert(dock.mode == "book" and not panel.visible and not screen.book.visible)
	await _click_at(screen.cards["tuomatou"][0].get_global_rect().get_center())
	assert(screen.book.cid == "tuomatou" and not hud.opened)
	await _click_at(hud.locate_button.get_global_rect().get_center())
	assert(screen.selected == w.capital_site("tuomatou") and screen.map.chart.zoom > 2)
	await _click_at(hud.reset_map_button.get_global_rect().get_center())
	assert(screen.map.chart.zoom == 1)
	screen.slider.value = 4
	await _shot("book-past")
	assert(screen.book.cutoff == 4 and screen.book.years.item_count == screen.frame.nations.tuomatou.get("fell",4)+1)
	await _click_at(dock.expand.get_global_rect().get_center())
	assert(screen.book.visible and screen.book.body.visible)
	_key(KEY_ESCAPE)
	assert(not screen.book.visible and dock.visible)
	_key(KEY_ESCAPE)
	assert(screen.past == 4 and not dock.visible)
	screen.latest.pressed.emit()
	screen._select("leviathan")
	assert(screen.map.get_global_rect() == screen.get_global_rect())
	assert(Records.fingerprint(w) == before)
	screen.map.zoom_at(screen.map.size/2,2.0)
	screen.map.center(w.capital_site(c.id))
	var chart = screen.map.chart
	var center = chart.root_map.position + chart.root_map.scale*w.geography.regions[w.geography.index[w.capital_site(c.id)]].center
	assert(screen.map.region_at(center) == w.capital_site(c.id))
	await _click_at(hud.news_button.get_global_rect().get_center())
	await _click_at(screen.national.get_global_rect().get_center())
	assert(screen.local_news and article.is_visible_in_tree())
	await _shot("country")
	var slot = Records.store(w)
	var restored = Records.restore(slot)
	assert(restored != null and restored.history == w.history)
	screen.advance.pressed.emit()
	restored.step()
	assert(Records.fingerprint(restored) == Records.fingerprint(w))
	screen.advance.pressed.emit()
	assert(w.turn == 21)
	screen.terrain_tools.mask_toggle.button_pressed = false
	assert(not screen.map.political and not chart.show_nations)
	screen.terrain_tools.mask_toggle.button_pressed = true
	assert(chart.show_nations)
	screen._labels()
	assert(not screen.map.labels)
	screen._labels()
	screen._choose()
	assert(screen.load_list.item_count > 0)
	await _shot("slots")
	screen.dialog.hide()
	screen._proceed("load")
	assert(Records.fingerprint(screen.sim) == before and screen.sim.turn == 19)
	var original = screen.sim
	var stamp = Records.fingerprint(original)
	screen.slider.value = 4
	screen.cards["chong"][0].pressed.emit()
	assert(screen.branch_button.visible)
	var known = Records.slots()
	screen.branch_button.pressed.emit()
	assert(screen.branch_prompt.visible and screen.inherit_rolls.button_pressed)
	await _shot("branch-options")
	screen.reroll.button_pressed = true
	screen.branch_prompt.get_cancel_button().pressed.emit()
	await process_frame
	assert(not screen.branch_prompt.visible and screen.past == 4 and Records.slots() == known)
	screen.branch_button.pressed.emit()
	assert(screen.inherit_rolls.button_pressed)
	screen.branch_prompt.get_ok_button().pressed.emit()
	assert(screen.sim != original and screen.focus == "chong" and screen.sim.turn == 5)
	assert(screen.sim.roll_stream == original.roll_stream and not screen.local_news)
	assert(screen.sim.history.back() == original.history[4] and screen.dirty)
	var saved = Records.slots().filter(func(f): return f not in known)
	assert(saved.size() == 1 and Records.fingerprint(Records.restore(saved[0])) == stamp)
	screen.advance.pressed.emit()
	var branch_save = Records.store(screen.sim)
	assert(Records.fingerprint(Records.restore(branch_save)) == Records.fingerprint(screen.sim))
	assert(Records.fingerprint(original) == stamp)
	await _shot("fork")
	screen._home()
	screen.menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(screen.menu.settings)
	while screen.menu.settings.watch.disabled:
		await process_frame
	screen.menu.settings.watch.pressed.emit()
	assert(screen.reset_prompt.visible)
	screen.reset_prompt.hide()
	screen.reset_prompt.confirmed.emit()
	assert(screen.sim.geography and screen.map.chart)
	assert(screen.sim.turn == 1 and screen.past == -1)
	assert(screen.previous_year.disabled and screen.next_year.disabled and not screen.slider.editable)
	await _shot("start")
	var initial = Records.fingerprint(screen.sim)
	screen._open_sectors()
	assert(screen.sectors.target.text.contains("预览"))
	hud.dock.collapse.pressed.emit()
	assert(Records.fingerprint(screen.sim) == initial)
	print("UI PASS")
	quit()
