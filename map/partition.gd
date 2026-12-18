extends RefCounted
## 生成器只处理中心、空间归属和逻辑邻接。编号从 1 开始，0 留给未分配位置。
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const Geo = preload("res://map/geography.gd")
const W = Geo.W
const H = Geo.H
const SIZE = Geo.SIZE
const VERSION = "partition-1"
const Steps = preload("partition_steps.gd")
const PRESETS = Steps.PRESETS


static func preset(title):
	return Steps.preset(title)


static func compile(rules):
	return Steps.compile(rules)


static func pair_key(i,j):
	return "%d-%d" % [mini(i,j),maxi(i,j)]


static func _spread(count:int,rng:RandomNumberGenerator,density:int):
	# 在独立候选池中逐次选取离已有中心最远的位置。
	var pool = PackedVector2Array()
	var distances = PackedFloat32Array()
	for k in count*density:
		pool.append(Vector2(rng.randf_range(4,W-4),rng.randf_range(4,H-4)))
		distances.append(INF)
	var centers = PackedVector2Array([pool[0]])
	while centers.size()<count:
		var last = centers[-1]
		var best = 0
		for j in pool.size():
			distances[j] = minf(distances[j],pool[j].distance_squared_to(last))
			if distances[j]>distances[best]: best = j
		centers.append(pool[best])
	return centers


static func _initial(count,seed_text,rules,types,attributes):
	var columns = roundi(sqrt(count*float(W)/H))
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_text.hash()
	var cells = []
	for i in count:
		var shape = rules.shapes.get(types[i] if types else "",[100,100])
		var a = {"行":i/columns,"列":i%columns,"行数":ceili(float(count)/columns),"列数":columns,
			"编号":i+1,"数量":count,"奇数行":(i/columns)%2,"邻数":0,"面积权重":shape[0],"长宽比":shape[1],
			"@x":rng.randf(),"@y":rng.randf()}
		if attributes:
			for field in attributes[i]: a["图_"+field] = attributes[i][field]
		cells.append(a)
	return cells


static func _positions(cells):
	var centers = PackedVector2Array()
	for a in cells: centers.append(Vector2(a["横坐标"],a["纵坐标"]))
	return centers


static func _fit(cells):
	var centers = _positions(cells)
	var bounds = Rect2(centers[0],Vector2.ZERO)
	for p in centers: bounds = bounds.expand(p)
	var scale = minf(W/(bounds.size.x+1),H/(bounds.size.y+1))
	for i in cells.size(): centers[i] = (centers[i]-bounds.get_center())*scale+Vector2(W,H)*0.5
	return centers


static func _divide(seed_text,cells,path,weights):
	var centers = _positions(cells)
	var anchors = PackedInt32Array()
	var scales = PackedVector2Array()
	for i in cells.size():
		var c = centers[i]
		if c.x<1 or c.x>=W-1 or c.y<1 or c.y>=H-1: return {"error":"第 %d 块中心越界，可先等比铺开" % (i+1)}
		var p = int(c.y)*W+int(c.x)
		if p in anchors: return {"error":"第 %d 块与已有中心重合，请调整坐标公式" % (i+1)}
		anchors.append(p)
		var ratio = cells[i]["长宽比"]*0.01
		var size = cells[i]["面积权重"]*0.01
		scales.append(Vector2(1.0/sqrt(size*ratio),sqrt(ratio/size)))
	var ids = _allocate(seed_text,centers,anchors,scales,path,weights)
	return measure(ids,anchors)


