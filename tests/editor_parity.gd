extends "res://tests/workshop.gd"
const Fixture = preload("res://tests/roster.gd")
const W = preload("res://simulation/entities/wonders.gd")
const Views = preload("res://map/view_library.gd")
const Browser = preload("res://game/ui/world_browser.gd")


func _run():
	_custom()
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["世界模板"].pressed.emit()
	var browser = menu.worlds
	browser.stock_mode.button_pressed = true
	await _shot("template")
	browser.starts["月影之森"].pressed.emit()
	assert(await _ready_map(),panel.hint.text)
	var plan = panel.frozen_draft()
	assert(not plan.get("genesis") and not plan.get("local_views",{}).has("metric"))
	for row in Browser.Templates.STARTS["月影之森"].tiles:
		var tile = plan.world_tiles[Browser.Templates.Types.identity(row[1])]
		assert(tile.attributes[row[2]]==row[3] and tile.rules.back().amount==row[4])
		assert(tile==plan.generator.types[tile.id])
		if row.size()>5: assert(tile.attributes["月华"]==80)
	menu.back()
	menu.back()
	assert(_select("world","无名之地",true))
	assert(await _ready_map())
	Fixture.select_settled(panel)
	var a = panel.frozen_draft()
	var world = panel.prepare_world(a)
	assert(world,panel.hint.text)
	var sid = a.bundled.niciyuan.required_primary
	for year in 4:
		var count = 0
		for site in world.local_state.tiles.values():
			var groups = site.get("mix",{}).get(sid,{})
			assert(not groups.get("unrecorded",0),str(groups))
			for n in groups.values(): count += n
		print("PAIR ",year," ",count)
		assert(count>0)
		world.step()
	panel._open_section(3)
	var tools = panel.layers
	tools.edit_view()
	var dialog = tools.editor
	var page = dialog.water_panel
	await process_frame
	dialog.scroll.scroll_vertical = 5000
	var toggle = page.find_children("*","CheckBox",true,false).front()
	toggle.button_pressed = false
	var swatch = page.find_children("*","ColorPickerButton",true,false).front()
	swatch.color = Color("ffa633")
	swatch.color_changed.emit(swatch.color)
	for box in page.find_children("*","SpinBox",true,false): box.value = 0
	await _shot("water")
	var saved = tools.snapshot()
	assert(Views.valid(saved) and saved.water.shallow=="ffa633" and not saved.water.margin and saved.water.bank_power==0)
	assert(not panel.preview.chart.shader.get_shader_parameter("extend_sea"))
	assert(panel.preview.chart.strokes.rivers.material.get_shader_parameter("ripple_power")==0.)
	dialog.apply.pressed.emit()
	var layer = {}
	tools.save_plan(layer)
	assert(layer.view_layers.water==saved.water)
	assert(not Views.valid(saved.merged({"water":{"foam_power":-1}},true)))
	panel.cancel()
	Fixture.edit_legacy_entities(menu)
	var editor = menu.editor
	editor._request("tuomatou")
	editor._tab(editor.Step.POLICY)
	editor.primary.select(1)
	editor.primary.item_selected.emit(1)
	var nation = editor._pack()
	assert(nation.required_primary==editor.primary.get_selected_metadata() and not nation.has("rights"))
	editor._load(nation)
	editor._tab(editor.Step.POLICY)
	assert(editor.primary.get_selected_metadata()==nation.required_primary)
	await _shot("survival")
	editor.primary.select(0)
	editor.primary.item_selected.emit(0)
	assert(not editor._pack().has("required_primary"))
	editor._load(menu.Packs.with_entities().originium)
	editor._tab(editor.Step.POLICY)
	editor.trait_button.pressed.emit()
	var form = editor.trait_editor.form
	form.set_residents({"species_trial":{"name":"试验居民"}})
	form.read(editor.entity_rules)
	form.immune.human.button_pressed = true
	form.immune.species_trial.button_pressed = true
	form.fields.air.text = "浮灰"
	form.fields.sediment.text = "底泥"
	form.fields.animals.text = "生物"
	var draft = form.draft()
	assert("species_trial" in draft.contact.immune and form.profile_ids.human in draft.contact.immune)
	assert(draft.deposit.surface.air=="浮灰" and draft.deposit.brush=="crystal")
	print("EDITOR PARITY PASS")
	quit()


func _custom():
	var pack = W.blank()
	var d = W.body("晨雾")
	d["属性"] = {"传播":{"初值":1,"上限":2}}
	d["取值"] = "露点"
	d["扩散"] = "传播"
	d["规律"] = {
		"附着":{"目标":W.DEPOSIT,"要素":"garden","存量":"露珠","公式":"A.地块读数+1"},
		"腐蚀":{"目标":"建筑损毁","公式":"A.地块读数"}}
	pack.definitions["mist"] = d
	W.place(pack,"mist","甲")
	assert(not W.problem(pack))
	var engine = W.new(JSON.parse_string(JSON.stringify(pack)))
	engine.advance({"甲":{"near":["乙"],"_readings":{"露点":3}},"乙":{"near":["甲"],"_readings":{"露点":5}}})
	assert(engine.inputs.size()==1 and engine.inputs[0].feature=="garden" and engine.inputs[0].field=="露珠" and engine.inputs[0].amount==4)
	assert(engine.audit.any(func(r):return r.region=="乙" and r.amount==5))
	d["规律"]["附着"].erase("存量")
	assert(W.problem(pack))
