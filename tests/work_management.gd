extends "res://tests/workshop.gd"
const Works = preload("res://game/world/works.gd")
const L = Works.L
const T = preload("res://game/ui/work_transfer.gd")


func _run():
	if DirAccess.dir_exists_absolute(L.ROOT) or Records.slots():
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
	var t = shelf.transfer
	var count = 0
	for label in shelf.categories:
		shelf.open(label)
		for i in shelf.categories[label].size():
			shelf.subtype.select(i)
			shelf._kind(i)
			var kind = shelf.kind
			var source = shelf.works.values().front() if shelf.works else Works.example(kind,panel)
			if kind=="surface_feature": source = preload("res://game/world/material_samples.gd").features()[0]
			var d = JSON.parse_string(JSON.stringify(source,"",false,true))
			var err = Works.issue(kind,d,panel)
			assert(not err,kind+" "+err)
			var original = shelf.works.duplicate(true)
			assert(not L.save(kind,"独立甲",d),str(kind))
			shelf._locate("独立甲")
			var uid = shelf.index_data["独立甲"].id
			shelf._details()
			shelf.fields.title.text = "改名"
			shelf.fields.author.text = "演化工坊"
			shelf.fields.tags.text = "试作品"
			shelf.details_dialog.hide()
			shelf._change_details()
			assert(shelf.index_data["改名"].id==uid and shelf.index_data["改名"].revision==2,str(kind))
			assert(shelf.works["改名"]==d,str(kind))
			shelf._favorite()
			shelf.search.text = "试作品"
			shelf._filter()
			assert(shelf.list.item_count==1)
			shelf.search.text = "查找一个不存在的词"
			shelf._filter()
			assert(not shelf.list.item_count and (shelf.new_button.visible or shelf.shortcut.visible))
			shelf._reveal()
			shelf._favorite()
			if kind=="world":
				assert(not L.save(kind,"独立乙",d))
				shelf._locate("独立乙")
			else:
				shelf._copy()
				shelf.title.text = "独立乙"
				assert(shelf._save(),kind+" "+shelf.note.text)
			assert(shelf.index_data["独立乙"].id!=uid)
			shelf.list.select(shelf._find("改名"),false)
			var selected = shelf._selected()
			assert(selected.size()==2)
			var path = "user://"+kind+".json"
			t.choose(kind,selected)
			t.hide()
			t._selected(path)
			assert(FileAccess.file_exists(path),shelf.note.text)
			shelf._ask_delete()
			shelf.confirm_delete.hide()
			shelf._delete()
			assert(L.list_entries(kind)==original,str(kind))
			var raw = FileAccess.get_file_as_string(path)
			err = t.inspect(kind,raw)
			assert(not err,kind+" "+err)
			t._confirm()
			var idx = {}
			var after = L.list_entries(kind,null,idx)
			assert(after.has_all(selected.keys()) and idx["改名"].id==uid,kind+" "+shelf.note.text)
			assert(after["改名"]==d,str(kind))
			assert(not t.inspect(kind,raw) and not t.choices.is_anything_selected(),str(kind))
			assert(not L.manage(kind,{"改名":d},idx))
			assert(L.list_entries(kind)["独立乙"]==selected["独立乙"])
			assert(not L.manage(kind,{"独立乙":selected["独立乙"]},idx))
			print("ROUNDTRIP ",kind)
			count += 1
		shelf.close()
	print("WORK MANAGEMENT PASS ",count)
	quit()
