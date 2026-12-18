extends SceneTree
const Plan = preload("res://map/group_plan.gd")
const Map = preload("res://map/region_world.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	var tile = Plan.Types.natural().filter(func(d):return d.name=="平原地块").front()
	var types = {tile.id:tile}
	var plan = Plan.blank()
	var weighted = Plan.blank()
	weighted.rows = [Plan.group(tile),Plan.group(tile)]
	weighted.rows[1].weight = 3
	assert(Plan.resolve(weighted,types,"分配").counts.values()==[50,150])
	var a = Plan.group(tile)
	var b = Plan.group(tile)
	var c = Plan.group(tile)
	plan.rows = [a,b,c]
	b.area_mode = 1
	b.share = 30
	a.mode = 1
	a.count = 50
	b.mode = 2
	b.low = 20
	b.high = 30
	plan.unit = "顷"
	var r = Plan.resolve(plan,types,"群山")
	assert(r.areas[a.id]==3500 and r.areas[c.id]==3500)
	assert(r.counts[a.id]==50 and r.counts[b.id]>=20 and r.counts[b.id]<=30)
	c.area_mode = 1
	c.share = 80
	assert(Plan.resolve(plan,types,"群山").has("error"))
	c.enabled = false
	assert(Plan.resolve(plan,types,"群山").has("error"))
	b.mode = 0
	assert(Plan.resolve(plan,types,"群山").areas[a.id]==7000)
	b.minimum = 30
	assert(Plan.resolve(plan,types,"群山").has("error"))
	b.minimum = 5
	b.maximum = 35
	b.vary = 40
	var recipe = Plan.recipe(plan,types)
	var first = Map.new()
	Map.PartitionMap.prepare(first,"群山",200,{"grouped":1},recipe)
	assert(not first.shape_error,first.shape_error)
	var second = Map.new()
	var parsed = JSON.parse_string(JSON.stringify(recipe))
	Map.PartitionMap.prepare(second,"群山",200,{"grouped":1},parsed)
	assert(first.district_ids==second.district_ids)
	var copied = Map.new()
	assert(copied.restore(JSON.parse_string(JSON.stringify(first.frozen))))
	var total = 0.0
	for t in first.cells:
		var cell = first.cells[t]
		assert(cell.area_unit=="顷" and cell.world_area==copied.cells[t].world_area)
		assert(first.near[t]==copied.near[t])
		if cell.group_id==b.id:
			assert(cell.world_area>=5 and cell.world_area<=35)
			total+=cell.world_area
	assert(is_equal_approx(total,3000))
	var sim = Sim.new(false)
	assert(sim.set_world({"regions":first}) and sim.configure_templates(sim.catalog.initial))
	sim.start(first.key)
	sim.step()
	var replay = Records.restore(Records.store(sim))
	assert(replay and replay.geography.cells["区001"].area_unit=="顷")
	assert(Records.fingerprint(replay)==Records.fingerprint(sim))
	assert(Records.branch(sim,1).history[1]==sim.history[1])
	var before = first.frozen.duplicate(true)
	b.direction = 1
	b.ratio = 5
	var other = Map.new()
	Map.PartitionMap.prepare(other,"群山",200,{"grouped":1},Plan.recipe(plan,types))
	assert(other.district_ids!=first.district_ids and first.frozen==before)
	parsed.groups.rows[0].tile = "missing"
	assert(Map.Generator.problem(parsed))
	print("GROUP PLAN PASS")
	quit()
