extends "res://tests/workshop.gd"
const Package = preload("res://game/world/world_package.gd")


func _type(field,value):
	field.text = value
	field.text_changed.emit(value)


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
	var dialog = panel.basis_editor
	dialog.edit()
	dialog._page(1,"tech")
	_type(dialog.controls.name,"格物")
	dialog._page(2,"study")
	assert(dialog.controls.formula.text=="A.格物")
	dialog._page(1)
	for i in 4: dialog._remove()
	assert(dialog.draft.skills.is_empty())
	assert("A." not in dialog.draft.effects.administration.formula)
	dialog._page(2)
	for i in 11: dialog._remove()
	assert(dialog.draft.effects.is_empty())
	dialog._page(1)
	dialog._add(false)
	_type(dialog.controls.name,"航海")
	var navigation = dialog.selected
	dialog._add(true)
	_type(dialog.controls.name,"手艺")
	var craft = dialog.selected
	dialog._page(2)
	dialog._add(false)
	_type(dialog.controls.name,"造船术")
	_type(dialog.controls.condition,"A.手艺 - 1")
	_type(dialog.controls.formula,"2 * A.手艺 + A.航海")
	var pick = dialog.controls.target
	pick.select(dialog.Effects.DEFAULTS.keys().find("voyage"))
	pick.item_selected.emit(pick.selected)
	await _shot("effect")
	dialog.apply()
	assert(not dialog.visible)
	panel._edit_roster(false)
	var editor = menu.editor
	editor._browse("tuomatou")
	editor.edit_button.pressed.emit()
	editor.tabs[editor.Step.STATS].pressed.emit()
	assert(editor.extra_skills.size()==2 and not editor.stats.tech.is_visible_in_tree())
	editor.extra_skills[craft].value = 3
	editor.extra_skills[navigation].value = 1
	editor.priority.select(editor.priority_ids.find(craft))
	editor.priority.item_selected.emit(editor.priority.selected)
	await _shot("country")
	var country = editor._pack()
	assert(country.initial_skills[craft]==3 and country.policy[2]==craft)
	var draft = editor.world_draft.duplicate(true)
	draft.bundled.tuomatou = country
	panel.open("play",draft)
	while panel.watch.disabled: await process_frame
	var plan = panel.frozen_draft()
	var w = panel.prepare_world(plan)
	assert(w and w.basis.effect(w.nations.tuomatou,"voyage")==7)
	var package = Package.snapshot(panel,plan,w.journal.world)
	var check = Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(check.has("data"),str(check.get("error")))
	assert(check.data.bundled.tuomatou.initial_skills[craft]==3)
	screen._install(w)
	screen._country_clicked("tuomatou")
	var card = screen.country_panel
	assert("科技" not in card.extras.text and "手艺" in card.extras.text)
	card.select(3)
	await _shot("abilities")
	assert("造船术" in card.abilities.get_parsed_text())
	assert(w.take("tuomatou"))
	screen._refresh()
	var turn = screen.console_panel
	assert(turn.stats.has(craft) and turn.stats.size()==2)
	turn.stats[craft].pressed.emit()
	assert(w.nations.tuomatou.abilities[craft]==4)
	assert(card.date.text==turn.year.text and "出海能力　9" in card.abilities.get_parsed_text())
	await _shot("growth")
	turn.undo.pressed.emit()
	assert(w.nations.tuomatou.abilities[craft]==3)
	print("CUSTOM ABILITIES UI PASS")
	quit()
