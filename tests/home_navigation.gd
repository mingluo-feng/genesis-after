extends "res://tests/workshop.gd"
## 隔离目录下，以实际按钮位置检查首页、开局、创作和进度恢复。


func _click(button):
	for i in 3: await process_frame
	assert(button.is_visible_in_tree() and not button.disabled,button.text)
	var point = button.get_global_rect().get_center()
	var viewport = button.get_viewport()
	if viewport is Window and viewport!=root and viewport.is_embedded():
		point += Vector2(viewport.position)
		viewport = root
	var move = InputEventMouseMotion.new()
	move.position = point
	viewport.push_input(move,true)
	assert(viewport.get_visible_rect().has_point(point),button.text)
	for pressed in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		viewport.push_input(event,true)
	await process_frame


func _button(title):
	for button in panel.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text==title: return button
	assert(false,title)
	return null


func _run():
	if Records.slots():
		push_error("请使用全新的隔离存档目录")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	menu = screen.menu
	panel = menu.settings
	await _shot("home")
	assert(not menu.continue_button.visible)
	await _click(menu.workshop_button)
	await _shot("workshop")
	await _click(menu.tools["基础地块库"])
	assert(menu.shelf.visible and menu.shelf.kind=="tile")
	menu.shelf.samples.pressed.emit()
	assert(menu.contents.is_visible_in_tree())
	await _shot("materials")
	menu.back()
	assert(menu.shelf.visible and menu.shelf.kind=="tile")
	menu.back()
	await _click(menu.tools["创造世界"])
	assert(panel.desk.next_step.text.begins_with("地图制作"))
	await _shot("blank")
	await _click(panel.desk.next_step)
	assert(panel.group_editor.visible and panel.group_editor.stage==0)
	menu.back()
	await _click(panel.desk.buttons["基础地块"])
	assert(menu.tile_studio.overview.is_visible_in_tree())
	menu.back()
	menu.back()
	assert(menu.workshop.visible)
	await _click(menu.tools["我的世界"])
	await _shot("choose")
	assert(menu.worlds.existing_worlds.is_anything_selected())
	await _click(menu.worlds.existing_button)
	assert(panel.entry=="edit",menu.worlds.template_notice.text)
	assert(await _ready_map() and panel.entry=="edit")
	await _shot("desk")
	assert(not panel.desk.sections["世界设定"].visible)
	await _click(panel.desk.toggles["世界设定"])
	assert(panel.desk.buttons["地块法则"].is_visible_in_tree())
	await _click(panel.desk.toggles["世界设定"])
	assert(panel.desk.buttons["开局方案"].is_visible_in_tree())
	await _click(panel.desk.next_step)
	assert(panel.openings.picker.visible)
	await _click(panel.openings.picker.get_ok_button())
	assert(panel.section==1)
	menu.back()
	assert(panel.section==0)
	var original = panel.frozen_draft()
	await _click(_button("内陆洼地"))
	assert(panel.law_editor.visible)
	var basin = panel.law_editor.pack.name
	assert(panel.law_editor.trial_mode and not panel.law_editor.editor_header.is_visible_in_tree())
	await _shot("basin")
	await _click(panel.law_editor.next_button)
	assert(panel.law_editor.frame.tick==1)
	menu.back()
	assert(not panel.law_editor.visible and panel.frozen_draft()==original)
	await _click(_button("林草演替"))
	var editor = panel.law_editor
	assert(editor.visible and editor.pack.name!=basin)
	assert(editor.trial_mode and not editor.title_edit.is_visible_in_tree())
	await _shot("forest")
	var selected = editor.chart.positions.keys()[2]
	var point = editor.chart.global_position+editor.chart.positions[selected]
	for pressed in [true,false]:
		var click = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = point
		click.pressed = pressed
		root.push_input(click,true)
	assert(editor.chart.pinned==selected)
	await _click(editor.next_button)
	assert(editor.frame.tick==1 and editor.chart.pinned==selected)
	var snapshot = editor.frame.duplicate(true)
	await _shot("year")
	await _click(editor.tabs[2])
	assert(editor.page==2)
	var views = editor.pack.views.duplicate(true)
	await _click(_button("并排对照"))
	assert(editor.comparison.is_visible_in_tree())
	await _shot("compare")
	var canvases = editor.comparison.find_children("*","Control",true,false).filter(func(c):return c.get_script()==editor.ViewPanel.Canvas)
	assert(canvases.size()==2)
	var start = canvases[0].scene
	var end = canvases[1].scene
	assert(start["keys"]==end["keys"] and start.nodes[selected].color!=end.nodes[selected].color)
	assert(editor.pack.views==views)
	menu.back()
	await process_frame
	assert(editor.visible and not is_instance_valid(editor.comparison))
	await _click(editor.trial_edit)
	assert(not editor.trial_mode and editor.title_edit.is_visible_in_tree())
	await _shot("advanced")
	await _click(editor.trial_toggle)
	assert(editor.trial_mode and editor.frame==snapshot and editor.chart.pinned==selected)
	assert(editor.history.size()==1 and not editor.dirty)
	await _click(editor.back)
	assert(editor.frame.tick==0)
	await _click(editor.next_button)
	assert(editor.frame==snapshot)
	await _click(editor.apply_button)
	assert(not editor.visible and panel.law_pack.name==editor.pack.name,panel.hint.text)
	assert(await _ready_map() and not panel.watch.disabled,panel.hint.text)
	assert(panel.surface_labels[0].text=="当前 · 林草演替")
	menu.back()
	assert(menu.workshop.visible)
	menu.back()
	await _click(menu.worlds_button)
	assert(not menu.resume.visible and not menu.load_game.visible)
	await _shot("worlds")
	await _click(menu.new_game)
	assert(await _ready_map() and panel.entry=="play" and not panel.desk.directory.visible)
	await _shot("setup")
	var map_rect = panel.preview.get_global_rect()
	assert(panel.map_heading.get_global_rect().end.y <= map_rect.position.y)
	assert(panel.map_tip.global_position.y >= map_rect.end.y)
	assert(panel.map_tip.get_global_rect().end.y <= panel.watch.global_position.y)
	assert(panel.profile.button.disabled and not panel.desk.buttons["世界内容库"].is_visible_in_tree())
	panel.preview.zoom_at(map_rect.size/2,1.5)
	await _click(panel.reset)
	assert(panel.preview.chart.zoom==1 and panel._draft().roster.is_empty())
	for tool in [panel.surface_labels[0],panel.trial_button,panel.desk.save_copy,panel.transfer.export_button]:
		assert(not tool.is_visible_in_tree())
	assert(not panel.presets.choices.has("rules") and not panel.openings.selections.has("rules"))
	for kind in ["map","opening"]:
		var prior = panel.frozen_draft()
		await _click(panel.openings.selections[kind][0])
		assert(panel.openings.picker.visible)
		await _shot("pick-"+kind)
		await _click(panel.openings.picker.get_cancel_button())
		assert(panel.section==0 and panel.frozen_draft()==prior)
	await _click(panel.settle_button)
	assert(panel._draft().roster==menu.catalog.initial and not panel.watch.disabled)
	await _shot("lineup")
	assert(not panel.settle_button.visible and panel.roster_seals.get_child_count()==menu.catalog.initial.size())
	await _shot("ready")
	await _click(panel.watch)
	assert(screen.game_view.visible and screen.sim.order==menu.catalog.initial)
	screen._step()
	screen._save()
	var saved = Records.fingerprint(screen.sim)
	screen._step()
	var current = Records.fingerprint(screen.sim)
	assert(saved!=current)
	screen._home()
	await _shot("paused")
	assert(menu.continue_button.visible and "第2年" in menu.continue_button.tooltip_text)
	await _click(menu.continue_button)
	assert(screen.game_view.visible and Records.fingerprint(screen.sim)==current and screen.dirty)
	screen.queue_free()
	await process_frame
	screen = Scene.instantiate()
	root.add_child(screen)
	menu = screen.menu
	await _shot("recent")
	assert(menu.continue_button.visible and "第1年" in menu.continue_button.tooltip_text)
	await _click(menu.continue_button)
	assert(screen.game_view.visible and Records.fingerprint(screen.sim)==saved)
	print("HOME NAVIGATION PASS")
	quit()
