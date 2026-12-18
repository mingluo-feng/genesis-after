extends "res://tests/workshop.gd"
const Works = preload("res://game/world/works.gd")
const T = preload("res://game/ui/work_transfer.gd")
const R = Works.S.Packs.Residents

func _run():
	if DirAccess.dir_exists_absolute(Works.L.ROOT) or Records.slots():
		push_error("请使用空白隔离目录")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var shelf = menu.shelf
	menu.open_workshop()
	var path = OS.get_environment("WORK_EXCHANGE")
	if OS.get_environment("WORK_RECEIVE"):
		shelf.open("国家库")
		if shelf.works: assert(not Works.L.manage("nation",shelf.works,shelf.index_data))
		assert(not Works.L.list_entries("nation"))
		shelf.transfer.read_pack("nation",FileAccess.get_file_as_string(path))
		print("READ ",path," ",shelf.note.text)
		var d = Works.L.list_entries("nation")["归国"]
		menu.tools["创造世界"].pressed.emit()
		var err = Works.apply(panel,"nation",[d],"world")
		assert(err=="",str(err))
		var pack = panel.genesis_pack
		var k = Works.K.new()
		var key = "species/"+d.required_primary
		var id = pack.defs.keys().front()
		assert(pack.objects[key].initial[id]==11)
		assert(not pack.get("tile_types",{}) and not pack.objects.has("tile/无源"))
		var isolated = pack.duplicate(true)
		isolated.objects["tile/无源"] = {"kind":"tile"}
		assert(not k.start(isolated,"迁移"))
		k.links = {key:{"location":["tile/无源"]}}
		assert(not k.advance(1))
		assert(k.peek(key,id)==21 and k.peek("tile/无源",id)==4)
		assert(not k.advance(1))
		assert(k.peek("tile/无源",id)==1 and k.peek(key,id)==31)
		assert(R.weights(panel.bundled[d.id])[d.required_primary]==6000)
		print("RECEIVE PASS")
		quit()
		return
	shelf.open("世界库")
	await _shot("world-library")
	shelf._create()
	assert(panel.map_pending and panel.return_library)
	panel.presets.ask("world")
	panel.presets.name_field.text = "未制图"
	panel.presets.dialog.hide()
	panel.presets._save()
	assert(shelf.visible and shelf.selected_name=="未制图",panel.hint.text)
	shelf._derive()
	assert(panel.entry=="create")
	panel.profile.data.description = "未提交"
	panel.cancel()
	assert(panel.leave_library.visible)
	panel.leave_library.custom_action.emit("discard")
	assert(shelf.visible and not Works.L.list_entries("world").has("未制图副本"))
	shelf.close()
	for label in Works.CATEGORIES:
		shelf.open(label)
		if label=="地图库":
			while shelf.map_preview.is_processing(): await process_frame
		await _shot(Works.CATEGORIES[label].keys()[0]+"-library")
		shelf.close()
	shelf.open("国家库")
	shelf.new_button.pressed.emit()
	var e = shelf.native
	e.title.text = "归国"
	e._tab(e.Step.SPECIES)
	await _shot("country-edit")
	e.create_species.pressed.emit()
	var canceled = menu.pick_stack.back()
	canceled.native.species_editor.species_name.text = "不提交"
	canceled.native.leave()
	assert(canceled.native.discard.visible)
	canceled.native.discard.hide()
	canceled.native.discard.confirmed.emit()
	canceled.close()
	assert(not menu.pick_stack and e.title.text=="归国" and e.provisional_species)
	e.create_species.pressed.emit()
	var people = menu.pick_stack.back()
	var pe = people.native
	pe.species_editor.species_name.text = "星族"
	await _shot("species-edit")
	pe.new_feature_button.pressed.emit()
	var feature = menu.pick_stack.back()
	feature.field.text = "魔力"
	feature.base.text = "7"
	feature.delta.text = "10"
	feature._attribute()
	feature._use_draft()
	assert(menu.pick_stack.size()==1,feature.note.text)
	pe.species_editor._apply()
	assert(people.visible,pe.species_editor.notice.text)
	people._design()
	people._manage()
	var mgr = people.manager
	mgr.initial.text = "11"
	mgr._set_value(true)
	mgr.demand.value = 3
	mgr._needs()
	mgr._commit()
	people._apply()
	people._use_draft()
	assert(not menu.pick_stack,people.note.text)
	assert(e.title.text=="归国" and e.population_mix.size()==1)
	var primary = e.population_mix.keys().front()
	for label in ["沙族","雨族","尘族"]:
		assert(not Works.L.save("people",label,{"name":label,"description":"","traits":[]}))
	e.library_button.pressed.emit()
	people = menu.pick_stack.back()
	for label in ["沙族","雨族"]:
		var i = people._find(label)
		people.list.select(i,false)
		people._select(i)
	await _shot("selection")
	people._apply()
	assert(e.population_mix.size()==3,people.note.text)
	e._remove_resident(e.population_mix.keys().back())
	e._set_percentage(primary,6000)
	e.required_primary = primary
	e._tab(e.Step.REVIEW)
	e._save()
	assert(shelf.visible,e.notice.text)
	assert(shelf.works.has("归国"),shelf.note.text)
	var d = shelf.works["归国"]
	assert(R.profiles(d).size()==2 and R.weights(d)[primary]==6000 and d.required_primary==primary)
	assert(d.genesis.objects.size()==1 and d.genesis.defs.size()==1 and d.genesis.rules.size()==3)
	assert(not Works.L.list_entries("people").has("星族"))
	shelf._verify()
	assert("申请" in shelf.result_text and "实际" in shelf.result_text,shelf.note.text)
	assert(not shelf._trial_on([Works.G.Types.natural()[0]]))
	assert(Works.L.list_entries("nation")["归国"]==d)
	var raw = T.encode("nation",{"归国":d},shelf.index_data)
	assert(not Works.L.write_text(path if path else "user://transfer.json",raw))
	await _shot("nation-saved")
	var other = d.duplicate(true)
	other.name = "外来者"
	shelf.transfer.read_pack("nation",T.encode("nation",{"归国":other},shelf.index_data),true)
	await _shot("conflict")
	assert(shelf.transfer.review.visible and not shelf.transfer.choices.is_anything_selected())
	shelf.transfer.review.hide()
	assert(shelf.works["归国"]==Works.L.list_entries("nation")["归国"])
	print("WORK FLOW PASS")
	quit()
