extends SceneTree
const Catalog = preload("res://simulation/tiles/entities/catalog.gd")
const Editor = preload("res://game/editors/tiles/entities/editor.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const Space = preload("res://simulation/tiles/entities/space.gd")
const Uses = preload("res://simulation/tiles/entities/uses.gd")
const Settlements = preload("res://simulation/tiles/entities/settlements.gd")
const Facilities = preload("res://simulation/tiles/entities/facilities.gd")
const Development = preload("res://simulation/tiles/development.gd")
const Records = preload("res://game/history/records.gd")
const Feed = preload("res://simulation/tiles/entities/map_feed.gd")


func _init():
	var pack = Catalog.defaults()
	assert(Catalog.problem(pack) == "")
	for key in ["bad","duplicate","missing","range","script","nan","kind","invalid"]:
		var bad = pack.duplicate(true)
		match key:
			"bad": bad.format = "tile-entities-2"
			"duplicate": bad.definitions.append(bad.definitions[0])
			"missing": bad.definitions[4].when.requires = ["absent"]
			"range": bad.definitions[0].pace = -1
			"script": bad.definitions[0].script = "file"
			"nan": bad.definitions[0].effects.food_capacity = NAN
			"kind": bad.definitions[0].kind = "other"
			"invalid": bad.definitions[3].tiers[0].min = 200
		assert(Catalog.problem(bad) != "" and not Sim.new(false).set_world({"entities":bad}))
	print("CATALOG PASS")
	var world = Sim.new()
	world.start("云海")
	var space = Space.new(world.geography)
	var defs = {}
	for d in pack.definitions: defs[d.id] = d
	for t in space.regions:
		var region = space.regions[t]
		assert(region.area == world.surface_cycle.state.tiles[t].nature.area)
		var adjacent = world.geography.natural_neighbors(t)
		adjacent.sort()
		assert(region.neighbors == adjacent,t)
		for other in adjacent:
			if t < other:
				var line = space.paths[Space.path_key(t,other)]
				assert(line[0] == region.center and line[-1] == space.regions[other].center)
		for p in region.ground: assert(world.geography.ids[p] == world.geography.index[t])
	for path in space.paths.values():
		for i in range(1,path.size()): assert(path[i]-path[i-1] in Sim.RegionWorld.CARDINAL)
	var r = space.regions[world.capital_site(world.order[0])]
	var filled = {"grove":{"cells":r.site}}
	var slots = Space.occupied(filled,defs)
	assert(Space.site_cells(r,slots,defs.village).is_empty())
	defs.village = defs.village.duplicate(true)
	defs.village.overlap = ["grove"]
	filled.village = {"cells":Space.site_cells(r,slots,defs.village)}
	assert(Space.area(r,filled,defs).shared == 1)
	print("SPACE PASS ",space.regions.size()," regions, ",space.paths.size()," paths")
	assert(Space.path_key("a/b","c") != Space.path_key("a","b/c"))
	var rule = {"when":{"owners":["A"],"terrain":["plain"],"species":{"elf":10},
		"nearby":["road"],"requires":["grove"],"excludes":["field"],"min":{"rain":400},"max":{"rain":800}}}
	var facts = {"owner":"A","terrain":"plain","people":{"elf":10},"rain":400}
	assert(Catalog.matches(rule,facts,{"grove":true},{"road":true}))
	assert(not Catalog.matches(rule,facts,{"grove":true,"field":true},{"road":true}))
	assert(not Catalog.matches(rule,facts,{"grove":true},{}))
	facts.rain = 801
	assert(not Catalog.matches(rule,facts,{"grove":true},{"road":true}))
	var f = {"population":100,"farmers":80,"harvest":100,"capacity":200,"owner":"A","cover":700,"soil":90,"cleared":0}
	var items = {}
	var events = []
	for i in 10: Uses.evolve(r,defs,items,f,{},{},i,events)
	assert(items.has_all(["field","pasture","grove"]))
	var original = items.field.cells.duplicate()
	var grove = items.grove.cells.size()
	f.harvest = 0
	f.farmers = 0
	Uses.evolve(r,defs,items,f,{},{},11,events)
	assert(items.field.status == "fallow" and items.field.cells == original)
	for i in range(12,35):
		Uses.evolve(r,defs,items,f,{},{},i,events)
		Space.area(r,items,defs)
	assert(not items.has("field") and not items.has("pasture") and items.grove.cells.size() > grove)
	print("LAND PASS cultivation / fallow / abandonment / recovery")
	f.population = 500
	for year in range(35,38): Settlements.evolve(r,defs,items,f,{},{},year,events)
	var anchor = items.village.cells[0]
	assert(items.village.level == 3 and items.village.cells.size() == 3)
	f.population = 50
	for year in range(38,42): Settlements.evolve(r,defs,items,f,{},{},year,events)
	assert(items.village.level == 2)
	f.population = 0
	for year in range(42,50): Settlements.evolve(r,defs,items,f,{},{},year,events)
	assert(items.village.status == "ruin" and items.village.cells.size() == 1)
	f.owner = "B"
	f.population = 80
	Settlements.evolve(r,defs,items,f,{},{},50,events)
	assert(items.village.rebuilt == 50 and items.village.since == 35 and items.village.founder == "A")
	assert(items.village.cells[0] == anchor and items.village.level == 1)
	print("SETTLEMENT PASS expansion / decline / vacancy / rebuild / original founder")
	_works(defs)
	_integrated(world,pack)
	_example(world)
	print("ENTITY CHECKS PASS")
	quit()


func _works(defs):
	var items = {}
	var f = {"population":80}
	var events = []
	for year in range(1,4):
		var plan = {"farmers":5,"workers":0,"materials_used":0}
		Development.facilities({"owner":"A","materials":1 if year==1 else 2},plan,
			{"granary":{"workers":3,"materials":2,"maintain":false,"cells":PackedInt32Array([3])}})
		assert(plan.farmers+plan.workers == 5)
		assert(plan.materials_used == (0 if year==1 else 2))
		Facilities.finish(defs,items,f,year,plan.facilities,events)
		if year==1: assert(items.is_empty())
		if year==2: assert(items.granary.status == "building")
	assert(items.granary.status == "active")
	for i in range(4,11): Facilities.finish(defs,items,f,i,{},events)
	assert(items.granary.status == "ruin")
	print("WORKS PASS materials / crew / construction / disrepair")


func _integrated(base,pack):
	var world = Sim.new(false)
	assert(world.set_world({"regions":base.geography,"entities":pack}))
	assert(world.configure(base.races,base.order))
	world.start(base.master)
	var cycle = world.surface_cycle.entities
	assert(not base.history[0].has("entities") and Feed.read(base.history[0]).is_empty())
	var opening = world.history[0].duplicate(true)
	var made = 0
	var links = 0
	var started = Records.fingerprint(world)
	world.preview(world.nations[world.order[0]],[60,40,0])
	assert(Records.fingerprint(world) == started and cycle.year == 0)
	for year in range(1,21):
		world.step()
		assert(cycle.year == year)
		links += cycle.routes.size()
		for t in cycle.places:
			var p = cycle.places[t]
			assert(p.area.remaining >= 0)
			for e in p.events:
				if e.has("workers"): made += e.workers
		assert(world.annual.materials_before == world.annual.materials_after+world.annual.materials_used)
	assert(made > 0 and links > 0)
	print("INTEGRATION PASS worker-years=",made," links=",links)
	assert(world.history[0] == opening)
	var stamp = Records.fingerprint(world)
	var frame = world.history.back()
	var view = Feed.read(frame)
	assert(view.year == frame.round and view.layers.size() == 5)
	for layer in Feed.LAYERS:
		assert(not view.layers[layer].is_empty(),layer)
		for item in view.layers[layer]:
			if layer == "route":
				assert(item.path.size() >= 2)
				var a = cycle.places[item.a].facts.owner
				assert(item.open == (a != "" and a == cycle.places[item.b].facts.owner))
			else:
				for p in item.cells: assert(world.geography.ids[p] == world.geography.index[item.tile])
	var custom = Feed.read(frame,["settlement"],3,{"settlement":"custom_town"})
	assert(custom.layers.size() == 1 and custom.layers.settlement.front().brush == "custom_town")
	custom.layers.settlement.front().cells[0] = -1
	view.layers.route.front().path[0] = -1
	assert(Records.fingerprint(world) == stamp and Feed.read(frame).layers.settlement.front().cells[0] >= 0)
	var save = Records.store(world)
	var replay = Records.restore(save)
	assert(replay != null and replay.history == world.history)
	var branch = Records.branch(world,6)
	assert(branch != null)
	branch.step()
	assert(branch.history.back().entities == world.history[7].entities and Records.fingerprint(world)==stamp)
	var args = OS.get_cmdline_user_args()
	var folder = args[0] if args.size() else "user://"
	var file = FileAccess.open(folder.path_join("example-layers.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(Feed.read(frame)))
	file.close()
	print("MAP FEED PASS 5 layers / replay / branch / isolation")


func _example(base):
	var pack = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/tiles/entities/林居与水磨坊.json"))
	assert(Catalog.problem(pack) == "")
	var world = Sim.new(false)
	assert(world.set_world({"regions":base.geography,"entities":pack}))
	assert(world.configure(base.races,base.order))
	world.start(base.master)
	var cycle = world.surface_cycle.entities
	var mills = 0
	var checked = false
	for year in range(1,101):
		world.step()
		assert(year == cycle.year and year == world.history.back().entities.year)
		assert(world.annual.materials_before == world.annual.materials_after+world.annual.materials_used)
		var frame = world.history.back()
		var rows = Feed.read(frame,["facility"],2,{"watermill":"mill_ink"}).layers.facility
		for row in rows:
			if row.type != "watermill" or row.status != "active": continue
			mills += 1
			if checked: continue
			assert(row.brush == "mill_ink")
			var distant = Feed.read(frame,["facility"],1).layers.facility
			assert(distant.all(func(q):return q.type != "watermill"))
			var generic = Feed.read(frame,["facility"],2).layers.facility
			assert(generic.any(func(q):return q.type == "watermill" and q.brush == "facility"))
			var options = {"modifiers":{}}
			cycle.prepare(world.local_state,options)
			var key = "entity/watermill/"+row.tile
			if options.modifiers.has(key):
				assert(options.modifiers[key].add.yield_percent == 3)
				checked = true
	assert(checked and mills > 0)
	print("CUSTOM PASS 100 years / active mill-years=",mills," / zoom / symbol fallback / production")
