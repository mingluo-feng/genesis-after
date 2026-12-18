extends RefCounted
## 按实例面积递归切分像素。每次使用投影值直方图确定切线，边界同分时按行序补齐。
const P = preload("partition.gd")
const Plan = preload("group_plan.gd")
const Zones = Plan.Zones
const W = P.W
const H = P.H
var ids = PackedByteArray()
var anchors = PackedInt32Array()
var rng = RandomNumberGenerator.new()
var slots
var axis
var local_coordinates


func build(key,plan,items,types={}):
	var best = _render(key,plan,items)
	if best.has("error") or not plan.get("distribution",[]).any(func(r):return r.enabled): return best
	var solver = preload("distribution_solver.gd").new()
	solver.setup(plan,items,types,key)
	best.checks = solver.report(best)
	var order = range(items.size()+1)
	for pass_index in 3:
		if not best.checks.error and (best.checks.score<0 or best.checks.score>=99.999): break
		solver.read(best)
		var swaps = solver.optimize()
		var next = [0]
		var arranged = []
		for i in range(1,order.size()):
			var id = swaps[order[i]]
			next.append(id)
			arranged.append(items[id-1].merged({"index":id-1}))
		if next==order: break
		var candidate = _render(key,plan,arranged,items)
		if candidate.has("error"): continue
		candidate.checks = solver.report(candidate)
		if candidate.checks.quality>best.checks.quality:
			best = candidate
			order = next
		elif not best.checks.error: break
	return best


func _render(key,plan,items,original=[]):
	slots = items
	axis = plan.axis
	rng.seed = (key+"/cuts").hash()
	ids = PackedByteArray()
	ids.resize(P.SIZE)
	anchors = PackedInt32Array()
	anchors.resize(slots.size())
	var custom = plan.has("layout") and not Zones.plain(plan.layout)
	local_coordinates = custom
	var space
	if items[0].has("anchor"):
		space = Plan.Drawing.measure(plan.drawing,items)
	else:
		var issue = _zones(plan.layout,items) if custom else _cut(PackedInt32Array(range(P.SIZE)),0,slots.size())
		if issue: return {"error":issue}
		space = P.measure(ids,anchors,custom)
	if space.has("error"): return space
	if not space.has("rule_edges"): space.rule_edges = space.borders.duplicate()
	P.apply_overrides(space,{})
	space.uses_tiles = false
	space.trace = {}
	if original: items = original
	var groups = []
	for item in items: groups.append([item.row.id,item.row.name])
	space.scale_data = {"area":plan.area,"unit":plan.unit,"groups":groups}
	if plan.has("labels"): space.scale_data.labels = plan.labels.slice(0,items.size())
	if plan.has("layout"):
		space.scale_data.canvas = {"separate":plan.layout.separate,
			"zones":plan.layout.zones.map(func(z):return [z.id,z.name]),
			"members":items.map(func(s):return s.zone),"quotas":items.map(func(s):return s.pixels)}
	return space


func _zones(layout,items):
	var areas = []
	var parts = []
	for z in layout.zones:
		areas.append(0)
		parts.append([])
	for i in items.size():
		var item = items[i]
		areas[item.zone]+=item.pixels
		parts[item.zone].append({"row":item.row,"pixels":item.pixels,"index":item.get("index",i)})
	var frames = Zones.frames(layout,areas)
	for i in parts.size():
		var points = Zones.raster(frames[i])
		slots = parts[i]
		if points.size()<slots.size(): return "「%s」绘图空间不足，请减少地块或调整轮廓" % layout.zones[i].name
		var sizes = Plan.split(points.size(),slots.map(func(s):return s.pixels))
		for j in sizes.size():
			if not sizes[j]:
				sizes[sizes.find(sizes.max())]-=1
				sizes[j]=1
		for j in sizes.size(): slots[j].pixels = sizes[j]
		var issue = _cut(points,0,slots.size())
		if issue: return issue
	slots = items
	return ""


func _cut(points:PackedInt32Array,start:int,end:int):
	if end-start==1:
		var index = slots[start].get("index",start)
		var center = Vector2.ZERO
		for p in points:
			ids[p] = index+1
			center+=P.Geo.point(p)
		center/=points.size()
		var best = INF
		for p in points:
			if p<W or p>=P.SIZE-W or p%W in [0,W-1]: continue
			var delta = center.distance_squared_to(P.Geo.point(p))
			if delta<best:
				best = delta
				anchors[index] = p
		if best==INF: return "「%s」有地块过窄，无法放置中心。请增大面积或减少大小差异。" % slots[start].row.name
		return ""
	var mid = start+1
	var quota = slots[start].pixels
	while mid<end-1 and absf(quota+slots[mid].pixels-points.size()*0.5)<absf(quota-points.size()*0.5):
		quota+=slots[mid].pixels
		mid+=1
	var x0 = W
	var y0 = H
	var x1 = 0
	var y1 = 0
	for p in points:
		x0 = mini(x0,p%W)
		x1 = maxi(x1,p%W)
		y0 = mini(y0,p/W)
		y1 = maxi(y1,p/W)
	var aspect = 0.0
	var rough = 0.0
	var compact = 0.0
	var automatic = rng.randf()<0.5
	for i in range(start,end):
		var row = slots[i].row
		var weight = float(slots[i].pixels)/points.size()
		var horizontal = row.direction==1 or (row.direction==0 and automatic)
		aspect+=weight*log(row.ratio)*(1 if horizontal else -1)
		rough+=weight*row.rough*0.01
		compact+=weight*row.compact*0.01
	var width = x1-x0+1
	var height = y1-y0+1
	var across = log(float(width)/height)>aspect+rng.randf_range(-0.55,0.55)*(1-compact)
	if start==0 and end==slots.size() and axis: across = axis==1
	var amplitude = minf(width,height)*rough*0.19
	var phase = rng.randf()*TAU
	var offset = PackedInt32Array()
	var span = height if across else width
	var origin = (y0 if across else x0) if local_coordinates else 0
	for i in (H if across else W):
		var angle = float(i-origin)/span*TAU
		offset.append(roundi(amplitude*(sin(angle+phase)+0.42*sin(2.7*angle+phase)+0.2*sin(6.3*angle-phase))))
	var hist = PackedInt32Array()
	hist.resize(W*3)
	for p in points:
		var v = p%W+offset[p/W] if across else p/W+offset[p%W]
		hist[v+W]+=1
	var cut = 0
	var rest = quota
	while hist[cut]<rest:
		rest-=hist[cut]
		cut+=1
	cut-=W
	var first = PackedInt32Array()
	var second = PackedInt32Array()
	for p in points:
		var v = p%W+offset[p/W] if across else p/W+offset[p%W]
		if v<cut or (v==cut and rest>0):
			if v==cut: rest-=1
			first.append(p)
		else: second.append(p)
	var issue = _cut(first,start,mid)
	if issue: return issue
	return _cut(second,mid,end)
