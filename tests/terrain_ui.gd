extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(_tile_index(studio,studio.Types.examples()[3].name))
	studio.impact_tab.pressed.emit()
	assert(studio.impacts.visible and studio._test(),studio.report.text)
	assert(studio.draft()==Types.island_example())
	await _shot("world-effects")
	studio.impacts.add()
	var opt = studio.impacts.rows.back()
	opt.op.select(Types.Impacts.ACTIONS.find("增加属性"))
	opt.op.item_selected.emit(opt.op.selected)
	assert(studio._test() and studio.draft().impacts.back().field=="浮力")
	var field = studio.fields[0].key
	field.text = "活性"
	field.text_changed.emit(field.text)
	assert(studio.draft().impacts[0].when=="活性" and studio.draft().impacts.back().field=="活性")
	assert(studio._test())
	studio._load(_tile_index(studio,studio.Types.examples()[3].name))
	studio.title.text = "浮岛"+tag.right(4)
	var d = studio.draft()
	studio.save_button.pressed.emit()
	assert(not studio.visible,studio.notice.text)
	_use_saved_tile(d)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var gen = panel.tile_editor.generator
	assert(gen.templates[d.id].impacts==JSON.parse_string(JSON.stringify(d.impacts)))
	gen.scope.select(2)
	gen.scope.item_selected.emit(2)
	gen._check(false)
	gen.options[d.id].check.button_pressed = true
	gen.options[gen.Generator.NATURAL].check.button_pressed = true
	gen.options[d.id].weight.value = 12
	gen.options[gen.Generator.NATURAL].weight.value = 70
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	var base = panel.sample
	var sites = base.frozen.biomes.sites
	var t = sites.find_key(d.id)
	var w = panel.prepare_world(panel.frozen_draft())
	assert(w and w.terrain_cycle)
	screen._install(w)
	screen.terrain_tools.set_view(false,55)
	var chart = screen.map.chart
	await _shot("world-initial")
	for year in 3:
		w.step()
		assert(not w.history.back().tile_laws.error)
	screen.latest.pressed.emit()
	assert(chart.world==w.geography)
	var stamp = Records.fingerprint(w)
	await _shot("world-raised")
	screen._open_laws()
	await process_frame
	var edges = {}
	for edge in screen.law_viewer.pack.links: edges[JSON.stringify([edge.name,edge.from,edge.to])] = true
	assert(edges.has_all(w.history.back().tile_laws.links.keys()))
	screen.law_viewer.go_back()
	assert(Types.inspect(w,w.history[0],t).surface=="水域" and w.land[t]!="水域")
	screen._scrub(2)
	assert(chart.world.closed.has(t) and chart.world.routes[t].is_empty())
	await _shot("world-closed")
	var end = chart.world.elevation
	for mode in [1,2,0]:
		var box = screen.game_view.ground_mode
		box.select(mode)
		box.item_selected.emit(mode)
		assert(chart.world.elevation==(base.elevation if mode==1 else end))
	screen._pick(t)
	if not screen.game_view.region.details.visible: screen.game_view.region.button.pressed.emit()
	assert("地块演化" in screen.game_view.region.details.get_parsed_text())
	screen._scrub(0)
	assert(chart.world.elevation==base.elevation)
	screen.latest.pressed.emit()
	assert(chart.world==w.geography and Records.fingerprint(w)==stamp)
	print("TERRAIN UI PASS")
	quit()
