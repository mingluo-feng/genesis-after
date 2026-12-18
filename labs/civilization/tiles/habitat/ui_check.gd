extends SceneTree
const Scene = preload("res://world.tscn")
var folder


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK)


func _run():
	var args = OS.get_cmdline_user_args()
	folder = args[0] if args.size() else "user://"
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var setup = screen.menu.settings
	setup.open()
	preload("res://tests/roster.gd").select_settled(setup)
	setup._tab(2)
	var started = Time.get_ticks_msec()
	while setup.watch.disabled:
		await process_frame
		if Time.get_ticks_msec()-started>25000:
			await _shot("blocked")
			push_error("World generation timed out: "+setup.hint.text)
			quit(1)
			return
	assert(setup._draft().has("habitat") and setup._draft().has("entities"))
	setup.entity_button.pressed.emit()
	setup.entity_editor.enabled.button_pressed = false
	setup.entity_editor._apply()
	setup.habitat_button.pressed.emit()
	setup.habitat_editor.enabled.button_pressed = false
	setup.habitat_editor._apply()
	assert(not setup._draft().has("habitat") and not setup._draft().has("entities"))
	await _shot("options")
	setup.habitat_button.pressed.emit()
	var editor = setup.habitat_editor
	editor.enabled.button_pressed = true
	await _shot("editor")
	var good = editor.code.text
	editor.code.text = "{}"
	editor._apply()
	assert(editor.visible and not setup._draft().has("habitat"))
	editor.code.text = good
	editor._apply()
	assert(setup._draft().has("habitat"))
	var w = setup.new_world()
	assert(w.habitat and not w.surface_cycle.entities)
	for i in 3: w.step()
	screen._install(w)
	var panel = screen.game_view.region
	screen._pick(w.capital_site(w.order[0]))
	panel.open(true)
	await _shot("land")
	assert("可用氧" in panel.details.get_parsed_text())
	var ocean = w.land.keys().filter(func(t):return w.land[t]=="水域")[0]
	screen._pick(ocean)
	panel.open(true)
	await _shot("sea")
	assert("溶氧" in panel.details.get_parsed_text())
	screen._scrub(0)
	screen._pick(ocean)
	panel.open(true)
	await _shot("start")
	assert("预计指数" in panel.details.get_parsed_text())
	print("HABITAT UI PASS profiles / invalid / land / sea / history")
	quit()
