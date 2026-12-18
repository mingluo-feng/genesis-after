extends SceneTree
## 比较同一张底图上不同来源的等价地块，覆盖默认、局部分配、正式演化和回放。
const Sim = preload("res://simulation/core/simulation.gd")
const Map = Sim.RegionWorld
const Types = Map.Types
const Gen = Map.Generator
const Records = preload("res://game/history/records.gd")


func _place(base,d):
	var plan = {"version":1,"seed":7,"scope":"森林","types":{d.id:d},"choices":{d.id:Gen.defaults(d)}}
	var result = Gen.generate(base,plan)
	assert(not result.has("error"),str(result.get("error")))
	var map = base.with_distribution(result)
	assert(map.frozen.biomes.sites.has_all(base.index.keys()))
	assert(map.frozen.pixels==base.frozen.pixels and map.cells==base.cells)
	for t in base.index:
		if base.land[t]=="森林":
			assert(map.land[t]==Types.display_name(d) and Types.definition(map,t).id==d.id)
		else: assert(Types.definition(map,t)==Types.definition(base,t))
	return map


func _start(map):
	var w = Sim.new(false)
	assert(w.set_world({"regions":map}))
	assert(w.configure_templates(w.catalog.initial))
	w.start(map.key)
	return w


func _init():
	var config = Sim.new(false).cfg.world_maps.regional
	var base = Map.new()
	base.build_tiles("云海",0,58,80,config)
	assert(base.frozen.locations.all(func(row):return row.size()==2))
	var t = base.land.find_key("森林")
	assert(t and base.frozen.biomes.sites.size()==base.cells.size())
	var broken = base.frozen.duplicate(true)
	broken.biomes.sites.erase(t)
	assert(not Map.new().restore(broken))
	var plain = Types.natural().filter(func(d):return d.name=="平原地块").front()
	var copy = plain.duplicate(true)
	copy.name = "风原"
	copy.id = Types.identity(copy.name)
	var a = _start(_place(base,plain))
	var b = _start(_place(base,copy))
	assert(a.land[t]=="平原" and b.land[t]==copy.name and base.land[t]=="森林")
	assert(a.local_state.tiles[t].land_template==plain.id and b.local_state.tiles[t].land_template==copy.id)
	for year in 3:
		for key in a.land:
			var left = a.local_state.tiles[key].duplicate(true)
			var right = b.local_state.tiles[key].duplicate(true)
			for tile in [left,right]:
				tile.erase("land_template")
				tile.land.erase("terrain")
				tile.land.erase("name")
			assert(left==right,key)
		assert(a.surface_cycle.state.tiles==b.surface_cycle.state.tiles)
		assert(a.nations==b.nations)
		a.step()
		b.step()
	# 单个模板可以改变生产参数及属性，无需另挂编辑器或国家脚本。
	copy.params.food_capacity = 137
	copy.attributes = {"晶体":2}
	copy.rules = [{"enabled":true,"every":1,"when":"","sign":"=","threshold":0,"target":"晶体","op":"增加","amount":3}]
	var custom = _place(base,copy)
	var c = _start(custom)
	assert(c.local_state.tiles[t].land.food_capacity==137)
	c.step()
	assert(Types.inspect(c,c.history[1],t).attributes["晶体"]==5)
	var loaded = Records.restore(Records.store(c))
	assert(loaded and Records.fingerprint(loaded)==Records.fingerprint(c))
	# 局部修改同名定义时，范围外仍保留旧版。
	var version = plain.duplicate(true)
	version.params.food_capacity = 77
	var part = _place(base,version)
	var other = base.land.find_key("平原")
	assert(part.tile_layout(100,0).tiles[other].land.food_capacity==plain.params.food_capacity)
	assert(part.tile_layout(100,0).tiles[t].land.food_capacity==77)
	assert(Map.new().restore(part.frozen))
	# 全图只放一件自制作品。没有隐藏的第二套地块，水面仍按高程判断。
	var lone = copy.duplicate(true)
	lone.params = Types.Profile.blank()
	var all = {"version":3,"seed":0,"scope":"全图","types":{lone.id:lone},"choices":{lone.id:{"weight":1}}}
	var single = base.with_distribution(Gen.generate(base,all))
	assert(single.frozen.biomes.types.keys()==[lone.id] and single.production_templates(100).keys()==[lone.id])
	assert(single.land.values().count("水域")==base.land.values().count("水域"))
	assert(single.frozen.biomes.sites.values().all(func(id): return id==lone.id))
	var solo = _start(single)
	solo.step()
	assert(Records.restore(Records.store(solo)))
	# 上一版的阈值与基底直接从原记录复原，不改写原件。
	var prior = base.frozen.duplicate(true)
	prior.tile_model = {"mountain":0.24,"forest":0.4}
	for d in prior.biomes.types.values():
		d.erase("params")
		var kind = Types.Bases.KINDS.keys().filter(func(key):return Types.Bases.KINDS[key][0]==Types.display_name(d)).front()
		d.foundation = {"id":kind,"values":{}}
	var v1 = Map.new()
	assert(v1.restore(prior) and not v1.independent() and v1.frozen==prior)
	var replay = _start(v1)
	replay.step()
	assert(Records.restore(Records.store(replay)))
	var old = Map.new()
	old.build_legacy("云海",0,58,80,config)
	var restored = Map.new()
	assert(restored.restore(old.frozen) and restored.land==old.land and restored.frozen==old.frozen)
	print("UNIFIED TILES PASS")
	quit()
