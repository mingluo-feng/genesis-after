extends RefCounted
## 同一区域内试换完整实例。试排用共边图估计收益，最终验收总是重新读取实际划界。
const Rules = preload("distribution_rules.gd")
const Formula = Rules.Formula
const Geo = preload("geography.gd")
const Zones = preload("zone_layout.gd")
var jobs = []
var by_item = [[]]
var attributes = [{}]
var scope = [-1]
var groups = [""]
var at = [0]
var points = [Vector2.ZERO]
var edges = [0.0]
var rim = {}
var graph
var zones = {}
var boxes = []
var shapes = []
var random = RandomNumberGenerator.new()
var seed_text
var has_relations = false


func setup(plan,items,types,key):
	seed_text = key
	random.seed = (key+"/distribution").hash()
	var names = Rules.fields(plan,types)
	var areas = []
	for z in plan.get("layout",{}).get("zones",[]): areas.append(0)
	for i in items.size():
		var slot = items[i]
		var a = Rules.readings(types[slot.row.tile])
		a["面积"] = float(slot.pixels)*plan.area/Geo.SIZE
		attributes.append(a)
		var z = int(slot.get("zone",0))
		if areas: areas[z]+=slot.pixels
		scope.append(z)
		groups.append(slot.row.id)
		by_item.append([])
		zones.get_or_add(z,[]).append(i+1)
	if plan.has("layout") and not Zones.plain(plan.layout):
		for frame in Zones.frames(plan.layout,areas):
			boxes.append(frame.box)
			shapes.append(frame.poly)
	else:
		boxes.append(Rect2(Vector2.ZERO,Zones.SPAN))
		shapes.append(PackedVector2Array([Vector2.ZERO,Vector2(Geo.W,0),Zones.SPAN,Vector2(0,Geo.H)]))
	var active = plan.get("distribution",[]).filter(func(r):return r.enabled)
	active.sort_custom(func(a,b):return a.id<b.id)
	for r in active:
		var code = Formula.compile(r.formula,names) if r.mode=="公式" else []
		var filter = Formula.compile(r.filter,names) if r.filter else []
		var job = {"rule":r,"code":code,"sources":{},"targets":{},"paint":{},"centers":{},"invalid":false,"covered":0}
		for p in r.paint: job.paint[int(p)] = true
		for i in items.size():
			var id = i+1
			var z = scope[id]
			if r.zone and r.zone!=plan.layout.zones[z].id: continue
			var row = items[i].row
			if Rules.matches(r.sources,row):
				var overridden = false
				if not r.zone and plan.has("layout"):
					for local in active:
						if local.zone==plan.layout.zones[z].id and local.mode==r.mode and Rules.matches(local.sources,row):
							overridden = true
							break
				if not overridden:
					job.sources[id] = true
					by_item[id].append(job)
				else: job.covered+=1
			if Rules.matches(r.targets,row):
				var pass_value = Formula.calc(filter,{"B":attributes[id]}) if filter else 1
				if not is_finite(pass_value): job.invalid = true
				if pass_value>0: job.targets[id] = true
		if job.covered and not job.sources: continue
		if r.mode=="相互连接": job.targets = job.sources
		if r.mode in ["均匀","相互连接","公式"] or r.mode in Rules.RELATIONS: has_relations = true
		for z in zones:
			var centers = []
			var n = int(r.centers)
			if not n: n = maxi(1,roundi(sqrt(job.sources.size())/3))
			var phase = float((key+r.id+str(z)).hash()%360)*PI/180
			for j in n:
				var angle = phase+TAU*j/n
				var distance = 0.19 if n==1 else 0.31
				centers.append(Vector2.ONE*0.5+Vector2.from_angle(angle)*distance)
			job.centers[z] = centers
		jobs.append(job)


