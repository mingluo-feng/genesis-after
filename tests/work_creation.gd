extends "res://tests/workshop.gd"
const Works = preload("res://game/world/works.gd")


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
	menu.open_workshop()
	var shelf = menu.shelf
	shelf.open("通用特性库")
	shelf._create()
	assert(not shelf._parse().traits)
	shelf.subtype.select(1)
	shelf._kind(1)
	var original = shelf.works.duplicate(true)
	shelf._create()
	var studio = menu.tile_studio
	var sub = studio.features
	assert(sub.save_dialog.visible)
	sub.save_name.text = "赤沙"
	sub._save_preset()
	assert(sub.items.size()==1,sub.hint.text)
	studio._save()
	assert(shelf.works.has("赤沙"),shelf.note.text)
	shelf._derive()
	assert(studio.feature_mode and studio.visible)
	studio._save()
	assert(shelf.works.has("赤沙 副本"),shelf.note.text)
	for label in original: assert(shelf.works[label]==original[label])
	shelf.close()
	for label in ["文风库","通用实体库","地图库"]:
		shelf.open(label)
		for i in shelf.subtype.item_count:
			shelf.subtype.select(i)
			shelf._kind(i)
			var kind = shelf.kind
			if kind=="complete": continue
			shelf._create()
			assert(not shelf.selected_name)
			match kind:
				"pen": shelf.get_child(-1)._save()
				"narrative": shelf.narrative_form._save()
				"voice": shelf.voice_form.hide()
				"activity","wonder_def","facility":
					assert(shelf.get_child(-1).has_method("_apply"),shelf.note.text)
					shelf.get_child(-1)._apply()
				"fill":
					assert(shelf.options.weights.values().all(func(n):return n.value==0))
					shelf.options.weights.values().front().value = 100
					shelf.options._accept()
					assert(not shelf.options.visible,shelf.options.hint.text)
				"entity": assert(not shelf._parse().defs)
				_: shelf.options._accept()
			shelf.title.text = "空白试作"+kind
			assert(shelf._save(),kind+" "+shelf.note.text)
			print("CREATE ",kind)
		shelf.close()
	shelf.open("种族库")
	shelf._create()
	shelf.native.species_editor.species_name.text = "初生族"
	shelf.native.species_editor._apply()
	assert(shelf.works.has("初生族"),shelf.note.text)
	shelf._derive()
	shelf.native.species_editor.species_name.text = "独立族"
	shelf.native.species_editor._apply()
	assert(shelf.works["初生族"].name=="初生族" and shelf.works["初生族 副本"].name=="独立族")
	shelf.close()
	print("WORK CREATION PASS")
	quit()
