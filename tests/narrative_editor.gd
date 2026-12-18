extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Scene = preload("res://world.tscn")
const Library = preload("res://game/narrative/narrative_pack.gd")
const C = preload("res://game/history/chronicle.gd")


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(name+".png")
		assert(root.get_texture().get_image().save_png(path) == OK)


func _run():
	assert(not DirAccess.dir_exists_absolute(Library.DIR) or DirAccess.get_files_at(Library.DIR).is_empty())
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	WorldFixture.edit_world(screen.menu)
	var edit = screen.menu.editor
	edit._request("chong")
	edit._open_narrative()
	var d = edit.narrative_editor
	assert(d.section.item_count == 8 and d.SECTIONS.has("国史正文") and d.SECTIONS.has("年度战报"))
	await _shot("draft")
	assert(d.visible and not edit.changed() and "枫谷" in d.preview.text)
	for i in d.SECTIONS.size():
		d._section(i)
		for j in d.entries.item_count:
			d._pick(j)
			d._edited()
	assert(d.draft == Library.preset("chong"))
	d._section(4)
	d._pick(d.group.keys().find("growth_after_claim"))
	d.field.text = "〔1.01〕伪造"
	d._edited()
	d.confirmed.emit()
	assert(d.visible and not Library.installed())
	d.field.text = "触到{region}，又添一处伤痕。"
	d._edited()
	d._preview()
	assert("触到枫谷" in d.preview.text)
	await _shot("proof")
	d.file_action = "write"
	d._file("user://sample.json")
	var before = d.draft.duplicate(true)
	d.source.select(1)
	d._blend()
	assert(d.draft != before)
	d._undo()
	assert(d.draft == before)
	d._reset()
	d.file_action = "mix"
	d._file("user://sample.json")
	d.file_action = "read"
	d._file("user://sample.json")
	assert(d.draft == before)
	d.confirmed.emit()
	assert(not d.visible and not edit.changed())
	assert("触到枫谷" in C.report(d.sample,"chong",1))
	edit._open_narrative()
	assert(d.draft == before)
	d._section(6)
	d._pick(d.group.keys().find("surpass"))
	d.year.value = 30
	assert("枫谷的创口" in d.preview.text)
	await _shot("recall")
	d._reset()
	d.confirmed.emit()
	assert(not Library.installed() and not edit.changed())
	assert("触到枫谷" not in C.report(d.sample,"chong",1))
	print("NARRATIVE EDITOR PASS")
	quit()
