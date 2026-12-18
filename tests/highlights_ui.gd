extends SceneTree

const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(label+".png")) == OK)


func _select(button,index):
	button.select(index)
	button.item_selected.emit(index)


func _run():
	var w = Sim.new()
	w.start_history_demo()
	for n in 60: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._select("leviathan")
	screen._open_book()
	var book = screen.book
	book.show_era(4)
	assert(not book.links)
	await _shot("entry")
	screen.highlights_button.pressed.emit()
	var panel = book.highlights_panel
	assert(panel.visible and panel.selection.size() == 2)
	var row = panel.selection.find_custom(func(s): return s.topic == "border_legacy")
	assert(row >= 0)
	_select(panel.list,row)
	assert(panel.summary.text.contains("人口归零") and panel.evidence.get_parsed_text().contains("〔22.06〕"))
	assert(panel.chart.series.back().year == 21)
	await _shot("legacy")
	panel.evidence.meta_clicked.emit(panel.active.sources.back())
	assert(not panel.visible and book.cid == "chong" and book.chosen == 22)
	book.report.meta_clicked.emit("check/22.06")
	assert(book.field_details.visible and book.field_details.details.get_parsed_text().contains("灵岭"))
	book.field_details.hide()
	screen.highlights_button.pressed.emit()
	assert(panel.active.topic == "recovered" and panel.chart.visible)
	await _shot("recovery")
	for i in panel.selection.size():
		_select(panel.list,i)
		assert(panel.chart.series.size() > 1 and panel.evidence.get_parsed_text().contains("为何选录"))
	_select(panel.country,0)
	_select(panel.ordering,1)
	assert(panel.selection.size() == panel.review.items.size())
	await _shot("all")
	for i in panel.selection.size():
		_select(panel.list,i)
		assert(panel.active.sources.size() > 0 and panel.summary.text)
		if panel.active.topic == "settled_growth" and panel.active.country == "tuomatou":
			panel.list.ensure_current_is_visible()
			await _shot("shift")
	_select(panel.ordering,2)
	for i in range(1,panel.selection.size()):
		assert(panel.selection[i-1].confirmed <= panel.selection[i].confirmed)
	_select(panel.country,w.order.find("mingmingming")+1)
	_select(panel.category,1+panel.review.CATEGORIES.keys().find("continuity"))
	assert(panel.active.topic == "empty_run")
	await _shot("empty-run")
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = panel.chart._area().position
	panel.chart._gui_input(click)
	assert(not panel.visible and book.cid == "mingmingming" and book.chosen == 5)
	assert(screen.focus == "leviathan" and screen.past == -1)
	book.hide()
	assert(not panel.review and not book.links)
	screen._scrub(4)
	screen._open_book()
	screen.highlights_button.pressed.emit()
	assert(panel.selection.size() == 1 and panel.active.topic == "zero")
	panel.evidence.meta_clicked.emit(w.journal.line+"/22/6")
	assert(panel.visible and panel.review.graph.cutoff == 4)
	panel.hide()
	book.hide()
	screen._scrub(0)
	screen._open_book()
	screen.highlights_button.pressed.emit()
	assert(panel.selection.is_empty() and panel.heading.text.contains("没有") and not panel.chart.visible)
	panel.hide()
	book.hide()
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == before)
	print("HIGHLIGHTS UI PASS")
	quit()
