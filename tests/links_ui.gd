extends SceneTree

const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(label+".png")) == OK)


func _run():
	var w = Sim.new()
	w.start_history_demo()
	for n in 60: w.step()
	var before = JSON.stringify(w.journal.pages)
	var stamp = Records.fingerprint(w)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._select("leviathan")
	screen._open_book()
	var book = screen.book
	book.show_round(4)
	assert(book.report_actions.links.visible and not book.links)
	await _shot("links-report")
	book.report.meta_clicked.emit("4.14")
	book.report_actions.links.pressed.emit()
	var panel = book.links_panel
	var famine = panel.current
	var accounts = w.journal.line+"/4/13"
	assert(panel.visible and panel.left.get_parsed_text().contains("直接因果"))
	panel.left.meta_clicked.emit(accounts)
	assert(panel.previous.disabled == false and panel.current == accounts)
	var past = panel.left.get_parsed_text()
	for label in ["〔2.05〕","〔3.13〕","〔0.02〕","0.875","前置条件"]:
		assert(past.contains(label))
	assert(panel.right.get_parsed_text().contains("〔4.14〕"))
	await _shot("links-ledger")
	panel.previous.pressed.emit()
	assert(panel.current == famine)
	panel.next.pressed.emit()
	assert(panel.current == accounts)
	panel.left.meta_clicked.emit(w.journal.line+"/2/5")
	assert(panel.right.get_parsed_text().contains("〔4.13〕"))
	panel.filter.select(3)
	panel.filter.item_selected.emit(3)
	assert(panel.right.get_parsed_text().contains("〔4.14〕") and panel.right.get_parsed_text().contains("经由〔4.13〕"))
	assert(panel.right.get_parsed_text().contains("缺粮 0.125"))
	await _shot("links-indirect")
	panel.filter.select(2)
	panel.filter.item_selected.emit(2)
	assert(not panel.left.get_parsed_text().contains("直接因果"))
	await _shot("links-same-year")
	panel.original.pressed.emit()
	assert(not panel.visible and book.chosen == 2 and book.cid == "leviathan")
	book.report.meta_clicked.emit("check/2.05")
	assert(book.field_details.visible and book.field_details.title == "产业调整")
	book.field_details.hide()
	book.country.item_selected.emit(w.order.find("chong"))
	book.show_round(2)
	book.report.meta_clicked.emit("links/2.07")
	panel.filter.select(1)
	panel.filter.item_selected.emit(1)
	assert(panel.left.get_parsed_text().contains("〔1.10〕"))
	panel.filter.select(0)
	panel.filter.item_selected.emit(0)
	assert(panel.right.get_parsed_text().contains("〔18.12〕"))
	panel.right.meta_clicked.emit(w.journal.line+"/18/12")
	await _shot("links-border")
	assert(panel.left.get_parsed_text().contains("雾津") and panel.left.get_parsed_text().contains("-1"))
	panel.original.pressed.emit()
	assert(book.cid == "niciyuan" and book.chosen == 18 and book.report.get_parsed_text().contains("〔18.12〕"))
	assert(screen.focus == "leviathan" and screen.past == -1)
	book.hide()
	assert(not book.links and not panel.graph)
	screen._scrub(23)
	screen._select("niciyuan")
	screen._open_book()
	book.report_tab.pressed.emit()
	book.report.meta_clicked.emit("links/23.17")
	assert(panel.visible and panel.graph.cutoff == 23 and not panel.right.get_parsed_text().contains("24.14"))
	var anchor = panel.current
	panel.right.meta_clicked.emit(w.journal.line+"/24/14")
	assert(panel.current == anchor)
	panel.hide()
	book.hide()
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == before)
	print("LINKS UI PASS")
	quit()