func read(space):
	graph = space.near
	points.resize(1)
	edges.resize(1)
	at.resize(1)
	rim.clear()
	for id in range(1,graph.size()):
		at.append(id)
		var p = Geo.point(space.anchors[id-1])
		var box = boxes[scope[id]]
		var uv = (p-box.position)/box.size
		points.append(uv)
		var dist = INF
		var poly = shapes[scope[id]]
		for k in poly.size():
			dist = minf(dist,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[k-1],poly[k])))
		edges.append(clampf(dist*2/minf(box.size.x,box.size.y),0,1))
	if jobs.any(func(j):return j.rule.mode=="被包围"):
		var ids = space.ids
		for p in Geo.SIZE:
			var a = ids[p]
			if not a or rim.has(a): continue
			if p<Geo.W or p>=Geo.SIZE-Geo.W or p%Geo.W in [0,Geo.W-1] or not ids[p-1] or not ids[p+1] or not ids[p-Geo.W] or not ids[p+Geo.W]:
				rim[a] = true


func _formula(job,pos,near_count):
	var r = job.rule
	var uv = points[pos]
	var a = attributes[at[pos]].duplicate()
	var closest = 0
	var distance = INF
	if r.targets:
		for j in zones[scope[pos]]:
			if j==pos or not job.targets.has(at[j]): continue
			var d = uv.distance_squared_to(points[j])
			if d<distance:
				closest = at[j]
				distance = d
		if not closest: return 0.0
	a.merge({"横坐标":uv.x*100,"纵坐标":uv.y*100,"距中心":uv.distance_to(Vector2.ONE*0.5)*141.421356,
		"距边缘":edges[pos]*100,"邻区数":graph[pos].size(),"目标邻数":near_count,
		"目标距离":sqrt(distance)*100 if closest else 100,"随机":(seed_text+str(pos)).hash()%101},true)
	for token in job.code:
		if token is Array and token[1].begins_with("邻均_"):
			var total = 0.0
			for other in graph[pos]: total+=attributes[at[other]].get(token[1].substr(3),0)
			a[token[1]] = total/maxi(1,graph[pos].size())
	var value = Formula.calc(job.code,{"A":a,"B":attributes[closest]})
	if not is_finite(value): return -1.0
	return clampf(value,0,100)


func _score(job,pos):
	var r = job.rule
	var p = points[pos]
	var delta = p-Vector2.ONE*0.5
	var v = 0.0
	var width = 0.09+r.spread*0.006
	match r.mode:
		"随机": v = float((seed_text+r.id+str(pos)).hash()%10001)/10000
		"聚集":
			var dist = INF
			for target in job.centers[scope[pos]]: dist=minf(dist,p.distance_to(target))
			v = 1-dist/width
		"带状": v = 1-absf(delta.cross(Vector2.from_angle(deg_to_rad(r.angle))))/width
		"环状": v = 1-absf(delta.length()-0.33)/width
		"中心": v = 1-delta.length()*1.41421356
		"边缘": v = 1-edges[pos]
		"上方": v = 1-p.y
		"下方": v = p.y
		"左侧": v = 1-p.x
		"右侧": v = p.x
		"指定坐标": v = 1-p.distance_to(Vector2(r.x,r.y)/100)*0.70710678
		"涂抹范围": v = float(job.paint.has(floori(p.y*Rules.ROWS)*Rules.COLS+floori(p.x*Rules.COLS)))
		_:
			var n = 0
			for other in graph[pos]:
				if (job.sources if r.mode=="均匀" else job.targets).has(at[other]): n+=1
			var degree = graph[pos].size()
			match r.mode:
				"均匀": v = 1-float(n)/maxi(degree,1)
				"靠近": v = float(n>0)
				"避免相邻": v = float(n==0)
				"相互连接": v = 0.0 if not n else 0.6+0.4*n/maxi(degree,1)
				"被包围": v = float(n)/(maxi(degree,1)+int(rim.has(pos)))
				"远离":
					var nearest = INF
					for j in zones[scope[pos]]:
						if j!=pos and job.targets.has(at[j]): nearest=minf(nearest,p.distance_squared_to(points[j]))
					v = sqrt(nearest) if is_finite(nearest) else 0.0
				"公式": return _formula(job,pos,n)
	return clampf(v*100,0,100)


func _gain(positions):
	var value = 0.0
	for p in positions:
		for job in by_item[at[p]]:
			var score = _score(job,p)
			var r = job.rule
			if r.hard and score<r.threshold: value-=1e8
			value+=score*r.weight
	return value


