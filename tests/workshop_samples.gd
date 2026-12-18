extends "res://tests/workshop.gd"
## 使用空白隔离目录，先模拟已有一件同名作品，再检查随附世界和模板的副本。
const W = preload("res://game/world/works.gd")
const L = W.L
const Templates = preload("res://game/world/world_templates.gd")


func _run():
	assert(not DirAccess.dir_exists_absolute(L.ROOT),"请使用新的隔离目录")
	var prior = {"labels":false,"landmarks":false,"places":true}
	assert(L.save("labels","无名之地",prior))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	var worlds = L.list_entries("world")
	assert(worlds.size()==5 and worlds.has("无名之地") and worlds.has_all(Templates.STARTS.keys()))
	var world = worlds["无名之地"]
	var installer = preload("res://game/world/world_install.gd")
	var renamed = world.duplicate(true)
	renamed.profile.name = "私藏"
	assert(installer._same_world({"私藏":renamed},world)=="私藏")
	renamed.profile.description = "自创"
	assert(not installer._same_world({"私藏":renamed},world))
	assert(world.profile.name=="无名之地")
	var people = L.list_entries("people")
	var nations = L.list_entries("nation")
	assert(people.size()==32 and nations.size()==27,str(nations.keys()))
	var complete_maps = L.list_entries("complete")
	var spaces = L.list_entries("space")
	var fills = L.list_entries("fill")
	var facilities = L.list_entries("facility")
	assert(facilities.size()==7 and facilities["谷仓"].definitions.size()==2)
	assert(facilities["灌渠"].definitions[0].id=="field")
	assert(L.list_entries("surface_feature").size()==2)
	for rows in [complete_maps,spaces,fills]:
		assert(rows.size()==5 and rows.has_all(worlds.keys()))
	for kind in L.SHARED:
		var seen = {}
		for data in L.list_entries(kind).values():
			var key = JSON.stringify(data,"",true,true)
			assert(not seen.has(key),kind)
			seen[key] = true
	var index = {}
	var tiles = L.list_entries("tile",null,index)
	assert(tiles.size()==37,str(tiles.keys()))
	for title in worlds:
		var plan = worlds[title]
		for country in plan.bundled.values():
			assert(nations[country.name]==W.owned(country,"country/"+country.id,plan.get("genesis",{}),plan))
		assert(W.recipe_for(complete_maps[title])==plan.generator,title)
		assert(not W.issue("complete",complete_maps[title],panel))
		assert(not W.issue("fill",fills[title],panel))
		for species in worlds[title].world_species.values(): assert(people[species.profile.name]==species.profile)
		for tile in worlds[title].world_tiles.values():
			var label = "无名之地·"+tile.name if title=="无名之地" else tile.name
			assert(tiles[label].attributes==tile.attributes and tiles[label].get("features")==tile.get("features"),str(label))
			assert(index[label].source=="随附" and title in index[label].tags)
	assert(tiles["森林地块"].id!=tiles["无名之地·森林地块"].id)
	for row in world.world_species.values(): assert(people[row.profile.name]==row.profile)
	for country in world.bundled.values(): assert(nations[country.name]==country)
	assert(L.list_entries("labels").is_empty())
	assert(L.list_entries("wonder_def")["源石风暴"]==world.wonders)
	assert(L.list_entries("activity")["失控源石"]==W.S.Packs.Behavior.definition(world.bundled.originium.entity_rules))
	var complete = L.list_entries("complete")["无名之地"]
	var space = L.list_entries("space")["无名之地"]
	var shape = panel._build_data(panel._spec(world,world.key))
	assert(space.fixed_map==JSON.parse_string(JSON.stringify(shape.space_copy(),"",false,true)))
	shape = shape.with_distribution(W.G.generate(shape,world.generator),world.get("attributes",{}))
	assert(complete.fixed_map==JSON.parse_string(JSON.stringify(shape.frozen,"",false,true)))
	menu.open_workshop()
	var shelf = menu.shelf
	for category in W.CATEGORIES:
		shelf.open(category)
		assert(shelf.list.item_count>0,category)
		shelf.list.select(0)
		shelf._select(0)
		assert(shelf._parse()!=null,shelf.note.text)
		if shelf.kind=="complete":
			while shelf.map_preview.pending or shelf.map_preview.running: await process_frame
			assert(shelf.map_preview.chart.visible,shelf.map_preview.caption.text)
		if shelf.kind in ["nation","activity","trait_pack","facility","complete"]: await _shot(shelf.kind)
		shelf.close()
	panel.open("create",Templates.create(panel.defaults,""))
	assert(not W.apply(panel,"complete",[complete],"world"))
	assert(await _ready_map())
	assert(panel.sample.frozen.biomes==shape.frozen.biomes)
	assert(not W.apply(panel,"facility",facilities.values(),"world"))
	assert(await _ready_map())
	assert(panel.entity_pack.definitions.size()==7)
	var collision = facilities["谷仓"].duplicate(true)
	collision.definitions.back().name = "其他粮仓"
	var before = panel.entity_pack.duplicate(true)
	assert(W.apply(panel,"facility",[collision],"world"))
	assert(panel.entity_pack==before)
	assert(not W.apply(panel,"nation",world.bundled.values(),"world"))
	assert(await _ready_map())
	assert(panel.bundled==world.bundled and panel.world_species.size()==world.world_species.size())
	panel.open("create",Templates.create(panel.defaults,"月影之森"))
	assert(await _ready_map())
	var metric = panel.layers.local_views.metric["魔力"]
	var trait_copy = L.list_entries("trait_pack")["月影之森 · 微光原"]
	var magic = Templates.IDS["月影之森"].defs["魔力"]
	assert(metric.source=="attr/"+magic and metric.end==300)
	assert(W.apply(panel,"metric",[metric],"world"))
	assert(not W.apply(panel,"trait_pack",[trait_copy],"world"))
	assert(await _ready_map())
	panel.checks.tuomatou.button_pressed = true
	assert(await _ready_map())
	var sim = panel.prepare_world(panel.frozen_draft())
	assert(sim and sim.genesis)
	sim.step()
	assert(sim.genesis.peek("world",magic)==3)
	assert(L.delete_work("metric","月影之森 · 魔力",metric))
	assert(not L.delete_work("people","月精灵",people["月精灵"]))
	assert(not L.delete_work("tile","微光原",tiles["微光原"]))
	assert(not L.delete_work("nation","太虚仙宗",nations["太虚仙宗"]))
	assert(not L.delete_work("facility","灌渠",facilities["灌渠"]))
	assert(not preload("res://game/world/world_install.gd").install(menu))
	assert(not L.list_entries("nation").has("太虚仙宗") and not L.list_entries("facility").has("灌渠"))
	assert(not L.list_entries("people").has("月精灵") and not L.list_entries("tile").has("微光原"))
	assert(not L.list_entries("metric").has("月影之森 · 魔力"))
	assert(worlds==L.list_entries("world"))
	print("WORKSHOP SAMPLES PASS")
	quit()
