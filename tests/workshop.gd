extends SceneTree
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
var screen
var menu
var panel
var tag = str(Time.get_ticks_usec())


func _initialize():
	_run.call_deferred()


func _use_saved_tile(tile):
	assert(menu.contents.visible)
	menu.back()
	if menu.shelf.visible: menu.back()
	menu.tools["创造世界"].pressed.emit()
	panel.desk.buttons["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio.import_button.pressed.emit()
	for i in studio.exchange.picker.item_count:
		if studio.exchange.picker.get_item_text(i)==tile.name:
			studio.exchange.picker.select(i)
			studio.exchange._select(i)
			break
	assert(studio.exchange.name_field.text==tile.name)
	studio.exchange.confirmed.emit()
	assert(panel.world_tiles.has(tile.id),studio.exchange.message.text)
	menu.back()
	_open_legacy_map()
	panel.watch.pressed.emit()
	panel.tile_editor.generator.open(panel.world_tiles[tile.id])


func _tile_index(studio,title):
	for i in range(1,studio.source.item_count):
		if studio.source.get_item_metadata(i).name==title: return i
	assert(false,title)
	return -1


func _tile_cards(studio):
	return studio.tile_grid.get_children().filter(func(card): return card.is_visible_in_tree())


func _shot(title):
	for i in 3: await process_frame
	var args = OS.get_cmdline_user_args()
	if DisplayServer.get_name()=="headless" or not "--capture" in args: return
	await RenderingServer.frame_post_draw
	var file = args[args.find("--capture")+1].path_join(title+".png")
	assert(root.get_texture().get_image().save_png(file)==OK)


func _add_natural_tiles():
	assert(not panel.WorldTiles.add_many(panel,panel.tile_editor.Types.natural()))
	assert(panel.map_pending and not panel.generating.is_started())


func _open_legacy_map():
	# 仅为导入和旧格式回归测试构造源图，创作入口统一使用分组。
	panel._open_section(3)


func _generate_default_map():
	assert(panel.map_pending and panel.section==0 and not panel.preview.visible)
	_open_legacy_map()
	assert(panel.watch.text=="生成地图" and not panel.watch.disabled)
	panel.watch.pressed.emit()
	assert(await _ready_map() and panel.preview.visible,panel.hint.text)
	panel.watch.pressed.emit()
	assert(panel.section==0 and not panel.map_pending)


func _ready_map():
	var deadline = Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		if panel.map_ready: return true
		await process_frame
	push_error("地图未就绪 %s / %s / %s" % [panel.entry,panel.map_label.text,panel.hint.text])
	return false


func _select(kind,title,edit=false):
	if kind=="world":
		menu.worlds.open()
		if not menu.worlds.rows.has(title): return false
		menu.worlds.rows[title].pressed.emit()
		if edit: menu.worlds._open_plan("edit")
		else: menu.new_game.pressed.emit()
		return true
	var choice = panel.presets.choices[kind][0]
	for i in choice.item_count:
		if choice.get_item_text(i)==title:
			choice.select(i)
			choice.item_selected.emit(i)
			return true
	return false


func _save(kind,title):
	if panel.entry=="play":
		# 构造隔离测试样本，不通过玩家页写入世界。
		var library = panel.presets.Library
		var plan = panel.frozen_draft()
		assert(kind=="world")
		library.Openings.remember(plan,panel.current_spec())
		assert(not library.save("world",title,library.extract("world",plan,panel.participants(plan))))
		return
	panel.presets.ask(kind)
	panel.presets.name_field.text = title
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	if kind=="world" and panel.entry in ["create","edit"]:
		assert(not panel.visible and panel.presets.Library.list_entries("world").has(title),panel.hint.text)
		return
	assert("已保存" in panel.hint.text or "已收录" in panel.hint.text,panel.hint.text)


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	await _shot("workshop")
	assert(menu.workshop.visible and not menu.home.visible)
	assert(not menu.tools.has("属性与规律") and not menu.tools.has("演化特性"))
	menu.tools["创造世界"].pressed.emit()
	await _generate_default_map()
	panel.desk._expand("世界设定",true)
	assert(panel.desk.buttons["种族与国家"].is_visible_in_tree() and not panel._draft().has("evolution_traits"))
	menu.back()
	assert(menu.workshop.visible)
	menu.tools["世界模板"].pressed.emit()
	menu.worlds.starts["月影之森"].pressed.emit()
	# 这段只测试业务地表供给表单。官方模板的 UUID 库存由 genesis_live 单独验证。
	panel.tile_editor.fields = {"魔力":{},"月华":{}}
	panel.desk.buttons["种族"].pressed.emit()
	var editor = menu.editor
	var species = editor.species_editor
	assert(editor.world_shelf.is_visible_in_tree() and not species.visible)
	editor.world_shelf.new_button.pressed.emit()
	assert(species.is_visible_in_tree())
	species.species_name.text = ("岚族"+tag).left(12)
	species.tabs[species.Page.NEEDS].pressed.emit()
	var fit = species.adaptation.needs
	fit.choices["魔力"].button.pressed.emit()
	var magic = fit.rows[0]
	magic.limit.value = 300
	assert(fit.choices["魔力"].button.disabled)
	fit.choices["月华"].button.pressed.emit()
	assert(fit.rows.size()==2)
	species.confirm_button.pressed.emit()
	assert(species.visible and "至少一项" in species.notice.text)
	magic.consumption.value = 80
	fit.rows[1].consumption.value = 100
	assert(fit.rows[1].absorption.editable)
	fit.rows[1].absorption.value = 3
	var habitat = species.draft_profile().habitat
	assert(habitat.absorption.size()==1 and habitat.absorption["月华"]==3,str(habitat))
	assert(habitat.minimums.size()==1 and habitat.minimums["魔力"]==300)
	assert(habitat.consumption.size()==2 and habitat.consumption["魔力"]==80 and habitat.consumption["月华"]==100)
	species.tabs[0].pressed.emit()
	species.tabs[species.Page.NEEDS].pressed.emit()
	assert(magic.key=="魔力" and magic.limit.value==300 and magic.consumption.value==80)
	assert(fit.rows[1].key=="月华" and fit.rows[1].limit.value==0)
	assert(fit.rows[1].consumption.value==100)
	assert(magic.absorption.value==1 and fit.rows[1].absorption.value==3)
	await _shot("species-needs")
	magic.consumption.value = 0
	fit._remove(fit.rows[1].card)
	species.tabs[0].pressed.emit()
	assert(not species.draft_profile().habitat.has("consumption"))
	assert(not species.draft_profile().habitat.has("absorption"))
	assert(species.draft_profile().habitat.minimums["魔力"]==300)
	var sid = editor.Species.key(species.draft_profile())
	await _shot("workshop-species")
	species.confirm_button.pressed.emit()
	assert(editor.species_profiles.has(sid),species.notice.text)
	assert(editor.world_shelf.is_visible_in_tree())
	menu.back()
	assert(await _ready_map())
	panel._edit_roster(false)
	assert(editor.species_profiles.has(sid) and not species.visible)
	menu.back()
	panel.cancel()
	menu.back()
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	# 先应用底图，再测试撤销分布和初值。取消首次制图会恢复未制图的空白世界。
	await _generate_default_map()
	_open_legacy_map()
	assert(await _ready_map())
	assert(panel.section==3 and not panel.rail.visible)
	var region = panel.sample.frozen.locations[0][0]
	var old_kind = panel.sample.land[region]
	var kind = "森林" if old_kind!="森林" else "山地"
	panel.preview.picked.emit(region)
	var tiles = panel.tile_editor
	assert(tiles.region==region)
	tiles.generate({"version":1,"seed":0,"choices":{kind:tiles.Generator.defaults({})},"types":{}})
	tiles.choose(region)
	assert(await _ready_map())
	assert(panel.sample.land[region]==kind)
	tiles.field.text = "魔力"
	tiles.amount.value = 600
	tiles._assign()
	assert(not panel.watch.disabled,panel.hint.text)
	_save("map","灵山"+tag)
	await _shot("workshop-map")
	menu.back()
	panel.desk._expand("世界设定",true)
	assert(await _ready_map())
	assert(panel.section==0 and not tiles.fields and panel.sample.land[region]==old_kind)
	await _shot("auto-rules")
	panel.desk.buttons["自动演化"].pressed.emit()
	var advanced = panel.auto_editor
	var policy = JSON.parse_string(advanced.code.text)
	policy.stress = 101
	advanced.code.text = JSON.stringify(policy)
	advanced._apply()
	assert(advanced.visible and advanced.message.text and not panel.auto_policy)
	policy.stress = 60
	advanced.code.text = JSON.stringify(policy,"  ")
	advanced._parse()
	await _shot("auto-policy")
	advanced._apply()
	assert(panel.auto_policy.stress==60)
	panel.desk.buttons["自动演化"].pressed.emit()
	advanced._load({})
	advanced._apply()
	assert(not panel.auto_policy and not panel._draft().has("auto_policy"))
	panel.desk.buttons["自动演化"].pressed.emit()
	advanced.code.text = JSON.stringify(policy)
	advanced._apply()
	panel.desk.buttons["地块法则"].pressed.emit()
	panel.law_editor.pack.groups[1].enabled = false
	panel.law_editor.apply_button.pressed.emit()
	assert(panel.law_pack.get("native_layout",false))
	assert(not panel.law_pack.has("objects"))
	panel.entity_editor.applied.emit({})
	panel.desk.buttons["种族与国家"].pressed.emit()
	panel.civil_editor._apply()
	assert(panel.civil_pack.name=="定居与发展" and "接管" in panel.desk.buttons["自动演化"].tooltip_text)
	await _shot("workshop-laws")
	panel.watch.pressed.emit()
	panel.presets.name_field.text = "实验世界"
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	# 切换地图保留各模块的生效配置。
	assert(_select("world","实验世界",true))
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	assert(_select("map","灵山"+tag))
	assert(await _ready_map(),panel.hint.text)
	assert(tiles.fields.has("魔力") and panel.sample.land[region]==kind,panel.hint.text)
	assert(panel.auto_policy.stress==60)
	assert(panel.civil_pack.name=="定居与发展" and panel.preview.sim.world_setup.civil_laws.name==panel.civil_pack.name)
	panel._edit_laws()
	panel.law_editor.apply_button.pressed.emit()
	assert(not panel.law_pack.fields.any(func(f): return f.name=="图_魔力"))
	assert(panel.auto_policy.stress==60 and panel.preview.sim.world_setup.auto_policy.stress==60)
	assert(not panel.entity_pack and tiles.fields["魔力"][region]==600)
	assert(not panel.preview.sim.world_setup.tile_laws.groups[1].enabled)
	assert(_select("map","南海"))
	assert(await _ready_map(),panel.hint.text)
	assert(not panel.preview.sim.world_setup.tile_laws.fields.any(func(f): return f.name=="图_魔力"))
	assert(panel.sample.frozen.locations.size()==180 and not panel.preview.sim.world_setup.tile_laws.groups[1].enabled)
	assert(_select("map","灵山"+tag))
	assert(await _ready_map(),panel.hint.text)
	panel.stock.ore = 7
	panel.checks[menu.catalog.initial.back()].button_pressed = false
	var first = menu.catalog.initial.front()
	panel.openings.begin_edit("")
	panel.openings.title.text = "灵山"
	panel.openings.flags.default.button_pressed = true
	panel._place(first)
	panel._capital_chosen(region)
	panel.openings.save()
	panel.desk.buttons["国家"].pressed.emit()
	menu.back()
	assert(await _ready_map())
	assert(panel.section==0 and panel.desk.buttons["国家"].is_visible_in_tree())
	assert(panel.stock.ore==7 and panel.capitals[first]==region)
	panel._tab(0)
	panel._open_section(3)
	panel._roll()
	assert(panel.undo_map.visible and not tiles.fields)
	panel.undo_map.pressed.emit()
	assert(await _ready_map())
	assert(tiles.fields.has("魔力"))
	panel._roll()
	menu.back()
	assert(await _ready_map())
	assert(panel.section==0 and tiles.fields.has("魔力") and panel.capitals[first]==region)
	_save("world","灵山纪"+tag)
	var legacy = panel.presets.Library.extract("world",panel.frozen_draft(),panel.participants(panel._draft()))
	legacy.stock.ore = 8
	assert(not panel.presets.Library.save("world","另一份名单"+tag,legacy))
	panel.presets.refresh()
	panel.open("play",panel.defaults.duplicate(true))
	assert(await _ready_map() and panel.watch.disabled)
	assert(_select("world","另一份名单"+tag))
	assert(await _ready_map() and panel._draft().roster==legacy.roster)
	assert(menu.worlds.selected=="另一份名单"+tag)
	panel._fill(panel.defaults)
	assert(await _ready_map())
	assert(_select("world","灵山纪"+tag))
	assert(await _ready_map(),panel.hint.text)
	assert(panel.stock.ore==7 and panel.capitals[first]==region and tiles.fields.has("魔力"),panel.hint.text)
	assert(panel.participants(panel._draft()).size()==4)
	assert(menu.worlds.selected=="灵山纪"+tag,menu.worlds.selected)
	await _shot("workshop-overview")
	# 同图同种族去掉额外属性，比较没有魔力响应时的第一年。
	var before = panel.frozen_draft()
	var baseline = before.duplicate(true)
	baseline.erase("attributes")
	panel._fill(baseline)
	var control = panel.prepare_world(baseline)
	assert(control,panel.hint.text)
	control.step()
	panel._fill(before)
	panel.trial_button.pressed.emit()
	assert("第 3 年" in panel.presets.trial_report.dialog_text)
	assert(screen.frame.is_empty() and panel._draft()==before and panel.applied==panel.defaults)
	panel.presets.trial_report.hide()
	panel.watch.pressed.emit()
	var sim = screen.sim
	assert(sim.world_setup.auto_policy.stress==60 and sim.world_setup.civil_laws.name=="定居与发展")
	assert(sim.land[region]==kind and sim.history[0].tile_laws.state[region]["图_魔力"]==600)
	sim.step()
	assert(sim.history[1].tile_laws.state[region]["图_魔力"]==600)
	assert(sim.history[1].nations==control.history[1].nations)
	assert(sim.history[1].owners==control.history[1].owners)
	var branch = Records.branch(sim,1)
	assert(branch and branch.land[region]==kind and branch.history[0]==sim.history[0])
	var stamp = Records.fingerprint(sim)
	assert(Records.fingerprint(Records.restore(Records.store(sim)))==stamp)
	screen._home()
	menu.workshop_button.pressed.emit()
	menu.tools["创造世界"].pressed.emit()
	await _generate_default_map()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	panel.desk.buttons["试跑三年"].pressed.emit()
	assert(panel.presets.trial_report.visible and Records.fingerprint(screen.sim)==stamp)
	print("WORKSHOP PASS")
	quit()
