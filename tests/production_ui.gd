extends "res://tests/workshop.gd"
const Case = preload("res://tests/world_production.gd")
const Package = preload("res://game/world/world_package.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	while panel.watch.disabled: await process_frame
	var initial = panel.frozen_draft()
	Package.Library.Openings.remember(initial,panel.current_spec())
	panel.open("edit",initial)
	panel.set_production(Case.PACK)
	panel.desk.buttons["世界产业"].pressed.emit()
	var edit = panel.production_editor
	edit._select(3)
	await _shot("production")
	assert(edit.size.y<=root.get_visible_rect().size.y-40,str(edit.size))
	assert(edit.draft.rows[3].outputs["贝币"]==18)
	edit._move(-1)
	assert(edit.draft.rows[2].id=="trade")
	edit._move(1)
	edit._add(false)
	edit._remove()
	edit.apply()
	assert(not edit.visible and panel.production==Case.PACK)
	edit.edit()
	edit._rename("造船")
	edit.apply()
	assert(edit.visible and panel.production==Case.PACK)
	edit.hide()
	var draft = panel.frozen_draft()
	draft.bundled.tuomatou.industries = Case.PREFS.duplicate()
	panel._fill(draft)
	while panel.watch.disabled: await process_frame
	var w = panel.prepare_world(panel.frozen_draft())
	assert(w and w.production.names.size()==4)
	var pack = Package.snapshot(panel,panel.frozen_draft(),w.journal.world)
	var check = Package.inspect(JSON.parse_string(JSON.stringify(pack,"",false,true)),panel)
	assert(check.has("data"),str(check.get("error")))
	panel._edit_roster(false)
	var editor = menu.editor
	editor._browse("tuomatou")
	editor.edit_button.pressed.emit()
	editor.tabs[editor.Step.STATS].pressed.emit()
	assert(editor.sliders.size()==4)
	await _shot("preferences")
	editor.sliders[1].value = 30
	assert(editor.shares[0]==50 and editor.shares[1]==30)
	screen._install(w)
	screen._country_clicked("tuomatou")
	await _shot("country")
	assert(screen.country_panel.work.size()==4 and "渔业" in screen.country_panel.work[0].text)
	screen.sector_button.pressed.emit()
	assert(screen.sectors.bars.size()==4)
	assert("贝币" in screen.sectors.resources)
	await _shot("ledger")
	screen.game_view.dock.close()
	assert(w.take("tuomatou"))
	screen._refresh()
	assert(screen.console_panel.sliders.size()==4)
	await _shot("turn")
	w.hand.finish(w)
	screen._refresh()
	screen._open_sectors()
	await _shot("settled")
	assert("贝币" in screen.sectors.products.text)
	var many = {"rows":[]}
	var weights = {}
	for i in Case.Model.LIMIT:
		many.rows.append({"id":"sector_"+str(i),"name":"产业"+str(i),"work":"direct","outputs":{"粮食":150}})
		weights["sector_"+str(i)] = 10 if i<10 else 0
	var wide = Case.make(many,weights)
	screen._install(wide)
	screen._country_clicked("tuomatou")
	await _shot("many")
	assert(screen.country_panel.work.size()==Case.Model.LIMIT)
	assert(screen.country_panel.work.back().get_global_rect().end.y<=screen.sector_button.get_global_rect().end.y)
	screen._open_sectors()
	assert(screen.sectors.bars.size()==Case.Model.LIMIT)
	screen._home()
	var plan = initial.duplicate(true)
	plan.production = many
	plan.bundled.tuomatou.industries = weights
	menu._edit(false,menu.open,plan)
	editor._switch("tuomatou")
	editor._tab(editor.Step.STATS)
	await _shot("many-preferences")
	assert(editor.sliders.size()==Case.Model.LIMIT)
	var scroll = editor.form_scrolls[editor.Step.STATS]
	var action = editor.next_button.get_global_rect()
	scroll.scroll_vertical = 10000
	await _shot("many-end")
	assert(scroll.get_global_rect().encloses(editor.sliders.back().get_global_rect()))
	assert(root.get_visible_rect().encloses(action) and editor.next_button.get_global_rect()==action)
	print("PRODUCTION UI PASS")
	quit()
