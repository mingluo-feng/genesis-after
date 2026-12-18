extends SceneTree
const Plan = preload("res://map/group_plan.gd")
const Rules = Plan.Distribution
const Map = preload("res://map/region_world.gd")


func _make(plan,types):
	var m = Map.new()
	Map.PartitionMap.prepare(m,"春风",plan.total,{"grouped":1},Plan.recipe(plan,types))
	return m


func _init():
	var tile = Plan.Types.natural()[0]
	var other = Plan.Types.natural()[1]
	var types = {tile.id:tile,other.id:other}
	var plan = Plan.blank()
	var a = Plan.group(tile)
	var b = Plan.group(other)
	plan.rows = [a,b]
	plan.total = 40
	var base = _make(plan,types)
	var r = Rules.make("g/"+a.id)
	r.mode = "左侧"
	r.name = "左侧"
	plan.distribution = [r]
	var first = _make(plan,types)
	assert(not first.shape_error,first.shape_error)
	assert(first.district_ids!=base.district_ids)
	assert(first.partition_space.checks.score>60,str(first.partition_space.checks))
	var before = first.frozen.duplicate(true)
	var second = _make(JSON.parse_string(JSON.stringify(plan)),types)
	assert(second.frozen==before)
	for t in base.cells:
		assert(first.cells[t].world_area==base.cells[t].world_area)
		assert(first.cells[t].group_id==base.cells[t].group_id)
	var clone = Map.new()
	assert(clone.restore(first.frozen))
	r.enabled = false
	assert(_make(plan,types).frozen==base.frozen)
	r.enabled = true
	r.hard = true
	r.threshold = 100
	var bad = _make(plan,types)
	assert(bad.shape_error and not bad.frozen and bad.partition_space.checks.failures)
	r.hard = false
	r.mode = "公式"
	r.targets = ["t/"+b.tile]
	r.formula = "100-A.横坐标+B.面积*0+A.邻均_湿度*0"
	r.filter = "B.海拔+1"
	assert(not _make(plan,types).shape_error)
	r.formula = "1/0"
	assert(_make(plan,types).shape_error)
	r.formula = "A.不存在"
	assert(Plan.problem(plan,types))
	r.formula = "A.目标邻数*25"
	r.mode = "靠近"
	var copy = Rules.import_rule(Rules.portable(r,plan,types),plan,types)
	assert(copy.rule.id!=r.id and copy.rule.sources==r.sources)
	var corrupt = Rules.portable(r,plan,types)
	corrupt.rule.sources = ["g/missing"]
	assert(Rules.import_rule(corrupt,plan,types).has("error"))
	plan.layout = Plan.Zones.initial()
	plan.layout.zones.append(Plan.Zones.zone("东"))
	r.zone = plan.layout.zones[0].id
	var multi = _make(plan,types)
	assert(not multi.shape_error)
	for id in multi.partition_space.checks.rows[0].sources:
		assert(multi.cells[multi.regions[id].name].zone_id==r.zone)
	var global = copy.rule
	plan.distribution.append(global)
	var combined = _make(plan,types)
	assert(not combined.shape_error,combined.shape_error)
	assert(combined.partition_space.checks.rows.size()==2)
	for row in combined.partition_space.checks.rows:
		assert(row.sources.size()==10)
		for id in row.sources:
			var zone = combined.cells[combined.regions[id].name].zone_id
			assert((zone==r.zone)==(row.id==r.id))
	plan.distribution.reverse()
	assert(_make(plan,types).frozen==combined.frozen)
	plan.erase("layout")
	global.mode = "相互连接"
	global.targets = []
	global.filter = ""
	global.hard = true
	plan.distribution = [global]
	var connected = _make(plan,types)
	assert(not connected.shape_error,connected.shape_error)
	assert(connected.partition_space.checks.passed==1)
	a.vary = 40
	b.vary = 55
	plan.distribution = []
	var varied = _make(plan,types)
	for mode in Rules.PATTERNS+Rules.POSITIONS+Rules.RELATIONS:
		var pattern = Rules.make("g/"+a.id)
		pattern.mode = mode
		if mode=="涂抹范围": pattern.paint = range(Rules.COLS*8)
		if mode in Rules.RELATIONS and mode!="相互连接": pattern.targets = ["t/"+b.tile]
		plan.distribution.append(pattern)
	var mixed = _make(plan,types)
	assert(not mixed.shape_error,mixed.shape_error)
	assert(mixed.partition_space.checks.rows.size()==plan.distribution.size())
	for t in varied.cells:
		assert(mixed.cells[t].world_area==varied.cells[t].world_area)
	assert(mixed.frozen==_make(JSON.parse_string(JSON.stringify(plan)),types).frozen)
	assert(first.frozen==before)
	print("DISTRIBUTION PASS")
	quit()
