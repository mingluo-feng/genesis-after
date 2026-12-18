extends RefCounted
## 只读当前地理与开局地块数据。特征按规则识别，视口只决定排字和避让。
const Geo = preload("res://map/geography.gd")
const Rules = preload("res://map/landmark_rules.gd")
var features = []
var visible_names = []


func build(map,recipe={},fields={}):
	features.clear()
	visible_names.clear()
	var used = {"names":{},"stems":{}}
	var waters = []
	var groups = Rules.defaults() if not recipe else recipe
	for rule in groups.rules:
		if not rule.enabled: continue
		var start = features.size()
		var mask = _mask(map,rule.conditions,fields)
		match rule.shape:
			"area": _ranges(map,rule,mask)
			"stream": _rivers(map,rule,mask)
			"lake","ocean":
				if not waters: waters = _basins(map)
				_water(map,rule,mask,waters)
		Rules.assign(map.key,rule,features,start,used)


# 空蒙版表示全图。先按地区查模板或初值，再用地区编号投到采样格。
func _mask(map,conditions,fields):
	var mask = PackedByteArray()
	if not conditions: return mask
	mask.resize(Geo.SIZE)
	mask.fill(1)
	for c in conditions:
		var data
		var ids
		if c.field in ["terrain","tile","attribute"]:
			ids = map.district_ids if "district_ids" in map and map.district_ids.size() else map.ids
			data = {}
			if "index" in map:
				for t in map.index:
					var d = map.Types.definition(map,t)
					var id = map.index[t]
					match c.field:
						"terrain": data[id] = map.Types.terrain(map,t)
						"tile": data[id] = map.Types.label(map,t)
						"attribute": data[id] = fields.get(c.key,{}).get(t,d.get("attributes",{}).get(c.key))
		else:
			data = map.get(c.field)
		var value = c.key if c.field in ["tile","terrain"] else c.value
		for i in Geo.SIZE:
			if not mask[i]: continue
			var v = data.get(ids[i]) if ids!=null else data[i]
			if v==null:
				mask[i] = 0
				continue
			match c.op:
				">": mask[i] = int(v>value)
				">=": mask[i] = int(v>=value)
				"=": mask[i] = int(v==value if value is String else is_equal_approx(v,value))
				"<=": mask[i] = int(v<=value)
				"<": mask[i] = int(v<value)
	return mask


# 先按真实水陆分出外海与封闭水域，条件只筛选落名位置，不能把浅海截成湖泊。
func _basins(map):
	var seen = map.ids.duplicate()
	var groups = []
	for i in Geo.SIZE:
		if seen[i]: continue
		var cells = PackedInt32Array([i])
		seen[i] = 1
		var head = 0
		while head < cells.size():
			var p = cells[head]
			head += 1
			for d in Geo.CARDINAL:
				var q = p+d
				if q < 0 or q >= Geo.SIZE or seen[q]: continue
				seen[q] = 1
				cells.append(q)
		groups.append(cells)
	return groups


func _water(map,rule,mask,waters):
	var spec = rule.sizes
	if rule.shape=="lake":
		var count = 0
		for i in range(1,waters.size()):
			var center = -1
			for p in waters[i]:
				if mask.size() and not mask[p]: continue
				if center<0 or map.shore[p]>map.shore[center]: center = p
			if center<0 or map.shore[center]<spec.room: continue
			features.append({"kind":rule.title,"shape":rule.shape,"anchor":center,"zoom":maxf(1.2,22.0/maxf(1,map.shore[center]))})
			count += 1
			if count>=rule.limit: break
		return
	if not waters: return
	var basins = []
	for p in waters[0]:
		var x = p%Geo.W
		var y = p/Geo.W
		if x%5 or y%5 or (mask.size() and not mask[p]): continue
		var room = minf(map.shore[p],minf(mini(x,Geo.W-x)*.72,mini(y,Geo.H-y)))
		if room >= spec.room:
			basins.append({"anchor":p,"room":room,"score":room-map.elevation[p]*18})
	basins.sort_custom(func(a,b): return a.score > b.score)
	var sites = []
	for basin in basins:
		var pt = Geo.point(basin.anchor)
		if sites.any(func(site): return site.distance_to(pt) < spec.gap): continue
		sites.append(pt)
		if sites.size()<=spec.skip: continue
		features.append({"kind":rule.title,"shape":rule.shape,"anchor":basin.anchor,"zoom":maxf(1.0,23.0/basin.room)})
		if sites.size()>=spec.skip+rule.limit: break


# 对满足条件的陆地做八邻接搜索，再沿该连片内的长轴排字。
func _ranges(map,rule,mask):
	var high = PackedByteArray()
	high.resize(Geo.SIZE)
	var parent = PackedInt32Array()
	parent.resize(Geo.SIZE)
	for i in Geo.SIZE:
		if map.ids[i] and (not mask.size() or mask[i]): high[i] = 1
	var paths = []
	for i in Geo.SIZE:
		if high[i]!=1: continue
		var end = i
		var enough = true
		for mark in [1,2]:
			var queue = PackedInt32Array([end])
			parent[end] = -1
			high[end] += 1
			var head = 0
			while head < queue.size():
				var p = queue[head]
				head += 1
				for d in Geo.AROUND:
					var q = p+d
					if high[q] == mark:
						high[q] += 1
						parent[q] = p
						queue.append(q)
			end = queue[-1]
			if queue.size()<rule.sizes.area:
				enough = false
				break
		if not enough: continue
		var line = PackedInt32Array()
		while end >= 0:
			line.append(end)
			end = parent[end]
		if line.size()>=rule.sizes.length: paths.append(line)
	_add_paths(paths,rule)


