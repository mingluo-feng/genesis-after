extends SceneTree
const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(name+".png")
		assert(root.get_texture().get_image().save_png(path) == OK)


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
	screen._select("tuomatou")
	screen._open_book()
	var book = screen.book
	book.show_round(27)
	assert(book.report.get_parsed_text().contains("典出〔10.02〕〔10.03〕"))
	assert(book.report.get_parsed_text().contains("落野的旧海图"))
	await _shot("map-memory")
	book.report.meta_clicked.emit("10.02")
	assert(book.chosen == 10 and book.active_ref == "10.02" and book.cid == "tuomatou")
	assert(not book.report.get_parsed_text().contains("落野的旧海图"))
	book.report_actions.check.pressed.emit()
	assert(book.field_details.visible and book.field_details.details.get_parsed_text().contains("落野"))
	await _shot("first-choice")
	book.field_details.hide()
	book.country.item_selected.emit(w.order.find("niciyuan"))
	book.show_round(48)
	assert(book.report.get_parsed_text().contains("典出〔23.17〕〔24.15〕"))
	await _shot("second-post")
	book.report.meta_clicked.emit("24.15")
	assert(book.chosen == 24 and book.active_ref == "24.15")
	book.report.meta_clicked.emit("23.17")
	assert(book.chosen == 23 and book.active_ref == "23.17")
	assert(not book.report.get_parsed_text().contains("农法第一帖"))
	book.hide()
	screen._scrub(26)
	screen._select("tuomatou")
	screen._open_book()
	assert(book.cutoff == 26)
	for i in book.years.item_count:
		assert(not book.years.get_item_text(i).contains("落野的旧海图"))
	assert(stamp == Records.fingerprint(w) and before == JSON.stringify(w.journal.pages))
	print("MEMORY UI PASS")
	quit()
