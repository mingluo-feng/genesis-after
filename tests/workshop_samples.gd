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
	var people = L.list_entries("people")
	var nations = L.list_entries("nation")
	assert(people.size()==32 and nations.size()==world.bundled.size(),str(people.keys()))
	var index = {}
	var tiles = L.list_entries("tile",null,index)
	assert(tiles.size()==37,str(tiles.keys()))
	for title in worlds:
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
	assert(complete.fixed_map==JSON.parse_string(JSON.stringify(shape.frozen,"",false,true)))
	menu.open_workshop()
	var shelf = menu.shelf
	for category in W.CATEGORIES:
		shelf.open(category)
		assert(shelf.list.item_count>0,category)
		shelf.list.select(0)
		shelf._select(0)
		assert(shelf._parse()!=null,shelf.note.text)
		if shelf.kind in ["nation","activity","trait_pack"]: await _shot(shelf.kind)
		shelf.close()
	panel.open("create",Templates.create(panel.defaults,""))
	assert(not W.apply(panel,"complete",[complete],"world"))
	assert(await _ready_map())
	assert(panel.sample.frozen.biomes==shape.frozen.biomes)
	assert(not W.apply(panel,"nation",nations.values(),"world"))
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
	assert(not preload("res://game/world/world_install.gd").install(menu))
	assert(not L.list_entries("people").has("月精灵") and not L.list_entries("tile").has("微光原"))
	assert(not L.list_entries("metric").has("月影之森 · 魔力"))
	assert(worlds==L.list_entries("world"))
	print("WORKSHOP SAMPLES PASS")
	quit()
