extends "res://tests/workshop.gd"

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(_tile_index(studio,studio.Types.examples()[2].name))
	studio.drawing_tab.pressed.emit()
	var page = studio.drawing.terrain
	var first = studio.draft()
	assert(page.is_visible_in_tree())
	for name in page.presets:
		page.presets[name].pressed.emit()
		studio.drawing.refresh()
		assert(not studio.Types.problem(studio.draft()))
	page.presets["森林"].pressed.emit()
	studio.drawing.refresh()
	await _shot("forest")
	var count = page.baker.builds
	page.visual.material.colors[0]="ff0000"
	studio.drawing.refresh()
	assert(page.baker.builds==count)
	assert(studio.draft().drawing.visual.material.pattern=="林冠")
	page.presets["深海"].pressed.emit()
	page._more()
	var stroke = page.form.get_child(-1)
	var amounts = stroke.find_children("*","SpinBox",true,false)
	amounts[0].value = 0
	amounts[1].value = 0
	amounts[2].value = 4
	var swatch = stroke.find_children("*","ColorPickerButton",true,false)[0]
	swatch.color = Color("ffa800")
	swatch.color_changed.emit(swatch.color)
	studio.drawing.refresh()
	var coat = studio.draft().drawing.visual.material
	assert(coat.waves==0 and coat.froth==0 and coat.line_depth==4 and coat.glint=="ffa800")
	assert(page.baker.table.get_pixel(2,6).a==0 and page.baker.table.get_pixel(2,7).a==0)
	assert(page.baker.table.get_pixel(2,8).r==4)
	await _shot("sea")
	var copy = studio.draft()
	assert(copy.params==first.params and copy.rules==first.rules)
	assert(not studio.Types.problem(copy))
	var bad = copy.duplicate(true)
	bad.drawing.erase("visual")
	assert(studio.Types.problem(bad))
	page.restore()
	assert(studio.draft()==first)
	studio.drawing.load_settings(copy.drawing)
	assert(studio.draft()==copy)
	studio.drawing.basic_tab.pressed.emit()
	assert(studio.draft()==copy and studio.texture_bar.visible)
	studio.title.text = "材质测试"+tag.right(4)
	var tile = studio.draft()
	studio.save_button.pressed.emit()
	var loaded = preload("res://game/world/workshop_library.gd").list_entries("tile")[tile.name]
	assert(loaded.drawing.visual==tile.drawing.visual)
	print("MATERIAL EDITOR PASS")
	quit()
