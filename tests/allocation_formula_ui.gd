extends "res://tests/resource_links.gd"
const Example = preload("res://tests/shared_supply.gd")


const Check = preload("res://tests/allocation_formula.gd")


func _type(input,text):
	input.text = text
	input.text_changed.emit(text)


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var country = Example.mixed()
	var sid = country.species_profiles.keys().front()
	menu.races = {country.id:country}
	preload("res://tests/roster.gd").open_library_copy(menu)
	panel.checks[country.id].button_pressed = true
	assert(await _ready_map(),panel.hint.text)
	var plan = panel.frozen_draft()
	var t = panel.preview.frame.nations[country.id].land.front()
	var elf = plan.bundled[country.id].population_mix.keys().filter(func(k):return k!=sid).front()
	plan.habitat.profiles[elf] = {"consumption":{"魔力":80}}
	plan.habitat.profiles[sid] = {"consumption":{"灵气":100},"absorption":{"灵气":3}}
	plan.attributes = {"灵气":{t:100}}
	panel._fill(plan)
	panel.link_button.pressed.emit()
	var editor = panel.link_editor
	var row = editor.rows["魔力"]
	_pick_source(row,"灵气")
	row.ratio.text = "0.8"
	row.ratio.text_changed.emit("0.8")
	assert(editor.selectors.keys()==["灵气"])
	var pick = editor.selectors["灵气"]
	pick.select(2)
	pick.item_selected.emit(2)
	var box = editor.formula_rows["灵气"]
	assert(box.box.visible and "精灵 200" in box.preview.text)
	_type(box.input,"")
	editor._insert(box.input,"人口")
	assert(box.input.text=="人口" and "精灵 100" in box.preview.text)
	for bad in ["", "气运", "吸收能力 - 2","1 / (人口 - 100)"]:
		_type(box.input,bad)
		assert(editor.get_ok_button().disabled and editor.message.text,bad)
		editor._apply()
		assert(editor.visible and not panel.resource_allocation)
	_type(box.input,Check.EXPR)
	pick.select(1)
	pick.item_selected.emit(1)
	assert(not box.box.visible)
	pick.select(2)
	pick.item_selected.emit(2)
	assert(box.input.text==Check.EXPR)
	assert(not editor.get_ok_button().disabled and "精灵 400" in box.preview.text and "修仙族 600" in box.preview.text,box.preview.text)
	_type(row.ratio,"1")
	assert("精灵 340" in box.preview.text)
	_type(row.ratio,"0.8")
	await _shot("allocation-formula")
	assert(box.preview.get_global_rect().end.y<=editor.scroll.get_global_rect().end.y+1)
	editor.get_ok_button().pressed.emit()
	var before = panel.frozen_draft()
	assert(before.resource_allocation==Check.RULES)
	panel.fit_button.pressed.emit()
	assert("权重 400" in panel.fit_text.text and "权重 600" in panel.fit_text.text and "魔力 需求 80，实得 32" in panel.fit_text.text,panel.fit_text.text)
	await _shot("formula-preview")
	panel.fit_dialog.hide()
	_save("world","公式"+tag)
	before = panel.frozen_draft()
	panel.link_button.pressed.emit()
	_type(editor.formula_rows["灵气"].input,"1")
	panel.cancel()
	assert(panel.frozen_draft()==before)
	panel._fill(plan)
	assert(_select("world","公式"+tag))
	assert(await _ready_map())
	assert(panel.frozen_draft().resource_allocation==Check.RULES)
	panel.link_button.pressed.emit()
	assert(editor.formula_rows["灵气"].input.text==Check.EXPR)
	panel.cancel()
	panel.watch.pressed.emit()
	var w = screen.sim
	assert(w.habitat.current[t].consumption[elf]["魔力"].gain==32)
	screen.advance.pressed.emit()
	assert(w.history[1].tile_laws.state[t]["图_灵气"]==0)
	screen._pick(t)
	var region = screen.game_view.region
	if not region.details.visible: region.button.pressed.emit()
	await process_frame
	assert(Check.EXPR in region.details.get_parsed_text())
	print("FORMULA UI PASS")
	quit()
