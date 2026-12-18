extends SceneTree
const Records = preload("res://game/history/records.gd")
const Sim = Records.Sim
const K = Sim.Genesis

func _init():
	var w = Sim.new(false)
	var data = Sim.RegionWorld.new()
	data.build("树",6,58,80,w.cfg.world_maps.regional)
	var spatial = Sim.RegionWorld.new()
	spatial.build_tiles("山地",6,58,80,w.cfg.world_maps.regional)
	assert(geometry(spatial))
	var part = Sim.RegionWorld.new()
	part.build_tiles("方格",6,58,12,w.cfg.world_maps.regional,{"partition":Sim.RegionWorld.PartitionMap.P.preset("规则方格")})
	assert(geometry(part))
	var template = preload("res://game/world/world_templates.gd").create({"regions":12},"月影之森")
	assert(template.genesis==preload("res://game/world/world_templates.gd").create({"regions":12},"月影之森").genesis)
	var example = Sim.RegionWorld.new()
	Sim.RegionWorld.PartitionMap.prepare(example,template.key,12,template.relief.partition,template.generator)
	var program = K.new()
	program.found({"master":"sample","world_setup":template,"geography":example,"land":example.land,"order":[],"local_state":{"species":{}}})
	var magic = template.genesis.defs.keys()[0]
	var sites = example.frozen.biomes.sites
	var checked = {}
	for tid in sites:
		var tile = template.world_tiles[sites[tid]]
		if tile.name=="落星岭": continue
		var value = 60 if tile.name=="微光原" else 300
		assert(program.peek("tile/"+tid,magic)==value and not tile.attributes.has("魔力"))
		checked[value] = tid
	assert(checked.size()==2)
	program.objects["tile/"+checked[300]].values[magic] = 290
	assert(not program.advance(1) and program.peek("tile/"+checked[300],magic)==300)
	print("TEMPLATE PASS")
	var outline = preload("res://map/outline_space.gd").generate("外轮廓",[[0.1,0.2],[0.8,0.4],[0.9,0.95],[0.45,0.7],[0.1,0.9]],18)
	var drawn = Sim.RegionWorld.new()
	assert(drawn.restore_space(JSON.parse_string(JSON.stringify(outline))) and drawn.district_ids[0]==0)
	assert(geometry(drawn))
	var p = K.Pack.blank()
	var attr = K.A.define(p.defs,{"name":"魔力","type":"int","base":null})
	var rid = K.A.uuid()
	p.rules[rid] = {"select":{"path":["*"],"kind":"tile","limit":3,"order":"random"},
		"actions":[{"op":"add","attr":attr,"expr":10}]}
	p.objects["world"] = {"kind":"world","rules":[rid]}
	p.traits[K.A.uuid()] = {"rules":[rid]}
	p.templates["seed"] = {"kind":"entity"}
	assert(not K.Pack.problem(p))
	assert(w.set_world({"regions":data,"genesis":p}))
	assert(w.configure_templates(w.catalog.initial))
	w.start("树")
	var tid = p.traits.keys()[0]
	# 从同一份开局模拟当前年度装卸，核对预览、重复提交、历史和分支。
	var mount = [{"op":"装配特性","target":"world","definition":tid,"origin":""}]
	var untouched = Records.fingerprint(w)
	assert(w.preview_evolution(mount).ok and untouched==Records.fingerprint(w))
	assert(w.apply_evolution(mount).ok and not w.apply_evolution(mount).ok)
	assert(not w.history[0].genesis.objects.world.traits)
	assert(w.genesis.objects.world.traits==[tid])
	var saved = Records.restore(Records.store(w))
	assert(saved and Records.fingerprint(saved)==Records.fingerprint(w))
	var place = [{"op":"放置实体","target":"tile/"+data.land.keys()[0],"definition":"seed","origin":""}]
	assert(w.apply_evolution(place).ok)
	var entity = w.genesis.objects.keys().filter(func(k):return w.genesis.objects[k].kind=="entity")[0]
	assert(w.apply_evolution([{"op":"移除实例","target":entity,"definition":"","origin":""}]).ok)
	assert(not w.genesis.objects.has(entity+"/location"))
	var stamp = Records.fingerprint(w)
	var snapshot = w.snapshot()
	snapshot.genesis.objects.clear()
	assert(Records.fingerprint(w)==stamp)
	w.step()
	var metrics = preload("res://map/map_metrics.gd")
	var row = metrics.preset("attr/"+attr)
	assert(metrics.valid(row))
	var fingerprint = Records.fingerprint(w)
	var columns = metrics.project(w.history.back(),[row],null)
	assert(columns[row.source].size()==3)
	assert(metrics.palette(data,columns,[row]))
	row.enabled = false
	assert(not metrics.palette(data,columns,[row]))
	assert(fingerprint==Records.fingerprint(w))
	assert(w.annual.genesis.requests.size()==3)
	assert(w.history[0].genesis.objects.values().all(func(h):return not h.values))
	w.step()
	var before = Records.fingerprint(w)
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(restored)==before)
	var branch = Records.branch(w,1)
	assert(branch)
	branch.step()
	assert(branch.history.back().genesis==w.history.back().genesis)
	assert(Records.restore(Records.store(branch)) and Records.fingerprint(w)==before)
	print("GENESIS LIVE OK · ",OS.get_user_data_dir())
	quit()

func geometry(map):
	var space = map.space_copy()
	assert(not space.has("biomes"))
	var restored = Sim.RegionWorld.new()
	assert(restored.restore_space(JSON.parse_string(JSON.stringify(space))))
	assert(restored.near==map.near and restored.district_ids==map.district_ids)
	var g = Sim.RegionWorld.Generator
	var recipe = {"version":1,"seed":0,"types":{},"choices":{},"basis":"area","scope":"全图"}
	for tile in g.Types.natural().slice(0,2):
		recipe.types[tile.id] = tile
		recipe.choices[tile.id] = g.defaults(tile)
	for basis in ["area","count"]:
		recipe.basis = basis
		var layout = g.generate(restored,recipe)
		assert(not layout.has("error"))
		var updated = restored.with_distribution(layout)
		assert(updated.near==map.near and updated.district_ids==map.district_ids)
		var frozen = Sim.RegionWorld.new()
		assert(frozen.restore(JSON.parse_string(JSON.stringify(updated.frozen))) and frozen.near==map.near)
	var p = K.Pack.blank()
	var m = K.A.define(p.defs,{"name":"魔力","type":"int","base":0})
	var id = map.frozen.biomes.sites.values().front()
	p.tile_types = {id:{"kind":"tile","initial":{m:500}}}
	p.objects["country/spare"] = {"kind":"country"}
	p.objects["entity"] = {"kind":"entity"}
	p.objects["owns"] = {"kind":"relation","edge":"owner","from":"entity","to":"country/spare"}
	var kernel = K.new()
	kernel.found({"master":"seed","world_setup":{"genesis":p},"geography":map,"land":map.land,"order":[],"local_state":{"species":{}}})
	assert(not kernel.objects.has("country/spare") and not kernel.objects.has("owns") and kernel.objects.has("entity"))
	var sites = map.frozen.biomes.sites
	for t in sites: assert(kernel.peek("tile/"+t,m)==(500 if sites[t]==id else 0))
	print("SPACE PASS ",map.land.size())
	return true
