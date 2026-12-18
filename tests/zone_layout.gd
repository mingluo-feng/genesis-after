extends SceneTree
const Plan = preload("res://map/group_plan.gd")
const Zones = Plan.Zones
const Map = preload("res://map/region_world.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	var tiles = Plan.Types.natural()
	var tile = tiles.filter(func(t):return t.name=="平原地块")[0]
	var sea = tiles.filter(func(t):return t.name=="近海地块")[0]
	var types = {tile.id:tile,sea.id:sea}
	var plan = Plan.blank()
	var a = Plan.group(tile)
	var b = Plan.group(sea)
	a.vary = 35
	b.mode = 1
	b.count = 10
	plan.rows = [a,b]
	plan.total = 73
	var layout = Zones.initial()
	plan.layout = layout
	layout.zones[0].name = "甲"
	var single = Map.new()
	Map.PartitionMap.prepare(single,"空间",73,{"grouped":1},Plan.recipe(plan,types))
	assert(single.cells["区001"].zone_name=="甲" and single.district_ids.count(0)==0)
	layout.zones.append(Zones.zone("乙"))
	layout.zones.append(Zones.zone("丙"))
	layout.counts[b.id] = [7,3,0]
	layout.zones[0].shape = 1
	layout.zones[1].shape = 4
	layout.zones[1].radii[0] = 0.4
	layout.zones[2].shape = 3
	var first = Plan.resolve(plan,types,"空间")
	var data = Zones.allocation(layout,first,Plan.expand(plan,first,"空间"))
	assert(data.totals==[28,24,21] and not data.issue,data.issue)
	var membership = {}
	var graph = {}
	for separate in [false,true]:
		layout.separate = separate
		var m = Map.new()
		Map.PartitionMap.prepare(m,"空间",73,{"grouped":1},Plan.recipe(plan,types))
		assert(not m.shape_error,m.shape_error)
		assert(m.district_ids.count(0)>0)
		var clone = Map.new()
		var saved = JSON.parse_string(JSON.stringify(m.frozen))
		assert(clone.restore(saved))
		var generated = Map.new()
		var recipe = JSON.parse_string(JSON.stringify(Plan.recipe(plan,types)))
		Map.PartitionMap.prepare(generated,"空间",73,{"grouped":1},recipe)
		assert(generated.frozen==m.frozen and clone.frozen==m.frozen)
		var totals = [0,0,0]
		var area = 0.0
		for t in m.cells:
			var cell = m.cells[t]
			var zone = layout.zones.find_custom(func(z):return z.id==cell.zone_id)
			assert(zone>=0 and clone.cells[t].zone_id==cell.zone_id)
			if separate: assert(membership[t]==[zone,cell.world_area])
			else: membership[t] = [zone,cell.world_area]
			totals[zone]+=cell.area
			area+=cell.world_area
			if cell.group_id==b.id: assert(zone!=2)
			for other in m.near[t]: assert(m.cells[other].zone_id==cell.zone_id)
		assert(totals==data.areas and is_equal_approx(area,plan.area))
		if separate: assert(m.near==graph)
		if not separate:
			graph = m.near
			for frame in data.frames:
				var c = frame.box.get_center()
				layout.centers.append([c.x+2,c.y])
			var moved = Map.new()
			Map.PartitionMap.prepare(moved,"空间",73,{"grouped":1},Plan.recipe(plan,types))
			assert(moved.district_ids!=m.district_ids and moved.near==m.near)
			layout.centers.clear()
		var sim = Sim.new(false)
		assert(sim.set_world({"regions":m}) and sim.configure_templates(sim.catalog.initial))
		sim.start(m.key)
		sim.step()
		var replay = Records.restore(Records.store(sim))
		assert(replay and Records.fingerprint(replay)==Records.fingerprint(sim))
		saved.scale_data.canvas.quotas[0] = 0
		assert(not Map.new().restore(saved))
	layout.separate = false
	layout.centers = [[240,150],[240,150],[240,150]]
	assert(Plan.instances(plan,types,"空间").has("error"))
	layout.centers.clear()
	layout.counts[b.id][0] = 0
	assert(Plan.instances(plan,types,"空间").has("error"))
	layout.counts[b.id] = [10,0]
	assert(Plan.problem(plan,types))
	print("ZONE LAYOUT PASS")
	quit()