# 每个河口只取一条主干。逆流遇到汇合点，选汇水量较大的支流。
func _rivers(map,rule,mask):
	var upstream = PackedInt32Array()
	upstream.resize(Geo.SIZE)
	upstream.fill(-1)
	var outlets = []
	for i in Geo.SIZE:
		if not map.ids[i] or (mask.size() and not mask[i]): continue
		var q = map.downstream[i]
		if q<0: continue
		if not map.ids[q]:
			outlets.append(i)
		elif upstream[q]<0 or map.flow[i]>map.flow[upstream[q]]:
			upstream[q] = i
	var paths = []
	for p in outlets:
		var line = PackedInt32Array()
		while p>=0:
			line.append(p)
			p = upstream[p]
		if line.size()>=rule.sizes.length: paths.append(line)
	_add_paths(paths,rule)


func _add_paths(paths,rule):
	paths.sort_custom(func(a,b): return a.size()>b.size())
	for i in mini(int(rule.limit),paths.size()):
		var path = paths[i]
		var threshold = 1.0 if i<rule.sizes.major else 1.45+i*.1
		features.append({"kind":rule.title,"shape":rule.shape,"anchor":path[path.size()/2],"path":path,"zoom":threshold})


func draw(chart,occupied,view):
	visible_names.clear()
	var k = chart.root_map.scale.x
	var ink = chart.annotation
	for item in features:
		if chart.zoom < item.zoom: continue
		var ridge = item.shape == "area"
		var river = item.shape == "stream"
		if river and not chart.strokes.rivers.visible: continue
		var px = 23 if ridge else (19 if river or item.shape == "lake" else 25)
		px += mini(5,int((chart.zoom-1)*2))
		var points = []
		if item.has("path"):
			points = _along(item,k,px,view,occupied)
		else:
			points = _water_label(item,chart.world,k,px,view,occupied)
		if points.is_empty(): continue
		visible_names.append(item.name)
		var color = Color("fff0cf") if ridge else Color("b9f2ff")
		var halo = Color("051b24f2")
		for j in points.size():
			var glyph = item.name[j]
			var pt = points[j]
			var start = (pt+Vector2(-px*.5,px*.37)).round()
			ink.draw_string_outline(chart.face,start,glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,px,6,halo)
			ink.draw_string_outline(chart.face,start,glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,px,1,color)
			ink.draw_string(chart.face,start,glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
			occupied.append(Rect2(pt,Vector2.ZERO).grow(px*.76))


func _water_label(item,map,k,px,view,occupied):
	var center = Geo.point(item.anchor)*k
	var step = px*(1.22 if item.shape == "lake" else 2.15)
	for dir in [Vector2.ZERO,Vector2.DOWN,Vector2.UP,Vector2.RIGHT,Vector2.LEFT]:
		var pt = center+dir*step
		var points = []
		for j in item.name.length():
			points.append(pt+Vector2(step*(j-(item.name.length()-1)*.5),0))
		if not _fits(points,px,view,occupied): continue
		var clear = true
		for point in points:
			var grid = Vector2i(point/k)
			if not Rect2i(0,0,Geo.W,Geo.H).has_point(grid) or map.shore[grid.x+grid.y*Geo.W]*k < px*.65:
				clear = false
				break
		if clear: return points
	return []


func _fits(points,px,view,occupied):
	var area = Rect2(points[0],Vector2.ZERO)
	for point in points: area = area.expand(point)
	area = area.grow(px*.69)
	return view.encloses(area) and not occupied.any(func(r): return r.intersects(area))


# 汉字保持直立，沿走势舒展。急弯、字距过小，或与已有标记冲突时改试邻段。
func _along(item,k,px,view,occupied):
	var path = item.path
	var count = item.name.length()
	if count==1:
		var point = Geo.point(item.anchor)*k
		return [point] if _fits([point],px,view,occupied) else []
	var step = maxi(2,roundi(px*1.37/k))
	var span = step*(count-1)
	var best = []
	var score = 0.0
	for i in range(0,path.size()-span,maxi(1,step/3)):
		var a = Geo.point(path[i])
		var b = Geo.point(path[i+span])
		var d = b-a
		if d.length() < span*.81: continue
		var length = 0.0
		for j in range(i,i+span):
			var diff = absi(path[j+1]-path[j])
			length += 1.0 if diff == 1 or diff == Geo.W else 1.4142
		var quality = d.length()/length - .42*absf(float(i+span*.5)/path.size()-.5)
		if quality < maxf(.61,score): continue
		var offset = Vector2.ZERO
		if item.shape == "stream": offset = d.orthogonal().normalized()*px*.85
		var points = []
		for j in count:
			var pt = Geo.point(path[i+j*step])*k+offset
			if not points.is_empty() and points[-1].distance_to(pt) < px*1.12: break
			points.append(pt)
		if points.size() < count or not _fits(points,px,view,occupied): continue
		if (d.y < 0 if absf(d.y) > 1.5*absf(d.x) else d.x < 0):
			points.reverse()
		best = points
		score = quality
	return best