# 每步读取上一步结果。地块公式只写自身，关系步骤遍历无序对，统一提交邻居数。
static func build(seed_text:String,count:int,rules,types=[],attributes=[]):
	var code = compile(rules)
	if code.has("error"): return code
	if count<1 or count>240 or (types and types.size()!=count) or (attributes and attributes.size()!=count):
		return {"error":"地块总数无效"}
	var cells = _initial(count,seed_text,rules,types,attributes)
	var weights = PackedInt32Array()
	weights.resize(101)
	weights.fill(1)
	var out = {}
	var links = {}
	var trace = {}
	for step in code.steps:
		var s = step.row
		var rng = RandomNumberGenerator.new()
		rng.seed = seed_text.hash() if s.id=="spread" else JSON.stringify([seed_text,s.id]).hash()
		var summary = ""
		if s.op in Steps.OBJECT_OPS:
			var target = Steps.TARGET.get(s.op,s.name)
			var changed = 0
			var low = INF
			var high = -INF
			for a in cells:
				a["随机"] = a.get("@"+s.id,rng.randf())
				var scope = {"A":a}
				var gate = Formula.calc(step.when,scope) if step.has("when") else 1.0
				var prefix = step.label+" · 地块 %d " % a["编号"]
				if not is_finite(gate): return {"error":prefix+"条件除零或溢出"}
				if gate<=0: continue
				var v = Formula.calc(step.expr,scope)
				if not is_finite(v) or absf(v)>1e9: return {"error":prefix+"除零或超限"}
				if s.op in ["ratio","size"] and (v<1 or v>1000): return {"error":prefix+"权重或长宽比须在 1～1000"}
				a[target] = v
				low = minf(low,v)
				high = maxf(high,v)
				changed+=1
			summary = "%d 块 · %.2f ～ %.2f" % [changed,low,high] if changed else "未命中地块"
		elif s.op in ["spread","fit"]:
			var centers
			if s.op=="spread":
				var density = Formula.calc(step.expr,{"A":{"数量":count}})
				if not is_finite(density) or density<1 or density>30: return {"error":step.label+"候选数须在 1～30"}
				centers = _spread(count,rng,roundi(density))
			else: centers = _fit(cells)
			for i in count:
				cells[i]["横坐标"] = centers[i].x
				cells[i]["纵坐标"] = centers[i].y
			summary = "%d 个中心" % count
		elif s.op=="cost":
			for i in 101:
				var v = Formula.calc(step.expr,{"A":{"噪声":i,"代价":weights[i]}})
				if not is_finite(v) or v<1 or v>100: return {"error":step.label+"噪声为 %d 时，代价须在 1～100" % i}
				weights[i] = roundi(v)
			summary = "代价 %d ～ %d" % [Array(weights).min(),Array(weights).max()]
		elif s.op in ["nearest","path"]:
			out = _divide(seed_text,cells,s.op=="path",weights)
			if out.has("error"): return {"error":step.label+out.error}
			for i in count:
				cells[i]["面积"] = out.areas[i+1]
				cells[i]["质心横"] = out.centroids[i+1].x
				cells[i]["质心纵"] = out.centroids[i+1].y
			summary = "%d 块 · %d 对共边" % [count,out.borders.size()]
		else:
			var n = links.size()
			var issue = _pairs(step,cells,types,links,out,rng)
			if issue: return {"error":step.label+issue}
			summary = "%s %d 对 · 共 %d 对" % ["新增" if s.op=="link" else "断开",absi(links.size()-n),links.size()]
		trace[s.id] = summary
	out.trace = trace
	out.rule_edges = links
	out.uses_tiles = code.uses_tiles
	apply_overrides(out,rules.overrides)
	return out


static func _pairs(step,cells,types,links,out,rng):
	var add = step.row.op=="link"
	var names = []
	for ref in step.refs:
		if ref.begins_with("甲_") or ref.begins_with("乙_"): names.append([ref,ref[0]=="甲",ref.substr(2)])
	for a in range(1,cells.size()+1):
		var left = cells[a-1]
		for b in range(a+1,cells.size()+1):
			var key = a*256+b
			if links.has(key)==add: continue
			var right = cells[b-1]
			var v = 0
			if step.row.expr=="A.共边":
				v = out.borders.get(key,0)
			else:
				var data = {"甲":a,"乙":b,"相邻":int(not add),"同类":int(types and types[a-1]==types[b-1])}
				if out: data["共边"] = out.borders.get(key,0)
				if "随机" in step.refs: data["随机"] = rng.randf()
				if "距离" in step.refs:
					var p = Vector2(left["横坐标"],left["纵坐标"]).floor()
					var q = Vector2(right["横坐标"],right["纵坐标"]).floor()
					data["距离"] = p.distance_to(q)
				for item in names: data[item[0]] = (left if item[1] else right).get(item[2],0)
				v = Formula.calc(step.expr,{"A":data})
				if not is_finite(v): return "在 %d 和 %d 之间除零或溢出" % [a,b]
			if v>0:
				if add: links[key] = true
				else: links.erase(key)
	for cell in cells: cell["邻数"] = 0
	for key in links:
		cells[key/256-1]["邻数"]+=1
		cells[key%256-1]["邻数"]+=1
	return ""


