extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Scene = preload("res://world.tscn")


func _initialize():
	_run.call_deferred()


func _shot(title):
	for i in 3: await process_frame
	var args = OS.get_cmdline_user_args()
	if DisplayServer.get_name()=="headless" or "--capture" not in args: return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(title+".png"))==OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	WorldFixture.edit_legacy_entities(menu)
	var editor = menu.editor
	editor._request(menu.originals.keys().front())
	editor._tab(editor.Step.POLICY)
	await _shot("policy")
	editor.feedback_button.pressed.emit()
	var box = editor.feedback_editor
	assert(box.visible and not box.draft)
	box._add(false)
	box._add(true)
	box._operation(2)
	await _shot("transfer")
	box._apply()
	assert(editor._pack().feedback.size()==2)
	editor._edit_feedback()
	box._remove()
	box.fields.amount.text_changed.emit("1 /")
	box._apply()
	assert(box.visible and editor._pack().feedback.size()==2)
	editor.leave()
	assert(not box.visible and editor.feedback.size()==2)
	editor._tab(editor.Step.SPECIES)
	editor._open_species(true)
	var species = editor.species_editor
	await _shot("profile")
	species.feedback_button.pressed.emit()
	box._add(false)
	await _shot("species")
	box._apply()
	assert(species.draft_profile().feedback[0].name=="森林共生")
	editor._close_species()
	editor._switch("originium")
	editor._tab(editor.Step.POLICY)
	editor.trait_editor.open()
	await _shot("entity")
	editor.trait_editor.edit_feedback()
	assert(box.visible and box.kind=="实体")
	box._add(false)
	box._apply()
	editor.trait_editor.apply()
	var rules = editor._pack().entity_rules
	assert(rules.feedback[0].name=="初始扬尘" and rules.feedback.back().name=="沉积侵蚀")
	assert(rules.deposit.surface==menu.Packs.with_entities().originium.entity_rules.deposit.surface)
	var w = preload("res://simulation/core/simulation.gd").new()
	var cid = w.order[0]
	w.races[cid] = w.races[cid].duplicate(true)
	w.races[cid].feedback = species.feedback.duplicate(true)
	w.races[cid].feedback[0].amount = "1"
	w.races[cid].feedback[0].condition = "1"
	w.start("林歌")
	w.step()
	var home = w.capital_site(cid)
	screen._install(w)
	screen.latest.pressed.emit()
	screen._pick(home)
	var region = screen.game_view.region
	if not region.details.visible: region.button.pressed.emit()
	assert("森林共生" in region.details.get_parsed_text())
	var lines = region.details.get_parsed_text().split("\n")
	assert("地块影响" in lines)
	await process_frame
	region.details.scroll_to_paragraph(lines.find("地块影响"))
	await _shot("district")
	print("TILE FEEDBACK UI PASS")
	quit()
