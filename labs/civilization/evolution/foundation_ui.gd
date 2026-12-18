extends SceneTree
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
const OUT = "res://.tmp/foundation/"


func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")


func _shot(label):
	for i in 3: await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OUT+label+".png")==OK)


func _choose(editor,label):
	for picker in editor.form.find_children("*","OptionButton",true,false):
		for i in picker.item_count:
			if picker.get_item_text(i)!=label: continue
			picker.select(i)
			picker.item_selected.emit(i)
			return
	assert(false,label)


func _blank_action(editor):
	editor._load(editor.F.blank())
	editor._section(7)
	editor._add()
	editor._rename(editor.keys[0],"学舍")
	editor._section(4)
	editor._add()
	editor._rename(editor.keys[0],"书院")
	_choose(editor,"国家")
	editor._section(5)
	editor._add()
	_choose(editor,"服务国家")
	_choose(editor,"书院")
	editor.form.find_children("*","CheckBox",true,false)[0].button_pressed=false
	editor._section(6)
	editor._add()
	editor._rename(editor.keys[0],"办学")
	_choose(editor,"产生")
	for button in editor.form.find_children("*","Button",true,false):
		if button.text=="添加步骤":
			button.pressed.emit()
			break
	_choose(editor,"建立")
	editor._section(0)
	editor._add()
	_choose(editor,"存续")
	_choose(editor,"办学")
	assert(editor._validate(),editor.status.text)
	editor._preview()
	assert("建立　书院" in editor.guide.get_parsed_text(),editor.guide.get_parsed_text())
	_choose(editor,"单步操作")
	assert(editor._validate())
	return true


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
	settings.civil_button.pressed.emit()
	var editor = settings.civil_editor
	assert(editor.visible and not settings._draft().has("civil_laws"))
	assert(_blank_action(editor))
	editor._cycle()
	assert(editor._validate())
	var cycle = settings._trial_civil(editor.draft)
	editor._preview()
	assert("连带断开" in editor.guide.get_parsed_text(),editor.guide.get_parsed_text())
	await _shot("cycle")
	editor._copy_rule()
	assert(editor._validate())
	editor._remove()
	editor._rename("筹建","开工")
	editor._section(7)
	editor._rename("工坊","作坊")
	editor._section(8)
	editor._section(5)
	editor._select(1)
	editor._section(4)
	editor._rename("匠会","同业会")
	editor._section(3)
	editor._rename("工艺","技艺")
	editor._section(0)
	assert(editor._validate() and editor.draft["规律"]["元年建邦"]["动作"]=="开工")
	editor._preview()
	assert("连带断开" in editor.guide.get_parsed_text())
	editor._trade()
	assert(editor._validate())
	editor._preview()
	assert("实耗 5" in editor.guide.get_parsed_text())
	await _shot("trade")
	editor._copy_rule()
	assert(editor._validate() and editor.draft["规律"].has("援建副本1"))
	editor._remove()
	editor._section(3)
	editor._select(editor.keys.find("晶石"))
	await _shot("attributes")
	editor._rename("晶石","矿晶")
	editor._rename("工艺","冶炼")
	assert(editor._validate() and editor.draft["规律"]["琢磨"]["来源"]=="矿晶" and "A.所属国_冶炼" in editor.draft["规律"]["学习"]["公式"])
	editor._section(2)
	editor._rename("技艺","手艺")
	assert(editor._validate() and "A.居民均值_手艺" in editor.draft["规律"]["开采"]["公式"])
	editor._load(editor.F.blank())
	for i in 8:
		editor._section(i)
		editor._add()
		assert(editor._validate())
		editor._remove()
	editor._load(editor.F.example())
	editor.draft["规律"]["维生"]["公式"] = "A.不存在"
	editor._apply()
	assert(editor.visible and not settings.civil_pack)
	editor._load(editor.F.example())
	editor._section(3)
	editor._rename("信仰","声望")
	assert(editor.draft["规律"]["信仰消退"]["目标"]=="声望" and "A.声望" in editor.draft["规律"]["信仰耗尽"]["条件"])
	editor._rename("声望","信仰")
	editor._section(5)
	editor._add()
	editor._rename(0,"同盟")
	editor._section(0)
	editor.files.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	editor._path(OUT+"example.json")
	editor._load(editor.F.blank())
	editor.files.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	editor._path(OUT+"example.json")
	assert(editor.draft.name=="汲能与信仰")
	editor._select(editor.keys.find("信仰耗尽"))
	editor._preview()
	assert("解体" in editor.guide.get_parsed_text())
	await _shot("example")
	editor._apply()
	assert(not editor.visible and settings._draft().has("civil_laws") and not settings.watch.disabled)
	settings.civil_button.pressed.emit()
	editor._load(editor.F.blank())
	settings.cancel()
	assert(settings.civil_pack.name=="汲能与信仰")
	settings.watch.pressed.emit()
	settings.watch.pressed.emit()
	var w = screen.sim
	var home = w.capital_site(w.order[0])
	screen._open_evolution()
	var ui = screen.evolution_panel
	assert(ui.visible and "同盟" in ui.network.get_parsed_text())
	var clean = Records.fingerprint(w)
	_mode(ui,"断开")
	ui._preview()
	assert(not ui.confirm.disabled and "按当前行动试算" in ui.result.get_parsed_text() and clean==Records.fingerprint(w))
	ui._commit()
	assert(not w.evolution_state.graph.links)
	_mode(ui,"法则")
	ui._preview()
	assert(not ui.confirm.disabled)
	ui._commit()
	assert(w.evolution_state.graph.links.size()==1)
	ui.hide()
	for i in 3: screen.advance.pressed.emit()
	assert(w.history.size()==4 and not w.owners)
	var stamp = Records.fingerprint(w)
	screen._scrub(1)
	screen.game_view.close()
	screen._pick(home)
	var panel = screen.game_view.region
	if not panel.details.visible: panel.button.pressed.emit()
	await _shot("history")
	assert("信仰 2" in panel.details.get_parsed_text() and "汲取" in panel.details.get_parsed_text())
	assert(Records.fingerprint(w)==stamp)
	var pending = cycle.order[1]
	screen._install(cycle,0,pending)
	screen._open_sectors()
	await _shot("waiting")
	for i in 3:
		screen.advance.pressed.emit()
		await process_frame
	assert(cycle.nations[pending].has("fell"))
	screen.game_view.dock.close()
	screen._open_evolution()
	assert("连带断开" in ui.audit.get_parsed_text())
	await _shot("retired")
	ui.hide()
	screen._scrub(1)
	screen._open_evolution()
	assert("工坊" in ui.network.get_parsed_text() and "筹建" not in ui.network.get_parsed_text())
	print("FOUNDATION UI PASS")
	quit()


func _mode(ui,op):
	for i in ui.mode.item_count:
		if ui.mode.get_item_metadata(i)==op:
			ui.mode.select(i)
			ui.mode.item_selected.emit(i)
			return
	assert(false,op)
