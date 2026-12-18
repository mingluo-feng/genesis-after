extends SceneTree
const Editor = preload("setup_editor.gd")
const OUT = "res://.tmp/evolution-setup/"
var received = []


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
	var registry = {"tile":{},"country":{"a":"河谷国","b":"托码头","c":"牛牛冲族"},
		"species":{"human":"人类","dwarf":"矮人","merfolk":"鲛人"},"cohort":{}}
	for i in 240:
		registry.tile["河谷/"+str(i)] = "河谷 %d · 平原" % (i+1)
	var ui = Editor.new()
	root.add_child(ui)
	ui.applied.connect(func(pack): received.append(pack))
	ui.edit(registry,{})
	await _shot("off")
	assert(not ui.enabled.button_pressed and ui.visible and not received)
	assert(ui.traits.get_item_text(0).contains("国家") and ui.host_title.text.contains("国家"))
	assert(ui.overview.is_visible_in_tree() and not ui.formulas.is_visible_in_tree())
	assert(ui.overview.get_children().any(func(c): return c is Label and "+8 个百分点" in c.text))
	assert(ui.overview.get_children().any(func(c): return c is Label and "+5 个百分点" in c.text))
	ui._apply()
	assert(received == [{}] and not ui.visible)
	ui.edit(registry,{})
	ui.enabled.button_pressed = true
	assert(ui._check(),ui.status.text)
	var initial = ui.draft.duplicate(true)
	ui.groups.get_child(0).button_pressed = false
	assert(not ui.draft.groups["耕作"])
	assert("已停用" in ui.group_label.text)
	ui.tabs[1].pressed.emit()
	assert(ui.formulas.is_visible_in_tree())
	ui.amount.text = "1/0"
	ui.amount.text_changed.emit(ui.amount.text)
	ui._apply()
	assert(ui.visible and received.size()==1)
	ui.groups.get_child(0).button_pressed = true
	ui.amount.text = "12"
	ui.amount.text_changed.emit(ui.amount.text)
	ui.every.text = "2"
	ui.every.text_changed.emit(ui.every.text)
	ui.unit.select(1)
	ui.unit.item_selected.emit(1)
	assert(not ui._check())
	ui.unit.select(0)
	ui.unit.item_selected.emit(0)
	assert(ui._check())
	ui.tabs[0].pressed.emit()
	assert(ui.overview.get_children().any(func(c): return c is Label and "+12 个百分点" in c.text))
	assert(ui.overview.get_children().any(func(c): return c is Label and "每 2 年" in c.text))
	ui.add.pressed.emit()
	assert(not ui._check() and ui.status.text.contains("重复"))
	ui.remove.pressed.emit()
	assert(ui._check())
	ui.traits.select(2)
	ui.traits.item_selected.emit(2)
	assert(ui.host.item_count==240 and ui.species.item_count==3 and ui.bindings.item_count==0)
	assert(ui.empty.visible and "地区族群" in ui.host_title.text)
	ui.add.pressed.emit()
	assert(not ui.empty.visible and ui.target_form.visible)
	ui.host.select(5)
	ui.host.item_selected.emit(5)
	ui.species.select(1)
	ui.species.item_selected.emit(1)
	ui.first.text = "5"
	ui.first.text_changed.emit(ui.first.text)
	ui.last.text = "3"
	ui.last.text_changed.emit(ui.last.text)
	assert(not ui._check())
	ui.last.text = "8"
	ui.last.text_changed.emit(ui.last.text)
	assert(ui._check(),ui.status.text)
	await _shot("cohort")
	var current = ui.draft.duplicate(true)
	assert(current.bindings.back().id==Editor.District.cohort_id("河谷/5","dwarf"))
	assert(current.bindings.back().start==5 and current.bindings.back().until==8)
	ui.add.pressed.emit()
	ui.remove.pressed.emit()
	assert(ui.draft==current)
	ui._dialog(true)
	ui.files.hide()
	ui._path(OUT+"demo.json")
	assert(not ui.dirty)
	ui._example()
	assert(ui.draft==initial)
	ui._dialog(false)
	ui.files.hide()
	ui._path("res://data/atlas.json")
	assert(ui.draft==initial)
	ui._path(OUT+"demo.json")
	assert(ui.draft.bindings.back().id==current.bindings.back().id and ui.visible)
	ui._source()
	ui.code.text = "{"
	ui.raw.confirmed.emit()
	assert(ui.raw.visible and ui.source_error.text and ui.code.text=="{")
	await _shot("invalid")
	ui.code.text = JSON.stringify(current,"",false)
	ui.raw.confirmed.emit()
	assert(not ui.raw.visible)
	ui._apply()
	assert(not ui.visible and received.size()==2 and received[1].bindings.back().start==5)
	var used = received[1].duplicate(true)
	ui.edit(registry,used)
	ui._remove()
	ui.hide()
	assert(used == received[1] and received.size()==2)
	var changed = registry.duplicate(true)
	changed.country.erase("a")
	ui.edit(changed,used)
	assert(not ui._check())
	ui._example()
	assert(ui._check())
	ui.enabled.button_pressed = false
	ui._apply()
	assert(received.back()=={})
	ui.edit(registry,{})
	assert(ui._validate_import(Editor.PackIO.parse('{"format":"evolution-traits-1","groups":{},"traits":{},"bindings":[]}')))
	assert(ui.rules.disabled and ui.host.disabled and ui.add.disabled)
	ui._example()
	assert(ui._check())
	assert(registry.country.has("a"))
	print("EVOLUTION SETUP PASS")
	quit()
