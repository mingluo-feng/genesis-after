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


func _pick(panel,slot):
	for i in panel.slots.item_count:
		if panel.slots.get_item_metadata(i) == slot:
			panel.slots.select(i)
			panel.slots.item_selected.emit(i)
			panel.load_button.pressed.emit()
			return
	assert(false)


func _run():
	var w = Sim.new()
	w.start_history_demo()
	for n in 60: w.step()
	var original = Records.fingerprint(w)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._scrub(1)
	assert(screen.branch_button.visible)
	await _shot("fork")
	screen.branch_button.pressed.emit()
	screen.reroll.button_pressed = true
	screen.branch_prompt.get_ok_button().pressed.emit()
	var slot = screen.original_slot
	assert(slot and screen.dirty and screen.sim.roll_stream and screen.sim.turn == 2)
	assert(Records.fingerprint(Records.restore(slot)) == original and screen.sim.history == w.history.slice(0,2))
	screen.sim.step()
	var alt = Records.store(screen.sim)
	assert(Records.restore(alt).journal.pages == screen.sim.journal.pages)
	screen._open_book()
	var book = screen.book
	screen.comparison_button.pressed.emit()
	var p = book.branch_panel
	assert(p.visible and p.slots.get_selected_metadata() == slot)
	p.load_button.pressed.emit()
	assert(p.model.cutoff == 2 and p.model.common == 1)
	p.hide()
	book.hide()
	var foreign = Sim.new()
	foreign.start("different")
	var bad_slot = Records.store(foreign)
	var fixed = Records.branch(w,1,"0123456789abcdef")
	while fixed.turn <= 60: fixed.step()
	var stamp = Records.fingerprint(fixed)
	var pages = JSON.stringify(fixed.journal.pages)
	screen._install(fixed)
	screen._open_book()
	await _shot("entry")
	screen.comparison_button.pressed.emit()
	_pick(p,bad_slot)
	assert(not p.model and p.summary.text.contains("开局不同") and not p.body.visible)
	_pick(p,slot)
	assert(p.visible and p.model.common == 1 and p.chosen == 2 and p.cid == "tuomatou")
	assert(p.summary.text.contains("托码头") and p.overview.get_parsed_text().contains("均失败"))
	assert(p.readers[0].get_parsed_text().contains("掷 9") and p.readers[1].get_parsed_text().contains("掷 5"))
	await _shot("split")
	assert(p.readers[1].get_global_rect().end.y < p.size.y)
	var a = fixed.journal.line+"/2/2"
	var b = w.journal.line+"/2/2"
	p.readers[1].meta_clicked.emit(a)
	assert(not p.details.visible)
	p.readers[1].meta_clicked.emit(b)
	assert(p.proof_side == 1 and p.details.visible and p.details.details.get_parsed_text().contains("掷出 5"))
	await _shot("source")
	p.details.hide()
	p.readers[0].meta_clicked.emit(a)
	assert(p.proof_side == 0 and p.details.details.get_parsed_text().contains("掷出 9"))
	p.details.hide()
	var i = w.order.find("chong")
	p.country.select(i)
	p.country.item_selected.emit(i)
	p.overview.meta_clicked.emit(31)
	assert(p.chosen == 31 and p.overview.get_parsed_text().contains("均为 21 人"))
	await _shot("peak")
	var claim = p.model.countries.chong.years[31].unique[0][0]
	p.readers[0].meta_clicked.emit(claim.id)
	assert(p.details.visible and p.details.heading.text.contains(p.model.calendar.date(claim.round)))
	p.details.hide()
	p.overview.meta_clicked.emit(61)
	assert(p.chosen == 31)
	p.years.select(0)
	p.years.item_selected.emit(0)
	assert(p.readers[0].get_parsed_text() == p.readers[1].get_parsed_text())
	p.hide()
	assert(not p.model and book.visible and book.chosen == 60)
	book.hide()
	screen._scrub(1)
	screen._open_book()
	screen.comparison_button.pressed.emit()
	_pick(p,slot)
	assert(p.model.cutoff == 1 and not p.model.first and p.years.item_count == 2)
	assert(not p.headings[0].text.contains("另掷"))
	await _shot("shared")
	book.hide()
	assert(not p.model and screen.past == 1 and screen.sim == fixed)
	assert(Records.fingerprint(fixed) == stamp and JSON.stringify(fixed.journal.pages) == pages)
	assert(Records.fingerprint(w) == original and Records.fingerprint(Records.restore(slot)) == original)
	print("BRANCHES UI PASS")
	quit()
