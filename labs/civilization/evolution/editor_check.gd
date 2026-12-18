extends SceneTree
const Editor = preload("editor_panel.gd")
const OUT = "res://.tmp/evolution-ui/"


func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	_run.call_deferred()


func _shot(name):
	await process_frame
	await process_frame
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OUT+name+".png")==OK)


func _run():
	var ui = Editor.new()
	root.add_child(ui)
	await _shot("opening")
	assert(ui.views.size() == 3 and ui.views[1].tiles.a.harvest == 21 and ui.views[2].tiles.a.harvest == 17)
	assert(ui.admissions[0].ok and not ui.admissions[1].ok)
	var initial = ui.state.duplicate(true)
	ui.groups.get_child(1).button_pressed = false
	assert(ui.views[1].tiles.a.harvest == 17)
	ui.groups.get_child(1).button_pressed = true
	ui.picker.select(2)
	ui.picker.item_selected.emit(2)
	ui.amount.text = "-25"
	ui.amount.text_changed.emit(ui.amount.text)
	ui.apply_button.pressed.emit()
	assert(ui.views[1].tiles.a.need == 7)
	ui.hosts.get_child(1).button_pressed = true
	ui.apply_button.pressed.emit()
	assert(ui.views[1].tiles.a.need == 6)
	ui.targets.b.pressed.emit()
	assert(ui.place=="b")
	await _shot("modified")
	var expected = ui.draft.duplicate(true)
	ui.amount.text = "1 / 0"
	ui.amount.text_changed.emit(ui.amount.text)
	ui.apply_button.pressed.emit()
	assert(ui.editing and ui.draft == expected)
	ui._fields()
	ui._dialog(true)
	ui.files.hide()
	ui.files.file_selected.emit(OUT+"test.json")
	assert(not ui.dirty)
	ui._example()
	ui._dialog(false)
	ui.files.hide()
	ui.files.file_selected.emit(OUT+"test.json")
	assert(ui.draft==expected and not ui.dirty)
	ui._path("res://data/atlas.json")
	assert(ui.draft==expected)
	ui._raw()
	var original = ui.source.text
	ui.source.text = "{"
	ui.raw_dialog.confirmed.emit()
	assert(ui.raw_dialog.visible and ui.draft == expected)
	await _shot("invalid")
	ui.source.text = original
	ui.source.text_changed.emit()
	await _shot("source")
	ui.raw_dialog.confirmed.emit()
	assert(not ui.raw_dialog.visible and ui.draft==expected)
	var sample = expected.duplicate(true)
	sample.traits["节食"].kind = "cohort"
	sample.bindings = sample.bindings.filter(func(b): return b.trait_id != "节食")
	sample.bindings.append({"kind":"cohort","id":"a/group_a","trait_id":"节食","start":2})
	assert(ui.load_text(JSON.stringify(sample,"",false),"导入地区族群试验"))
	assert(ui.hosts.get_child_count()==6 and ui.hosts.get_child(0).disabled)
	assert(ui.views[1].tiles.a.need==8)
	ui.hosts.get_child(3).button_pressed = true
	ui.apply_button.pressed.emit()
	await _shot("cohort")
	assert(ui.draft.bindings.back().id=="b/group_b")
	assert(ui.load_text('{"format":"evolution-traits-1","groups":{},"traits":{},"bindings":[]}',"空包"))
	assert(ui.picker.disabled and ui.views[1].tiles.a.harvest == 14)
	assert(ui.state == initial)
	print("EVOLUTION EDITOR PASS")
	quit()
