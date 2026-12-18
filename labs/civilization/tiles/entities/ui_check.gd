extends SceneTree
const Scene = preload("res://world.tscn")
var folder


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(folder.path_join(label+".png")) == OK)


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
	while setup.watch.disabled: await process_frame
	await _shot("settings")
	setup.entity_button.pressed.emit()
	var editor = setup.entity_editor
	editor.enabled.button_pressed = true
	editor.toggle.pressed.emit()
	assert(not editor.draft.definitions[0].enabled)
	editor.toggle.pressed.emit()
	editor.code.text = editor.code.text.replace('"id": "field"','"id": "orchard"')
	assert(editor._commit() and editor.draft.definitions[5].when.requires == ["orchard"])
	editor.edit(editor.Catalog.defaults())
	await _shot("editor")
	editor._copy()
	editor.code.text = editor.code.text.replace("农田 副本","测试田")
	assert(editor._commit() and editor.draft.definitions.back().name == "测试田")
	editor._file(true)
	assert(editor.files.visible and editor.writing)
	editor.files.hide()
	var path = folder.path_join("export.json")
	editor._path(path)
	editor._remove()
	assert(editor.draft.definitions.size() == 7)
	editor._file(false)
	assert(editor.files.visible and not editor.writing)
	editor.files.hide()
	editor._path(path)
	assert(editor.draft.definitions.size() == 8)
	editor._apply()
	assert(setup._draft().entities.definitions.size() == 8)
	setup.entity_button.pressed.emit()
	editor.code.text = "{}"
	editor._apply()
	assert(editor.visible and setup.entity_pack.definitions.size() == 8)
	editor.hide()
	var w = setup.new_world()
	assert(w != null and w.world_setup.entities.definitions.size() == 8)
	for i in 4:
		w.step()
		assert(w.surface_cycle.state.year == i+2 and w.history.back().entities.year == i+1)
	screen._install(w)
	var site = w.capital_site(w.order[0])
	screen._pick(site)
	var panel = screen.game_view.region
	panel.open(true)
	await _shot("detail")
	assert("地块实体" in panel.details.get_parsed_text())
	print("ENTITY UI PASS draft / copy / export / import / invalid / new game / detail")
	quit()
