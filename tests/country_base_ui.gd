extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Scene = preload("res://world.tscn")
const Packs = preload("res://simulation/countries/civilizations.gd")


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(name+".png"))==OK)


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	var source = menu.originals.keys().front()
	var country = menu.races[source].duplicate(true)
	WorldFixture.edit_legacy_entities(menu)
	var editor = menu.editor
	editor._request("originium")
	editor._edit_base(2)
	var entity = editor.base_editor
	assert("源石晶簇" in entity.guide.text and "最后的净土" in entity.guide.text)
	assert(entity.draft["规律"]["建立接触"]["特性"]=="源石感染")
	assert("免疫　人类" in entity.guide.text and "无实体种族" not in entity.guide.text)
	await _shot("country-base-entity")
	entity.cancel()
	editor._request(source)
	editor._tab(editor.Step.STATS)
	await _shot("country-base-stats")
	editor.base_buttons[0].pressed.emit()
	var b = editor.base_editor
	assert(b.visible and b.draft["特性"]["港口百业"])
	assert(b.draft["属性"].has_all(Packs.Base.Core.FIELDS))
	b._select("人口")
	assert("开局 300 人" in b.guide.text)
	await _shot("country-core")
	b.form.get_child(4).pressed.emit()
	assert(b.draft["规律"][b.selected]["目标"]=="人口")
	b._trial()
	assert("300 → 301" in b.guide.text)
	b._remove()
	b._switch(0)
	b._select("科技")
	var stat = b.form.get_child(2)
	stat.text_changed.emit("11")
	b._apply()
	assert(b.visible and editor.stats.tech.value==country.stats.tech)
	stat.text = "6"
	stat.text_changed.emit("6")
	b._remove()
	assert(b.draft["属性"].has("科技"))
	b._open_rule("港口百业")
	await _shot("country-base-builtin")
	b._load(Packs.Base.blank())
	b.sources.select(b.sources.item_count-1)
	b.sources.item_selected.emit(b.sources.selected)
	for i in b.library.item_count:
		if b.library.get_item_text(i)=="议席典礼": b.library.select(i)
	b._copy_template()
	assert(b.draft["规律"]["议席典礼"]["国技"]=="rite" and b.draft["特性"]["议席典礼"])
	b.sources.select(0)
	b.sources.item_selected.emit(0)
	b._load(Packs.Base.blank())
	b.library.select(2)
	b._copy_template()
	assert(b.draft["属性"].has("水利") and b.draft["规律"].size()==1)
	b._load(Packs.Base.blank())
	b.library.select(0)
	b._copy_template()
	b._switch(2)
	b._select("灌溉增产")
	b._trial()
	assert("第 10 年" in b.guide.text)
	await _shot("country-base-rules")
	b.example_inputs.select(2)
	b._trial()
	assert("存粮 150" in b.guide.text)
	b._switch(0)
	b._select("水利")
	b._remove()
	assert(b.draft["属性"].has("水利"))
	var name_field = b.form.get_child(1)
	name_field.grab_focus()
	name_field.text = "渠道"
	name_field.release_focus()
	name_field.grab_focus()
	name_field.text = "河渠"
	name_field.release_focus()
	assert(b.draft["规律"]["灌溉增产"]["公式"]=="2*A.河渠")
	b._switch(1)
	b._linked_rule()
	var key = b.selected
	assert(b.draft["规律"][key]["特性"]=="兴修水利")
	b.draft["规律"][key]["公式"] = "A.不存在"
	b._apply()
	assert(b.visible and editor.country_base==country.country_base)
	b._remove()
	b._apply()
	assert(not b.visible and editor.changed())
	assert(editor.stats.tech.value==6 and editor._pack().stats.tech==6)
	editor._tab(editor.Step.POLICY)
	await _shot("country-base-policy")
	editor.base_buttons[1].pressed.emit()
	b._add(false)
	editor.leave()
	assert(editor.discard.visible)
	editor.discard.confirmed.emit()
	editor.discard.hide()
	assert(not b.visible and editor.country_base["规律"].size()==2)
	var id = editor.draft_id
	editor._tab(editor.Step.REVIEW)
	editor._save()
	var loaded = WorldFixture.saved(menu)
	assert(loaded.has(id) and loaded[id].country_base["属性"].has("河渠"))
	assert(loaded[id].stats.tech==6)
	editor._request(id)
	assert(not editor.changed())
	editor._edit_base(0)
	assert(b.draft["属性"].has("河渠"))
	b.cancel()
	editor.leave()
	menu.back()
	menu.get_meta("test_world").bundled = {id:loaded[id]}
	WorldFixture.open_library_copy(menu)
	var settings = menu.settings
	settings.checks[id].button_pressed = true
	for i in 600:
		if not settings.watch.disabled: break
		await process_frame
	var package = preload("res://game/world/world_package.gd")
	var path = "user://country-base.world"
	assert(package.export_world(path,settings)=="")
	var opened = package.read(path,settings)
	assert(opened.has("data"),str(opened.get("error")))
	assert(opened.data.bundled[id].country_base==loaded[id].country_base)
	var w = settings.prepare_world(settings.frozen_draft())
	assert(w and w.country_plans.has(id))
	settings.cancel()
	w.step()
	screen._install(w)
	await process_frame
	var panel = screen.game_view.region
	panel.open(true)
	await _shot("country-base-world")
	assert("河渠" in screen.cards[id][0].tooltip_text)
	assert("灌溉增产" in panel.details.get_parsed_text())
	print("COUNTRY BASE UI PASS")
	quit()
