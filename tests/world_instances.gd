extends "res://tests/workshop.gd"
const Library = preload("res://game/world/workshop_library.gd")
const Upgrade = preload("res://game/world/world_upgrade.gd")
const Species = Library.WorldSpecies


func _run():
	assert(not Library.list_entries("world") or "--world-copies" in OS.get_cmdline_user_args(),"请在隔离目录运行")
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var browser = menu.worlds
	print("UPGRADE ",menu.conversion_notice)
	menu.workshop_button.pressed.emit()
	menu.tools["我的世界"].pressed.emit()
	var snapshot = browser.worlds.duplicate(true)
	assert(snapshot.has("无名之地"))
	for title in snapshot:
		var data = snapshot[title]
		print(title," tiles=",data.get("world_tiles",{}).size()," species=",data.get("world_species",{}).size()," countries=",data.bundled.size())
		assert(data.world_tiles and data.world_species and data.bundled)
		assert(data.bundled.values().all(func(p): return not p.has("rights")))
		assert(not panel.presets.world_problem(data))
		for cid in data.bundled:
			var p = data.bundled[cid]
			assert(Species.Residents.profiles(p).keys().size()==Species.Residents.weights(p).size())
		var i = browser.worlds.keys().find(title)
		for j in browser.existing_worlds.item_count:
			if browser.existing_worlds.get_item_text(j)==title: i = j
		browser.existing_worlds.select(i)
		browser._describe_choice(i)
		assert(("种族 %d 个" % data.world_species.size()) in browser.template_notice.text)
		await _shot("list-"+title)
		browser.existing_button.pressed.emit()
		assert(await _ready_map() and panel.entry=="edit" and not panel.watch.disabled,panel.hint.text)
		assert(panel.desk.buttons["种族"].text=="种族　%d"%data.world_species.size())
		assert(panel.desk.buttons["基础地块"].text=="基础地块　%d 种"%data.world_tiles.size())
		assert(not panel.preview.chart.display.level("features"))
		assert(panel.base_sample.frozen.biomes.sites==panel.sample.frozen.biomes.sites)
		await _shot("edit-"+title)
		panel.cancel()
		menu.tools["我的世界"].pressed.emit()
	assert(not Upgrade.convert(menu) and Library.list_entries("world")==snapshot)
	var draft = snapshot["无名之地"].duplicate(true)
	var human = draft.world_species.keys().filter(func(id):return draft.world_species[id].profile.name=="人类").front()
	var profile = draft.world_species[human].profile.duplicate(true)
	profile.description = "这一个世界的居民"
	assert(Species.put(draft,human,profile).id==human)
	var sid = Species.Species.key(profile)
	assert(draft.bundled.tuomatou.population_mix[sid]==8500 and draft.bundled.leviathan.population_mix[sid]==2000)
	assert(draft.bundled.values().all(func(p):return not p.has("rights")))
	assert(snapshot["无名之地"].world_species[human].profile.description!=profile.description)
	assert(not panel.presets.world_problem(draft))
	browser.template_dialog.hide()
	panel.open("edit",panel.presets.world_plan(draft))
	assert(await _ready_map())
	panel.checks.tuomatou.button_pressed = true
	var w = panel.prepare_world(panel.frozen_draft())
	assert(w and w.nations.tuomatou.people.has(sid),panel.hint.text)
	w.step()
	assert(Records.fingerprint(Records.restore(Records.store(w)))==Records.fingerprint(w))
	panel.desk.buttons["种族"].pressed.emit()
	var shelf = menu.editor.world_shelf
	shelf._select(shelf.choices.keys().find(human))
	await _shot("species")
	shelf._ask_delete()
	assert(shelf.remove_dialog.get_ok_button().disabled)
	await _shot("replace")
	for i in shelf.replacement.item_count:
		if shelf.replacement.get_item_text(i)=="鲛人":
			shelf.replacement.select(i)
			shelf.replacement.item_selected.emit(i)
	assert(not shelf.remove_dialog.get_ok_button().disabled)
	shelf.remove_dialog.hide()
	shelf.remove_dialog.confirmed.emit()
	menu.back()
	assert(await _ready_map() and panel.world_species.size()==9)
	assert(panel.candidates.leviathan.custom_species.name=="鲛人" and panel.candidates.tuomatou.population_mix.size()==3)
	panel.desk.buttons["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	assert(_tile_cards(studio).size()==8 and studio.source.item_count==9)
	await _shot("tiles")
	var used = panel.tile_editor.recipe.types.keys().front()
	assert("分组" in panel.WorldTiles.remove(panel,used) and panel.world_tiles.has(used))
	var card = _tile_cards(studio).filter(func(c):return not panel.tile_editor.recipe.types.has(c.get_meta("tile_id"))).front()
	var tid = card.get_meta("tile_id")
	card.pressed.emit()
	studio.remove_button.pressed.emit()
	assert(studio.remove_dialog.visible)
	studio.remove_dialog.hide()
	studio.remove_dialog.confirmed.emit()
	menu.back()
	assert(await _ready_map() and not panel.world_tiles.has(tid) and not panel.tile_editor.recipe.types.has(tid))
	panel.tile_editor.generator.open()
	assert(not panel.tile_editor.generator.options.has(tid))
	panel.tile_editor.generator.hide()
	panel.desk.buttons["国家"].pressed.emit()
	var editor = menu.editor
	editor._request("tuomatou")
	editor.title.text = "新港"
	editor._tab(editor.Step.REVIEW)
	editor._save()
	assert(editor.roster.tuomatou.name=="新港",editor.notice.text)
	editor._remove_country(["frost"])
	menu.back()
	assert(await _ready_map() and panel.candidates.size()==6 and panel.checks.tuomatou.button_pressed)
	var saved = Library.extract("world",panel.frozen_draft(),panel.participants(panel.frozen_draft()))
	assert(not Library.save("world","删除验证",saved))
	assert(not Upgrade.convert(menu))
	var read = Library.list_entries("world")["删除验证"]
	assert(read.world_tiles.size()==7 and read.world_species.size()==9 and read.bundled.size()==6)
	assert(not panel.presets.world_problem(read) and Library.list_entries("world")["无名之地"]==snapshot["无名之地"])
	var other = {"name":"海民","description":"","traits":["grudge_book"]}
	assert(not Species.profile_problem(other))
	assert(Species.Species.skills(other)[0].owners==[Species.Species.key(other)])
	print("WORLD INSTANCES PASS")
	quit()
