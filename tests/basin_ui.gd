extends "res://tests/basin_world.gd"
const Scene = preload("res://world.tscn")
const Views = preload("res://map/view_library.gd")


func _initialize():
	call_deferred("_run")


func _shot(title):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+title+".png")==OK)


func _run():
	var w = make_world()
	for year in 8: w.step()
	var stamp = Records.fingerprint(w)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen.terrain_tools.apply_view(Views.presets()["自然景观"])
	screen._scrub(1)
	await _shot("basin-natural")
	var water = screen.map.chart.ground.terrain_texture.get_image()
	assert(water.get_pixel(w.geography.index[A],0).a>0.95)
	var hidden = Views.presets()["自然景观"]
	hidden.visibility = {"pools":0}
	screen.terrain_tools.apply_view(hidden)
	assert(screen.map.chart.shader.get_shader_parameter("pool_opacity")==0)
	assert(Records.fingerprint(w)==stamp)
	screen.terrain_tools.apply_view(Views.presets()["洼地水深"])
	screen._pick(A)
	var panel = screen.game_view.region
	panel.open(true)
	assert("积水断路" in panel.details.get_parsed_text())
	await _shot("wet")
	var v = Views.presets()["洼地水深"]
	v.rows = [Views.Metrics.preset("species/human/incoming")]
	screen.terrain_tools.apply_view(v)
	screen.map.zoom_at(screen.map.size/2,1.35)
	assert(screen.map.chart.ground.columns["species/human/incoming"][B]>0)
	await _shot("move")
	screen._scrub(-1)
	screen.terrain_tools.apply_view(Views.presets()["洼地水深"])
	assert(screen.map.chart.ground.columns.depth[A]==0)
	await _shot("dry")
	assert(Records.fingerprint(w)==stamp)
	print("BASIN UI PASS")
	quit()
