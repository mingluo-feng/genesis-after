extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Voice = preload("res://game/narrative/voice_pack.gd")
const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Annals = preload("res://game/narrative/voice_annals.gd")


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
	for file in DirAccess.get_files_at(Voice.PRESETS):
		if file.get_extension() == "json":
			var result = Voice.read_file(Voice.PRESETS+file)
			assert(result.has("pack"))
			for key in result.pack.lines:
				var sample = Voice.events[key].sample.duplicate()
				sample.merge(Voice.events[key].get("when",{}))
				for i in result.pack.lines[key].size():
					var text = Voice.render(result.pack,key.get_slice(".",0),sample,i)
					assert(text and not "{" in text)
	var basic = {"schema":1,"name":"拾忆者","lines":{"famine":["还剩 {after} 位{people}。"]}}
	assert(Voice.problem(basic) == "")
	assert(Voice.render(basic,"famine",Voice.events["famine.one"].sample,0) == "还剩 1 位国民。")
	var legacy = {"id":"old/4/13","kind":"famine","data":Voice.events["famine.one"].sample}
	assert(Voice.quote(basic,legacy) == "还剩 1 位国民。")
	var mixture = {"schema":2,"name":"机器","lines":{"famine":["主"],"famine.one":["仅剩一个。"]},
		"mix":{"percent":30,"voice":basic}}
	assert(Voice.problem(mixture) == "" and Voice.quote(mixture,legacy) == "仅剩一个。")
	var count = 0
	for i in 1000:
		var line = Voice.pick(mixture,"famine",Voice.events.famine.sample,str(i))
		count += int(line == "还剩 3 位国民。")
	assert(count > 240 and count < 360)
	for n in [-5,0,100,1.5,"30"]:
		mixture.mix.percent = n
		assert(Voice.problem(mixture) != "")
	mixture.mix.percent = 50
	mixture.mix.voice = mixture.duplicate(true)
	assert(Voice.problem(mixture) != "")
	for bad in [{"missing":["句子"]},{"famine":["{wrong}"]},{"famine":["〔1.01〕"]},{"growth":"句子"},{"growth":[""]}]:
		var broken = basic.duplicate(true)
		broken.lines = bad
		assert(not Voice.problem(broken).is_empty())
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	WorldFixture.edit_world(menu)
	var edit = menu.editor
	edit._request("")
	edit.story.text = "鲸背上的船队，循潮汐而行。"
	edit.voice_button.pressed.emit()
	var dialog = edit.voice_editor
	assert(dialog.visible and dialog.recommendation.text.contains("潮汐航记"))
	edit.story.text = ""
	assert(not edit.changed())
	var preset = -1
	for index in dialog.presets.item_count:
		if dialog.presets.get_item_metadata(index) == Voice.PRESETS+"network.json":
			preset = index
	assert(preset >= 2)
	dialog._preset(preset)
	assert(dialog.draft.name == "集群日志")
	assert(dialog.preview.text.contains("云津（山地）"))
	await _shot("voice-region")
	dialog._import("res://data/civilizations.json")
	assert(dialog.draft.name == "集群日志" and not dialog.notice.text.is_empty())
	dialog.hide()
	assert(not edit.changed())
	edit.voice_button.pressed.emit()
	assert(dialog.draft.lines.is_empty())
	dialog.variables.get_child(1).pressed.emit()
	await process_frame
	assert(dialog.sentences.text == "{we}" and dialog.preview.text.contains("我们"))
	dialog._import(Voice.PRESETS+"network.json")
	dialog.sentences.text = "{bad}"
	dialog.sentences.text_changed.emit()
	assert(dialog.get_ok_button().disabled)
	dialog.sentences.text = "{we}第一次相遇，在{terrain}。"
	dialog.sentences.text_changed.emit()
	assert(dialog.preview.text.contains("集群第一次相遇，在山地。"))
	var i = Voice.events.keys().find("famine.zero")
	dialog.event_list.select(i)
	dialog.event_list.item_selected.emit(i)
	assert(dialog.preview.text.contains("最后一次同步"))
	await _shot("voice-editor")
	var tides = -1
	for index in dialog.blends.item_count:
		if dialog.blends.get_item_metadata(index) == Voice.PRESETS+"tides.json":
			tides = index
	assert(tides > 0)
	dialog._blend(tides)
	assert(dialog.mix_row.visible and dialog.active.name == "潮汐航记")
	dialog.slider.value = 35
	dialog._channel(1)
	dialog.event_list.select(4)
	dialog.event_list.item_selected.emit(4)
	assert(dialog.current == "annals.fallow" and dialog.preview.text.contains("65%") and dialog.preview.text.contains("35%"))
	dialog.sentences.text = "又过 {years} 年，点名时再无人应答。"
	dialog.sentences.text_changed.emit()
	await _shot("mixed")
	assert(dialog.draft.mix.voice.lines["annals.fallow"][0].contains("点名"))
	dialog._layer(0)
	assert(dialog.sentences.text.contains("农业负载"))
	dialog._remove_mix()
	assert(not dialog.draft.has("mix"))
	dialog._blend(1)
	assert(dialog.picker.visible and dialog.importing_secondary)
	dialog.picker.hide()
	dialog.picker.file_selected.emit(Voice.PRESETS+"tides.json")
	dialog.slider.value = 35
	dialog._channel(0)
	dialog.sentences.text = ""
	dialog.sentences.text_changed.emit()
	var zero = Voice.events.keys().find("famine.zero")
	dialog.event_list.select(zero)
	dialog.event_list.item_selected.emit(zero)
	dialog.sentences.text = "最后一次同步，潮水照旧往还。"
	dialog.sentences.text_changed.emit()
	assert(DirAccess.make_dir_recursive_absolute("user://voices/") == OK)
	var path = "user://voices/"+preload("res://simulation/countries/civilizations.gd").new_id()+".json"
	dialog.picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog._file(path)
	assert(Voice.read_file(path).pack == dialog.draft)
	dialog.get_ok_button().pressed.emit()
	assert(edit.changed() and edit._pack().voice == dialog.draft)
	edit.voice_button.pressed.emit()
	assert(dialog.presets.get_item_metadata(dialog.presets.item_count-1).begins_with("user://voices/"))
	dialog._preset(1)
	assert(dialog.draft.lines.is_empty())
	dialog._import(path)
	assert(dialog.draft == edit.voice)
	dialog.hide()
	edit.title.text = edit.draft_id.right(8)
	edit._tab(edit.Step.REVIEW)
	edit.save_button.pressed.emit()
	assert(edit.shelf.visible and not edit.form.visible)
	edit.leave()
	var id = edit.draft_id
	assert(WorldFixture.countries(menu)[id].voice == dialog.draft)
	WorldFixture.open_library_copy(menu)
	WorldFixture.select_settled(menu.settings)
	while menu.settings.watch.disabled:
		await process_frame
	menu.settings.watch.pressed.emit()
	var personal = screen.sim
	assert(C.report(personal,id,0).contains("集群第一次相遇"))
	var w = Sim.new()
	var baseline = Sim.new()
	var roster = w.races.duplicate(true)
	roster.leviathan.voice = dialog.draft.duplicate(true)
	assert(w.configure(roster))
	w.start_history_demo()
	baseline.start_history_demo()
	for n in 6:
		w.step()
		baseline.step()
	assert(w.history == baseline.history and w.dice == baseline.dice)
	var before = JSON.stringify(w.journal.pages)
	var report = C.report(w,"leviathan",4)
	assert(report.contains("〔4.14〕") and report.contains("← 4.13") and report.contains("最后一次同步"))
	assert(not C.report(baseline,"leviathan",4).contains("最后一次同步"))
	assert(C.report(w,"leviathan",4) == report and JSON.stringify(w.journal.pages) == before)
	var note = Annals.inscription(w.journal.pages,"leviathan",4,4,dialog.draft)
	assert(note.topic == "fallow" and note.sources.map(C.ref_no) == ["2.15","4.14"])
	assert(note == Annals.inscription(w.journal.pages.slice(0,5),"leviathan",4,4,dialog.draft))
	assert(Annals.inscription(w.journal.pages,"leviathan",2,3,dialog.draft).is_empty())
	assert(Annals.inscription(w.journal.pages,"leviathan",0,0,dialog.draft).topic == "found")
	assert(Annals.inscription(w.journal.pages,"leviathan",0,6,basic).is_empty())
	var history = Sim.new()
	history.start_history_demo()
	for year in 25:
		history.step()
	var pages = history.journal.pages
	var change = Annals.inscription(pages,"niciyuan",24,24,dialog.draft)
	assert(change.topic == "effective" and change.sources[1].source == change.sources[0].id)
	assert(Annals.inscription(pages,"niciyuan",23,23,dialog.draft).get("topic") != "effective")
	assert(Annals.inscription(pages,"chong",1,1,dialog.draft).topic == "frontier")
	var route = Annals.inscription(pages,"tuomatou",4,4,dialog.draft)
	assert(route.topic == "route" and route.sources.map(C.ref_no) == ["2.03","4.02"])
	assert(route.text.contains("云川") and route.text.contains("龙原"))
	assert(Annals.inscription(pages,"tuomatou",1,3,dialog.draft).get("topic") != "route")
	assert(Annals.inscription(pages,"chong",10,10,dialog.draft).topic == "route")
	screen._install(w)
	screen._select("leviathan")
	screen._open_book()
	screen.book.show_era(4)
	assert(screen.book.report.get_parsed_text().contains("最后一次同步"))
	assert(screen.book.narrative.get_parsed_text().contains(note.text))
	await _shot("voice-report")
	assert("〔" not in screen.book.narrative.get_parsed_text())
	screen.book.source_button.pressed.emit()
	assert("〔2.15〕" in screen.book.source_notes.get_parsed_text())
	screen.book.source_notes.meta_clicked.emit("2.15")
	assert(screen.book.chosen == 2 and screen.book.report.get_parsed_text().contains("〔2.15〕"))
	var slot = Records.store(w)
	roster.leviathan.voice.lines.clear()
	var restored = Records.restore(slot)
	assert(C.report(restored,"leviathan",4) == report)
	var fork = Records.branch(restored,4)
	assert(C.report(fork,"leviathan",4) == report)
	assert(Annals.inscription(fork.journal.pages,"leviathan",4,4,fork.races.leviathan.voice) == note)
	assert(C.report(Records.restore(Records.store(fork)),"leviathan",4) == report)
	print("VOICES PASS")
	quit()
