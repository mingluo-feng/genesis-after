extends RefCounted
const Catalog = preload("catalog.gd")
const Space = preload("space.gd")


# 请求只占用本区余下的工班与物料。实际施工以经济模块回传的凭据为准。
static func requests(region,defs,items,f,active,nearby):
	var jobs = {}
	var slots = Space.occupied(items,defs)
	for id in defs:
		var d = defs[id]
		if d.kind != "facility" or not f.population or not f.owner or not Catalog.matches(d,f,active,nearby): continue
		var item = items.get(id,{})
		var cells = item.cells if item else Space.site_cells(region,slots,d)
		if cells.is_empty(): continue
		for p in cells: slots.built[p] = id
		var maintain = item.get("progress",0) >= int(d.build.years)
		jobs[id] = {"cells":cells,"maintain":maintain,
			"workers":int(d.build.staff if maintain else d.build.workers),
			"materials":int(d.build.upkeep if maintain else d.build.materials)}
	return jobs


static func finish(defs,items,f,year,work,events):
	for id in defs:
		var d = defs[id]
		if d.kind != "facility": continue
		var item = items.get(id,{})
		var before = item.get("status","")
		var order = work.get(id,{})
		if order.get("paid",false):
			if not item:
				item = {"cells":order.cells.duplicate(),"progress":0,"since":year,"founder":order.owner}
			item.idle = 0
			if not order.maintain: item.progress += 1
			item.status = "active" if item.progress >= int(d.build.years) else "building"
			if not f.population: item.status = "idle"
		elif item:
			item.idle += 1
			item.status = "idle"
			if item.idle > int(d.get("grace",0)):
				item.progress = maxi(0,item.progress-1)
				if item.progress == 0: item.status = "ruin"
		else:
			continue
		if item.status != before or order.get("paid",false):
			events.append({"type":id,"year":year,"change":item.status,
				"workers":order.get("workers",0) if order.get("paid",false) else 0,
				"materials":order.get("materials",0) if order.get("paid",false) else 0})
		items[id] = item


# 端点均满足条件才建立一条边。图形路径与连通性分开，国界封闭的边不产生经济效果。
static func network(space,defs,places):
	var routes = {}
	for id in defs:
		var d = defs[id]
		if d.kind != "route" or not d.get("enabled",true): continue
		var ends = {}
		for t in places:
			var place = places[t]
			if Catalog.matches(d,place.facts,place.active,place.nearby):
				ends[t] = place.facts
		for a in ends:
			for b in space.regions[a].neighbors:
				if a >= b or not ends.has(b): continue
				var same = ends[a].owner != "" and ends[a].owner == ends[b].owner
				var key = Space.path_key(a,b)
				routes[id+"/"+key] = {"type":id,"a":a,"b":b,"open":same,
					"level":mini(ends[a].road,ends[b].road),"path":space.paths[key]}
	return routes
