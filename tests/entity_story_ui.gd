extends SceneTree
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")


func _initialize():
	call_deferred("run")


func shot(title):
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute("res://.tmp")
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://.tmp/entity-"+title+".png")==OK)


func run():
	var lab = preload("res://labs/translator/lab.tscn").instantiate()
	lab.scenario = lab.Sim.new(false).cfg.world_maps.regional.presets.size()+2
	root.add_child(lab)
	var world = lab.demo_world
	var stamp = Records.fingerprint(world)
	var ids = lab.Entities.countries(world)
	assert(lab.demo_id=="originium" and lab.overview.official.text==lab.study.comparison.official)
	assert(lab.trial==null and lab.current.tags=="【实体叙事】＋【客观记录】")
	assert(lab.study.national==lab.study.triggered and lab.study.national.size()==2)
	await shot("home")
	lab.open_paths()
	assert(not lab.records.buttons[1].visible and not lab.records.buttons[4].visible)
	assert("消散" not in lab.records.export_data().trial.text)
	await shot("paths")
	lab.home()
	lab.demo_annual=false
	lab.demo_last=4
	lab.show_live()
	assert(lab.overview.official.text==lab.study.comparison.official)
	lab.home()
	lab.choose_reader(ids.find("frost"))
	assert("霜花" in lab.overview.official.text and "源石" not in lab.overview.official.text)
	lab.choose_reader(ids.find("tuomatou"))
	assert("源石" in lab.overview.official.text)
	assert(lab.trial and "ledger_notes" in lab.study.national and not lab.study.national.has("entity_narrative"))
	await shot("ordinary")
	lab.queue_free()
	await process_frame
	var screen = preload("res://world.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(world)
	screen._scrub(2)
	screen._open_book()
	var book = screen.book
	assert(book.country.item_count==ids.size())
	book.country.item_selected.emit(ids.find("tuomatou"))
	book.preview_button.pressed.emit()
	assert(book.preview.visible)
	book.country.item_selected.emit(ids.find("originium"))
	assert(book.body.visible and not book.preview.visible and not book.preview_button.visible)
	assert(book.cutoff==2 and book.years.item_count==3 and book.metric_names[1].text=="分布地区")
	await shot("history")
	book._toggle_sources()
	book._locate(C.ref_no(world.journal.entity_pages[1].originium[0]))
	assert(book.chosen==1 and "最后的净土" in book.report.get_parsed_text())
	await shot("report")
	assert(not world.journal.entity_pages[1].originium[0].evidence.inputs.entities[0].routes)
	book._toggle_draft()
	assert(not book.draft_button.visible and "覆盖率" in book.report.get_parsed_text())
	book._toggle_draft()
	book.country.item_selected.emit(ids.find("frost"))
	assert("霜花" in book.report.get_parsed_text())
	assert(book.route_button.visible)
	book.route_button.pressed.emit()
	assert(world.journal.entity_pages[1].frost[0].evidence.inputs.entities[0].routes)
	await shot("routes")
	book.route_button.pressed.emit()
	book.country.item_selected.emit(ids.find("tuomatou"))
	assert("源石" in book.report.get_parsed_text() and book.metric_names[1].text=="领地" and not book.route_button.visible)
	await shot("receiver")
	assert(stamp==Records.fingerprint(world))
	print("ENTITY STORY UI PASS")
	quit()
