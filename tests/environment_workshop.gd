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
	assert(await _ready_map())
	var target = panel.sample.land.keys().filter(func(t):return not panel.sample.is_water(t)).front()
	panel.tile_editor.fields = {"初始林冠":{target:625},"树耗水率":{target:70}}
	panel._refresh()
	assert(await _ready_map())
	for preset in [10,11]:
		var key = "树量" if preset==10 else "洼地底高"
		panel._edit_laws()
		var ed = panel.law_editor
		ed._preset(preset)
		assert(ed.pack.outputs.has(key))
		if preset==10:
			assert(ed.frame.state[target]["图_树耗水率"]==70)
			assert(ed.frame.state[target]["树量"]==625*ed.frame.state[target]["面积"])
		ed.advance(1)
		assert(ed.frame.tick==1)
		var trial = ed.frame.environment
		await _shot("preset-"+str(preset))
		ed._previous()
		assert(ed.frame.tick==0)
		ed._apply(true)
		assert(not ed.visible and panel.law_pack.has("native_layout"),panel.hint.text)
		assert(await _ready_map(),panel.hint.text)
		var first = panel.prepare_world(panel.frozen_draft())
		assert(first and first.world_setup.tile_laws.outputs.has(key),panel.hint.text)
		var catalog = preload("res://game/editors/species/species_catalog.gd").new(panel.frozen_draft())
		var field = "林冠千分比" if preset==10 else "积水深度"
		assert(catalog.entries.has(field) and not catalog.entries[field].stock)
		for t in trial.tiles:
			var forecast = first.surface_cycle.forecast.state.tiles[t]
			assert(trial.tiles[t].nature.pool==forecast.nature.pool)
			if preset==10: assert(trial.tiles[t].nature.trees==forecast.nature.trees)
			else: assert(trial.tiles[t].basin==forecast.basin)
		var file = "user://preset-"+str(preset)+".world"
		var problem = Package.export_world(file,panel)
		assert(not problem,str(problem))
		panel.transfer.mode="library"
		panel.transfer.selected(file)
		assert(panel.transfer.pending,panel.hint.text)
		panel.transfer.confirm.hide()
		panel.open("play",panel.presets.world_plan(panel.transfer.pending))
		assert(await _ready_map(),panel.hint.text)
		var second = panel.prepare_world(panel.frozen_draft())
		assert(second and Records.fingerprint(first)==Records.fingerprint(second),panel.hint.text)
		first.step()
		second.step()
		assert(first.history==second.history)
		print("WORKSHOP PASS ",key," ",first.land.size())
	quit()
