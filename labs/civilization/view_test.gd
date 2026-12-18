extends SceneTree
const Scene = preload("res://world.tscn")

func _initialize():
	call_deferred("_run")

func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(name+".png")) == OK)

func _run():
	var lab = Scene.instantiate()
	root.add_child(lab)
	await _shot("lab")
	assert(lab.census.world.total == 1800 and lab.seals.size()==5)
	lab.fresh.pressed.emit()
	lab.mode.select(1)
	lab.variant.select(1)
	await _shot("setup")
	lab._new_game()
	lab.cells["6-4"].pressed.emit()
	lab.decade.pressed.emit()
	for i in 14:
		await process_frame
	assert(lab.state.year == 11)
	lab.layer.select(2)
	lab.layer.item_selected.emit(2)
	await _shot("year10")
	var save = JSON.stringify(lab.state)
	lab.fresh.pressed.emit()
	lab._cancel_setup()
	assert(lab.visible and not lab.setup.visible)
	lab._ask_quit()
	assert(lab.quit_dialog.visible)
	lab.quit_dialog.hide()
	lab.cells["1-0"].pressed.emit()
	assert(JSON.stringify(lab.state)==save)
	print("LAB UI PASS")
	quit()
