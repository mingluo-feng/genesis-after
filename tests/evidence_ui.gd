extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")

const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(label+".png")
		assert(root.get_texture().get_image().save_png(path) == OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	WorldFixture.edit_world(screen.menu)
	var edit = screen.menu.editor
	edit.rows["tuomatou"].pressed.emit()
	edit.edit_button.pressed.emit()
	edit._tab(edit.Step.POLICY)
	assert(edit.preferences.coastal.button_pressed and not edit.preferences.support_first.button_pressed)
	edit.preferences.support_first.button_pressed = true
	edit.title.text = edit.draft_id.right(8)
	assert(edit.changed() and edit._pack().field_preferences.size() == 2)
	await _shot("site-preferences")
	edit._tab(edit.Step.REVIEW)
	edit.save_button.pressed.emit()
	assert(edit.shelf.visible and not edit.form.visible)
	edit.leave()
	assert(not edit.visible and WorldFixture.saved(screen.menu)[edit.draft_id].field_preferences.size() == 2)
	var w = Sim.new()
	w.start_history_demo()
	for n in 6: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	screen._install(w)
	screen._select("leviathan")
	screen._open_book()
	var book = screen.book
	book.show_round(4)
	assert(book.report_actions.check.text == "查决策")
	book.report_actions.check.pressed.emit()
	assert(book.field_details.visible and book.field_details.details.get_parsed_text().contains("投入前"))
	book.field_details.hide()
	book.report.meta_clicked.emit("4.13")
	assert(book.report_actions.check.text == "查收支")
	book.report_actions.check.pressed.emit()
	var dialog = book.field_details
	assert(dialog.visible and dialog.title == "年度收支")
	var detail = dialog.details.get_parsed_text()
	for term in ["0.875","0.125","饥荒","农业用地不足","实际口粮","产业方案比较"]:
		assert(detail.contains(term))
	await _shot("ledger")
	dialog.details.scroll_to_paragraph(dialog.details.get_paragraph_count()-1)
	await _shot("production")
	dialog.hide()
	book.report.meta_clicked.emit("2.05")
	assert(book.chosen == 2 and book.report_actions.check.text == "查决策")
	book.report.meta_clicked.emit("check/4.13")
	assert(not dialog.visible)
	book.report.meta_clicked.emit("check/2.05")
	assert(dialog.visible and dialog.title == "产业调整")
	assert(dialog.details.get_parsed_text().contains("采用 100／0／0"))
	await _shot("policy")
	dialog.hide()
	book.country.item_selected.emit(w.order.find("tuomatou"))
	book.show_round(2)
	book.report.meta_clicked.emit("check/2.03")
	assert(dialog.visible and dialog.details.get_parsed_text().contains("会选中龙原"))
	await process_frame
	dialog.details.scroll_to_paragraph(dialog.details.get_paragraph_count()-1)
	await _shot("coast")
	dialog.hide()
	book.show_round(0)
	book.report.meta_clicked.emit("check/0.01")
	assert(dialog.visible and dialog.title == "建国物资")
	dialog.hide()
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == before)
	print("EVIDENCE UI PASS")
	quit()
