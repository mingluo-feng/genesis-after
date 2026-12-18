extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const Batch = preload("res://game/editors/countries/country_batch.gd")
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+label+".png") == OK)


func _country(title):
	var p = Packs.builtin("tuomatou")
	p.id = Packs.new_id()
	p.name = title
	p.erase("population_mix")
	p.erase("species_profiles")
	p.species = "human"
	return p


func _species_names(menu):
	var a = _country("西岸")
	a.custom_species = {"name":"汐族","description":"逐潮而居","traits":[]}
	a.species = Packs.Species.key(a.custom_species)
	var b = a.duplicate(true)
	b.name = "东岸"
	b.id = Packs.new_id()
	var other = a.duplicate(true)
	other.name = "北岸"
	other.id = Packs.new_id()
	other.custom_species.description = "住在高山"
	other.species = Packs.Species.key(other.custom_species)
	var builtin = a.duplicate(true)
	builtin.id = Packs.new_id()
	builtin.name = "南岸"
	builtin.custom_species.name = "人类"
	builtin.species = Packs.Species.key(builtin.custom_species)
	assert(not Packs.species_conflict({a.id:a,b.id:b}))
	assert(Packs.species_conflict({a.id:a,other.id:other}))
	assert(not Packs.species_conflict({builtin.id:builtin}))
	var mixed = _country("群山")
	mixed.erase("species")
	mixed.population_mix = {a.species:6000,other.species:4000}
	mixed.species_profiles = {a.species:a.custom_species,other.species:other.custom_species}
	assert(not Packs._write("user://种族.json",[a,b,other,builtin,mixed]))
	var batch = Batch.new()
	batch.read_files(["user://种族.json"],menu.races,menu.defaults,menu.originals.keys())
	assert(batch.additions.keys() == [a.id,b.id] and batch.skipped.size() == 3,str(batch.skipped))
	for line in batch.skipped: assert("同名种族" in line,line)


func _pick(panel,paths):
	panel.load_button.pressed.emit()
	assert(panel.picker.visible and panel.picker.file_mode == FileDialog.FILE_MODE_OPEN_FILES)
	panel.picker.hide()
	panel.picker.files_selected.emit(paths)


func _tap(control):
	assert(control.is_visible_in_tree())
	var position = control.get_global_rect().get_center()
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.pressed = down
		root.push_input(event,true)
	await process_frame
	await process_frame


