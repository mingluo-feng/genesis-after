extends "res://tests/workshop.gd"
const Studio = preload("res://game/editors/countries/voice_studio.gd")
const Works = preload("res://game/world/works.gd")
const C = preload("res://game/history/chronicle.gd")


func _run():
	assert(not FileAccess.file_exists(Studio.DRAFT))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.open_workshop()
	var shelf = menu.shelf
	shelf.open("文风库")
	shelf.subtype.select(2)
	shelf._kind(2)
	shelf.edit_button.pressed.emit()
	var view = shelf.get_child(-1)
	assert(view is Studio and view.drafts.size()==5)
	var samples = view.samples.samples
	var custom = Studio.Design.preset("forum_voice")
	var article = {"facts":{"句式":{"pattern":"本年巡查{地点}，派去{派出}人。","values":{"地点":"派去湾","派出":12}}}}
	assert("今年巡查派去湾。分过去了12人。" in Studio.Design.annual(custom,article))
	assert(Studio.Design._outside_facts("楼主去晴岳派去14人",{"楼主":"回帖人","去晴":"误","派去1":"误"},{"晴岳":true,"14":true})=="回帖人去晴岳派去14人")
	assert(view.outputs.forum_voice.text.find("315人")<view.outputs.forum_voice.text.find("晴岳"))
	await _shot("five-voices")
	view.compare.button_pressed = true
	view.compare.pressed.emit()
	await _shot("five-builtin")
	view.compare.button_pressed = false
	for sample in view.samples.samples:
		view.topic.select(view.samples.samples.find(sample))
		view.topic.item_selected.emit(view.topic.selected)
		if sample.has("titles"):
			for i in range(1,view.section.item_count):
				view.section.select(i)
				view.section.item_selected.emit(i)
				for output in view.outputs.values():
					assert(output.text and "无法对齐" not in output.text and "null" not in output.text)
				if sample.topic=="连年开图" and i==3: await _shot("five-grain")
			view.section.select(0)
			view.section.item_selected.emit(0)
			if sample.kind=="国史长篇": await _shot("five-long")
			continue
		var results = {}
		for skill in view.drafts:
			var rendered = view.outputs[skill].text
			if sample.kind=="年报":
				for value in sample.facts["句式"].values.values(): assert(str(value) in rendered,str(rendered))
			else: assert("鹤川" in rendered,str(rendered))
			assert(rendered not in results and "null" not in rendered,str(rendered))
			results[rendered] = true
			print(sample.topic," ",view.countries[skill]," ",rendered.replace("\n"," "))
		if sample.year==1: await _shot("five-loss")
		if sample.kind=="国史":
			view._select("forum_voice")
			await _shot("five-history")
			view._evidence()
			await process_frame
			assert(sample.refs[0] in view.source_text.text)
			view.evidence.hide()
	view.topic.select(0)
	view._select("forum_voice")
	var before = view.outputs.port_voice.text
	view.inputs.words.text = "取得→"
	view.inputs.words.text_changed.emit()
	assert(view.commit.disabled)
	view._reset()
	view.inputs.speaker.text = "回帖人"
	view.inputs.speaker.text_changed.emit("回帖人")
	assert("回帖人" in view.outputs.forum_voice.text and before==view.outputs.port_voice.text)
	view.commit.pressed.emit()
	await process_frame
	var work = shelf._parse()
	assert(work.skill=="forum_voice" and work.profile.speaker=="回帖人")
	shelf.title.text = "回帖试验"
	shelf._save()
	assert(Works.L.list_entries("pen")["回帖试验"]==work)
	shelf.close()
	assert(_select("world","无名之地") and await _ready_map())
	assert(not Works.apply(panel,"pen",[work],"country/tuomatou"))
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	var world = panel.new_world()
	for i in 8: world.step()
	for sample in samples:
		if sample.has("titles"): continue
		var year = int(sample.year)
		var base = C.annual(world.journal.reports,"tuomatou",year,true) if sample.kind=="年报" else C.volume(world.journal.reports,"tuomatou",0,year,{},true)
		assert(base.text==sample.text and sample.refs.size()==sample.evidence.size())
		for ref in sample.refs: assert(sample.evidence.has(ref))
	var draft = C.annual(world.journal.reports,"tuomatou",5,true)
	var official = C.annual(world.journal.reports,"tuomatou",5)
	print("OFFICIAL ",official.text)
	assert("回帖人" in official.text and "回帖人" not in draft.text)
	var history = C.volume(world.journal.reports,"tuomatou",0,5)
	print("HISTORY ",history.text)
	assert("回帖人" in history.text and "回帖人　楼主" not in history.text)
	var restored = Records.restore(Records.store(world))
	assert(restored and C.annual(restored.journal.reports,"tuomatou",5).text==official.text)
	var lab = preload("res://labs/translator/lab.tscn").instantiate()
	root.add_child(lab)
	var trial = lab.open_voices()
	trial.inputs.speaker.text = "本埠"
	trial.inputs.speaker.text_changed.emit("本埠")
	trial.commit.pressed.emit()
	trial.close()
	await process_frame
	trial = lab.open_voices()
	assert(trial.inputs.speaker.text=="本埠")
	print("VOICE STUDIO PASS")
	quit()
