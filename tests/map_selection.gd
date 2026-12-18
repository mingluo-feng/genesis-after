extends "res://tests/workshop.gd"


func _move(pos):
	var motion = InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion,true)


func _click(pos):
	_move(pos)
	for down in [true,false]:
		var button = InputEventMouseButton.new()
		button.position = pos
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		root.push_input(button,true)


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
	assert(await _ready_map(),panel.hint.text)
	var tiles = panel.tile_editor
	var chart = panel.preview.chart
	var map = panel.sample
	var draft = panel.frozen_draft()
	await _shot("map-pick")
	assert(chart.show_districts)
	var center = chart.size*.5
	var id = chart.at(center)
	assert(id)
	var t = map.regions[id].name
	_click(chart.global_position+center)
	assert(tiles.region==t and chart.selected==id)
	var adjacent = center+Vector2(120,40)
	_move(chart.global_position+adjacent)
	assert(chart.hovered_district==chart.at(adjacent) and chart.selected==id)
	await _shot("map-hover")
	_click(tiles.search.get_global_rect().get_center())
	assert(tiles.results.item_count==map.index.size() and tiles.dropdown.visible)
	tiles.search.text = "没有这个地名"
	tiles.search.text_changed.emit(tiles.search.text)
	assert(not tiles.results.item_count and tiles.region==t)
	tiles.search.text = "水域"
	tiles.search.text_changed.emit(tiles.search.text)
	assert(tiles.results.item_count>1)
	var water = tiles.results.get_item_metadata(0)
	assert(map.land[water]=="水域")
	await _shot("map-find")
	_click(tiles.results.global_position+tiles.results.get_item_rect(0).get_center())
	assert(tiles.region==water and chart.selected==map.index[water] and chart.zoom>2)
	assert(not tiles.dropdown.visible and not chart.hovered_district)
	await _shot("map-locate")
	_click(tiles.clear_selection.get_global_rect().get_center())
	assert(not tiles.region and not chart.selected)
	_click(tiles.search.get_global_rect().get_center())
	tiles.search.text = map.place_name(t)
	tiles.search.text_changed.emit(tiles.search.text)
	tiles.search.text_submitted.emit(tiles.search.text)
	assert(tiles.region==t)
	assert(panel.frozen_draft()==draft)
	tiles.generate_button.pressed.emit()
	var gen = tiles.generator
	var forest = tiles.Types.identity("森林地块")
	gen.search.text = "森林"
	gen.search.text_changed.emit(gen.search.text)
	await _shot("map-filter")
	_click(gen.options[forest].pick.get_global_rect().get_center())
	assert(gen.selected==forest and gen.draft().choices.has(forest))
	assert(gen.draft().choices.has(gen.Generator.NATURAL))
	gen._check(false)
	assert(gen.draft().choices.keys()==[gen.Generator.NATURAL])
	gen._check(true)
	gen.search.clear()
	gen.search.text_changed.emit("")
	gen.checked_only.button_pressed = true
	await _shot("map-types")
	assert(not gen.options[tiles.Types.identity("山地地块")].pick.is_visible_in_tree())
	gen.method.select(2)
	gen.method.item_selected.emit(2)
	assert(not gen.draft().choices.has(gen.Generator.NATURAL) and gen.draft().choices.has(forest))
	gen.hide()
	assert(panel.frozen_draft()==draft)
	tiles.borders.button_pressed = false
	assert(not chart.show_districts)
	tiles.borders.button_pressed = true
	panel._tab(0)
	assert(not chart.show_districts and not chart.hovered_district and not chart.selected)
	print("MAP SELECTION PASS")
	quit()
