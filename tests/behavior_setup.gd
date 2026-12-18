extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func _shot(id):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+id+".png") == OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	assert(menu.races.keys() == menu.catalog.initial+["frost"])
	menu.new_game.pressed.emit()
	var settings = menu.settings
	assert(not settings._draft().roster)
	WorldFixture.select_settled(settings)
	while settings.watch.disabled: await process_frame
	settings.tabs[1].pressed.emit()
	assert(menu.worlds.selected=="无名之地" and settings.checks.keys()==menu.catalog.initial+["originium","frost"])
	assert(not settings.checks.originium.button_pressed and not settings.checks.frost.button_pressed)
	assert(settings.participants(settings._draft()).keys() == menu.catalog.initial)
	assert(not settings.preview.sim.world_setup.has("entity_countries"))
	await process_frame
	settings.countries.get_parent().ensure_control_visible(settings.site_buttons.originium)
	await _shot("default")
	menu.back()
	WorldFixture.edit_legacy_entities(screen.menu)
	var editor = screen.menu.editor
	assert(editor.rows.has("originium"))
	editor._request("originium")
	assert("landless" in editor._pack().entity_rules.traits)
	assert(editor.national_pen.disabled and editor.summary["国家文风"].text=="实体叙事＋客观记录")
	editor._tab(editor.Step.VOICE)
	assert(not editor.style_sample.get_parsed_text().is_empty() and not editor.extra_voice.visible)
	await _shot("observation-voice")
	editor._tab(editor.Step.POLICY)
	editor.trait_button.pressed.emit()
	var setup = editor.trait_editor
	var form = setup.form
	assert(form.fields.landless.button_pressed and not setup.warning.visible)
	assert(form.fields.entity_narrative.button_pressed and "entity_narrative" in form.draft().traits)
	assert(form.fields.objective_record.button_pressed)
	form.fields.objective_record.button_pressed = false
	form.fields.entity_narrative.button_pressed = false
	form.fields.landless.button_pressed = false
	form.fields.landless.button_pressed = true
	assert(not setup.warning.visible)
	assert(form.library.selected == 0 and not form.entity_warning.visible)
	await _shot("template")
	assert(form.fields.affects_bodiless.button_pressed and form.draft().contact.affects_bodiless)
	form.ensure_control_visible(form.fields.affects_bodiless)
	await _shot("contact")
	form.fields.affects_bodiless.button_pressed = false
	assert(not form.draft().contact.has("affects_bodiless"))
	form.fields.affects_bodiless.button_pressed = true
	form.scroll_vertical = 0
	form.library.item_selected.emit(0)
	assert(form.draft().traits == ["landless"])
	form.library.item_selected.emit(1)
	assert(form.entity_warning.visible and form.library.selected == 0)
	await _shot("warning")
	form.entity_warning.hide()
	form.entity_warning.canceled.emit()
	assert(form.library.selected == 0 and form.draft().traits == ["landless"])
	form.library.item_selected.emit(1)
	form.entity_warning.hide()
	form.entity_warning.confirmed.emit()
	assert(form.draft().traits == ["frost_bloom","landless"])
	form.library.item_selected.emit(0)
	assert(form.draft().traits == ["landless"] and not form.draft().has("birth"))
	form.fields.objective_record.button_pressed = true
	form.fields.entity_narrative.button_pressed = true
	setup.apply()
	assert(not setup.visible and editor._pack().entity_rules.traits == ["landless","entity_narrative","objective_record"])
	editor._tab(editor.Step.REVIEW)
	await _shot("review")
	editor.save_button.pressed.emit()
	var cid = "originium"
	assert(WorldFixture.countries(screen.menu)[cid].name == "失控源石",editor.notice.text)
	assert(WorldFixture.countries(screen.menu)[cid].crest_id == "originium")
	var icon = screen.menu.pack_crest(WorldFixture.countries(screen.menu)[cid]).get_image()
	assert(icon.save_png("user://originium.png") == OK)
	for y in range(65,192): assert(icon.get_pixel(128,y).r < 0.15)
	for point in [Vector2i(128,40),Vector2i(128,218),Vector2i(40,128),Vector2i(218,128)]:
		assert(icon.get_pixelv(point).r > 0.85)
	editor.leave()
	WorldFixture.open_library_copy(menu)
	assert(not settings._draft().roster)
	WorldFixture.select_settled(settings)
	while settings.watch.disabled: await process_frame
	assert(settings.tabs.size() == 3)
	settings.tabs[1].pressed.emit()
	var t = settings.preview.frame.nations.tuomatou.land[0]
	await process_frame
	settings.countries.get_parent().ensure_control_visible(settings.site_buttons[cid])
	settings.checks[cid].button_pressed = true
	assert(not settings.entity_warning.visible and settings.checks[cid].button_pressed)
	assert(settings.participants(settings._draft()).keys() == menu.catalog.initial+[cid])
	settings.preview.picked.emit(t)
	assert(settings.origins[cid] == t)
	await _shot("placement")
	settings._check_all(true)
	assert(settings.entity_warning.visible and not settings.checks.frost.button_pressed)
	settings.entity_warning.hide()
	settings.entity_warning.canceled.emit()
	settings.checks.frost.button_pressed = true
	assert(settings.entity_warning.visible and not settings.checks.frost.button_pressed)
	settings.entity_warning.hide()
	settings.entity_warning.confirmed.emit()
	settings.preview.picked.emit(t)
	assert(settings.origins.frost == t)
	settings.watch.pressed.emit()
	var w = screen.sim
	var hud = screen.game_view
	assert(w.entity_countries.size() == 2 and hud.country_toggle.visible)
	var layer = screen.map.chart.entity_layer
	var chart = screen.map.chart
	assert(not w.has_wonders() and not w.surface_cycle.features.sites)
	assert(layer.visible and layer.marked_count == 1 and layer.combined[t].r and layer.combined[t].b)
	assert(hud.rail.get_children().all(func(button):return button.text!="实体"))
	hud.layers_button.pressed.emit()
	var views = screen.terrain_tools
	var distribution = views.entries.keys().find("实体分布")
	assert(distribution>=0 and views.picker.is_visible_in_tree())
	views.picker.select(distribution)
	views.picker.item_selected.emit(distribution)
	hud.close()
	assert(chart.subject_layer.target=="country/originium" and chart.subject_layer.marks[t].units==1)
	hud.subject_picker.types.item_selected.emit(1)
	assert(chart.subject_layer.target=="country/frost" and chart.subject_layer.marks[t].units==w.entity_countries[1].sites[t].units)
	hud.subject_picker.leave.emit()
	assert(w.entity_countries[0].sites[t].units==1 and not w.entity_countries[0].entity)
	var before = Records.fingerprint(w)
	hud.layers_button.pressed.emit()
	await _shot("map")
	hud.country_toggle.button_pressed = false
	assert(not layer.visible and before == Records.fingerprint(w))
	hud.country_toggle.button_pressed = true
	assert(layer.visible and before == Records.fingerprint(w))
	hud.layers_button.pressed.emit()
	screen.advance.pressed.emit()
	await process_frame
	assert(screen.frame.round == 1 and w.entity_countries[0].inside > 0)
	assert(not w.entity_countries[0].births and not w.has_wonders())
	assert(hud.layers_button.visible and not chart.shader.get_shader_parameter("use_features"))
	assert(Records.restore(Records.store(w)).history == w.history)
	screen.map.chart.zoom_at(screen.map.chart.size/2,3)
	screen.map.chart.center_region(w.geography.index[t])
	screen.map.picked.emit(t)
	hud.region.open(true)
	await _shot("details")
	screen.slider.value = 0
	assert(layer.marked_count == 1 and layer.combined[t].r and layer.combined[t].b)
	assert(not chart.wonder_layer.visible and not screen.frame.entity_countries[0].births)
	screen._home()
	WorldFixture.edit_world(menu)
	for id in ["originium","frost"]:
		editor.rows[id].pressed.emit()
		editor._remove_country()
	# 移除公共作品保留现有世界的自带居民、参演名单和实体选址。
	assert(settings.applied.roster == menu.catalog.initial+["originium","frost"])
	assert(settings.applied.origins == {"originium":t,"frost":t})
	editor.leave()
	WorldFixture.open_library_copy(menu)
	assert(not settings._draft().roster)
	WorldFixture.select_settled(settings)
	while settings.watch.disabled: await process_frame
	assert(settings._draft().roster == menu.catalog.initial and not settings._draft().has("origins"))
	assert(settings.checks.keys() == menu.catalog.initial)
	settings._check_all(true)
	assert(not settings.entity_warning.visible and not settings.preview.sim.world_setup.has("entity_countries"))
	menu.back()
	WorldFixture.edit_world(menu)
	assert(editor.rows.keys() == menu.catalog.initial)
	assert(not Records.Sim.Packs._write("user://源石.json",["originium"]))
	editor.batch_panel.preview(["user://源石.json"])
	editor.batch_panel.confirm.pressed.emit()
	editor.leave()
	WorldFixture.open_library_copy(menu)
	assert(not settings._draft().roster)
	WorldFixture.select_settled(settings)
	while settings.watch.disabled: await process_frame
	assert(settings.checks.keys() == menu.catalog.initial+["originium"])
	assert(not settings.checks.originium.button_pressed)
	menu.back()
	WorldFixture.edit_world(menu)
	WorldFixture.reset_roster(editor)
	editor.leave()
	menu.new_game.pressed.emit()
	assert(not settings._draft().roster)
	WorldFixture.select_settled(settings)
	while settings.watch.disabled: await process_frame
	assert(not settings.checks.originium.button_pressed and not settings.checks.frost.button_pressed)
	assert(settings.participants(settings._draft()).keys() == menu.catalog.initial)
	assert(not settings.preview.sim.world_setup.has("entity_countries"))
	menu.back()
	WorldFixture.edit_world(menu)
	editor._request("")
	assert(not editor._pack().has("entity_rules"))
	editor.title.text = "逐云"
	editor._tab(editor.Step.POLICY)
	editor.trait_button.pressed.emit()
	form.fields.landless.button_pressed = true
	assert(setup.warning.visible and not form.fields.landless.button_pressed)
	await _shot("territory-warning")
	setup.warning.hide()
	setup.warning.canceled.emit()
	assert(not form.draft())
	form.fields.landless.button_pressed = true
	setup.warning.hide()
	setup.warning.confirmed.emit()
	assert(form.draft().traits == ["landless"])
	setup.apply()
	assert(not editor.policy_fields.visible and not editor.economy_fields.visible)
	var cloud = editor.draft_id
	editor._tab(editor.Step.REVIEW)
	assert("无国土" in editor.review_story.text)
	editor.save_button.pressed.emit()
	assert(WorldFixture.countries(menu)[cloud].entity_rules.traits == ["landless"])
	editor.leave()
	WorldFixture.open_library_copy(menu)
	assert(not settings._draft().roster)
	WorldFixture.select_settled(settings)
	while settings.watch.disabled: await process_frame
	settings.tabs[1].pressed.emit()
	var target = settings.preview.frame.nations.tuomatou.land[0]
	settings.seats[cloud].pressed.emit()
	assert(not settings.checks[cloud].button_pressed and not settings.placing)
	settings.checks[cloud].button_pressed = true
	assert(settings.placing == cloud and not settings.player)
	settings.preview.picked.emit(target)
	assert(settings.origins[cloud] == target and settings.preview.frame.owners[target] == "tuomatou")
	settings.watch.pressed.emit()
	if screen.reset_prompt.visible:
		screen.reset_prompt.hide()
		screen.reset_prompt.confirmed.emit()
	assert(screen.sim.entity_countries[0].origin == target and cloud not in screen.sim.order)
	assert(screen.sim.entity_countries[0].failure.reason == "zero_population")
	screen.country_list.get_child(-1).pressed.emit()
	await _shot("landless")
	assert("逐云" in screen.game_view.region.details.get_parsed_text())
	assert("人口归零" in screen.game_view.region.details.get_parsed_text())
	print("BEHAVIOR SETUP PASS")
	quit()
