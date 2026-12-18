extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")


# 两种地块共用同名属性，按相反的海拔偏好分配，各自只触发本类型的规律。
func _check_pair(tiles,d):
	var second = d.duplicate(true)
	second.name = "沉寂之林"
	second.id = Types.identity(second.name)
	second.attributes["魔力"] = 400
	second.rules = [second.rules.front()]
	second.rules[0].op = "减少"
	var high = {"weight":1,"formula":"A.海拔","cluster":0}
	var low = {"weight":1,"formula":"-A.海拔","cluster":0}
	var plan = {"version":1,"seed":42,"types":{d.id:d,second.id:second},"choices":{d.id:high,second.id:low}}
	tiles.generate(plan)
	assert(not panel.watch.disabled,panel.hint.text)
	var world = panel.prepare_world(panel.frozen_draft())
	var m = world.geography
	var samples = m.frozen.biomes.sites
	assert(samples.values().count(d.id)==80 and samples.values().count(second.id)==80)
	var min_high = INF
	var max_low = -INF
	world.step()
	for t in samples:
		if samples[t] not in [d.id,second.id]: continue
		var r = m.regions[m.index[t]]
		var magic = Types.inspect(world,world.history[1],t).attributes["魔力"]
		if samples[t]==d.id:
			min_high = minf(min_high,r.height_sum/r.area)
			assert(magic==610)
		else:
			max_low = maxf(max_low,r.height_sum/r.area)
			assert(magic==390)
	assert(min_high+0.000001>=max_low)
	var restored = Records.restore(Records.store(world))
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(world))


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	await _shot("workshop")
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	assert(not studio.world_sidebar.visible)
	assert(studio.overview.is_visible_in_tree() and not studio.page.visible and studio.initial==null)
	assert(_tile_cards(studio).size()==studio.source.item_count-1)
	await _shot("tile-overview")
	assert(_tile_cards(studio).size()==studio.Library.list_entries("tile").size())
	_tile_cards(studio)[_tile_index(studio,Types.tidal_example().name)-1].pressed.emit()
	assert(studio.page.is_visible_in_tree() and studio.draft()==Types.tidal_example())
	menu.back()
	assert(studio.overview.visible and not studio.page.visible)
	assert(_tile_cards(studio).size()==studio.source.item_count-1)
	studio.new_button.pressed.emit()
	assert(studio.page.visible and not studio.title.text and not studio.fields and not studio.rules)
	studio.title.text = "未保存的地块"
	menu.back()
	assert(studio.discard.visible)
	studio.discard.hide()
	studio.discard.confirmed.emit()
	assert(studio.overview.visible and not studio.page.visible)
	menu.back()
	assert(not studio.visible and menu.workshop.visible)
	menu.tools["基础地块"].pressed.emit()
	studio.new_button.pressed.emit()
	assert(studio.parameter_editor.is_visible_in_tree())
	studio.edit_tabs[studio.properties].pressed.emit()
	var library = studio.page.find_children("*","Button",true,false).filter(func(b):return b.text=="属性与规律库")
	assert(library.size()==1 and library.front().is_visible_in_tree())
	library.front().pressed.emit()
	assert(studio.shared.visible and studio.page.visible and not studio.overview.visible)
	studio._catalog(1)
	for i in studio.catalog.item_count:
		if studio.catalog.get_item_text(i).begins_with("魔力森林"):
			studio.catalog.select(i)
			break
	studio.shared.hide()
	studio.shared.confirmed.emit()
	assert(studio.draft().attributes.has("魔力") and studio.draft().rules.size()==1)
	studio._load(_tile_index(studio,studio.Types.examples()[0].name))
	await _shot("tile-editor")
	assert(studio.visible and studio._test(),studio.report.text)
	var d = studio.draft()
	assert(d.name=="魔力森林" and not d.has("base") and Types.trial(d,30).rows[30]["图_魔力"]==800)
	studio.drawing_tab.pressed.emit()
	await _shot("texture-import")
	studio._import("res://assets/world-mist.png")
	assert(studio.cropper.visible and studio.picture==d.image)
	studio.cropper.slider.value = 145
	await _shot("crop-tile")
	studio.cropper.confirmed.emit()
	assert(studio.portrait.texture.get_size()==Vector2(128,128))
	studio.properties_tab.pressed.emit()
	assert(studio.picture!=d.image and Types.Art.image(studio.picture,"tile").get_width()<=128)
	studio._show_image(d.image)
	studio._add_rule({"target":"灵性","op":"减少","amount":5,"every":2})
	assert(studio._test(),studio.report.text)
	if FileAccess.file_exists(studio.Library.ROOT+"tile/"+"魔力森林".sha256_text()+".json"): studio.title.text = "魔力森林"+tag.right(4)
	d = studio.draft()
	assert(Types.trial(d,10).rows[10]["图_灵性"]==5)
	studio.save_button.pressed.emit()
	assert(not studio.visible and menu.contents.visible,studio.notice.text)
	menu.back()
	menu.tools["创造世界"].pressed.emit()
	_add_natural_tiles()
	_open_legacy_map()
	panel.watch.pressed.emit()
	assert(not panel.WorldTiles.put(panel,d))
	panel.tile_editor.generator.open(d)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var tiles = panel.tile_editor
	var gen = tiles.generator
	assert(panel.section==3 and gen.visible and gen.selected==d.id)
	menu.edit_tile()
	var matching = _tile_cards(studio).filter(func(card):return card.get_meta("tile_id")==d.id)
	assert(matching.size()==1)
	await _shot("tile-saved")
	var draft = panel.frozen_draft()
	assert(studio.world_sidebar.is_visible_in_tree())
	studio.shelf_tabs["自然法则"].pressed.emit()
	studio.law_bar.get_children().filter(func(b):return b.text=="全部法则 →").front().pressed.emit()
	assert(panel.law_editor.is_visible_in_tree())
	menu.back()
	assert(studio.overview.is_visible_in_tree() and gen.visible and not panel.law_editor.visible)
	assert(panel.frozen_draft()==draft)
	studio.shelf_tabs["地块库"].pressed.emit()
	assert(_tile_cards(studio).size()==panel.world_tiles.size())
	await _shot("tile-mine")
	var saved = _tile_cards(studio).filter(func(b):return b.tooltip_text==d.name)
	assert(saved.size()==1)
	saved.front().pressed.emit()
	assert(studio.page.visible and studio.draft()==d)
	menu.back()
	menu.back()
	assert(not studio.visible and gen.visible)
	assert(gen.scope.text=="全图")
	gen.scope.select(1)
	gen.scope.item_selected.emit(1)
	assert(gen.Generator.quotas(gen.draft().choices,160)[d.id]==24)
	gen._check(false)
	assert(gen.go.disabled)
	gen.options[d.id].check.button_pressed = true
	var plain = Types.identity("平原地块")
	assert(not gen.options.has("平原"))
	gen.options[plain].check.button_pressed = true
	gen.options[plain].weight.value = 45
	assert(gen.Generator.quotas(gen.draft().choices,160)[d.id]==40)
	gen._load({},d)
	gen.scope.select(1)
	gen.scope.item_selected.emit(1)
	gen._focus(d.id)
	gen.formula.text = "1 / 0"
	gen._edit()
	gen._apply()
	assert(gen.visible and "除零" in gen.status.text,gen.status.text)
	gen.formula.text = "A.湿度 + A.河流 - A.海拔 + A.随机 * 0.5"
	gen._edit()
	gen.group.value = 40
	gen.name_field.text = "魔力河谷" if not panel.collection.get("generator",{}).has("魔力河谷") else "河谷"+tag
	var saved_name = gen.name_field.text
	gen._save()
	assert("已另存" in gen.status.text,gen.status.text)
	await _shot("tile-generation")
	gen.go.pressed.emit()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	var map = panel.sample
	var layout = map.frozen.biomes
	var selected = layout.sites.keys().filter(func(t):return layout.sites[t]==d.id)
	assert(selected.size()==24 and layout.sites.size()==map.cells.size())
	var a = selected[0]
	var b = selected[1]
	assert(map.land[a]==d.name and map.cells[a]==panel.base_sample.cells[a] and Types.label(map,a)==d.name)
	assert(panel.preview.chart.shader.get_shader_parameter("use_biomes"))
	tiles.reroll.pressed.emit()
	assert(panel.sample.frozen.biomes.sites!=layout.sites and panel.sample.frozen.pixels==map.frozen.pixels)
	tiles.generate_button.pressed.emit()
	gen._natural()
	assert(not tiles.recipe and panel.sample.frozen.biomes==panel.base_sample.frozen.biomes)
	var create = tiles.toolbar.find_children("*","Button",true,false).filter(func(b):return b.text=="＋ 新建地块")
	create.front().pressed.emit()
	assert(studio.page.is_visible_in_tree() and not studio.title.text and not studio.overview.visible)
	menu.back()
	assert(not studio.visible and panel.visible)
	_check_pair(tiles,d)
	var map_choice = panel.preset
	map_choice.select(1)
	map_choice.item_selected.emit(1)
	assert(await _ready_map())
	assert(panel.sample.key=="南海" and panel.sample.frozen.biomes.sites.size()==panel.sample.cells.size())
	assert(panel.sample.frozen.biomes.sites.values().count(d.id)==90)
	map_choice.select(0)
	map_choice.item_selected.emit(0)
	assert(await _ready_map())
	assert(panel.sample.key=="云海")
	tiles.generate({})
	tiles.generate_button.pressed.emit()
	for i in gen.preset.item_count:
		if gen.preset.get_item_text(i)==saved_name:
			gen.preset.select(i)
			gen.preset.item_selected.emit(i)
			break
	gen.go.pressed.emit()
	assert(panel.sample.frozen.biomes==layout)
	panel.preview.picked.emit(a)
	tiles.field.text = "魔力"
	tiles.amount.value = 798
	tiles._assign()
	await _shot("tile-map")
	panel.save_map_button.pressed.emit()
	assert(panel.presets.dialog.visible and panel.presets.saving=="map")
	panel.presets.name_field.text = "紫林"+tag
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	panel.watch.pressed.emit()
	assert(panel.section==0 and not panel.map_pending)
	panel.presets.ask("world")
	panel.presets.name_field.text="紫林世界"
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	assert(_select("world","紫林世界"),panel.hint.text)
	assert(panel.section==0 and panel.scoped_roster)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	assert(panel.sample.frozen.biomes.sites.has_all(panel.sample.index.keys()))
	assert(panel.sample.frozen.biomes.types.has(d.id))
	assert(_select("map","紫林"+tag))
	assert(await _ready_map(),panel.hint.text)
	assert(panel.sample.frozen.biomes.types[d.id].image==d.image)
	var preview_plan = panel.frozen_draft()
	panel.openings.Plans.remember(preview_plan,panel.current_spec())
	panel.open("edit",preview_plan)
	assert(await _ready_map())
	panel.desk.buttons["地块法则"].pressed.emit()
	panel.law_editor.apply_button.pressed.emit()
	assert(not panel.watch.disabled,panel.hint.text)
	panel.open("play",panel.frozen_draft())
	assert(await _ready_map())
	panel.watch.pressed.emit()
	var sim = screen.sim
	assert(sim.world_setup.tile_laws.rules.filter(func(r):return r.name.begins_with(d.name)).size()==2)
	assert(Types.inspect(sim,sim.history[0],a).attributes["魔力"]==798)
	for i in 2: screen.advance.pressed.emit()
	var facts = Types.inspect(sim,sim.history[2],a)
	assert(facts.attributes["魔力"]==808 and facts.attributes["灵性"]==25)
	assert(Types.inspect(sim,sim.history[2],b).attributes["魔力"]==620)
	assert(Types.request(facts,"种群甲","魔力",-2).delta==-2)
	assert(not Types.request(facts,"种群甲","未知",-2))
	facts.attributes["魔力"] = 0
	assert(sim.history[2].tile_laws.state[a]["图_魔力"]==808)
	screen._pick(a)
	await _shot("tile-live")
	assert("808" in screen.game_view.region.tile_values.text)
	var restored = Records.restore(Records.store(sim))
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(sim))
	assert(restored.geography.frozen.biomes==sim.geography.frozen.biomes)
	assert(Records.branch(sim,1).history[1]==sim.history[1])
	var stamp = Records.fingerprint(sim)
	screen._home()
	menu.workshop_button.pressed.emit()
	menu.tools["我的世界"].pressed.emit()
	var choices = menu.worlds.existing_worlds
	for i in choices.item_count:
		if choices.get_item_text(i)=="紫林世界": choices.select(i)
	menu.worlds.existing_button.pressed.emit()
	panel.desk.buttons["地图生成"].pressed.emit()
	assert(tiles.recipe.types.has(d.id))
	assert(_select("map","紫林"+tag))
	panel._roll()
	assert(await _ready_map(),panel.hint.text)
	assert(tiles.recipe and panel.sample.frozen.biomes.sites.values().count(d.id)==24)
	assert(panel.sample.key!=map.key and sim.geography.frozen.biomes.sites.has(a))
	assert(Records.fingerprint(sim)==stamp)
	print("TILE STUDIO PASS")
	quit()
