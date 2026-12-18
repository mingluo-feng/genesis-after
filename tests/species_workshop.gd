extends SceneTree

const Scene = preload("res://world.tscn")


func _initialize():
	_run.call_deferred()


func _settle():
	for i in 3: await process_frame


func _shot(title):
	await _settle()
	var args = OS.get_cmdline_user_args()
	if DisplayServer.get_name()=="headless" or "--capture" not in args: return
	await RenderingServer.frame_post_draw
	var file = args[args.find("--capture")+1].path_join(title+".png")
	assert(root.get_texture().get_image().save_png(file)==OK)


func _click(button):
	assert(button.is_visible_in_tree() and not button.disabled)
	var center = button.get_global_rect().get_center()
	assert(root.get_visible_rect().has_point(center))
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = center
		event.pressed = down
		root.push_input(event,true)
	await _settle()


func _choose_target(rule,key):
	for i in rule.effect.item_count:
		if rule.effect.get_item_metadata(i)==key:
			rule.effect.select(i)
			rule.effect.item_selected.emit(i)
			return
	assert(false,"未找到种族属性 "+key)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await _settle()
	var menu = screen.menu
	var tile = preload("res://simulation/tiles/tile_types.gd").examples()[0]
	tile.name = "雾潮林"
	tile.id = preload("res://simulation/tiles/tile_types.gd").identity(tile.name)
	tile.attributes["潮能"] = 90
	tile.attributes["灵气"] = 80
	assert(not preload("res://game/world/workshop_library.gd").save("tile",tile.name,tile))
	menu.workshop_button.pressed.emit()
	menu.tools["世界模板"].pressed.emit()
	menu.worlds.starts["月影之森"].pressed.emit()
	menu.settings.desk.buttons["种族"].pressed.emit()
	menu.editor.world_draft.erase("generator")
	menu.editor.world_draft.world_tiles.clear()
	menu.editor.world_draft.world_tiles[tile.id] = tile
	var editor = menu.editor
	var sub = editor.species_editor
	var picker = sub.picker
	var list = editor.world_shelf
	await _shot("species-start")
	assert(list.is_visible_in_tree() and not sub.visible and not sub.workshop_header.visible)
	var fish = list.choices.keys().filter(func(id):return list.choices[id].name=="鲛人").front()
	list._select(list.choices.keys().find(fish))
	await _click(list.edit_button)
	assert(not list.visible and sub.species_name.text=="鲛人" and not sub.changed())
	assert("两栖" in sub.summaries["自身属性"].text)
	menu.back()
	await _settle()
	assert(list.is_visible_in_tree() and not sub.visible)
	await _click(list.new_button)
	assert(not sub.species_name.text and not sub.changed())
	assert(sub.overview.is_visible_in_tree() and not picker.is_visible_in_tree())
	await _click(sub.workshop_links["种族特性"])
	assert(picker.visible and not sub.overview.visible and not sub.changed())
	await _click(sub.confirm_button)
	assert(sub.species_name.has_focus() and sub.notice.text and sub.overview.visible)
	await _click(sub.cancel_button)
	list._select(list.choices.keys().find(fish))
	list._copy()
	assert(not sub.changed() and "两栖" in sub.summaries["自身属性"].text)
	sub.species_name.text = "鲛人"
	await _click(sub.tabs[sub.Page.TRAITS])
	await _click(sub.confirm_button)
	assert("同名" in sub.notice.text)
	sub.species_name.text = "雾潮族"
	sub.species_name.text_changed.emit(sub.species_name.text)
	await _click(sub.workshop_links["自身属性"])
	var fit = sub.adaptation
	var attrs = fit.attributes
	await _click(attrs.add_button)
	var spirit = attrs.rows.values().front()
	spirit.title.text = "灵力"
	spirit.title.text_changed.emit("灵力")
	spirit.initial.value = 60
	spirit.max.value = 50
	await _click(sub.confirm_button)
	assert("初值" in sub.notice.text and attrs.is_visible_in_tree())
	spirit.max.value = 100
	await _click(attrs.add_button)
	var other = attrs.rows.values().back()
	other.title.text = "灵力"
	other.title.text_changed.emit("灵力")
	assert("同名" in attrs.warning.text)
	other.title.text = "感知"
	other.title.text_changed.emit("感知")
	other.mode.select(0)
	other.initial.value = 15
	await _click(sub.body_tabs[1])
	var water = fit.rows.water_heat
	assert(water.pin.is_visible_in_tree() and fit.rows.heat.pin.is_visible_in_tree())
	await _shot("species-habitat")
	var old = water.line.get_child(0).value
	water.line.get_child(0).value = 990
	await _click(sub.tabs[sub.Page.NEEDS])
	await _click(sub.confirm_button)
	assert(water.pin.is_visible_in_tree() and water.status.text=="下限过高")
	water.line.get_child(0).value = old
	await _click(sub.tabs[0])
	await _click(sub.workshop_links["生存需求"])
	var needs = fit.needs
	await _shot("species-library")
	assert(needs.choices.has("潮能") and fit.reactions.choices.has("潮能"))
	await _click(needs.choices["潮能"].button)
	assert(needs.choices["潮能"].button.disabled)
	needs.rows[0].consumption.value = 80
	needs.rows[0].limit.value = 20
	needs.search.text = "地力"
	needs.search.text_changed.emit("地力")
	await _settle()
	await _click(needs.choices["地力"].button)
	assert(not needs.rows[1].consumption.editable)
	needs.rows[1].limit.value = 30
	needs.search.clear()
	needs.search.text_changed.emit("")
	await _shot("species-resources")
	await _click(sub.tabs[sub.Page.RESPONSES])
	var reactions = fit.reactions
	await _click(reactions.choices["潮能"].button)
	var rule = reactions.rows[0]
	assert(rule.effect.text=="灵力")
	_choose_target(rule,"attr_2")
	rule.amount.value = 5
	await _click(rule.add_condition)
	assert(reactions.adding and "取消" in rule.add_condition.text)
	await _click(rule.add_condition)
	assert(not reactions.adding and rule.conditions.size()==1)
	await _click(rule.add_condition)
	await _click(reactions.choices["灵气"].button)
	assert(rule.conditions.size()==2 and reactions.rows.size()==1)
	var energy = rule.conditions[1]
	energy.sign.select(3)
	energy.threshold.value = 80
	await _click(rule.add_condition)
	await _click(reactions.source_tabs[1])
	assert(not reactions.choices["潮能"].button.is_visible_in_tree())
	assert(reactions.own_choices.has("work") and reactions.own_choices.has("attr_2"))
	reactions.search.text = "灵力"
	reactions.search.text_changed.emit("灵力")
	await _settle()
	assert(not reactions.reserve.visible and not reactions.own_choices["attr_2"].button.visible)
	await _click(reactions.own_choices["attr_1"].button)
	assert(rule.conditions.size()==3 and not reactions.adding)
	var cultivation = rule.conditions[2]
	assert(cultivation.own and rule.effect.text=="感知" and cultivation.sign.get_selected_metadata()==">=")
	cultivation.threshold.value = 100
	await _click(rule.conditions[0].remove)
	assert(rule.conditions.size()==2 and "灵气不低于80 且 自身 · 灵力不低于100" in rule.note.text)
	assert("感知 +5" in rule.note.text)
	reactions.search.clear()
	reactions.search.text_changed.emit("")
	await _click(reactions.attribute_button)
	assert(attrs.is_visible_in_tree())
	spirit.title.text = "修为"
	spirit.title.text_changed.emit("修为")
	await _click(spirit.remove)
	assert("触发条件" in attrs.warning.text and attrs.rows.size()==2)
	await _click(other.remove)
	assert("仍在使用" in attrs.warning.text and attrs.rows.size()==2)
	await _click(sub.tabs[sub.Page.RESPONSES])
	assert(cultivation.label.text=="自身 · 修为" and "修为不低于100" in rule.note.text)
	assert(rule.effect.text=="感知")
	await _shot("species-responses")
	await _click(reactions.attribute_button)
	assert(not attrs.warning.text)
	await _shot("species-attributes")
	await _click(attrs.add_button)
	var temp = attrs.rows.values().back()
	temp.title.text = "备用"
	temp.title.text_changed.emit("备用")
	await _settle()
	await _click(temp.remove)
	await _click(sub.tabs[sub.Page.RESPONSES])
	assert(not reactions.own_choices.has("attr_3"))
	await _click(reactions.source_tabs[0])
	await _click(reactions.choices["潮能"].button)
	var tide = reactions.rows[1]
	tide.conditions[0].sign.select(4)
	tide.conditions[0].threshold.value = 75
	tide.amount.value = 40
	assert(tide.effect.text=="修为")
	await _click(reactions.choices["潮能"].button)
	var third = reactions.rows[2]
	_choose_target(third,"birth")
	third.conditions[0].threshold.value = 40
	assert(third.effect.text=="生育潜力" and rule.effect.text=="感知")
	await _click(sub.tabs[0])
	assert("潮能" in sub.summaries["生存需求"].text)
	assert("生育潜力" in sub.summaries["响应规律"].text)
	await _click(sub.workshop_links["种族特性"])
	await _shot("species-traits")
	await _click(picker.shortcuts.get_child(2))
	assert(picker.family.text=="生境")
	await _click(picker.rows.farming.button)
	assert("farming" in picker.selected)
	picker.search.text = "平原"
	picker.search.text_changed.emit("平原")
	var draft = sub.draft_profile()
	await _click(sub.tabs[0])
	assert("平原耕作" in sub.summaries["种族特性"].text)
	await _shot("species-profile")
	await _click(sub.tabs[sub.Page.TRAITS])
	assert(picker.search.text=="平原" and picker.family.text=="生境" and sub.draft_profile()==draft)
	await _click(sub.tabs[0])
	await _click(sub.tabs[sub.Page.TRAITS])
	await _click(picker.shortcuts.get_child(-1))
	picker.search.clear()
	picker.search.text_changed.emit("")
	assert(picker.family.text=="文风")
	await _shot("species-filter")
	await _click(picker.create_button)
	await _shot("species-create")
	assert(sub.tabs[0].disabled and sub.confirm_button.disabled)
	menu.back()
	await _settle()
	await _click(sub.cancel_button)
	assert(editor.discard.visible and draft==sub.draft_profile())
	editor.discard.hide()
	await _click(sub.confirm_button)
	assert(editor.species_profiles.has(editor.Species.key(draft)),sub.notice.text)
	assert(editor.species_profiles[editor.Species.key(draft)]==draft)
	assert(list.is_visible_in_tree() and not sub.visible and list.choices[list.selected].name==draft.name)
	await _shot("species-saved")
	await _click(list.edit_button)
	assert(sub.draft_profile()==draft and not sub.changed())
	assert(fit.needs.rows.size()==2 and fit.reactions.rows.size()==3)
	assert(fit.reactions.rows[1].effect.text=="修为" and attrs.rows.size()==2)
	var saved = fit.reactions.rows[0]
	assert(saved.conditions.size()==2 and saved.conditions[1].label.text=="自身 · 修为")
	assert(saved.conditions[0].key=="灵气" and saved.conditions[0].threshold.value==80)
	assert(saved.effect.text=="感知" and saved.amount.value==5)
	assert(not fit.reactions.rows[1].conditions[0].own and fit.reactions.rows[2].effect.text=="生育潜力")
	menu.back()
	assert(list.is_visible_in_tree())
	menu.back()
	assert(menu.settings.visible)
	menu.settings._edit_roster(true)
	await _settle()
	assert(list.is_visible_in_tree() and not sub.visible)
	list._select(list.choices.values().map(func(item):return item.name).find(draft.name))
	await _click(list.edit_button)
	assert(sub.draft_profile()==draft)
	sub.species_name.text = "临时改名"
	await _click(sub.cancel_button)
	assert(editor.discard.visible)
	editor.discard.hide()
	editor.discard.confirmed.emit()
	assert(list.is_visible_in_tree() and not editor.changed())
	menu.back()
	menu.settings._edit_roster(false)
	assert(not list.visible and not list.new_button.is_visible_in_tree())
	editor._request("leviathan")
	editor._tab(editor.Step.SPECIES)
	editor.adjust_species.pressed.emit()
	await _settle()
	assert(not sub.workshop_header.visible and sub.country_links.is_visible_in_tree())
	assert(picker.family.is_visible_in_tree() and picker.search.is_visible_in_tree())
	assert(not picker.shortcuts.visible and not sub.changed())
	sub.habitat_button.pressed.emit()
	fit.tabs[fit.Page.RESPONSES].button_pressed = true
	assert(fit.reactions.is_visible_in_tree() and not fit.needs.is_visible_in_tree())
	fit._save()
	assert(not sub.changed())
	print("SPECIES WORKSHOP PASS")
	quit()
