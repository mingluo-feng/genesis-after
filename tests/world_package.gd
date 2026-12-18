extends "res://tests/workshop.gd"
const Package = preload("res://game/world/world_package.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const PATH = "user://roundtrip.world"


func _run():
	if FileAccess.file_exists(Packs.ROSTER) or FileAccess.file_exists(PATH):
		push_error("请使用新的隔离用户目录运行世界包测试")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var installed_count = menu.worlds.worlds.size()
	menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	var ui = panel.transfer
	await _shot("world-export")
	ui.export_button.pressed.emit()
	assert(ui.picker.visible and ui.picker.current_file.ends_with(".world"))
	ui.picker.hide()
	ui.picker.file_selected.emit(PATH)
	assert("已导出" in panel.hint.text,panel.hint.text)
	var default_result = Package.read(PATH,panel)
	assert(default_result.has("data"),str(default_result.get("error")))
	assert(default_result.data.tile_laws.groups and default_result.data.auto_policy)
	assert(default_result.data.variant=="ruling")
	assert(not default_result.data.has("surface"))
	# 导入只接受当前地图字段，不隐式转换或丢弃旧数据。
	var prior = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	prior.data.surface = {}
	assert(Package.inspect(prior,panel).has("error"))
	# 同一国名分别装配混居和单族，封存时不从编号还原默认配比。
	var legacy = panel.frozen_draft()
	var explicit = panel.prepare_world(legacy)
	assert(explicit.nations.niciyuan.people.size()==2)
	var one = Packs.builtin("niciyuan")
	one.species = one.required_primary
	one.custom_species = one.species_profiles[one.species]
	one.erase("population_mix")
	one.erase("species_profiles")
	legacy.bundled.niciyuan = one
	assert(Packs.Residents.weights(one)=={one.species:10000})
	panel._fill(legacy)
	legacy = panel.frozen_draft()
	var reference = panel.prepare_world(legacy)
	var opening = reference.journal.world
	var package = Package.snapshot(panel,legacy,opening)
	var result = Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(result.has("data"),str(result.get("error")))
	panel.open("play",panel.presets.world_plan(result.data))
	assert(await _ready_map())
	var loaded = panel.prepare_world(panel.frozen_draft())
	assert(loaded.journal.world==opening and loaded.nations.niciyuan.people==reference.nations.niciyuan.people)
	assert(loaded.nations.niciyuan.people.values()==[300])
	assert(loaded.local_state.species[loaded.nations.niciyuan.people.keys()[0]].name==Packs.SPECIES.newt.name)
	panel._fill(panel.defaults.merged({"bundled":menu.defaults.duplicate(true)}))
	assert(panel.frozen_draft().variant=="ruling" and panel.watch.disabled and not panel._draft().roster)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var original = panel.prepare_world(panel.frozen_draft())
	assert(original,panel.hint.text)
	var old_slot = Records.store(original)
	var old = Records.read_slot(old_slot)
	assert(not old.has("creation"))
	screen.saved_collection.from_save(old)
	assert(not screen.saved_collection.export_button.visible)
	assert(not screen.saved_collection.entries.any(func(e):return e.kind=="rules"))
	assert(not screen.saved_collection.entries.any(func(e):return e.kind=="world"))
	screen.saved_collection.hide()
	var custom = Packs.builtin("tuomatou")
	custom.id = Packs.new_id()
	custom.name = "云岸国"
	for key in ["population_mix","species_profiles","required_primary"]: custom.erase(key)
	custom.custom_species = {"name":"汐族","description":"逐潮而居","traits":[]}
	custom.species = Packs.Species.key(custom.custom_species)
	var tile = Types.tidal_example()
	custom.artwork = {"crest":tile.image}
	menu.races = {custom.id:custom,"originium":Packs.with_entities().originium,"tuomatou":menu.originals.tuomatou}
	panel.cancel()
	menu.new_game.pressed.emit()
	assert(await _ready_map())
	var plan = panel.frozen_draft()
	plan.bundled = menu.races.duplicate(true)
	plan.key = "潮汐群岛"
	plan.erase("world_tiles") # 自定义旧地图使用原版潮滩，不继承示例的源石地块和奇观。
	plan.erase("wonders")
	plan.erase("relief") # 此样本换用旧版自然地图，不能沿用新世界分组分区。
	plan.regions = 60
	plan.stock.ore = 9
	plan.speed = 4
	plan.pause = 25
	plan.player = custom.id
	plan.roster = [custom.id,"originium"]
	plan.generator = {"version":1,"seed":1,"choices":{tile.id:panel.tile_editor.Generator.defaults(tile)},"types":{tile.id:tile}}
	plan.auto_policy = panel.Simulation.Automatic.defaults().duplicate(true)
	plan.auto_policy.stress = 68
	plan.resource_allocation = {"灵气":"absorption"}
	panel._fill(plan)
	assert(await _ready_map(),panel.hint.text)
	var t = panel.sample.frozen.locations.front()[0]
	plan.capitals = {custom.id:t}
	plan.origins = {"originium":t}
	plan.capital_map = panel.sample_spec
	plan.origin_map = panel.sample_spec
	plan.tile_laws = default_result.data.tile_laws
	plan.tile_laws.groups[1].enabled = false
	panel._fill(plan)
	assert(await _ready_map(),panel.hint.text)
	var control = panel.prepare_world(panel.frozen_draft())
	assert(control)
	var editor = panel.profile
	editor.button.pressed.emit()
	editor.name_field.text = "潮汐之境"
	editor.description.text = "海".repeat(241)
	assert(editor.get_ok_button().disabled)
	editor.description.text = "每逢涨潮，群岛间便亮起连绵的蓝光。汐族沿着光带，在退潮前赶往下一座岛。"
	assert(not editor.get_ok_button().disabled and not editor.counter.text.begins_with("0 "))
	editor.picker.popup_centered_ratio(.78)
	editor.picker.current_path = ProjectSettings.globalize_path("res://assets/world-mist.png")
	await process_frame
	editor.picker.get_ok_button().pressed.emit()
	await process_frame
	assert(editor.cropper.visible and not editor.image_data)
	await _shot("crop-cover")
	editor.cropper.confirmed.emit()
	assert(editor.preview.texture.get_size()==Vector2(1280,800))
	assert(editor.image_data and not editor.clear_button.disabled)
	await _shot("world-profile")
	editor.confirmed.emit()
	var profile = panel.frozen_draft().profile
	assert(profile.name=="潮汐之境" and profile.cover and not editor.visible)
	editor.edit()
	editor.adjust_button.pressed.emit()
	assert(editor.cropper.visible)
	editor.cropper.slider.value = 200
	editor.cropper.hide()
	assert(editor.image_data==profile.cover)
	editor.clear_button.pressed.emit()
	assert(not editor.image_data)
	editor.hide()
	assert(panel.frozen_draft().profile==profile)
	ui.export_button.pressed.emit()
	assert(ui.picker.current_file=="潮汐之境.world")
	ui.picker.hide()
	var issue = Package.export_world(PATH,panel)
	assert(issue=="",str(issue))
	var file = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	assert(file.data.profile==profile)
	assert(Package.Library.Openings.default_roster(file.data)==[custom.id,"originium"] and not file.data.has("roster") and file.data.bundled.has("tuomatou"))
	panel.cancel()
	var local = custom.duplicate(true)
	local.name = "本地国"
	menu.races = {custom.id:local}
	menu.new_game.pressed.emit()
	assert(await _ready_map())
	var before = panel.frozen_draft()
	menu.worlds.import_button.pressed.emit()
	ui.picker.hide()
	ui.picker.file_selected.emit(PATH)
	assert(ui.confirm.visible and before==panel.frozen_draft(),panel.hint.text)
	assert(ui.pending.generator==file.data.generator)
	var conversion = preload("res://game/world/map_upgrade.gd").convert(panel,ui.pending)
	assert("改变水陆" in conversion.get("error",""),str(conversion.get("error","无转换错误")))
	assert(ui.pending.generator==file.data.generator)
	assert(ui.headline.text==profile.name and ui.introduction.text==profile.description and ui.cover.texture)
	await _shot("world-import")
	ui.confirm.hide()
	ui.confirm.canceled.emit()
	assert(not ui.pending and before==panel.frozen_draft())
	var bad = file.duplicate(true)
	bad.versions.rules = "unknown"
	assert(Package.inspect(bad,panel).has("error"))
	bad = file.duplicate(true)
	bad.data.profile.cover = "broken"
	assert(Package.inspect(bad,panel).has("error"))
	bad = file.duplicate(true)
	bad.data.bundled.erase(custom.id)
	assert(Package.inspect(bad,panel).has("error"))
	bad = file.duplicate(true)
	bad.data.collection.opening[Package.Library.Openings.primary(bad.data.collection.opening)].stores.ore = 8
	assert(Package.inspect(bad,panel).has("error"))
	assert(before==panel.frozen_draft())
	ui.selected(PATH)
	ui.confirm.hide()
	ui.confirm.confirmed.emit()
	var browser = menu.worlds
	assert(browser.name_dialog.visible)
	browser.name_dialog.confirmed.emit()
	assert(_select("world",profile.name))
	assert(await _ready_map(),panel.hint.text)
	assert(menu.races[custom.id].name=="本地国" and panel.candidates[custom.id].name=="云岸国")
	assert(panel.frozen_draft().speed==1 and not panel.player and panel.origins.originium==t)
	assert(panel.resource_allocation==plan.resource_allocation)
	assert(panel.profile.data==profile)
	await _shot("world-loaded")
	assert(panel.auto_policy.stress==68 and not panel.law_pack.groups[1].enabled)
	var title = profile.name
	panel.cancel()
	assert(browser.caption.text==profile.name and browser.introduction.text==profile.description)
	assert(menu.art.texture!=menu.world_picture and browser.rows.size()==installed_count+1 and browser.rows.has_all(["无名之地",title]))
	await _shot("world-gallery")
	browser.rows["无名之地"].pressed.emit()
	assert(menu.art.texture==menu.world_picture and browser.caption.text=="无名之地")
	browser.rows[title].pressed.emit()
	assert(browser.caption.text==profile.name)
	menu.new_game.pressed.emit()
	assert(await _ready_map())
	assert(_select("world",title))
	assert(await _ready_map())
	assert(panel.profile.data==profile)
	assert(panel.bundled.has("tuomatou") and not panel.checks.tuomatou.button_pressed)
	panel._fill(panel.defaults)
	assert(panel.bundled.is_empty() and panel.candidates.is_empty())
	panel._fill(panel.defaults.merged({"bundled":menu.defaults.duplicate(true)}))
	var expected = menu.defaults.duplicate(true)
	assert(not panel.WorldSpecies.collect(panel.defaults.duplicate(true),expected))
	assert(panel.bundled==expected and not panel.candidates.has(custom.id))
	assert(_select("world",title))
	assert(await _ready_map(),panel.hint.text)
	var imported = panel.prepare_world(panel.frozen_draft())
	assert(imported,panel.hint.text)
	assert(Records.fingerprint(control)==Records.fingerprint(imported))
	control.step()
	imported.step()
	assert(Records.fingerprint(control)==Records.fingerprint(imported))
	var real = panel.new_world()
	assert(real.creation and real.creation.species.has(custom.species))
	var slot = Records.store(real)
	assert(Records.slot_world(slot)==browser.ids[title] and slot not in Records.slots(""))
	var restored = Records.restore(slot)
	assert(restored and Records.fingerprint(real)==Records.fingerprint(restored))
	assert(Records.branch(restored,0).creation==restored.creation)
	var hash_before = FileAccess.get_sha256("user://"+slot)
	root.size = Vector2i(980,640)
	await process_frame
	browser.open()
	screen._choose()
	await _shot("world-saves")
	screen.load_collect.pressed.emit()
	var copies = screen.saved_collection
	assert(copies.visible)
	assert(copies.entries.any(func(e):return e.kind=="space" and not e.value.has("attributes") and not e.value.has("generator")))
	assert(copies.entries.any(func(e):return e.kind=="people") and copies.entries.any(func(e):return e.kind=="nation"))
	copies.select(copies.entries.find_custom(func(e): return e.kind=="world"))
	await _shot("world-collect")
	assert(copies.size.y<=root.get_visible_rect().size.y-40,str(copies.size))
	assert(copies.export_button.visible)
	copies.picker.file_selected.emit("user://from-save.world")
	var shared = Package.read("user://from-save.world",panel)
	assert(shared.has("data"),str(shared.get("error")))
	assert(shared.data.profile==profile)
	assert(shared.data.bundled.has("tuomatou") and "tuomatou" not in shared.data.roster)
	var saved_name = copies.name_field.text
	copies.confirmed.emit()
	assert("已保存" in copies.notice.text,copies.notice.text)
	assert(Package.Library.list_entries("world")[saved_name].bundled[custom.id].custom_species.description=="逐潮而居")
	copies.confirmed.emit()
	assert("同名" in copies.notice.text)
	for kind in ["space","complete","tile","people","nation"]:
		var index = copies.entries.find_custom(func(e): return e.kind==kind)
		assert(index>=0)
		copies.select(index)
		copies.confirmed.emit()
		assert("已保存" in copies.notice.text,copies.notice.text)
	assert(menu.races.size()==1 and menu.races[custom.id].name=="本地国")
	assert(FileAccess.get_sha256("user://"+slot)==hash_before)
	assert(Records.fingerprint(Records.restore(slot))==Records.fingerprint(real))
	copies.hide()
	screen.dialog.hide()
	panel.open()
	assert(await _ready_map())
	assert(_select("world","潮汐之境"))
	assert(await _ready_map(),panel.hint.text)
	assert(panel.profile.data==profile)
	var extracted = panel.prepare_world(panel.frozen_draft())
	assert(extracted.journal.world==real.journal.world)
	panel._fill(panel.defaults.merged({"bundled":menu.defaults.duplicate(true)}))
	assert(await _ready_map())
	assert(menu.races.size()==1 and panel.bundled==expected and not panel.profile.data)
	print("WORLD PACKAGE PASS")
	quit()