static func apply_overrides(out,overrides):
	var edges = out.rule_edges.duplicate()
	for pair in overrides:
		var i = int(pair.get_slice("-",0))
		var j = int(pair.get_slice("-",1))
		if j>out.anchors.size(): continue
		if overrides[pair]: edges[i*256+j] = true
		else: edges.erase(i*256+j)
	var graph = []
	for i in out.anchors.size()+1: graph.append([])
	var sorted = edges.keys()
	sorted.sort()
	for key in sorted:
		var a = key/256
		var b = key%256
		graph[a].append(b)
		graph[b].append(a)
	out.near = graph
	out.edges = edges.size()


# 同一个多源队列。距离模式直接比较到中心的距离，路径模式逐步累加正代价。
static func _allocate(seed_text:String,centers:PackedVector2Array,anchors:PackedInt32Array,scales:PackedVector2Array,path:bool,weights:PackedInt32Array):
	var noise = FastNoiseLite.new()
	noise.seed = (seed_text+"/boundary").hash()
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	var ids = PackedByteArray()
	ids.resize(SIZE)
	var costs = PackedInt32Array()
	costs.resize(SIZE)
	costs.fill(2147483647)
	var steps = PackedInt32Array()
	steps.resize(SIZE)
	if path:
		for p in SIZE: steps[p] = weights[clampi(roundi(50+noise.get_noise_2d(p%W,p/W)*70),0,100)]
	var queue = {0:[]}
	for i in anchors.size():
		var p = anchors[i]
		ids[p] = i+1
		costs[p] = 0
		queue[0].append(p)
	var level = 0
	while queue:
		if not queue.has(level):
			level+=1
			continue
		var batch:Array = queue[level]
		queue.erase(level)
		for p:int in batch:
			if costs[p]!=level: continue
			var id = ids[p]
			var scale = scales[id-1]
			for d:int in Geo.CARDINAL:
				var q = p+d
				if q<0 or q>=SIZE or (d==1 and q%W==0) or (d==-1 and p%W==0) or costs[q]<=level: continue
				var cost:int
				if path:
					cost = level+maxi(1,roundi(steps[q]*(scale.x if absi(d)==1 else scale.y)))
				else:
					var delta = (Vector2(q%W+0.5,q/W+0.5)-centers[id-1])*scale
					cost = maxi(level+1,roundi(delta.length()*128))
				if cost>=costs[q]: continue
				costs[q] = cost
				ids[q] = id
				queue.get_or_add(cost,[]).append(q)
		level+=1
	return ids


static func measure(ids:PackedByteArray,anchors:PackedInt32Array,allow_blank=false):
	var count = anchors.size()
	if ids.size()!=SIZE or count<1 or count>255: return {"error":"分区数量无效"}
	var areas = PackedInt32Array()
	areas.resize(count+1)
	var borders = {}
	var mid = PackedVector2Array()
	mid.resize(count+1)
	for i in count:
		var p = anchors[i]
		if p<0 or p>=SIZE or ids[p]!=i+1 or p%W in [0,W-1] or p<W or p>=SIZE-W:
			return {"error":"分区中心无效"}
	for p in SIZE:
		var a = ids[p]
		if allow_blank and not a: continue
		if not a or a>count: return {"error":"分区编号无效"}
		areas[a]+=1
		mid[a]+=Geo.point(p)
		for d:int in [1,W]:
			if p+d>=SIZE or (d==1 and p%W==W-1): continue
			var b = ids[p+d]
			if allow_blank and not b: continue
			if a==b: continue
			var pair = mini(a,b)*256+maxi(a,b)
			borders[pair] = borders.get(pair,0)+1
	for id in range(1,count+1): mid[id]/=areas[id]
	return {"centroids":mid,"ids":ids,"anchors":anchors,"areas":areas,"borders":borders}