func _run():
	# 使用隔离的空白用户目录运行。
	assert(not FileAccess.file_exists(Packs.ROSTER))
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	_species_names(menu)
	WorldFixture.edit_legacy_entities(menu)
	var edit = menu.editor
	var panel = edit.batch_panel
	var start = WorldFixture.countries(menu).keys()
	var example = Batch.new()
	example.read_files(["res://tests/fixtures/失控源石和霜眠.json"],menu.originals,menu.defaults,edit.order)
	assert(example.additions.keys() == ["originium","frost"] and example.has_entities)
	var earlier = _country("远山")
	var later = _country("北湖")
	var interrupted = Batch.new()
	assert(not Batch.export_roster("user://双城.json",{earlier.id:earlier,later.id:later}))
	interrupted.read_files(["user://双城.json"],WorldFixture.countries(menu),menu.defaults,edit.order)
	assert(interrupted.additions.keys() == [earlier.id,later.id])
	# 预览之后名单已变，整批取消。
	WorldFixture.countries(menu)[later.id] = later
	assert(interrupted.commit(edit) != "")
	assert(not WorldFixture.countries(menu).has(earlier.id) and not FileAccess.file_exists(Packs.ROSTER))
	WorldFixture.countries(menu).erase(later.id)
	var first = _country("雾港")
	var second = _country("长明岛")
	second.population_mix = {"elf":3500,"human":6500}
	second.erase("species")
	var third = _country("澄江")
	var broken = _country("荒城")
	broken.stats.pop = 0
	var conflict = first.duplicate(true)
	conflict.name = "旧雾港"
	var paths = PackedStringArray(["user://雾港.json","user://群岛.json","user://残页.json","user://澄江.json"])
	assert(not Packs._write(paths[0],first))
	assert(not Packs._write(paths[1],[second,broken,conflict,first,"originium"]))
	var file = FileAccess.open(paths[2],FileAccess.WRITE)
	file.store_string("{")
	file.close()
	assert(not Packs._write(paths[3],third))
	await _shot("roster")
	_pick(panel,paths)
	assert(panel.visible and not panel.confirm.disabled)
	var ids = [first.id,second.id,third.id]
	assert(panel.batch.additions.keys() == ids and panel.batch.skipped.size() == 5)
	await _shot("preview")
	menu.back()
	assert(not panel.visible and WorldFixture.countries(menu).keys() == start)
	assert(not FileAccess.file_exists(Packs.ROSTER) and not FileAccess.file_exists(Packs.LEGACY_DIR+first.id+".json"))
	_pick(panel,paths)
	panel.confirm.pressed.emit()
	assert(not panel.visible and WorldFixture.countries(menu).keys() == start+ids, panel.hint.text)
	var loaded = WorldFixture.saved(menu)
	assert(loaded.keys() == start+ids)
	assert(not DirAccess.dir_exists_absolute(Packs.LEGACY_DIR))
	assert(not FileAccess.file_exists(Packs.ROSTER))
	var elf = Packs.Species.key(Packs.Species.builtin("elf","精灵"))
	var human = Packs.Species.key(Packs.Species.builtin("human","人类"))
	assert(loaded[second.id].population_mix == {elf:3500.0,human:6500.0})
	await _shot("imported")
	_pick(panel,paths)
	assert(panel.confirm.disabled and not panel.batch.additions)
	panel.cancel_button.pressed.emit()
	panel.export_button.pressed.emit()
	assert(panel.picker.file_mode == FileDialog.FILE_MODE_SAVE_FILE)
	panel.picker.hide()
	panel.picker.file_selected.emit("user://全部.json")
	var shared = Batch.new()
	shared.read_files(["user://全部.json"],{},menu.defaults,edit.order)
	assert(shared.additions.keys() == start+ids and shared.has_entities and not shared.skipped,shared.skipped)
	assert(shared.additions[second.id] == loaded[second.id])
	assert(Batch.export_roster(Packs.ROSTER,WorldFixture.countries(menu)) != "")
	var selection = edit.selection
	var dialog = edit.confirm_roster
	assert(selection.checks.keys() == start+ids and selection.remove_button.disabled)
	await _tap(selection.checks.tuomatou)
	assert(selection.selected_ids() == ["tuomatou"])
	await _tap(selection.checks.originium)
	await _tap(edit.rows.frost)
	assert(edit.selected_id == "frost" and selection.selected_ids() == ["tuomatou","originium"])
	await _tap(selection.checks.frost)
	await _tap(selection.checks.tuomatou)
	assert(selection.selected_ids() == ["originium","frost"])
	await _shot("multiselect")
	await _tap(selection.remove_button)
	assert(dialog.visible and "还剩 8 国" in dialog.dialog_text)
	dialog.hide()
	dialog.canceled.emit()
	assert(selection.selected_ids().size() == 2 and WorldFixture.countries(menu).keys() == start+ids)
	await _tap(selection.all_button)
	assert(selection.selected_ids() == start+ids)
	await _tap(selection.clear_button)
	assert(not selection.selected_ids() and selection.remove_button.disabled)
	for cid in start: selection.checks[cid].button_pressed = true
	assert(selection.selected_ids() == start)
	await _tap(selection.remove_button)
	dialog.hide()
	dialog.confirmed.emit()
	await _shot("only-custom")
	assert(selection.checks.keys() == ids and WorldFixture.countries(menu).keys() == ids)
	assert(WorldFixture.saved(menu).keys() == ids)
	await _tap(selection.all_button)
	await _tap(selection.remove_button)
	assert(dialog.visible and "清空世界国家库" in dialog.dialog_text)
	await _shot("confirm-clear")
	dialog.hide()
	dialog.confirmed.emit()
	assert(WorldFixture.countries(menu).is_empty() and selection.remove_button.disabled)
	assert(WorldFixture.saved(menu).is_empty())
	assert(edit.rows.is_empty())
	_pick(panel,["user://全部.json"])
	assert(panel.batch.has_entities and panel.batch.additions.keys() == start+ids)
	await _shot("reimport")
	panel.confirm.pressed.emit()
	assert(WorldFixture.countries(menu).keys() == start+ids)
	edit.leave()
	menu.new_game.pressed.emit()
	assert(menu.worlds.selected=="无名之地" and menu.settings.candidates.keys()==start and not is_same(menu.settings.candidates,menu.defaults))
	menu.settings.cancel()
	menu.worlds._manage(0)
	menu.settings.desk.buttons["国家"].pressed.emit()
	_pick(panel,["user://全部.json"])
	assert(panel.batch.additions.keys()==ids)
	panel.confirm.pressed.emit()
	assert(not panel.visible and edit.roster.keys()==start+ids)
	edit.leave()
	while not menu.settings.map_ready: await process_frame
	menu.settings.openings.begin_edit("默认开局")
	WorldFixture.select_settled(menu.settings)
	for frame in 1500:
		if not menu.settings.watch.disabled: break
		await process_frame
	assert(not menu.settings.watch.disabled,menu.settings.hint.text)
	assert(menu.settings.checks.keys() == edit.rows.keys() and edit.rows.keys() == WorldFixture.countries(menu).keys())
	for id in edit.rows:
		assert(menu.settings.seats[id].title.text == edit.rows[id].text)
	menu.settings.openings.save()
	menu.settings.watch.pressed.emit()
	menu.new_game.pressed.emit()
	while not menu.settings.map_ready: await process_frame
	menu.settings._tab(1)
	assert(menu.settings.count_label.text == "参演国家  8 / 10")
	await _shot("opening-list")
	menu.settings.watch.pressed.emit()
	assert(screen.sim.order == menu.catalog.initial+ids)
	var newt = Packs.builtin("niciyuan").required_primary
	var orc = Packs.Species.key(Packs.Species.builtin("orc","兽人"))
	assert(screen.sim.nations.niciyuan.people == {newt:200,orc:100})
	screen._step()
	assert(Records.restore(Records.store(screen.sim)).history == screen.sim.history)
	_legacy(menu)
	print("COUNTRY BATCH PASS")
	quit()


func _legacy(menu):
	var listed = _country("旧港")
	var extra = _country("名名名")
	assert(DirAccess.make_dir_recursive_absolute(Packs.LEGACY_DIR) == OK)
	for p in [listed,extra]:
		assert(not Packs._write(Packs.LEGACY_DIR+p.id+".json",p))
	assert(not Packs._write(Packs.ROSTER,["mingmingming",listed.id]))
	var upgrade = preload("res://game/world/world_upgrade.gd")
	assert("工坊原野" in upgrade.convert(menu))
	var loaded = upgrade.Library.list_entries("world")["工坊原野"].bundled
	assert(loaded.keys() == ["mingmingming",listed.id] and loaded[listed.id].custom_species.name=="人类")
	assert(not FileAccess.file_exists(Packs.ROSTER))
	assert(JSON.parse_string(FileAccess.get_file_as_string(Packs.LEGACY_DIR+extra.id+".json")).name == "名名名")
