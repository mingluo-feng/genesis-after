extends SceneTree
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")


func _initialize():
	DirAccess.make_dir_recursive_absolute("res://.tmp/laws")
	call_deferred("_run")


func _shot(title):
	for i in 3: await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("res://.tmp/laws/"+title+".png")==OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen.menu.new_game.pressed.emit()
	var settings = screen.menu.settings
	preload("res://tests/roster.gd").select_settled(settings)
	while settings.watch.disabled: await process_frame
	settings.rules_button.pressed.emit()
	await _shot("setup")
	settings.law_button.pressed.emit()
	var editor = settings.law_editor
	assert(editor.visible and editor.pack.space.size()==settings.sample.land.size())
	editor._preset(9)
	assert(editor._check())
	editor.advance(2)
	assert(editor.frame.tick==2 and editor.frame.processes.values().any(func(p):return p["触发"].has("晶雨")))
	await _shot("crystal-world")
	editor._preset(4)
	assert("整套法则" in editor.apply_button.text)
	editor.apply_button.pressed.emit()
	assert("群" in settings.law_button.text)
	settings.law_button.pressed.emit()
	assert(editor.pack.name=="晨雾聚散")
	editor._apply(false)
	assert(not settings._draft().has("tile_laws"))
	settings.law_button.pressed.emit()
	await _shot("ports")
	assert(editor.pack.name=="原生地表" and editor.pack.groups.size()==5)
	editor._select("objects",0)
	var check = editor.form.find_children("*","CheckBox",true,false)
	assert(check.size()==1+editor.pack.outputs.size() and check[1].button_pressed)
	check[1].button_pressed=false
	assert(not editor.pack.objects[0].values.has("年降雨"))
	check[1].button_pressed=true
	assert(editor.pack.objects[0].values["年降雨"]==0)
	editor._select("rules",0)
	await _shot("coverage")
	editor._select("rules",3)
	await _shot("infiltration")
	var edit=editor.form.find_children("*","Button",true,false).filter(func(b):return b.text=="编辑动作")[0]
	edit.pressed.emit()
	assert(editor.category=="actions" and editor.pack.actions[editor.selected].name=="入渗")
	await _shot("action")
	var expr=editor.form.find_children("*","TextEdit",true,false)[0]
	var previous=expr.text
	expr.text="0"
	expr.text_changed.emit()
	editor.advance(1)
	assert(editor.frame.state.values().all(func(d):return not d.get("入渗量",0)))
	expr.text=previous
	expr.text_changed.emit()
	var action=editor.pack.actions[editor.selected]
	editor._rename(action,{"text":"雨水下渗"},"name","actions")
	assert(editor.pack.rules[3].effects[0].action=="雨水下渗")
	editor._rename(action,{"text":"入渗"},"name","actions")
	editor._duplicate()
	editor._remove()
	editor._add("actions")
	var created=editor.pack.actions.back()
	editor._rename(created,{"text":"新凝结"},"name","actions")
	editor._clause({"effects":created.effects,"via":"对象对"},false)
	assert(created.effects.size()==2)
	editor._remove()
	assert(editor._check())
	editor._select("groups",1)
	editor.advance(1)
	assert(editor.frame.state[editor.pack.objects[0].name]["年降雨"]>0)
	await _shot("native-groups")
	editor._select("groups",1)
	editor._change_value(editor.pack.groups[1],"enabled",false,true)
	editor.advance(2)
	assert(editor.frame.tick==2)
	editor.apply_button.pressed.emit()
	assert(not settings.watch.disabled and not editor.visible and not settings.law_pack.groups[1].enabled)
	settings.watch.pressed.emit()
	settings.watch.pressed.emit()
	var w = screen.sim
	assert(w.history[0].tile_laws.tick==0)
	for i in 4: screen.advance.pressed.emit()
	var stamp = Records.fingerprint(w)
	var hud = screen.game_view
	hud.layers_button.pressed.emit()
	await _shot("layers")
	assert(not hud.layers.get_global_rect().intersects(hud.rail.get_global_rect()))
	assert(hud.layers.get_global_rect().end.y < hud.history_line.global_position.y)
	assert(hud.layers.size.y == hud.layers.get_combined_minimum_size().y)
	var button = hud.ground_row.get_children().filter(func(c): return c is Button and c.text=="地块视图")[0]
	button.pressed.emit()
	var viewer = screen.law_viewer
	assert(viewer.visible and viewer.view_only and viewer.frame.tick==4 and viewer.history.size()==4)
	await _shot("live")
	assert(not hud.layers.visible and viewer.details_panel.visible and not viewer.edit_panel.visible)
	assert(viewer.chart.pinned==screen.selected and viewer.chart.size.x>viewer.details_panel.size.x)
	var other = viewer.chart.scene.nodes.keys().filter(func(t):return t!=screen.selected)[0]
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = viewer.chart.global_position+viewer.chart.positions[other]
	root.push_input(click,true)
	click.pressed = false
	root.push_input(click,true)
	await process_frame
	assert(viewer.chart.pinned==other and viewer.subject.get_item_text(viewer.subject.selected).begins_with(other+"  ·"))
	viewer.tabs[1].pressed.emit()
	assert(viewer.page==1)
	viewer.tabs[2].pressed.emit()
	await _shot("live-records")
	viewer.tabs[0].pressed.emit()
	viewer.edit_button.pressed.emit()
	assert(viewer.edit_panel.visible and not viewer.details_panel.visible)
	viewer._duplicate()
	viewer.pack.views.back().layers[0].palette="金橙"
	viewer._view_changed()
	await _shot("live-edit")
	viewer.go_back()
	assert(viewer.visible and viewer.details_panel.visible)
	viewer._select("views",0)
	viewer.ViewPanel.compare(viewer)
	var controls = viewer.get_child(-1).find_children("*","OptionButton",true,false)
	assert(controls[0].selected==controls[2].selected and controls[1].selected==3 and controls[3].selected==4)
	await _shot("live-years")
	controls[2].select(2)
	controls[2].item_selected.emit(2)
	controls[3].select(2)
	controls[3].item_selected.emit(2)
	await _shot("live-compare")
	viewer.go_back()
	await process_frame
	assert(viewer.visible and not is_instance_valid(viewer.comparison))
	viewer.go_back()
	assert(not viewer.visible)
	assert(Records.fingerprint(w)==stamp)
	screen._scrub(2)
	screen._open_laws()
	assert(viewer.history.size()==2 and viewer.frame==viewer.SurfaceWorld.read_page(w.history[2].tile_laws))
	assert(viewer.pack.views.size()==w.world_setup.tile_laws.views.size()+1)
	viewer.hide()
	hud.close()
	var t = w.capital_site(w.order[0])
	screen._pick(t)
	hud.region.button.pressed.emit()
	assert("地块法则 · 原生地表" in hud.region.details.get_parsed_text())
	assert(Records.fingerprint(w)==stamp)
	var baseline = screen.Simulation.new()
	baseline.start("云海")
	screen._install(baseline)
	screen._open_laws()
	await _shot("live-start")
	assert(viewer.history.is_empty() and viewer.pack.views[viewer.view_index].name=="植被覆盖")
	viewer.hide()
	baseline.step()
	stamp = Records.fingerprint(baseline)
	screen._install(baseline)
	screen._open_laws()
	t = baseline.capital_site(baseline.order[0])
	assert(viewer.frame.tick==1 and viewer.frame.state[t]["年降雨"]==baseline.history[1].surface[t].rain)
	assert(Records.fingerprint(baseline)==stamp)
	print("LIVE LAWS UI PASS")
	quit()
