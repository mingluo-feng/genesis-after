extends SceneTree

const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
var screen


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var panel = screen.menu.settings
	if panel.is_visible_in_tree():
		var page = panel.pages[panel.section].get_global_rect()
		assert(page.end.x <= panel.preview.global_position.x)
		assert(page.end.y <= panel.watch.global_position.y)
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(name+".png")
		var error = root.get_texture().get_image().save_png(path)
		assert(error == OK)


func _click(control):
	_click_at(control.get_global_rect().get_center())


func _click_at(position):
	for pressed in [true,false]:
		var click = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = position
		root.push_input(click,true)


func _sid(key,title):
	var species = screen.menu.Packs.Species
	return species.key(species.builtin(key,title))


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	assert(menu.visible and not screen.game_view.visible and screen.frame.is_empty())
	assert(menu.entries.filter(func(b):return b.visible).map(func(b): return b.text)==["开始演化","创始工坊"] and screen.sim.history.is_empty())
	assert(not menu.tools.has("皮肤图层"))
	assert(menu.quit_button.visible and menu.quit_button.text=="退出游戏")
	assert(menu.world_picture != null and menu.art.texture == menu.world_picture)
	await _shot("title")
	assert(menu.entries[2] == menu.workshop_button and menu.workshop_button.text == "创始工坊")
	_click(menu.workshop_button)
	assert(menu.workshop.is_visible_in_tree() and not menu.home.visible)
	await _shot("workshop")
	assert(menu.tools["世界库"].get_parent().get_child_count()==8)
	assert(menu.tools["世界库"].is_visible_in_tree() and menu.tools["通用特性库"].is_visible_in_tree())
	_click(menu.tools["通用特性库"])
	await _shot("materials")
	assert(menu.shelf.is_visible_in_tree())
	menu.back()
	menu.back()
	assert(menu.home.is_visible_in_tree())
	_click(menu.gear)
	assert(menu.display.visible and menu.display.resolution.item_count>1)
	await _shot("display")
	menu.display.mode_choice.item_selected.emit(1)
	assert(menu.display.resolution.disabled)
	menu.display.mode_choice.item_selected.emit(0)
	assert(not menu.display.resolution.disabled)
	menu.display.hide()
	menu.display.confirmed.emit()
	assert(FileAccess.file_exists(menu.display.PATH))
	_click(menu.worlds_button)
	await _shot("worlds")
	assert(menu.worlds.visible and not menu.home.visible and menu.worlds.caption.text=="无名之地")
	assert(menu.resume.disabled==Records.slots().is_empty() and menu.load_game.disabled==menu.resume.disabled)
	var key = InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_RIGHT
	screen._unhandled_key_input(key)
	assert(screen.sim.history.is_empty())
	_click(menu.new_game)
	assert(menu.new_game.text=="设置开局" and menu.resume.text=="继续演化")
	assert(menu.settings.visible and not menu.home.visible and screen.frame.is_empty())
	while not menu.settings.map_ready:
		await process_frame
	assert(menu.settings.preview.chart and menu.settings.key_field.text == "云海")
	await _shot("world-details")
	var settings = menu.settings
	# 无名之地自带风暴定义，允许只观察地表，未参演时没有源石国家和风暴实例。
	assert(settings.preview.sim.has_wonders() and not settings.watch.disabled and not settings.trial_button.disabled)
	assert(not settings.preview.sim.world_setup.has("entity_countries") and not settings.wonder_pack.seeds)
	assert(settings.preview.frame.nations.is_empty())
	assert(settings._draft().roster.is_empty() and not settings.player)
	_click(settings.roster_button)
	await _shot("world-empty")
	assert(settings.checks.values().all(func(box): return not box.button_pressed))
	_click(settings.checks.leviathan)
	assert(settings._draft().roster == ["leviathan"] and not settings.watch.disabled and not settings.player)
	_click(settings.checks.leviathan)
	assert(not settings.watch.disabled and settings._draft().roster.is_empty())
	_click(settings.tabs[0])
	await process_frame
	assert(menu.settings.preview.sim.world_setup.variant == "ruling")
	assert(not menu.settings.resource_mode.is_visible_in_tree())
	assert(not settings.openings.selections.has("rules"))
	settings.open("edit",settings.frozen_draft())
	settings.desk._expand("世界设定",true)
	await _shot("world-modules")
	assert(settings.desk.buttons["种族与国家"].is_visible_in_tree())
	for b in settings.find_children("*","Button",true,false):
		assert(not b.text.begins_with("附加规则"))
	assert(settings.section == 0 and not settings.desk.buttons.has("法则方案"))
	settings.open("play",settings.frozen_draft())
	# 以下旧版云海地图验收需要固定原始地形和深海。
	var classic = settings.defaults.merged({"profile":menu.worlds.worlds["无名之地"].profile,"bundled":menu.defaults})
	settings.open("play",classic)
	while not settings.map_ready: await process_frame
	preload("res://tests/roster.gd").select_settled(settings)
	assert(not settings.openings.selections.has("rules"))
	assert(menu.settings.pages[0].is_visible_in_tree() and not menu.settings._draft().has("evolution_traits"))
	menu.settings.watch.pressed.emit()
	var applied = settings.applied.duplicate(true)
	var first = screen.sim
	assert(first.geography == menu.settings.preview.chart.world)
	assert(first.geography.deep and first.habitat and first.surface_cycle.entities)
	assert(first.world_setup.has("nutrition") and first.history[0].deep == first.geography.deep)
	assert(first.local_state.tiles.size() == first.land.size() and first.capacity == 160)
	assert(first.land.size() == 160+first.land.values().count("水域"))
	assert(first.Regional.Population.census(first.local_state).world.total == 1800)
	assert(first.nations.leviathan.people[_sid("merfolk","鲛人")] == 160)
	assert(first.nations.niciyuan.people == {menu.originals.niciyuan.required_primary:200,_sid("orc","兽人"):100})
	screen._select("tuomatou")
	screen._country_clicked("tuomatou")
	await _shot("regional-founding")
	assert(not menu.visible and screen.game_view.visible and first.turn == 1)
	assert(first.commands.is_empty() and first.history.size() == 1 and not screen.dirty)
	assert(screen.timer.is_stopped())
	for cid in first.order:
		screen.cards[cid][0].pressed.emit()
		assert(screen.focus == cid and first.commands.is_empty())
	screen.advance.pressed.emit()
	assert(first.turn == 2 and first.commands == [["step"]])
	assert(first.history[1].tiles != first.history[0].tiles)
	assert(first.nations.mingmingming.balance.eat == 0)
	await _shot("regional-year")
	var stamp = Records.fingerprint(first)
	screen.home_button.pressed.emit()
	menu.worlds_button.pressed.emit()
	assert(menu.visible and not menu.resume.disabled and screen.timer.is_stopped())
	await _shot("pause")
	menu.new_game.pressed.emit()
	assert(menu.settings.visible and not screen.reset_prompt.visible)
	assert(not menu.settings._draft().roster)
	while not menu.settings.map_ready: await process_frame
	assert(not menu.settings.watch.disabled and menu.settings.preview.sim.has_wonders())
	preload("res://tests/roster.gd").select_settled(menu.settings)
	menu.settings.stock.ore = 9
	menu.settings.watch.pressed.emit()
	assert(screen.reset_prompt.visible and screen.sim == first)
	screen.reset_prompt.hide()
	screen.reset_prompt.canceled.emit()
	assert(menu.settings.visible and menu.settings.applied == applied)
	menu.back()
	assert(menu.worlds.visible and not menu.settings.visible)
	menu.resume.pressed.emit()
	assert(not menu.visible and Records.fingerprint(screen.sim) == stamp)
	screen._save()
	var restart = Scene.instantiate()
	root.add_child(restart)
	await process_frame
	restart.menu.worlds_button.pressed.emit()
	assert(restart.frame.is_empty() and not restart.menu.resume.disabled)
	restart.menu.back()
	assert(restart.frame.is_empty() and restart.menu.home.visible)
	restart.menu.worlds_button.pressed.emit()
	restart.menu.resume.pressed.emit()
	assert(restart.game_view.visible and Records.fingerprint(restart.sim) == stamp)
	restart.queue_free()
	screen._home()
	menu.new_game.pressed.emit()
	while not menu.settings.map_ready: await process_frame
	preload("res://tests/roster.gd").select_settled(menu.settings)
	menu.settings.watch.pressed.emit()
	assert(screen.sim != first and screen.sim.commands.is_empty() and screen.sim.turn == 1)
	assert(not screen.dirty and not menu.visible)
	screen.play.pressed.emit()
	key.keycode = KEY_ESCAPE
	screen._unhandled_key_input(key)
	assert(screen.timer.is_stopped() and menu.visible)
	menu.worlds_button.pressed.emit()
	menu.load_game.pressed.emit()
	assert(screen.dialog.visible)
	screen.dialog.hide()
	screen.dialog.confirmed.emit()
	assert(not menu.visible and Records.fingerprint(screen.sim) == stamp)
	assert(screen.sim.commands == [["step"]])
	screen._step()
	await _world_settings()


