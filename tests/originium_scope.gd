extends "res://tests/workshop.gd"
## 发行样例与默认名单彼此独立。安装升级只在世界浏览器内匹配未改动的随附内容。
const Upgrade = preload("res://game/world/world_upgrade.gd")
const Form = preload("res://game/editors/species/behavior_fields.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.defaults.has("originium") and not menu.races.has("originium"))
	var worlds = menu.worlds.worlds
	assert(not worlds.has("源石荒原"))
	var available = worlds["无名之地"]
	var country = available.bundled.originium
	assert(country.entity_rules.contact.delay==5 and not available.roster)
	assert(available.wonders.definitions.has("originium_storm") and not available.wonders.seeds)
	assert(available.world_tiles.values().all(func(tile):return tile.features))
	var blank = panel.defaults.duplicate(true)
	blank.bundled = menu.defaults.duplicate(true)
	assert(not panel.WorldSpecies.collect(blank,blank.bundled))
	assert(blank.world_species.values().all(func(row): return menu.Packs.Species.key(row.profile)!=country.species))
	assert(not blank.get("wonders",{}).get("definitions",{}).has("originium_storm"))
	var installed = Upgrade.Library.list_entries("world")
	for title in Upgrade.REVISIONS:
		var edited = installed[title].duplicate(true)
		edited.profile.description = "保留自定义说明"
		var keep = {title:edited,"另一个世界":installed[title]}
		Upgrade.refresh_examples(keep)
		assert(is_same(keep[title],edited) and is_same(keep["另一个世界"],installed[title]))
		assert(worlds[title].world_species==installed[title].world_species)
	var form = Form.new()
	root.add_child(form)
	form.hide()
	form.build()
	form.read(menu.Packs.Behavior.from_country(country))
	assert(form.immune.human.button_pressed and form.draft().contact.immune==country.entity_rules.contact.immune)
	form.immune.human.button_pressed = false
	assert(not form.draft().contact.immune)
	form.queue_free()
	assert(_select("world","无名之地") and await _ready_map())
	assert(not panel.checks.originium.button_pressed and panel.candidates.originium==country)
	preload("res://tests/roster.gd").select_settled(panel)
	while panel.watch.disabled: await process_frame
	assert(not panel.preview.sim.world_setup.has("entity_countries"))
	panel.tabs[1].pressed.emit()
	panel.checks.originium.button_pressed = true
	while panel.watch.disabled: await process_frame
	await _shot("optional-origin")
	panel.watch.pressed.emit()
	var w = screen.sim
	assert(w.entity_countries.size()==1 and w.entity_countries.front().id=="originium")
	var entry = w.world_setup.entity_countries.front()
	assert(entry.rules.contact==country.entity_rules.contact)
	assert(w.surface_cycle.wonder_readings()[entry.place]["源石数量"]==1)
	for year in 4: w.step()
	assert(w.entity_countries.front().pop==3 and not w.wonders.living)
	assert(installed==Upgrade.Library.list_entries("world"))
	print("ORIGINIUM SCOPE PASS")
	quit()
