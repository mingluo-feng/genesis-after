extends "res://tests/workshop.gd"
const Package = preload("res://game/world/world_package.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	while panel.watch.disabled: await process_frame
	var draft = panel.frozen_draft()
	Package.Library.Openings.remember(draft,panel.current_spec())
	panel.open("edit",draft)
	preload("res://tests/roster.gd").select_settled(panel)
	panel.desk.toggles["世界设定"].pressed.emit()
	panel.desk.buttons["世界基底"].pressed.emit()
	var editor = panel.basis_editor
	assert(editor.visible)
	editor._page(3)
	var dialog = editor.decision_editor
	dialog.edit()
	dialog.example()
	dialog.explain()
	assert(dialog.note.text.contains("签约"),dialog.note.text)
	await _shot("decision")
	dialog.toggle()
	var original = dialog.code.text
	dialog.code.text = "{}"
	dialog.apply()
	assert(dialog.visible and dialog.code.text=="{}" and not editor.draft.has("decision"))
	dialog.code.text = original
	dialog.apply()
	assert(not dialog.visible and editor.draft.decision.operations.act_claim==["owner"])
	editor.apply()
	assert(not editor.visible,editor.notice.text)
	var plan = panel.frozen_draft()
	assert(plan.basis.decision.mode=="apply")
	var world = panel.prepare_world(plan)
	assert(world and world.decision_index)
	var package = Package.snapshot(panel,plan,world.journal.world)
	var check = Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(check.has("data"),str(check.get("error")))
	assert(check.data.basis.decision==plan.basis.decision)
	assert(world.order)
	world.step()
	assert(world.decision_reports)
	assert(Records.restore(Records.store(world)))
	var trial = preload("res://game/world/supply_trial.gd").create()
	screen._install(trial)
	screen._step()
	var stamp = Records.fingerprint(trial)
	screen.sector_button.pressed.emit()
	assert(screen.sectors.basis_button.visible)
	screen.sectors.basis_button.pressed.emit()
	assert("行动回执" in screen.sectors.rationale.text and "雾港" in screen.sectors.rationale.text)
	await process_frame
	await process_frame
	await _shot("decision-reasons")
	assert(Records.fingerprint(trial)==stamp)
	print("DECISION UI PASS")
	quit()