func _world_settings():
	var menu = screen.menu
	var panel = menu.settings
	var prior = screen.sim
	var applied = panel.applied.duplicate(true)
	var stamp = Records.fingerprint(prior)
	screen._home()
	menu.new_game.pressed.emit()
	var classic = panel.defaults.merged({"bundled":menu.defaults})
	panel.open("play",classic)
	preload("res://tests/roster.gd").select_settled(panel)
	while panel.watch.disabled:
		await process_frame
	assert(panel.visible and panel.preview.chart and panel.preview.sim.capacity == panel.defaults.regions)
	assert(panel.applied == applied and panel.openings.catalog.map.size()==1)
	await _shot("world-default")
	_click(panel.tabs[2])
	await _shot("world-advanced")
	assert(not panel.resource_mode.is_visible_in_tree() and not panel.fit_button.is_visible_in_tree())
	assert(panel.openings.fields.keys()==panel.basis_pack.stores.keys())
	var spacing = panel.spacing
	var initial = spacing.value
	_click(spacing.get_parent().get_child(-1))
	assert(spacing.value == initial+1 and panel.preview.sim.world_setup.spacing == initial+1)
	_click(spacing.get_parent().get_child(spacing.get_index()-1))
	assert(spacing.value == initial)
	assert(not panel.basis_editor.visible)
	_click(panel.tabs[0])
	await process_frame
	_click(panel.openings.selections.map[0])
	await _shot("world-map")
	assert(panel.openings.picker.visible and not panel.layers.is_visible_in_tree())
	panel.openings.picker.hide()
	await process_frame
	_click(panel.tabs[2])
	await process_frame
	assert(not panel.preset.is_visible_in_tree())
	_click(panel.tabs[1])
	await _shot("world-nations")
	assert(not panel.desk.buttons["国家"].is_visible_in_tree())
	assert(panel.pages[1].find_children("*","OptionButton",true,false).is_empty())
	assert(panel.checks.values()[0].is_visible_in_tree() and not panel.layers.is_visible_in_tree())
	assert(await _choose_sites(panel))
	panel._check_all(false)
	assert(panel.watch.disabled)
	menu.back()
	assert(menu.worlds.visible and not panel.visible and panel.applied == applied)
	menu.new_game.pressed.emit()
	panel.open("edit",classic)
	panel._open_section(3)
	var map_picker = panel.preset
	assert(map_picker.is_visible_in_tree())
	preload("res://tests/roster.gd").select_settled(panel)
	panel.checks[menu.races.keys()[0]].button_pressed = false
	panel.stock.ore = 8
	for i in range(1,panel.maps.regional.presets.size()):
		map_picker.show_popup()
		await process_frame
		var popup = map_picker.get_popup()
		assert(popup.visible)
		popup.hide()
		popup.index_pressed.emit(i)
		await process_frame
		while not panel.map_ready:
			await process_frame
		assert(panel.preview.chart.world == panel.preview.sim.geography and panel.preset.selected == i)
		assert(panel.key_field.text == panel.preset.get_item_text(i))
		assert(panel.preview.sim.capacity == panel.region_count.value and panel.stock.ore == 8)
		assert(not panel.checks[menu.races.keys()[0]].button_pressed)
		await _shot("preset-%d" % i)
	panel._roll()
	assert(not panel.key_field.text.is_empty() and panel.watch.disabled)
	panel.key_field.text = "潮汐纪元"
	panel.key_field.text_changed.emit("潮汐纪元")
	while panel.watch.disabled:
		await process_frame
	assert(panel.preset.text == "自定义")
	var prepared = panel.frozen_draft()
	panel.openings.Plans.remember(prepared,panel.current_spec())
	panel.open("play",prepared)
	panel.spacing.value = 6
	panel.stock.foodPerPop = 3
	panel.stock.ore = 8
	panel.stock.beast = 4
	assert(panel.speed.item_count==3 and panel.SPEEDS==[1,2,4])
	panel.speed.select(2)
	panel.pause_year.value = 2
	panel._tab(1)
	var ids = panel.preview.frame.nations.keys()
	for i in ids.size():
		panel.site_buttons[ids[i]].pressed.emit()
		panel._capital_chosen(panel.preview.sim.land.keys()[i])
	assert(panel.capitals.size() == ids.size() and not panel.player)
	panel._tab(0)
	var preview = panel.preview.sim
	var seats = panel.preview.frame.owners.duplicate()
	var order = panel.preview.frame.nations.keys()
	assert(preview.history.is_empty() and order == menu.catalog.initial.slice(1) and preview.geography == panel.preview.chart.world)
	await _shot("world-settings")
	panel.watch.pressed.emit()
	assert(screen.reset_prompt.visible and screen.sim == prior and Records.fingerprint(prior) == stamp)
	screen.reset_prompt.hide()
	screen.reset_prompt.confirmed.emit()
	var w = screen.sim
	assert(w.master == "潮汐纪元" and w.land == preview.land and w.owners == seats)
	assert(w.world_setup.capitals == panel.applied.capitals)
	for cid in ids:
		assert(w.nations[cid].land[0] == w.world_setup.capitals[cid])
	assert(w.order == order and w.world_setup.spacing == 6)
	assert(w.nations.niciyuan.people == {menu.originals.niciyuan.required_primary:200,_sid("orc","兽人"):100})
	for c in w.nations.values():
		assert(c.food == 3*c.pop and c.ore == 8 and c.beast == 4)
	assert(screen.rate == 4 and screen.pause_year == 2)
	await _shot("world-start")
	screen._toggle()
	screen._step()
	assert(not screen.timer.is_stopped())
	screen._step()
	assert(screen.timer.is_stopped() and w.turn == 3)
	screen._toggle()
	screen._step()
	assert(not screen.timer.is_stopped() and w.turn == 4)
	screen._save()
	assert(Records.restore(Records.slots().front()).history == w.history)
	assert(Records.branch(w,1).history[0].owners == seats)
	screen._home()
	menu.worlds_button.pressed.emit()
	menu.new_game.pressed.emit()
	while not panel.map_ready: await process_frame
	assert(not panel.preview.frame.owners and panel.preview.sim.has_wonders() and not panel.watch.disabled)
	assert(not panel.capitals and not panel.player)
	preload("res://tests/roster.gd").select_settled(panel)
	panel._roll()
	while panel.watch.disabled: await process_frame
	assert(not panel.capitals and not panel.preview.sim.world_setup.has("capitals"))
	menu.back()
	menu.new_game.pressed.emit()
	assert(not panel._draft().roster)
	panel._fill(panel.applied)
	while panel.watch.disabled: await process_frame
	assert(panel.preview.frame.owners == seats)
	panel.watch.pressed.emit()
	assert(screen.sim.order == w.order and screen.sim.commands.is_empty() and screen.sim.land == w.land)
	screen._home()
	menu.new_game.pressed.emit()
	panel.open("play",classic)
	assert(not panel._draft().roster and panel.watch.disabled)
	while not panel.map_ready:
		await process_frame
	assert(panel.preview.chart and panel.key_field.text == "云海")
	menu.back()
	assert(panel.applied.key == "潮汐纪元" and menu.worlds.visible)
	assert(screen.sim.land == w.land and w.order == menu.catalog.initial.slice(1) and w.entity_countries.is_empty())
	print("MENU PASS")
	menu.back()
	screen.dirty = true
	menu.quit_button.pressed.emit()
	assert(not screen.reset_prompt.visible)


