extends "res://tests/workshop.gd"
const Templates = preload("res://game/world/world_templates.gd")
const Catalog = preload("res://game/editors/species/species_catalog.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Tiles = preload("res://game/world/world_tiles.gd")


func _run():
	assert(not Library.list_entries("world") and not Library.list_entries("tile"))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var browser = menu.worlds
	var desk = panel.desk
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	assert(panel.map_pending and not panel.map_ready and desk.template_box.is_visible_in_tree())
	assert(not desk.buttons["切换世界"].is_visible_in_tree() and desk.buttons["世界资料"].is_visible_in_tree())
	assert(not panel.candidates and not panel.Catalog.new(panel.frozen_draft()).entries)
	await _shot("blank-desk")
	assert(not panel.preview.visible and not panel.sample and not panel.generating.is_started())
	assert(panel.map_label.text=="尚未生成地图" and not desk.save_copy.disabled)
	assert(desk.buttons["实体"].disabled and not desk.buttons["导出世界包"].disabled)
	panel.watch.pressed.emit()
	assert(panel.group_editor.visible)
	var ed = panel.group_editor
	_add_natural_tiles()
	ed._add(panel.world_tiles[ed.Types.identity("平原地块")])
	ed.field_controls.total.value = 80
	await _shot("blank-map-editor")
	assert(ed.stage==0 and not panel.generating.is_started() and not panel.preview.visible)
	ed.quick.pressed.emit()
	assert(panel.generating.is_started() and not panel.preview.visible)
	panel.cancel()
	while panel.generating.is_started(): await process_frame
	assert(not panel.sample and panel.map_pending and not panel.preview.visible)
	panel.open_generation()
	ed._add(panel.world_tiles[ed.Types.identity("平原地块")])
	ed.field_controls.total.value = 90
	ed.quick.pressed.emit()
	assert(await _ready_map() and panel.preview.visible and panel.sample_spec[3]==90)
	await _shot("generated-map")
	panel.cancel()
	assert(panel.map_pending and not panel.preview.visible and not panel.sample)
	desk.buttons["世界资料"].pressed.emit()
	assert(panel.profile.visible)
	panel.profile.name_field.text = "草稿"
	panel.profile.apply()
	var before = panel.frozen_draft()
	desk.template_buttons["月影之森"].pressed.emit()
	assert(desk.template_dialog.visible)
	await _shot("template-confirm")
	desk.template_dialog.hide()
	assert(panel.frozen_draft()==before)
	for title in desk.Templates.STARTS:
		desk.template_buttons[title].pressed.emit()
		desk.template_dialog.hide()
		desk.template_dialog.confirmed.emit()
		assert(await _ready_map() and panel.profile.data.name==title and panel.world_tiles.size()==desk.Templates.STARTS[title].tiles.size())
		assert(not desk.buttons["切换世界"].is_visible_in_tree())
		assert(panel.candidates.keys()==menu.defaults.keys() and not panel._draft().roster,str([panel.candidates.keys(),panel._draft().roster]))
		assert(panel.genesis_pack.defs.values().any(func(d):return d.name==desk.Templates.STARTS[title].tiles[0][2]))
	await _shot("template-desk")
	desk.template_buttons[""].pressed.emit()
	desk.template_dialog.hide()
	desk.template_dialog.confirmed.emit()
	assert(panel.map_pending and not panel.preview.visible and not panel.candidates and not panel.world_tiles and not panel.profile.data)
	assert(not panel.Catalog.new(panel.frozen_draft()).entries)
	menu.back()
	menu.back()
	var alien = Templates.create(panel.defaults,"铜海机境").world_tiles.values()[0]
	assert(not Library.save("tile",alien.name,alien))
	for title in Templates.STARTS:
		var plan = Templates.create(panel.defaults,title)
		assert(not Tiles.Generator.problem(plan.generator))
		assert(not Tiles.problem(plan.world_tiles,plan.generator))
		var sample = Catalog.new(plan)
		assert(plan.genesis.defs.values().any(func(d):return d.name=="电能")==(title=="铜海机境"))
		for tile in plan.world_tiles.values():
			for key in tile.attributes: assert(sample.entries[key].stock)
		panel.open("create",plan)
		assert(await _ready_map(),title+" "+panel.hint.text)
		var initial = panel.tile_editor.all_fields()
		assert(not initial.has(Templates.STARTS[title].tiles[0][2]),str(initial.keys()))
		panel.checks.values()[0].button_pressed = true
		assert(panel.prepare_world(panel.frozen_draft()),panel.hint.text)
		panel.cancel()
	menu.worlds_button.pressed.emit()
	await _shot("gallery")
	browser.templates_button.pressed.emit()
	assert(not browser.existing_row.visible)
	await _shot("templates")
	browser.starts["月影之森"].pressed.emit()
	assert(await _ready_map())
	await _shot("overview")
	assert(not desk.template_grid.is_visible_in_tree() and desk.template_toggle.is_visible_in_tree())
	desk.template_toggle.button_pressed = true
	desk.template_toggle.pressed.emit()
	assert(desk.template_grid.is_visible_in_tree())
	desk.template_toggle.button_pressed = false
	desk.template_toggle.pressed.emit()
	assert(not desk.template_grid.is_visible_in_tree())
	panel.tile_editor.fields = {"魔力":{}}
	panel.species_button.pressed.emit()
	var editor = menu.editor
	var sub = editor.species_editor
	var shelf = editor.world_shelf
	var initial_count = shelf.choices.size()
	shelf.new_button.pressed.emit()
	sub.species_name.text = "夜栖族"
	sub.tabs[sub.Page.NEEDS].pressed.emit()
	var fields = sub.adaptation
	var needs = fields.needs
	assert(needs.choices.has("魔力") and not needs.choices.has("电能"))
	assert(not fields.reactions.choices.has("灵气") and not fields.tolerances.choices.has("地块/电能"))
	needs.choices["魔力"].button.pressed.emit()
	needs.rows[0].limit.value = 30
	needs.rows[0].consumption.value = 5
	await _shot("needs")
	needs.reserve.pressed.emit()
	var studio = menu.tile_studio
	assert(studio.visible and studio.world_mode)
	studio.new_button.pressed.emit()
	studio.title.text = "夜泉"
	studio._add_field("夜露",80)
	var spring = studio.draft()
	studio.save_button.pressed.emit()
	assert(studio.overview.visible,studio.notice.text)
	menu.back()
	assert(needs.is_visible_in_tree() and sub.species_name.text=="夜栖族")
	assert(needs.rows[0].limit.value==30 and needs.rows[0].consumption.value==5)
	assert(needs.choices.has("夜露") and fields.reactions.choices.has("夜露"))
	assert(fields.tolerances.choices.has("地块/夜露"))
	needs.choices["夜露"].button.pressed.emit()
	needs.rows[1].limit.value = 2
	sub.confirm_button.pressed.emit()
	assert(shelf.choices.size()==initial_count+1)
	var local_id = shelf.selected
	menu.back()
	assert(await _ready_map())
	assert(panel.world_tiles.has(spring.id) and not panel.tile_editor.recipe.types.has(spring.id))
	panel.attribute_button.pressed.emit()
	assert("夜栖族" in panel.attribute_list.text and "未分布" in panel.attribute_list.text)
	await _shot("attributes")
	panel.attribute_dialog.hide()
	var draft = panel.frozen_draft()
	draft.world_tiles.erase(spring.id)
	assert(Catalog.new(draft).issues.size()==1)
	# 同样的缺失定义，只有该种族参演时才阻止试跑。未分布的来源可以解除阻止。
	var profile = draft.world_species[local_id].profile
	var country = panel.Packs.builtin("tuomatou").duplicate(true)
	country.id = panel.Packs.new_id()
	country.name = "夜泉国"
	country.species = panel.Packs.Species.key(profile)
	country.custom_species = profile
	draft.bundled[country.id] = country
	draft.roster = ["tuomatou"]
	panel._fill(draft)
	assert(await _ready_map() and not panel.trial_button.disabled,panel.hint.text)
	panel.checks[country.id].button_pressed = true
	assert(panel.trial_button.disabled and not panel.save_blocked and "夜露" in panel.hint.text)
	draft.world_tiles[spring.id] = spring
	draft.roster = [country.id]
	panel._fill(draft)
	assert(await _ready_map() and not panel.trial_button.disabled,panel.hint.text)
	panel.tiles_button.pressed.emit()
	for i in range(1,studio.source.item_count):
		if studio.source.get_item_metadata(i).id==spring.id: studio._load(i)
	studio.remove_button.pressed.emit()
	assert("夜栖族" in studio.remove_dialog.dialog_text and "夜露" in studio.remove_dialog.dialog_text)
	studio.remove_dialog.hide()
	menu.back()
	menu.back()
	assert(panel.world_tiles.has(spring.id))
	panel.watch.pressed.emit()
	panel.presets.name_field.text = "月影之森试作"
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	assert(browser.worlds["月影之森试作"].world_tiles.has(spring.id))
	menu.back()
	menu.workshop_button.pressed.emit()
	menu.tools["我的世界"].pressed.emit()
	await _shot("choose-species")
	assert(browser.existing_worlds.get_item_text(browser.existing_worlds.get_selected_items()[0])=="月影之森试作")
	browser._open_existing()
	assert(not desk.template_box.is_visible_in_tree())
	assert(desk.buttons["切换世界"].is_visible_in_tree())
	desk.buttons["切换世界"].pressed.emit()
	assert(desk.switch_dialog.visible)
	desk.switch_dialog.hide()
	panel.desk.buttons["种族"].pressed.emit()
	assert(panel.entry=="edit" and panel.world_id and shelf.choices.has(local_id) and shelf.visible)
	menu.back()
	assert(await _ready_map())
	panel.cancel()
	menu.back()
	menu.workshop_button.pressed.emit()
	menu.tools["世界模板"].pressed.emit()
	browser.starts["云海洞天"].pressed.emit()
	panel.desk.buttons["种族"].pressed.emit()
	shelf.new_button.pressed.emit()
	assert(not needs.choices.has("魔力") and not needs.choices.has("夜露"))
	assert(panel.genesis_pack.defs.values().any(func(d):return d.name=="灵气"))
	print("WORLD ENVIRONMENT PASS")
	quit()
