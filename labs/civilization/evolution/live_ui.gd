extends SceneTree
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
const OUT = "res://.tmp/evolution-live/"


func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")


func _shot(label):
	for i in 3: await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OUT+label+".png")==OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen.menu.new_game.pressed.emit()
	var settings = screen.menu.settings
	preload("res://tests/roster.gd").select_settled(settings)
	while settings.watch.disabled: await process_frame
	settings.rules_button.pressed.emit()
	await _shot("settings")
	assert(not settings._draft().has("evolution_traits"))
	settings.law_button.pressed.emit()
	settings.law_editor._preset(9)
	settings.law_editor.apply_button.pressed.emit()
	assert(settings.law_pack and not settings.evolution_pack and not settings.watch.disabled)
	await _shot("enabled")
	settings.watch.pressed.emit()
	settings.watch.pressed.emit()
	var w = screen.sim
	assert(not w.world_setup.has("evolution_traits") and w.world_setup.tile_laws.name=="晶雨原野")
	var before = Records.fingerprint(w)
	screen._open_evolution()
	var ui = screen.evolution_panel
	assert(ui.visible and not ui.view.bindings and not w.evolution_plan)
	assert(ui.ACTIONS.keys()==["产生","消亡","建立","断开","法则"])
	assert(screen.game_view.evolution_button.text=="关系管理")
	_pick(ui.mode,"产生")
	ui.input.text = "初始农会"
	ui._preview()
	assert(not ui.confirm.disabled and Records.fingerprint(w)==before and not w.evolution_plan)
	ui._commit()
	before = Records.fingerprint(w)
	_pick(ui.mode,"建立")
	_pick(ui.definition,"协作耕种")
	_pick(ui.target,w.order[0])
	ui._preview()
	assert(not ui.confirm.disabled and Records.fingerprint(w)==before)
	ui._commit()
	ui.hide()
	assert(not w.evolution_state.pack.bindings and w.evolution_state.graph.links.size()==1)
	var saved = Records.restore(Records.store(w))
	assert(saved and Records.fingerprint(saved)==Records.fingerprint(w))
	for i in 2: screen.advance.pressed.emit()
	assert(w.history.size() == 3 and w.history[1].annual.has("evolution"))
	var stamp = Records.fingerprint(w)
	var home = w.history[1].annual.evolution.sites.keys().front()
	screen._scrub(1)
	screen.game_view.close()
	screen._pick(home)
	var panel = screen.game_view.region
	if not panel.details.visible: panel.button.pressed.emit()
	await _shot("region")
	assert("演化特性" in panel.details.get_parsed_text() and "全区收成" in panel.details.get_parsed_text())
	assert(Records.fingerprint(w)==stamp)
	assert(await _dynamic(screen,w))
	print("LIVE EVOLUTION UI PASS")
	quit()


func _pick(picker,key):
	for i in picker.item_count:
		if picker.get_item_metadata(i)==key:
			picker.select(i)
			picker.item_selected.emit(i)
			return
	assert(false,str(key))


func _dynamic(screen,w):
	var hud = screen.game_view
	screen._scrub(-1)
	hud.close()
	hud.settings_button.pressed.emit()
	assert(hud.evolution_button.is_visible_in_tree())
	hud.evolution_button.pressed.emit()
	var ui = screen.evolution_panel
	assert(ui.visible and not ui.history_mode)
	_pick(ui.mode,"消亡")
	ui._preview()
	ui._commit()
	assert(not w.evolution_state.graph.links)
	var stamp = Records.fingerprint(w)
	_pick(ui.mode,"产生")
	ui.input.text = "河谷农会"
	ui.preview_button.pressed.emit()
	assert(not ui.confirm.disabled and Records.fingerprint(w)==stamp)
	ui.hide()
	assert(Records.fingerprint(w)==stamp)
	screen._open_evolution()
	_pick(ui.mode,"产生")
	ui.input.text = "河谷农会"
	ui._preview()
	ui.confirm.pressed.emit()
	assert(w.evolution_state.graph.objects==[["site","河谷农会"]])
	_pick(ui.mode,"建立")
	_pick(ui.definition,"粮田扩容")
	var t = w.capital_site(w.order[0])
	_pick(ui.target,t)
	ui._preview()
	await _shot("connection")
	assert(not ui.confirm.disabled and "河谷农会" in ui.result.get_parsed_text())
	ui._commit()
	assert(w.evolution_state.graph.links.size()==1)
	_pick(ui.mode,"消亡")
	ui._preview()
	await _shot("removal")
	assert("连带断开" in ui.result.get_parsed_text())
	_pick(ui.mode,"断开")
	assert(ui.confirm.disabled)
	ui._preview()
	ui._commit()
	assert(not w.evolution_state.graph.links and w.evolution_state.graph.objects.size()==1)
	_pick(ui.mode,"建立")
	_pick(ui.definition,"粮田扩容")
	_pick(ui.target,t)
	ui._preview()
	ui._commit()
	ui.hide()
	screen.advance.pressed.emit()
	screen._open_evolution()
	_pick(ui.mode,"消亡")
	ui._preview()
	ui._commit()
	ui.hide()
	screen.advance.pressed.emit()
	assert(not w.evolution_state.graph.objects)
	stamp = Records.fingerprint(w)
	screen._scrub(3)
	screen._open_evolution()
	await _shot("past")
	assert(ui.history_mode and not ui.confirm.is_visible_in_tree())
	assert("河谷农会" in ui.network.get_parsed_text() and "粮田扩容" in ui.audit.get_parsed_text())
	ui.hide()
	assert(Records.fingerprint(w)==stamp)
	print("DYNAMIC UI PASS")
	return true
