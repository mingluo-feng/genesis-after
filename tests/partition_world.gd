extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Map = Sim.RegionWorld
const P = Map.PartitionMap.P
const Records = preload("res://game/history/records.gd")


func _init():
	var sim = Sim.new(false)
	var m = Map.new()
	var rules = P.preset("规则六边形")
	rules.overrides = {"1-2":false,"1-80":true}
	m.build_tiles("分区",0,58,80,sim.cfg.world_maps.regional,{"partition":rules})
	assert(not m.shape_error,m.shape_error)
	assert(m.index.size()==80 and m.near["区001"].has("区080") and not m.near["区001"].has("区002"))
	var saved = JSON.parse_string(JSON.stringify(m.frozen))
	var restored = Map.new()
	assert(restored.restore(saved))
	assert(restored.near==m.near and restored.district_ids==m.district_ids and restored.land==m.land)
	var d = Map.Types.examples()[0]
	var recipe = {"version":1,"scope":"全图","seed":5,"types":{d.id:d},"choices":{d.id:Map.Generator.defaults(d)}}
	var layout = Map.Generator.generate(m,recipe)
	var copy = m.with_distribution(layout)
	assert(copy.district_ids==m.district_ids and copy.near==m.near)
	assert(copy.land.values().count(d.name)==80 and m.land!=copy.land)
	var selected = Map.new()
	d.attributes["晶体"] = 125
	recipe.choices[d.id].cluster = 0
	var custom = P.preset("规则方格")
	custom.steps.insert(3,P.Steps.make("size","crystal","A.图_晶体"))
	Map.PartitionMap.prepare(selected,"作品优先",40,custom,recipe)
	assert(not selected.shape_error,selected.shape_error)
	assert(selected.partition_space.trace.crystal=="40 块 · 125.00 ～ 125.00")
	assert(selected.frozen.biomes.sites==Map.Generator.generate(selected,recipe).biomes.sites)
	assert(sim.set_world({"regions":m}) and sim.capacity==72)
	assert(sim.configure_templates(sim.catalog.initial))
	sim.start(m.key)
	sim.step()
	var replay = Records.restore(Records.store(sim))
	assert(replay and Records.fingerprint(replay)==Records.fingerprint(sim))
	assert(Records.branch(sim,1).history[1]==sim.history[1])
	var damaged = saved.duplicate(true)
	damaged.locations[0][1] = damaged.locations[1][1]
	assert(not Map.new().restore(damaged))
	var isolated = Map.new()
	rules.steps.back().expr = "0"
	rules.overrides = {}
	isolated.build_tiles("孤立",0,58,40,{},{"partition":rules})
	assert(isolated.near.values().all(func(row):return row.is_empty()))
	var water = Map.Types.natural().filter(func(row):return row.params.surface=="水域").front()
	var sea = isolated.with_distribution(Map.Generator.generate(isolated,{"version":1,"scope":"全图","seed":2,
		"types":{water.id:water},"choices":{water.id:Map.Generator.defaults(water)}}))
	assert(sea.land.values().count("水域")==40 and sea.near==isolated.near)
	var empty = Sim.new(false)
	assert(empty.set_world({"regions":sea}) and empty.capacity==0)
	assert(Map.new().restore(JSON.parse_string(JSON.stringify(sea.frozen))))
	var separate = Sim.new(false)
	assert(separate.set_world({"regions":isolated}) and separate.configure_templates(separate.catalog.initial))
	separate.start(isolated.key)
	separate.step()
	assert(Records.restore(Records.store(separate)))
	print("PARTITION WORLD PASS")
	quit()