func _choose_sites(panel):
	var original = panel.preview.frame.owners.duplicate()
	var first = original.values()[0]
	var other = original.values()[1]
	var target = original.keys()[1]
	var chart = panel.preview.chart
	var center = chart.world.regions[chart.world.index[target]].center
	var point = chart.root_map.global_position+center*chart.root_map.scale
	_click(panel.site_buttons[first])
	_click_at(point)
	assert(panel.capitals == {first:target} and not panel.player)
	assert(panel.preview.frame.owners[target] == first and panel.preview.frame.owners.size() == original.size())
	await _shot("world-placement")
	_click(panel.seats[other])
	assert(not panel.player and panel.openings.inspected==other)
	await process_frame
	_click(panel.openings.inspect_button)
	_click(panel.site_buttons[other])
	_click_at(point)
	assert(panel.player == other and panel.capitals == {first:target} and "已由" in panel.site_note.text)
	var neighbors = panel.preview.sim.near[target]
	var water = neighbors.filter(func(t): return panel.preview.sim.land[t]=="水域")
	if water:
		panel._capital_chosen(water.front())
		assert(panel.capitals=={first:target} and "陆地定都" in panel.site_note.text)
	var adjacent = neighbors.filter(func(t): return panel.preview.sim.land[t]!="水域").front()
	panel._capital_chosen(adjacent)
	assert(panel.preview.frame.owners[adjacent] == other and panel.preview.frame.owners[target] == first)
	await _shot("world-adjacent")
	_click(panel.auto_site)
	assert(panel.capitals == {first:target})
	_click(panel.auto_all)
	assert(panel.preview.frame.owners == original and not panel.preview.sim.world_setup.has("capitals"))
	_click_at(point)
	panel.checks[other].button_pressed = false
	assert(not panel.player and not panel.capitals and not panel.placing)
	panel.checks[other].button_pressed = true
	assert(panel.preview.frame.owners == original)
	return true
