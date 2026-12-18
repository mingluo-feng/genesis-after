extends "res://tests/plant_world.gd"
const Scene = preload("res://world.tscn")
const Metrics = preload("res://map/map_metrics.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+label+".png")==OK)


func _run():
	var w = make_world()
	w.step()
	var stamp = Records.fingerprint(w)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._pick(A)
	var panel = screen.game_view.region
	panel.open(true)
	assert("开局模板" in panel.details.get_parsed_text() and "制成 3 份" in panel.details.get_parsed_text())
	await _shot("forest")
	screen._scrub(0)
	assert(not panel.logging_button.visible)
	assert("制成 3 份" not in panel.details.get_parsed_text())
	screen._scrub(-1)
	assert(Records.fingerprint(w)==stamp)
	panel.logging_button.pressed.emit()
	assert(w.surface_cycle.logging_bans.has(A))
	screen._step()
	assert(w.history.back().surface[A].logging.banned)
	screen.map.zoom_at(screen.map.size/2,2.1)
	screen.map.center(B)
	screen._pick(B)
	panel.open(true)
	await _shot("grass")
	print("PLANT UI PASS")
	quit()
