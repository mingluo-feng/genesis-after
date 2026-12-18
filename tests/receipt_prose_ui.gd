extends SceneTree
## 只读试验局，复查正文、段落引用和实际判定窗口。
const Trial = preload("res://game/world/supply_trial.gd")
const Records = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+name+".png")==OK)


func _run():
	var w = Trial.create()
	w.step()
	var before = Records.fingerprint(w)
	var screen = preload("res://world.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._scrub(-1)
	screen._select("tuomatou")
	screen._open_book()
	var book = screen.book
	book.chapters.select(0)
	book._chapter(0)
	print(OS.get_user_data_dir()," ",book.narrative.get_parsed_text())
	assert("探明星谷" in book.narrative.get_parsed_text() and "缺粮126" in book.narrative.get_parsed_text())
	await _shot("volume")
	book.source_button.pressed.emit()
	var refs = book.source_notes.get_parsed_text()
	for id in ["1.01","1.02","2.02","2.03"]: assert(id in refs,str(refs))
	await _shot("refs")
	book.source_notes.meta_clicked.emit("2.02")
	assert(book.chosen==2 and book.active_ref=="2.02")
	assert("实食181" in book.report.get_parsed_text())
	await _shot("report")
	book.draft_button.pressed.emit()
	assert(book.reading_draft and "缺粮126" in book.report.get_parsed_text())
	book.draft_button.pressed.emit()
	book.report_actions.check.pressed.emit()
	assert(book.field_details.visible and "国家决策依据" in book.field_details.details.get_parsed_text())
	var detail = book.field_details.details.get_parsed_text()
	assert("采用 扩张 星谷" in detail and "雾港" not in detail and "龙溪" in detail,str(detail))
	await _shot("proof")
	assert(before==Records.fingerprint(w))
	print("RECEIPT UI PASS")
	quit()
