extends "res://tests/workshop.gd"
## 用正式视图选择器逐一打开随附组合，核对来源、有效区、存档与跨世界清理。
const L = preload("res://game/world/workshop_library.gd")
const W = preload("res://game/world/works.gd")
const Views = preload("res://map/view_library.gd")

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	var args = OS.get_cmdline_user_args()
	if "--player" in args:
		var row = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--player")+1]))
		assert(not L.Openings.unpack(row.data))
		assert(not panel.presets.world_problem(row.data) and not W.check_targets(row.data,panel))
		assert(row.data.local_views.view.size()==4)
		print("PLAYER PASS")
	var worlds = L.list_entries("world")
	var previous = []
	var total = 0
	for title in ["无名之地","月影之森","熔火原野","云海洞天","铜海机境"]:
		print("OPEN ",title)
		var plan = worlds[title]
		var library = plan.local_views
		assert(Views.valid_local(library) and library.view.size()==3)
		assert(not W.check_targets(plan,panel))
		panel.open("edit",panel.presets.world_plan(plan))
		assert(await _ready_map(),panel.hint.text)
		if title=="无名之地":
			preload("res://tests/roster.gd").select_settled(panel)
			panel.checks.originium.button_pressed = true
			panel._refresh()
		var draft = panel.frozen_draft()
		var world = panel.prepare_world(draft)
		assert(world,panel.hint.text)
		world.creation = preload("res://game/world/world_package.gd").snapshot(panel,draft,world.journal.world)
		panel._open_section(3)
		panel.layers.apply_view(library.view.values()[1])
		await _shot(title+"-制图")
		panel.cancel()
		world.step()
		screen._install(world)
		var tools = screen.terrain_tools
		tools.restore_plan(world.creation.data)
		var stamp = Records.fingerprint(world)
		for name in previous: assert(not tools.entries.has(name))
		previous = library.view.keys()
		var original = tools.snapshot()
		var atlas = screen.map
		var chart = atlas.chart
		var ids = chart.district_ids.duplicate()
		var frame = atlas.frame.duplicate(true)
		for name in library.view:
			var index = tools.entries.keys().find(name)
			assert(index>=0,name)
			tools.picker.select(index)
			tools.picker.item_selected.emit(index)
			var view = library.view[name]
			assert(Views.signature(tools.snapshot())==Views.signature(view),name)
			assert(chart.reality.overlays.size()==view.draws.size())
			for layer in chart.reality.overlays:
				assert(layer.active and Array(layer.field.surface).max()>0 and Array(layer.field.surface).min()==0,name)
			for metric in view.rows:
				var numbers = chart.ground.columns.get(metric.source,{}).values()
				print(name," ",metric.source," ",numbers.size()," max ",numbers.max())
				assert(numbers and numbers.max()!=null,name)
				assert(numbers.max()>0,name)
			if view.rows:
				tools.edit_view()
				var editor = tools.editor
				editor.tabs[1].pressed.emit()
				assert("当前范围" in editor.note.text,editor.note.text)
				editor.apply.pressed.emit()
			assert(chart.district_ids==ids)
			await _shot(title+"-"+name)
			total+=1
		tools.apply_view(original)
		assert(not chart.reality.overlays and atlas.frame==frame)
		assert(Records.fingerprint(world)==stamp)
		assert(world.creation.data.local_views==library)
		screen.game_view.hide()
		menu.open()
	print("WORLD TOPICS PASS ",total)
	quit()
