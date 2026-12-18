extends "res://tests/resource_links.gd"
const Example = preload("res://tests/shared_supply.gd")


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
	assert(pick.selected==0)
	pick.select(1)
	pick.item_selected.emit(1)
	await _shot("stock-rules")
	assert(editor.position.y+editor.size.y<=root.size.y)
	editor.get_ok_button().pressed.emit()
	var before = panel.frozen_draft()
	assert(before.resource_allocation=={"灵气":"absorption"})
	var lib = panel.presets.Library
	assert(lib.extract("world",before,panel.participants(before)).resource_allocation==before.resource_allocation)
	assert(not lib.extract("map",before,{}).has("resource_allocation"))
	panel.fit_button.pressed.emit()
	assert("按吸收能力" in panel.fit_text.text and "魔力 需求 80，实得 20" in panel.fit_text.text and "灵气 需求 100，实得 75" in panel.fit_text.text,panel.fit_text.text)
	await _shot("allocation-preview")
	panel.fit_dialog.hide()
	_save("world","能力"+tag)
	before = panel.frozen_draft()
	panel.link_button.pressed.emit()
	pick = editor.selectors["灵气"]
	assert(pick.selected==1)
	pick.select(0)
	pick.item_selected.emit(0)
	panel.cancel()
	assert(panel.frozen_draft()==before)
	panel.link_button.pressed.emit()
	pick = editor.selectors["灵气"]
	pick.select(0)
	pick.item_selected.emit(0)
	editor.get_ok_button().pressed.emit()
	assert(not panel.frozen_draft().has("resource_allocation"))
	panel.fit_button.pressed.emit()
	assert("魔力 需求 80，实得 40" in panel.fit_text.text and "灵气 需求 100，实得 50" in panel.fit_text.text)
	panel.fit_dialog.hide()
	panel._fill(plan)
	assert(not panel.frozen_draft().has("resource_allocation"))
	assert(_select("world","能力"+tag))
	assert(await _ready_map())
	assert(panel.frozen_draft().resource_allocation==before.resource_allocation)
	panel.watch.pressed.emit()
	var w = screen.sim
	assert(w.habitat.current[t].consumption[elf]["魔力"].gain==20)
	screen.advance.pressed.emit()
	assert(w.history[1].tile_laws.state[t]["图_灵气"]==0)
	screen._pick(t)
	var region = screen.game_view.region
	if not region.details.visible: region.button.pressed.emit()
	await process_frame
	assert("按吸收能力" in region.details.get_parsed_text())
	print("ALLOCATION UI PASS")
	quit()
