extends SceneTree
const Map = preload("res://map/region_world.gd")
const Workshop = preload("res://game/world/workshop_map.gd")
const Generator = preload("res://map/tile_generator.gd")


func _init():
	var rules = JSON.parse_string(FileAccess.get_file_as_string("res://labs/map/regional.json"))
	rules.presets["密集群岛"] = {"sea":4,"regions":240,"relief":preload("res://map/relief.gd").PRESETS["破碎群岛"]}
	for key in rules.presets:
		var setup = rules.presets[key]
		var map = Map.new()
		map.build_tiles(key,int(setup.get("sea",rules.sea)),int(setup.get("hills",rules.hills)),int(setup.get("regions",rules.default_count)),rules,setup.get("relief",{}))
		print(key," cells ",map.cells.size()," lakes ",map.lakes.size()," deep ",map.deep.size())
		assert(0 not in map.district_ids and map.cells.size()==map.land.size())
		assert(map.cells.size()<=255 and map.cells.size()==map.index.size())
		var total = 0
		for t in map.cells:
			var c = map.cells[t]
			total+=c.area
			assert(c.area>0 and c.area==map.district_ids.count(c.id))
			assert(map.district_ids[int(c.center.y)*map.W+int(c.center.x)]==c.id)
			assert(c.near==map.near[t] and t not in c.near)
			for n in c.near: assert(t in map.cells[n].near)
			if map.lakes.has(t):
				assert(c.environment["封闭"]==100 and c.environment["水面"]==100)
				for n in c.near: assert(map.land[n]!="水域")
		assert(total==map.SIZE)
		var other = Map.new()
		assert(other.restore(map.frozen))
		assert(other.cells==map.cells and other.district_ids==map.district_ids)
		assert(JSON.stringify(other.frozen)==JSON.stringify(map.frozen))
		if key=="云海": _compatibility(map,rules)
	print("TILE SPACE PASS")
	quit()


func _compatibility(map,rules):
	var old = Map.new()
	old.build("云海",0,58,160,rules)
	old.enable_waters(Map.Deep.VERSION)
	var prior = Workshop.Native.build(old)
	var compact = Workshop.unbind_fields(prior,old,{})
	assert(compact.native_layout and not compact.has("substrate"))
	var expanded = Workshop.expand(compact,map)
	assert(expanded.objects.filter(func(o):return o.kind=="水域").size()==51)
	var current = Workshop.Native.build(map)
	var portable = Workshop.unbind_fields(current,map,{})
	assert(Workshop.expand(portable,map)==current)
	var d = Map.Types.tidal_example()
	d.erase("params")
	d.base = "森林"
	d.rules = []
	var recipe = {"version":1,"seed":0,"choices":{d.id:Generator.defaults(d)},"types":{d.id:d}}
	var layout = Generator.generate(map,recipe)
	assert(layout.terrain.size()==160 and layout.terrain.values().count(d.name)==160)
	var migrated = map.with_distribution(layout)
	var converted = Map.Types.definition(migrated,layout.terrain.keys()[0])
	assert(converted.params.forest>0 and not converted.has("base") and not converted.has("foundation"))
	assert(not layout.biomes.sites.has(map.lakes.keys()[0]))
	var restored = Map.new()
	assert(restored.restore(old.frozen) and not restored.cells and restored.district_ids==old.district_ids)
