extends SceneTree
const Scene = preload("res://world.tscn")
const R = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func shot(name):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(name+".png")) == OK)


func click_at(pos):
	for down in [true,false]:
		var mouse = InputEventMouseButton.new()
		mouse.position = pos
		mouse.pressed = down
		mouse.button_index = MOUSE_BUTTON_LEFT
		root.push_input(mouse,true)
	await process_frame
	await process_frame


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen.menu.new_game.pressed.emit()
	var settings = screen.menu.settings
	preload("res://tests/roster.gd").select_settled(settings)
	while settings.watch.disabled: await process_frame
	settings.layers.mask_toggle.button_pressed = false
	settings._tab(1)
	assert(settings.preview.political)
	await shot("observer")
	var id = screen.menu.races.keys()[1]
	await click_at(settings.seats[id].title.get_global_rect().get_center())
	assert(not settings.player and settings.openings.inspected==id)
	await click_at(settings.openings.inspect_button.get_global_rect().get_center())
	await click_at(settings.portrait.mode[1].get_global_rect().get_center())
	assert(settings.player == id and settings.portrait.visible and settings.manual)
	assert(settings.portrait.values.ap.text == "2")
	assert(settings.seats[id].subtitle.text == "偏好水域 · 科技优先")
	assert(settings.portrait.lead.text.contains(settings.seats[id].subtitle.text))
	await click_at(settings.view_country.get_global_rect().get_center())
	assert(not settings.portrait.visible and settings.preview.focus == id)
	await shot("capital")
	var chart = settings.preview.chart
	var capital = settings.preview.frame.nations[id].land[0]
	var center = chart.world.regions[chart.world.index[capital]].center
	await click_at(chart.root_map.global_position+center*chart.root_map.scale)
	assert(settings.player == id and settings.openings.inspected==id)
	await click_at(settings.checks[id].get_global_rect().get_center())
	assert(not settings.manual and not settings.player and not settings.portrait.visible)
	await click_at(settings.seats[id].get_global_rect().get_center())
	assert(not settings.checks[id].button_pressed and not settings.player)
	await click_at(settings.checks[id].get_global_rect().get_center())
	await click_at(settings.openings.inspect_button.get_global_rect().get_center())
	assert(settings.checks[id].button_pressed)
	settings.portrait.mode[1].pressed.emit()
	await shot("seat")
	settings._tab(0)
	assert(not settings.preview.political)
	settings.layers.mask_toggle.button_pressed = true
	assert(settings.seat_label.visible and settings.seat_label.text.contains(screen.menu.races[id].name))
	settings._tab(1)
	settings.watch.pressed.emit()
	var w = screen.sim
	var cid = w.order[1]
	assert(w.hand and w.player == cid and screen.focus == cid)
	var panel = screen.console_panel
	assert(panel.visible)
	assert(panel.stats.keys() == ["rule","tech","culture","pop"])
	assert("行动力 2/2" in panel.points.text)
	assert("预计次年行动力 2" in panel.forecast.text and "行政能力" in panel.points.tooltip_text)
	assert("−20%" in panel.points.text)
	await shot("normal")
	await click_at(panel.modes[2].get_global_rect().get_center())
	assert("行动力 4/4" in panel.points.text and "用料 2" in panel.costs.text)
	assert("预计产出变化" in panel.costs.text and panel.finish.get_global_rect().end.y <= screen.size.y)
	await shot("mobilization")
	await click_at(panel.undo.get_global_rect().get_center())
	assert("行动力 2/2" in panel.points.text and not w.hand.actions)
	panel.stats.culture.pressed.emit()
	assert("−25%" in panel.points.text)
	panel.undo.pressed.emit()
	assert("−20%" in panel.points.text)
	panel.stats.tech.pressed.emit()
	panel._cycle()
	panel.sliders[0].drag_started.emit()
	panel.sliders[0].value = 45
	panel.sliders[0].value = 65
	panel.sliders[0].drag_ended.emit(true)
	assert(w.hand.actions.size() == 2)
	assert(w.nations[cid].shares[0] == 65)
	assert(not panel.field.explore.disabled)
	panel.field.explore.pressed.emit()
	assert(w.journal.pending[cid].back().kind == "explore")
	assert("行动力 1/2" in panel.points.text)
	await shot("turn")
	await click_at(panel.region_button.get_global_rect().get_center())
	var region = screen.game_view.region
	assert(region.is_visible_in_tree() and region.expanded and region.title.text == screen.map.observed.place_name(screen.selected))
	assert("本年尚未结算" in region.details.get_parsed_text())
	await shot("turn-region")
	assert(region.details.get_v_scroll_bar().value == 0)
	await click_at(region.button.get_global_rect().get_center())
	assert(region.overview.is_visible_in_tree() and "行动力 1/2" in panel.points.text)
	screen.game_view.close()
	assert(panel.finish.get_global_rect().end.y <= screen.size.y)
	panel.undo.pressed.emit()
	panel.field.explore.pressed.emit()
	panel.orders.pressed.emit()
	await process_frame
	panel.mode.select(1)
	panel._enable_limits(1)
	panel.duration.value = 5
	await process_frame
	panel.policy.hide()
	panel.policy.confirmed.emit()
	assert(w.directive.mode == "rest" and w.directive.until == 6)
	screen._save()
	var slot = R.slots()[0]
	assert(R.restore(slot).hand)
	screen._choose()
	await shot("switch")
	assert(screen.load_original == cid and screen.load_seat.is_empty())
	screen.load_choices[w.order[0]].pressed.emit()
	assert(screen.load_seat == w.order[0] and screen.load_hint.text.contains("结算"))
	screen.load_reset.pressed.emit()
	assert(not screen.load_seat)
	screen.load_choices[w.order[0]].pressed.emit()
	assert(screen.load_banner.texture == screen.menu.pack_picture(w.races[w.order[0]]))
	await shot("switch-new")
	screen.dialog.hide()
	screen.dialog.confirmed.emit()
	var other = screen.sim
	assert(other.player == w.order[0] and not other.hand and other.turn == 2 and screen.dirty)
	assert(other.directive.is_empty() and R.restore(slot).hand)
	assert(R.restore(R.store(other)).journal.pages == other.journal.pages)
	screen._restore(slot)
	panel.finish.pressed.emit()
	assert(screen.sim.turn == 2 and screen.sim.hand)
	assert("行动力 2/2" in panel.points.text)
	panel.release.pressed.emit()
	assert(not screen.sim.hand and screen.sim.turn == 3)
	screen._step()
	screen._scrub(1)
	screen._ask_branch()
	screen.take_branch.button_pressed = true
	screen.branch_prompt.hide()
	screen.branch_prompt.confirmed.emit()
	assert(screen.sim.player == cid and screen.sim.hand and screen.sim.turn == 2)
	panel.release.pressed.emit()
	screen._open_book()
	var e = screen.sim.journal.pages[1][cid].filter(func(x): return x.kind == "explore")[0]
	screen.book._locate(screen.C.ref_no(e))
	await shot("take_entry")
	assert(screen.book.report_actions.take.visible)
	screen.book.report_actions.take.pressed.emit()
	screen.take_prompt.hide()
	screen.take_prompt.confirmed.emit()
	assert(screen.sim.hand and screen.sim.journal.serial == e.seq-1)
	assert(screen.selected == e.data.region)
	screen.game_view.take_button.pressed.emit()
	assert(screen.past == 0 and not panel.visible)
	screen.latest.pressed.emit()
	assert(panel.visible and screen.focus == cid)
	screen._pick(e.data.region)
	await shot("take")
	panel.release.pressed.emit()
	screen._select(w.order[0])
	screen.game_view.take_button.pressed.emit()
	screen.take_prompt.hide()
	screen.take_prompt.confirmed.emit()
	assert(screen.sim.hand and screen.focus == cid)
	panel.release.pressed.emit()
	screen._open_book()
	screen.book._country(w.order[0])
	screen.book.show_round(1)
	assert(not screen.book.report_actions.take.visible)
	screen.book.hide()
	screen._home()
	var extra_id = ""
	for i in 12:
		var race = screen.menu.races[id].duplicate(true)
		extra_id = screen.Simulation.Packs.new_id()
		race.id = extra_id
		race.name = "自建第%02d号国家" % i
		screen.menu.races[extra_id] = race
	settings.open()
	settings._tab(1)
	await process_frame
	await process_frame
	var scroll = settings.countries.get_parent()
	scroll.ensure_control_visible(settings.seats[extra_id])
	await process_frame
	await click_at(settings.seats[extra_id].get_global_rect().get_center())
	assert(settings.player == extra_id and settings.portrait.heading.text == screen.menu.races[extra_id].name)
	await shot("seat-custom")
	settings.observe.pressed.emit()
	assert(not settings.player and not settings.manual)
	print("TURN UI PASS")
	quit()