func _join_components(job):
	# 先沿共边从已有的密集处扩展，再交换圈内外的实例，避免孤块困在局部最优。
	for zone in zones:
		var sources = []
		var start = -1
		var max_neighbors = -1
		for p in zones[zone]:
			if not job.sources.has(at[p]): continue
			sources.append(p)
			var count = 0
			for q in graph[p]:
				if job.sources.has(at[q]): count+=1
			if count>max_neighbors:
				start = p
				max_neighbors = count
		if sources.size()<2: continue
		var frontier = [start]
		var visited = {start:true}
		var holes = []
		var index = 0
		while index<sources.size() and index<frontier.size():
			var p = frontier[index]
			index+=1
			if not job.sources.has(at[p]): holes.append(p)
			for q in graph[p]:
				if visited.has(q): continue
				visited[q] = true
				frontier.append(q)
		if index!=sources.size(): continue
		var keep = frontier.slice(0,index)
		for p in sources:
			if p in keep: continue
			var q = holes.pop_back()
			var old = at[p]
			at[p] = at[q]
			at[q] = old


func optimize():
	var total = graph.size()-1
	var budget = clampi(6000/maxi(1,jobs.size()),total,2200)
	for k in budget:
		var i = 1+k%total
		var pool = zones[scope[i]]
		if pool.size()<2: continue
		var j = pool[random.randi_range(0,pool.size()-1)]
		if i==j: continue
		if groups[at[i]]==groups[at[j]] and (attributes[at[i]]["面积"]==attributes[at[j]]["面积"] or not jobs.any(func(job):return job.rule.mode=="公式")): continue
		var changed = [i,j]
		if has_relations:
			for p in graph[i]+graph[j]:
				if p not in changed: changed.append(p)
		var before = _gain(changed)
		var a = at[i]
		at[i] = at[j]
		at[j] = a
		if _gain(changed)<=before:
			at[j] = at[i]
			at[i] = a
	for job in jobs:
		if job.rule.mode=="相互连接": _join_components(job)
	return at.duplicate()


func _connected(job):
	var result = {}
	var seen = {}
	for id in job.sources:
		if seen.has(id): continue
		var members = [id]
		seen[id] = true
		var index = 0
		while index<members.size():
			for other in graph[members[index]]:
				if job.sources.has(other) and not seen.has(other):
					seen[other] = true
					members.append(other)
			index+=1
		var z = scope[id]
		if result.get(z,[]).size()<members.size(): result[z] = members
	return result


func report(space):
	read(space)
	var rows = []
	var sum = 0.0
	var weight = 0
	var failures = 0
	var hard = 0
	var passed = 0
	var error = ""
	for job in jobs:
		var r = job.rule
		var misses = []
		var score = 0.0
		var invalid = job.invalid
		var components = _connected(job) if r.mode=="相互连接" else {}
		var reason = ""
		for id in job.sources:
			var value = _score(job,id)
			if components: value = 100 if id in components[scope[id]] else 0
			if value<0:
				value = 0
				invalid = true
			score+=value
			if value<r.threshold: misses.append(id)
		var n = job.sources.size()
		if n: score/=n
		if invalid: reason = "公式计算无效，请检查除数和数值范围"
		elif not n: reason = "无生效地块，请检查分组、区域或同类覆盖"
		elif misses:
			reason = "%d / %d 块未达到 %d 分" % [misses.size(),n,r.threshold]
			if r.mode=="相互连接": reason = "%d 块未接入本区最大连片" % misses.size()
			elif r.targets and not job.targets: reason = "没有符合条件的目标地块"
		if r.hard:
			hard+=1
			if reason: failures+=maxi(1,misses.size())
			else: passed+=1
		elif n:
			sum+=score*r.weight
			weight+=r.weight
		if invalid or (r.hard and reason):
			if not error: error = "「%s」%s" % [r.name,reason]
		rows.append({"id":r.id,"name":r.name,"score":score,"hard":r.hard,"reason":reason,"misses":misses,
			"sources":job.sources.keys(),"targets":job.targets.keys()})
	return {"rows":rows,"hard":hard,"passed":passed,"score":sum/weight if weight else -1.0,
		"error":error,"failures":failures,"quality":sum/maxi(1,weight)-failures*1000-(1e6 if error and not failures else 0)}
