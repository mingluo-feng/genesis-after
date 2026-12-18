extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Scene = preload("res://world.tscn")


func _initialize():
	call_deferred("_run")


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	WorldFixture.edit_legacy_entities(menu)
	var editor = menu.editor
	editor._request("originium")
	editor._tab(editor.Step.POLICY)
	editor.trait_button.pressed.emit()
	var setup = editor.trait_editor
	var before = editor._pack().entity_rules.duplicate(true)
	setup.edit_base()
	var b = setup.base_editor
	assert(b.visible and b.draft==before.entity_base)
	b._switch("规律","转化后留下")
	b._trial()
	assert("第 40 天" in b.guide.text and "转化 6 人" in b.guide.text)
	b._trial(3650)
	assert("第 10 年" in b.guide.text and "转化 6 人" in b.guide.text,b.guide.text)
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("user://entity-base.png")==OK)
	b._switch("属性")
	b._add(false)
	var entry = b.form.get_child(1)
	entry.grab_focus()
	entry.text = "储光"
	entry.release_focus()
	assert(b.draft["属性"].has("储光"))
	b._switch("特性")
	b._add(false)
	b._switch("规律")
	b._add(false)
	var law = b.draft["规律"][b.selected]
	law["特性"] = "新特性"
	law["公式"] = "A.不存在"
	b._apply()
	assert(b.visible and editor._pack().entity_rules==before)
	law["公式"] = "1"
	b._trial()
	assert("储光　40" in b.guide.text)
	b.file.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	b._transfer("user://sample.json")
	var draft = JSON.parse_string(JSON.stringify(b.draft))
	b.file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	var bad = FileAccess.open("user://bad.json",FileAccess.WRITE)
	bad.store_string("{}")
	bad.close()
	b._transfer("user://bad.json")
	assert(JSON.parse_string(JSON.stringify(b.draft))==draft and "版本" in b.status.text)
	b._load(b.Base.blank())
	b._transfer("user://sample.json")
	assert(b.draft==draft)
	b._apply()
	assert(not b.visible and setup.visible and editor._pack().entity_rules==before)
	setup.apply()
	assert(editor._pack().entity_rules.entity_base==draft)
	editor._tab(editor.Step.REVIEW)
	var id = editor.draft_id
	editor._save()
	var restored = WorldFixture.saved(menu)
	assert(restored[id].entity_rules.entity_base==draft)
	assert(not restored.frost.entity_rules.entity_base["属性"].has("储光"))
	editor._request("tuomatou")
	editor._tab(editor.Step.POLICY)
	editor.trait_button.pressed.emit()
	setup._reuse()
	assert(setup.form.entity_warning.visible)
	setup.form.entity_warning.hide()
	setup.form.entity_warning.confirmed.emit()
	assert(not setup.form.fields.landless.button_pressed and not setup.form.fields.population.button_pressed)
	setup.edit_base()
	assert(b.visible and b.draft["属性"].has("余辉") and "余辉" in b.guide.text)
	b.cancel()
	setup.apply()
	assert(editor._pack().entity_rules.entity_base["特性"]["蓄光"])
	print("ENTITY BASE UI PASS")
	quit()
