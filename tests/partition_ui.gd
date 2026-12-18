extends "res://tests/workshop.gd"
const Package = preload("res://game/world/world_package.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	_add_natural_tiles()
	_open_legacy_map()
	panel.watch.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var original = panel.sample
	var editor = panel.partition_editor
	editor.open()
	assert(editor.current,editor.status.text)
	await _shot("partition-natural")
	editor.preset.select(6)
	editor.preset.item_selected.emit(6)
	assert(not editor.program.steps and not editor.preview.world)
	for key in ["spread","nearest","link"]: editor.program.insert(key)
	assert(editor._preview() and editor.preview.world.partition_space.edges>0)
	editor.program.move(-1)
	assert(not editor._preview() and "共边" in editor.status.text)
	editor.program.move(1)
	assert(editor._preview())
	editor.preset.select(5)
	editor.preset.item_selected.emit(5)
	editor.program.select_step(4)
	assert("调整系数" in editor.program.inputs and "面积" in editor.program.inputs)
	await _shot("partition-balance")
	editor.preset.select(3)
	editor.preset.item_selected.emit(3)
	assert(editor.current.partition.steps[0].expr.contains("奇数行"))
	await process_frame
	for id in [1,2,160]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		var box = editor.preview.bounds()
		event.position = box.position+editor.P.Geo.point(editor.preview.world.partition_space.anchors[id-1])*box.size.x/editor.P.W
		editor.preview._gui_input(event)
	assert(editor.overrides=={"1-2":false,"1-160":true})
	editor.program.select_step(4)
	await _shot("partition-hex")
	editor.program.expression.text = "1 / 0"
	editor.program.expression.text_changed.emit("1 / 0")
	editor._apply()
	assert(editor.visible and panel.sample==original and not panel.relief)
	editor.program.expression.text = "A.共边"
	editor.program.expression.text_changed.emit("A.共边")
	assert(editor._preview())
	var program = editor.program
	var before = editor.preview.world.partition_space
	program.add.item_selected.emit(program.S.OPS.keys().find("unlink")+1)
	assert(program.index==5 and program.steps[5].op=="unlink")
	program.expression.clear()
	program.fields[1].item_selected.emit(program.inputs.find("距离")+1)
	assert(program.steps.back().expr=="A.距离")
	program.expression.text = "A.距离 - 28"
	program.expression.text_changed.emit(program.expression.text)
	assert(editor._preview() and editor.preview.world.partition_space.edges<before.edges)
	assert(editor.preview.world.partition_space.ids==before.ids)
	program.duplicate_button.pressed.emit()
	assert(program.steps[6].id!=program.steps[5].id)
	program.up.pressed.emit()
	program.remove.pressed.emit()
	program.up.pressed.emit()
	assert(editor._preview() and editor.preview.world.partition_space.near==before.near)
	program.down.pressed.emit()
	program.enabled.button_pressed = false
	assert(editor._preview() and editor.preview.world.partition_space.near==before.near)
	program.enabled.button_pressed = true
	var saved_steps = program.steps.duplicate(true)
	editor._tab(1)
	var id = editor.Types.identity("森林地块")
	editor.rows[id][1].value = 45
	editor.rows[id][2].value = 185
	editor.rows[id][3].value = 250
	editor.name_field.text = "六角试验"+tag
	editor._save()
	assert("已另存" in editor.status.text,editor.status.text)
	await _shot("partition-types")
	var graph = editor.preview.world.partition_space
	var land = editor.preview.world.land.duplicate()
	menu.back()
	assert(not editor.visible and panel.sample==original)
	editor.open()
	for i in editor.preset.item_count:
		if editor.preset.get_item_text(i)=="六角试验"+tag: editor._select(i)
	assert(editor.draft().partition.shapes[id][0]==185,editor.status.text)
	assert(editor.program.steps==saved_steps)
	editor._apply()
	assert(await _ready_map(),panel.hint.text)
	assert(panel.sample.district_ids==graph.ids and panel.sample.land==land)
	assert(panel.sample.partition_space.near==graph.near and panel.sample.near["区001"].has("区160"))
	await _shot("partition-map")
	_save("map","分区试验"+tag)
	var plan = panel.frozen_draft()
	var live = panel.prepare_world(plan)
	assert(live,panel.hint.text)
	var bundle = Package.snapshot(panel,plan,live.journal.world)
	var check = Package.inspect(JSON.parse_string(JSON.stringify(bundle,"",false,true)),panel)
	assert(not check.has("error"),str(check.get("error")))
	live.step()
	assert(Records.fingerprint(Records.restore(Records.store(live)))==Records.fingerprint(live))
	panel._fill(panel.defaults.merged({"collection":panel.collection}))
	assert(await _ready_map())
	assert(_select("map","分区试验"+tag))
	assert(await _ready_map(),panel.hint.text)
	assert(panel.sample.district_ids==graph.ids and panel.sample.near["区001"].has("区160"))
	editor.open()
	editor._legacy()
	assert(panel.relief_editor.visible and not editor.visible)
	panel.relief_editor._apply()
	assert(await _ready_map(),panel.hint.text)
	assert(not panel.relief and panel.sample.district_ids==original.district_ids)
	print("PARTITION UI PASS")
	quit()
