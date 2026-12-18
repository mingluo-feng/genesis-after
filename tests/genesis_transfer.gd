extends "res://tests/workshop.gd"
const W = preload("res://game/world/works.gd")
const T = preload("res://game/world/world_templates.gd")

func extract(kind,owner="world"):
	var shelf = menu.shelf
	var category = "基础地块库" if kind=="tile" else "地图库"
	shelf.open(category,panel)
	var i = W.CATEGORIES[category].keys().find(kind)
	shelf.subtype.select(i)
	shelf._kind(i)
	for j in shelf.hosts.item_count:
		if shelf.hosts.get_item_metadata(j)==owner: shelf.hosts.select(j)
	shelf._extract()
	var data = shelf._parse()
	assert(data!=null,shelf.note.text)
	shelf.close()
	return data

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.open_workshop()
	menu.tools["世界模板"].pressed.emit()
	menu.worlds.starts["月影之森"].pressed.emit()
	assert(await _ready_map())
	var map = panel.sample
	var magic = T.IDS["月影之森"].defs["魔力"]
	var key = map.land.keys()[0]
	panel.genesis_pack.objects["tile/"+key] = {"kind":"tile","initial":{magic:123}}
	var overlay = W.Layers.Metrics.preset("attr/"+magic)
	assert(W.Views.missing_attribute([overlay],{}) and not W.Views.missing_attribute([overlay],panel.genesis_pack.defs))
	var combination = W.Views.presets()["农业观察"]
	combination.rows = [overlay]
	assert(W.L.save("view","魔力视图",combination))
	assert(not panel.layers.save_local("view","魔力视图",combination))
	panel.layers.reload_views()
	assert(panel.layers.entries.has("魔力视图") and not W.L.list_entries("view").has("魔力视图"))
	var item = extract("tile","type/"+T.Types.identity("微光原"))
	assert(item.genesis.defs.keys()==[magic] and not item.genesis.objects)
	var complete = extract("complete")
	assert(complete.genesis.objects.size()==1 and complete.genesis.objects["tile/"+key].initial[magic]==123)
	var no_types = map.frozen.duplicate(true)
	no_types.erase("biomes")
	var native = W.complete_map(panel.frozen_draft(),{"frozen":no_types})
	assert(native.genesis.objects["tile/"+key].initial[magic]==123 and not native.genesis.get("tile_types",{}))
	var space = extract("space")
	assert(not space.has("genesis") and not space.fixed_map.has("biomes"))
	var fill = extract("fill")
	assert(not fill.has("regions") and fill.genesis.defs.has(magic) and not fill.genesis.objects)
	var invalid = fill.duplicate(true)
	invalid.choices.values()[0].formula = "1 / (A.随机 - A.随机)"
	var saved_draft = panel.frozen_draft()
	assert(W.apply(panel,"fill",[invalid],"world")!="" and panel.frozen_draft()==saved_draft)
	for basis in ["area","count"]:
		fill.basis = basis
		var reason = W.apply(panel,"fill",[fill],"world")
		assert(not reason,str(reason))
		assert(await _ready_map())
		assert(panel.sample.near==map.near and panel.sample.district_ids==map.district_ids)
		print("REFILL PASS ",basis)
	panel.open("create",T.create(panel.defaults,""))
	assert(not W.apply(panel,"tile",[item],"world"))
	assert(panel.genesis_pack.defs.has(magic))
	var issue = W.apply(panel,"complete",[complete],"world")
	assert(not issue,str(issue))
	assert(await _ready_map())
	assert(panel.sample.near==map.near and panel.sample.frozen.biomes==map.frozen.biomes)
	assert(panel.genesis_pack.objects["tile/"+key].initial[magic]==123)
	assert(panel.world_tiles.has_all(complete.fixed_map.biomes.types.keys()))
	var fake = W.example("trait_pack",panel)
	fake.rules.values()[0].select = {"id":"group/missing"}
	assert(W.apply(panel,"trait_pack",[fake],"world").contains("找不到指定对象"))
	var prior = panel.frozen_draft()
	var broken = complete.duplicate(true)
	broken.genesis.defs[magic].base = 4
	assert(W.apply(panel,"complete",[broken],"world")!="" and prior==panel.frozen_draft())
	var layer = W.example("relations",panel)
	assert(W.apply(panel,"relations",[layer],"world"))
	var local = panel.layers.snapshot()
	local.relations = [layer]
	panel.layers.apply_view(local)
	assert(panel.layers.snapshot().relations[0].edge=="location")
	var frame = {"genesis":{"objects":{"edge":{"kind":"relation","from":"tile/"+key,"to":"tile/"+map.land.keys()[1],"edge":"location"}}}}
	var lines = preload("res://map/relation_lines.gd").project(map,frame,[layer])
	assert(lines.size()==1)
	var templates = T.create(panel.defaults,"月影之森")
	panel.open("create",templates)
	assert(await _ready_map())
	panel.checks.values()[0].button_pressed = true
	var sim = panel.prepare_world(panel.frozen_draft())
	assert(sim and sim.genesis)
	var invalid_plan = panel.frozen_draft().duplicate(true)
	invalid_plan.genesis.rules.values()[0].select = {"id":"group/missing"}
	assert(not panel.prepare_world(invalid_plan))
	var before = Records.fingerprint(sim)
	var land = sim.geography.frozen.biomes.sites
	var first = land.keys()[0]
	var kind = land[first]
	var group_id = sim.geography.cells[first].group_id
	assert(sim.genesis.select_targets("world",{"id":"type/"+kind},"s").size()==land.values().count(kind))
	assert("tile/"+first in sim.genesis.select_targets("world",{"id":"group/"+group_id},"s"))
	for id in land:
		var tile = templates.world_tiles[land[id]]
		if tile.name=="月影林": assert(sim.genesis.peek("tile/"+id,magic)==300)
	var Package = preload("res://game/world/world_package.gd")
	assert(not Package.export_world("user://official.world",panel))
	var read = Package.read("user://official.world",panel)
	assert(read.has("data"),str(read.get("error","")))
	assert(read.data.genesis.defs.has(magic) and Records.fingerprint(sim)==before)
	screen.saved_collection.open_source(read,"世界包")
	var maps = screen.saved_collection.entries.filter(func(e): return e.kind=="complete")
	assert(maps.size()==1 and maps[0].value.fixed_map.biomes.sites==land)
	assert(maps[0].value.genesis.defs.has(magic) and not maps[0].value.has("generator"))
	screen.saved_collection.hide()
	sim.step()
	var restored = Records.restore(Records.store(sim))
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(sim))
	print("GENESIS TRANSFER PASS")
	quit()
