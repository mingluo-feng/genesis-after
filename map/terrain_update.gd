extends RefCounted
## 按开局像素与累计位移构造当年的地形。地区编号、共边和地块模板不随水陆改变。
const Geo = preload("geography.gd")
const Space = preload("tile_space.gd")
const CLIFF = .35


static func build(base,shifts,closed):
	if not shifts and not closed: return base
	var m = base.get_script().new()
	m.partition_space = base.partition_space
	for field in ["key","rain","heat","frozen","index","district_ids"]: m.set(field,base.get(field))
	m.land = base.land.duplicate()
	m.shifts = shifts.duplicate()
	m.closed = closed.duplicate()
	if shifts:
		_rebuild(m,base)
		if base.partition_space:
			m.near = base.near.duplicate(true)
			for t in m.near:
				m.cells[t].near = m.near[t]
				for key in ["group_id","group_name","world_area","area_unit","zone_id","zone_name"]:
					if base.cells[t].has(key): m.cells[t][key] = base.cells[t][key]
				if base.cells[t].has("zone_id"): m.cells[t].area = base.cells[t].area
				m.regions[m.index[t]].near = base.regions[base.index[t]].near.duplicate()
	else:
		for field in ["elevation","ids","regions","flow","downstream","fill_depth","shore","terrain_image",
				"land_count","lakes","deep","near","cells"]: m.set(field,base.get(field))
	m.routes = m.near.duplicate(true)
	for t in m.routes:
		for other in m.near[t]:
			if closed.has(t) or closed.has(other) or _cliff(m,t,other):
				m.routes[t].erase(other)
	return m


static func _cliff(m,a,b):
	if not m.shifts.has(a) and not m.shifts.has(b): return false
	if m.land[a]=="水域" and m.land[b]=="水域": return false
	var barrier = m.crossings.get(Vector2i(m.index[a],m.index[b]),INF)
	return barrier>CLIFF


static func _rebuild(m,base):
	var delta = PackedFloat32Array()
	delta.resize(256)
	for t in m.shifts: delta[m.index[t]] = m.shifts[t]*.001
	m.elevation = base.elevation.duplicate()
	m.ids = base.ids.duplicate()
	for p in Geo.SIZE:
		var id = m.district_ids[p]
		if not delta[id]: continue
		# 最外圈是全图的排水边界。
		if p<Geo.W or p>=Geo.SIZE-Geo.W or p%Geo.W in [0,Geo.W-1]: continue
		m.elevation[p] = clampf(base.elevation[p]+delta[id],-1.,1.)
		m.ids[p] = id if m.elevation[p]>0 else 0
	for t in base.index:
		var c = base.regions[base.index[t]].center
		m._add_region(t,int(c.y)*Geo.W+int(c.x))
	m.shore.resize(Geo.SIZE)
	m.flow.resize(Geo.SIZE)
	m.downstream.resize(Geo.SIZE)
	m.downstream.fill(-1)
	m._hydrology()
	m._summarize()
	m._pack()
	var isolated = {}
	for lake in Space._lakes(m):
		for p in lake:
			var id = m.district_ids[p]
			isolated[id] = isolated.get(id,0)+1
	var centers = {}
	for t in m.index:
		var id = m.index[t]
		var r = m.regions[id]
		if not r.area:
			m.land[t] = "水域"
			if isolated.get(id,0)==base.cells[t].area: m.lakes[t] = true
		elif m.shifts.has(t):
			if m.frozen.has("tile_model"): m.land[t] = "陆地"
			else: m.land[t] = "山地" if r.mountain>=.24*r.area else ("森林" if r.forest>=.4*r.area else "平原")
			centers[id] = INF
	for p in Geo.SIZE:
		var a = m.district_ids[p]
		if m.ids[p] and centers.has(a):
			var d = Geo.point(p).distance_squared_to(base.regions[a].center)
			if d<centers[a]:
				centers[a] = d
				m.regions[a].center = Geo.point(p)
		if not delta[a]: continue
		for step in Geo.CARDINAL:
			var q = p+step
			if q<0 or q>=Geo.SIZE or (abs(step)==1 and (p%Geo.W==0 and step<0 or p%Geo.W==Geo.W-1 and step>0)): continue
			var b = m.district_ids[q]
			if not b or a==b: continue
			if not m.ids[p] and m.regions[a].area or not m.ids[q] and m.regions[b].area: continue
			var grade = absf(maxf(0,m.elevation[p])-maxf(0,m.elevation[q]))
			var edge = Vector2i(a,b)
			if grade<m.crossings.get(edge,INF):
				m.crossings[edge] = grade
				m.crossings[Vector2i(b,a)] = grade
	Space._collect(m)
	for t in m.land:
		if m.land[t]!="水域" or m.lakes.has(t): continue
		if not m.shifts.has(t):
			if base.deep.has(t): m.deep[t] = base.deep[t]
		else:
			var depth = roundi(m.cells[t].environment["水深"]*10)
			if depth>=450: m.deep[t] = {"depth":depth,"water_pressure":roundi(depth*.1)}
		if m.deep.has(t): m.cells[t].environment["水深"] = m.deep[t].depth*.1
	if m.frozen.has("tile_model"): m._project()
