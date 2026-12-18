extends SceneTree
const Packs = preload("res://simulation/countries/civilizations.gd")
const Species = Packs.Species
const Scene = preload("res://world.tscn")


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(name+".png")
		assert(root.get_texture().get_image().save_png(path)==OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen.menu.worlds.choose_template()
	screen.menu.worlds.starts["月影之森"].pressed.emit()
	screen.menu.settings.tile_editor.fields = {"魔力":{}}
	screen.menu.settings.desk.buttons["国家"].pressed.emit()
	var edit = screen.menu.editor
	edit._request("leviathan")
	var original = edit._pack()
	var other = original.population_mix.find_key(2000)
	assert(other and original.species_profiles[other].traits==Species.skill_pack.species.human)
	edit._tab(edit.Step.SPECIES)
	edit.adjust_species.pressed.emit()
	var sub = edit.species_editor
	assert(sub.visible and not sub.changed())
	var panel = sub.adaptation
	sub.habitat_button.pressed.emit()
	await _shot("species-merfolk")
	assert(panel.visible and panel.rows.deep.pin.button_pressed)
	assert(panel.rows.pressure_limit.line.get_child(0).value==100)
	panel._save()
	assert(not sub.changed())
	sub.habitat_button.pressed.emit()
	panel.rows.deep.line.get_child(0).select(0)
	panel.rows.pressure_limit.line.get_child(0).value = 0
	panel.rows.heat.pin.button_pressed = true
	panel.rows.heat.line.get_child(0).value = 900
	panel._save()
	assert(panel.visible and not sub.changed())
	panel.rows.heat.pin.button_pressed = false
	panel._save()
	assert(sub.changed() and not sub.habitat.deep and sub.habitat.pressure_limit==0)
	assert(not sub.habitat.has("heat") and Species.Habitat.presets.merfolk.deep)
	await _shot("species-edited")
	sub.confirm_button.pressed.emit()
	assert(sub.visible and "同名种族" in sub.notice.text)
	sub.species_name.text = "浅海鲛人"
	sub.confirm_button.pressed.emit()
	var country = edit._pack()
	var sid = edit.species_id
	assert(country.population_mix=={sid:8000,other:2000})
	assert(country.species_profiles[other]==original.species_profiles[other])
	assert(country.species_profiles[sid].traits==Species.skill_pack.species.merfolk)
	var library = preload("res://game/world/workshop_library.gd")
	var plan = library.extract("world",edit.world_draft,{})
	plan.bundled = {country.id:country}
	assert(not library.WorldSpecies.collect(plan,plan.bundled))
	assert(not library.save("world","浅海",plan))
	var saved = library.list_entries("world")["浅海"].bundled[country.id]
	assert(saved.species_profiles==country.species_profiles)
	edit.adjust_species.pressed.emit()
	sub.habitat_button.pressed.emit()
	panel._load({})
	panel._save()
	assert(not sub.draft_profile().has("habitat") and sub.changed())
	sub.cancel_button.pressed.emit()
	assert(edit._pack()==country)
	edit.create_species.pressed.emit()
	assert(not sub.habitat)
	sub.species_name.text = "潮居者"
	sub.habitat_button.pressed.emit()
	for key in ["breath","deep","pressure_limit"]: panel.rows[key].pin.button_pressed = true
	panel.rows.breath.line.get_child(0).select(2)
	panel.rows.deep.line.get_child(0).select(1)
	panel.rows.pressure_limit.line.get_child(0).value = 85
	panel.needs.choices["魔力"].button.pressed.emit()
	panel.needs.rows[0].limit.value = 300
	await _shot("species-custom")
	panel._save()
	sub.confirm_button.pressed.emit()
	var rows = Packs.Residents.environment({"test":edit._pack()}).profiles
	assert(rows[edit.species_id].minimums["魔力"]==300)
	assert(Species.Habitat.can_live_deep(rows,edit.species_id,85))
	assert(not Species.Habitat.can_live_deep(rows,edit.species_id,86))
	assert(not Species.Habitat.can_live_deep(rows,sid,85))
	await _shot("species-mix")
	print("SPECIES UI PASS · builtin copy / edit / reset / cancel / save / custom / mixed")
	quit()
