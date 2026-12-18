extends "res://tests/workshop.gd"
const Package = preload("res://game/world/world_package.gd")


func _type(input,value):
	input.text = value
	input.text_changed.emit(value)


func _choose(pick,value):
	for i in pick.item_count:
		if pick.get_item_text(i)==value:
			pick.select(i)
			pick.item_selected.emit(i)
			return
	assert(false,value)


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	while panel.watch.disabled: await process_frame
	var initial = panel.frozen_draft()
	Package.Library.Openings.remember(initial,panel.current_spec())
	panel.open("edit",initial)
	var d = panel.basis_editor
	d.edit()
	d._page(2)
	d._add(false)
	_type(d.controls.name,"星光灌注")
	d._metric()
	d.metric_name.text = "魔力强度"
	d.metric_dialog.confirmed.emit()
	_type(d.controls.formula,"A.科技 * 5")
	var metric = d.draft.effects[d.selected].target
	assert(d.draft.metrics[metric]=="魔力强度")
	await _shot("metric")
	d._page(4)
	d._remove()
	d._remove()
	assert(not d.draft.templates)
	d._add(false)
	var key = d.selected
	_type(d.controls.name,"炼金")
	d.controls.add_condition.pressed.emit()
	_choose(d.controls.field0,"指标 · 魔力强度")
	d.controls.value0.value = 20
	await _shot("conditions")
	d.action_tab = 1
	d._select(0)
	d.controls.add_costs.pressed.emit()
	d.controls["costs/amount/food"].value = 5
	d.controls.add_gains.pressed.emit()
	_choose(d.controls["gains/food"],"矿产")
	d.controls["gains/amount/ore"].value = 3
	await _shot("balance")
	d.action_tab = 3
	d._select(0)
	_type(d.controls[key],"A.魔力强度 - 10")
	d._add(true)
	_choose(d.controls.type,"迁入并占领")
	d.action_tab = 4
	d._select(d.ids.find(d.selected))
	_choose(d.controls.sea_metric,"魔力强度")
	await _shot("water")
	d._remove()
	d.apply()
	assert(not d.visible,d.notice.text)
	var plan = panel.frozen_draft()
	var w = panel.prepare_world(plan)
	assert(w and w.basis.templates.size()==1 and w.basis.templates.has(key))
	var package = Package.snapshot(panel,plan,w.journal.world)
	var check = Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(check.has("data"),str(check.get("error")))
	assert(check.data.basis==plan.basis)
	screen._install(w)
	assert(w.take("tuomatou"))
	screen._refresh()
	var controls = screen.console_panel.field
	assert(controls.size()==1 and not controls[key].disabled)
	var c = w.nations.tuomatou
	var ore = c.ore
	var food = c.food
	controls[key].pressed.emit()
	assert(c.food==food-5 and c.ore==ore+3)
	await _shot("turn")
	screen.console_panel.undo.pressed.emit()
	assert(w.nations.tuomatou.food==food and w.nations.tuomatou.ore==ore)
	print("ACTION TEMPLATES UI PASS")
	quit()
