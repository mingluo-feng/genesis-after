extends RefCounted
const Catalog = preload("catalog.gd")
const Space = preload("space.gd")


static func facts(tile,place,work={}):
	var count = 0
	for v in tile.people.values(): count += int(v)
	var n = place.nature
	var plan = work.get("development",{})
	return {"population":count,"people":tile.people.duplicate(),"owner":tile.owner,"terrain":tile.land.terrain,
		"harvest":int(work.get("harvest",0)),"farmers":plan.get("farmers",0),"industry":plan.get("reserved_workers",0),
		"food":tile.food,"shortage":work.get("shortage",0),"soil":tile.land_state.soil,
		"road":tile.land_state.road,"cover":n.cover,"rain":place.get("rain",0),
		"water":roundi(n.water/float(n.area)),"capacity":maxi(1,tile.land.food_capacity+tile.land_state.cleared*tile.land.development.food_unit),
		"cleared":tile.land_state.cleared}


static func demand(d,f):
	var limit = int(d.limit)
	match d.driver:
		"harvest": return mini(limit,roundi(450.0*f.harvest/f.capacity)+30*f.cleared)
		"farmers": return mini(limit,roundi(limit*f.farmers/float(maxi(1,f.population))))
		"cover": return mini(limit,f.cover)
	return limit


# 按实际面积确定本年可开垦或退回的像素。休耕宽限期间不继续提供生产效果。
static func _target(d,old,f,area,active,nearby):
	var current = old.get("cells",[]).size()
	var wanted = demand(d,f) if Catalog.matches(d,f,active,nearby) else 0
	var idle = 0 if wanted else old.get("idle",0)+1
	var target = floori(area*wanted/1000.0)
	if idle > 0 and idle <= int(d.get("grace",0)): target = current
	var pace = ceili(area*d.pace/1000.0)
	var retreat = ceili(area*d.retreat/1000.0)
	return {"size":clampi(target,maxi(0,current-retreat),current+pace),"idle":idle}


static func evolve(region,defs,items,f,active,nearby,year,events):
	var slots = Space.occupied(items,defs)
	slots.base.clear()
	var previous = {}
	var plans = {}
	var fields = 0
	var expansion = 0
	# 已有农业用地先保留旧址，再分配新增用地。自然地表随空地恢复。
	for kind in ["land","nature"]:
		for id in defs:
			var d = defs[id]
			if d.kind != kind or not d.get("enabled",true): continue
			var old = items.get(id,{})
			var plan = _target(d,old,f,region.area,active,nearby)
			plans[id] = plan
			var cells = old.get("cells",PackedInt32Array())
			previous[id] = cells.size()
			plan.cells = cells.slice(0,mini(plan.size,cells.size()))
			if kind == "land":
				for p in plan.cells: slots.base[p] = id
		for id in plans:
			var d = defs[id]
			if d.kind != kind: continue
			var plan = plans[id]
			var cells = plan.cells
			if kind == "nature":
				cells = Space.allocate(region,slots,defs,d,cells,plan.size)
			elif cells.size() < plan.size:
				cells.append_array(Space.allocate(region,slots,defs,d,[],plan.size-cells.size()))
			var count = cells.size()
			if count != previous[id]:
				events.append({"type":id,"year":year,"change":"area","before":previous[id],"after":count})
			if not count:
				items.erase(id)
				continue
			if kind == "land":
				expansion += maxi(0,count-previous[id])
				if d.driver == "harvest": fields += count
			var item = items.get(id,{"since":year,"founder":f.owner})
			item.cells = cells
			item.idle = plan.idle
			item.status = "active" if not plan.idle else "fallow"
			items[id] = item
	return {"fields":roundi(1000.0*fields/region.area),"cut":roundi(1000.0*expansion/region.area)}
