extends "res://tests/world_tiles.gd"
## 在隔离工坊核对真实世界地块的保存、重新生成及世界包往返。
func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	menu.open_workshop()
	var world = Library.list_entries("world")["无名之地"]
	panel.open("edit",panel.presets.world_plan(world))
	assert(await _ready_map())
	var sites = panel.sample.frozen.biomes.sites.duplicate(true)
	var ids = panel.sample.district_ids.duplicate()
	assert(sites.size()==211)
	panel.desk.buttons["真实视图"].pressed.emit()
	var editor = panel.real_editor
	await _shot("nameless-preview")
	editor._tab(2)
	await _shot("nameless-palette")
	editor._tab(0)
	editor.base.enabled = false
	editor._preview()
	assert(editor.chart.materials.bound)
	editor.base.enabled = true
	editor._preview()
	assert(not editor.chart.materials.bound)
	editor.flat_preview.button_pressed = true
	assert(editor.base.lighting and not editor.chart.shader.get_shader_parameter("lighting"))
	editor._close()
	panel.desk.buttons["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	var key = Types.Paint.Visual.PRESETS["森林"]
	_select_tile(studio,key)
	studio.drawing_tab.pressed.emit()
	var page = studio.drawing.terrain
	assert(page.visual.material.pattern=="林冠")
	await _shot("nameless-forest")
	page.visual.material.colors[0] = "11a055"
	studio.save_button.pressed.emit()
	assert(panel.world_tiles[key].drawing.visual.material.colors[0]=="11a055",studio.notice.text)
	menu.back()
	assert(await _ready_map())
	var plan = panel.frozen_draft()
	assert(plan.generator.types[key].drawing.visual.material.colors[0]=="11a055")
	assert(panel.sample.district_ids==ids and panel.sample.frozen.biomes.sites==sites)
	assert(Library.list_entries("world")["无名之地"].world_tiles[key].drawing.visual.material.colors[0]!="11a055")
	var file = "user://material-test.world"
	assert(not Package.export_world(file,panel))
	var result = Package.read(file,panel)
	assert(not result.has("error"),result.get("error",""))
	assert(result.data.world_tiles[key].drawing.visual.material.colors[0]=="11a055")
	print("MATERIAL WORLD PASS")
	quit()
