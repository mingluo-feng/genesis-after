extends "res://tests/workshop.gd"
const Scenario = preload("res://labs/civilization/originium/scenario.gd")
const Behavior = Scenario.Trial.Behavior


func _run():
	# 同地投放两种实体。流萤随风迁移，霜花不动，活动与遗留物都应隔离。
	var base = Scenario.world()
	var t = base.capital_site("tuomatou")
	var setup = base.world_setup.duplicate(true)
	var frost = Behavior.examples().filter(func(e): return e.country.id=="frost").front()
	var fire = frost.duplicate(true)
	var sample = Behavior.fireflies()
	fire.country.id = "fire"
	fire.country.name = "萤谷"
	fire.country.traits[0] = sample.activity
	for key in ["birth","deposit","entity_base"]: fire[key] = sample[key]
	assert(not Behavior.problem(fire),str(Behavior.problem(fire)))
	setup.entity_countries = [{"rules":fire,"place":t,"units":1},{"rules":frost,"place":t,"units":1}]
	var w = Scenario.Sim.new(false)
	assert(w.set_world(setup) and w.configure_templates(w.catalog.initial))
	w.start(base.master)
	w.step()
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	var hud = screen.game_view
	var chart = screen.map.chart
	var layer = chart.entity_layer
	var tools = screen.terrain_tools
	var previous = tools.snapshot()
	var subject = chart.subject_layer
	var picker = hud.subject_picker
	var stamp = Records.fingerprint(w)
	assert(hud.rail.get_children().all(func(button):return button.text!="实体"))
	hud.layers_button.pressed.emit()
	var views = screen.terrain_tools
	var distribution = views.entries.keys().find("实体分布")
	assert(distribution>=0 and views.picker.is_visible_in_tree())
	views.picker.select(distribution)
	views.picker.item_selected.emit(distribution)
	hud.close()
	assert(hud.subject_panel.visible and picker.types.item_count==2 and not hud.roster.visible)
	assert(not layer.visible and not chart.shader.get_shader_parameter("show_tiles") and not chart.shader.get_shader_parameter("use_features"))
	assert(subject.target=="country/fire" and not subject.edges)
	picker.buttons.activity.pressed.emit()
	var report = w.journal.entity_pages[1].fire[0].evidence.inputs.entities[0]
	assert(subject.edges and subject.route_count==report.routes.size())
	assert(not chart.ground.columns and not chart.wonder_layer.visible)
	await _shot("entity-routes")
	var combined = tools.snapshot()
	combined.rows = [tools.Views.Metrics.preset("species/human/count")]
	assert(tools.Views.valid(combined))
	var start = Time.get_ticks_usec()
	tools.apply_view(combined)
	await _shot("entity-species")
	print("切换及绘制微秒 ",Time.get_ticks_usec()-start)
	assert(subject.edges and chart.ground.columns["species/human/count"])
	assert(hud.metric_key.visible and hud.metric_key.position.y>=hud.subject_panel.position.y+hud.subject_panel.size.y)
	assert(Records.fingerprint(w)==stamp)
	combined.rows = []
	tools.apply_view(combined)
	var busiest = ""
	for place in subject.marks:
		var center = chart.world.regions[chart.world.index[place]].center
		if center.distance_to(chart.SPAN*.5)>chart.SPAN.y*.24: continue
		if not busiest or subject.marks[place].visits>subject.marks[busiest].visits: busiest = place
	assert(busiest)
	var spot = chart.world.regions[chart.world.index[busiest]].center
	assert(chart.at(chart.root_map.position+spot*chart.root_map.scale)==chart.world.index[busiest])
	screen._pick(busiest)
	assert(subject.pinned==busiest and not hud.opened)
	await _shot("entity-local")
	screen._pick(busiest)
	assert(not subject.pinned)
	screen._scrub(0)
	assert(not subject.edges and subject.marks[t].count==1)
	screen.latest.pressed.emit()
	assert(subject.route_count==report.routes.size())
	picker.types.item_selected.emit(1)
	assert(subject.target=="country/frost")
	picker.buttons.deposits.pressed.emit()
	assert(subject.marks and not subject.edges)
	for site in subject.marks:
		assert(subject.marks[site].units==screen.frame.entity_countries[1].sites[site].units)
	await _shot("entity-theme")
	tools.edit_view()
	assert(tools.editor.subject_page.visible)
	assert(not tools.editor.save.is_visible_in_tree())
	assert(tools.save_local("view","霜花分布",tools.snapshot()))
	assert(tools.snapshot().subject=={"mode":"deposits","target":"country/frost"})
	tools.editor.subject_picker.types.item_selected.emit(0)
	tools.editor.cancel.pressed.emit()
	assert(subject.target=="country/frost")
	picker.leave.emit()
	assert(tools.snapshot()==previous and not subject.visible and layer.visible and hud.roster.visible)
	assert(Records.fingerprint(w)==stamp)
	print("ENTITY FOCUS PASS")
	quit()
