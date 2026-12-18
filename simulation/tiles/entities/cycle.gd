extends RefCounted
## 每局持有一份规则副本。投产效果读年初，施工和用地读年末，各区同时换年。
const Catalog = preload("catalog.gd")
const Space = preload("space.gd")
const Uses = preload("uses.gd")
const Settlements = preload("settlements.gd")
const Facilities = preload("facilities.gd")
var defs = {}
var space
var places = {}
var routes = {}
var opening
var year = 0


func _init(map,local,natural,pack):
	for d in pack.definitions:
		defs[d.id] = d.duplicate(true)
	space = Space.new(map)
	for t in space.regions:
		var f = Uses.facts(local.tiles[t],natural.tiles[t])
		var place = {"items":{},"facts":f,"active":{},"nearby":{},"events":[]}
		Settlements.evolve(space.regions[t],defs,place.items,f,{},{},0,place.events)
		# 只有自然覆盖在开局时直接按原植被落位，农业面积由实际生产扩张。
		var slots = Space.occupied(place.items,defs)
		for id in defs:
			var d = defs[id]
			if d.kind != "nature" or not Catalog.matches(d,f,{},{}): continue
			var target = floori(space.regions[t].area*Uses.demand(d,f)/1000.0)
			var cells = Space.allocate(space.regions[t],slots,defs,d,[],target)
			if cells.size():
				place.items[id] = {"since":0,"founder":"","cells":cells,"status":"active","idle":0}
		places[t] = place
	_index()
	opening = places.duplicate(true)


func _index():
	# 所有道路先对照同一份旧索引，再同时登记。道路之间的引用不依赖规则书写顺序。
	routes = Facilities.network(space,defs,places)
	for t in places:
		var p = places[t]
		p.area = Space.area(space.regions[t],p.items,defs)
		p.active = {}
		for id in p.items:
			if p.items[id].status == "active": p.active[id] = true
	for edge in routes.values():
		if edge.open:
			places[edge.a].active[edge.type] = true
			places[edge.b].active[edge.type] = true
	for t in places:
		places[t].nearby = {}
		for other in space.regions[t].neighbors:
			places[t].nearby.merge(places[other].active)


# 与正式的调配预览共用。调用后只改变本轮 options，不能在这里写回实体。
func prepare(state,options,initial=false):
	var view = opening if initial else places
	options.facility_orders = {}
	for t in view:
		var tile = state.tiles[t]
		if not tile.owner or tile.get("inundated",false): continue
		var p = view[t]
		var current = p.facts.duplicate()
		current.owner = tile.owner
		current.people = tile.people
		current.population = tile.people.values().reduce(func(a,b):return a+int(b),0)
		var requests = Facilities.requests(space.regions[t],defs,p.items,current,p.active,p.nearby)
		if p.facts.get("sealed",false): continue
		if requests: options.facility_orders[t] = requests
		for id in p.active:
			var d = defs[id]
			if not d.get("effects",{}): continue
			if d.kind == "route" and current.owner != p.facts.owner: continue
			if not Catalog.matches(d,current,p.active,p.nearby): continue
			options.modifiers["entity/"+id+"/"+t] = Catalog.modifiers(d,t)


func advance(result,natural):
	assert(year+1 == result.year)
	year = result.year
	var areas = {}
	for t in places:
		var p = places[t]
		var econ = result.tiles[t].economy
		var tile = result.state.tiles[t]
		var f = Uses.facts(tile,natural.tiles[t],econ)
		p.events = []
		Facilities.finish(defs,p.items,f,year,econ.development.get("facilities",{}),p.events)
		var sealed = result.get("ecology",{}).get(t,{}).get("occupied",0)>=1000
		if not sealed: Settlements.evolve(space.regions[t],defs,p.items,f,p.active,p.nearby,year,p.events)
		var hits = result.get("hits",{}).get(t,{})
		if sealed:
			f.sealed = true
			var request = {"amount":1000,"actual":0,"reason":""}
			result.ecology[t].displaced = request
			hits = hits.duplicate()
			hits["建筑损毁"] = hits.get("建筑损毁",[])+[request]
		if hits:
			preload("../../entities/impact.gd").buildings(hits,defs,p,tile,year)
			f.road = tile.land_state.road
		# 当年施工已结算，受袭建筑从下一年的可用清单中撤出。自然覆盖与道路不变。
		for species in result.get("entity_countries",[]):
			if not species.hits.has(t): continue
			for id in p.items.keys():
				if defs[id].kind in species.destroy and p.items[id].status != "ruin":
					species.losses.append({"place":t,"day":species.hits[t],"building":defs[id].name,"id":id})
					p.items.erase(id)
		areas[t] = Uses.evolve(space.regions[t],defs,p.items,f,p.active,p.nearby,year,p.events)
		p.facts = f
	return areas


# 按新陆地重建选址与道路。保留仍在陆地上的占地，淹没的位置退出使用。
func reshape(map,local,natural):
	space = Space.new(map)
	for t in places.keys():
		if not space.regions.has(t): places.erase(t)
	for t in space.regions:
		var place = places.get_or_add(t,{"items":{},"events":[],"active":{},"nearby":{}})
		place.facts = Uses.facts(local.tiles[t],natural.tiles[t])
		for key in place.items.keys():
			var item = place.items[key]
			var cells = PackedInt32Array()
			for p in item.cells:
				if map.ids[p]==map.index[t]: cells.append(p)
			if cells.is_empty(): place.items.erase(key)
			else: item.cells = cells
	_index()


# 年末新增自然覆盖。沿用定义顺序、用地限制和建筑重叠规则，同类申请按比例分配。
func plant(t,requests):
	for id in requests:
		if not places.has(t) or defs.get(id,{}).get("kind")!="nature":
			for row in requests[id]: row.issue = "当地无陆地或自然实体未登记"
	if not places.has(t): return
	var place = places[t]
	var region = space.regions[t]
	var slots = Space.occupied(place.items,defs)
	for id in defs:
		if not requests.has(id) or defs[id].kind!="nature": continue
		var d = defs[id]
		if not Catalog.matches(d,place.facts,place.active,place.nearby):
			for row in requests[id]: row.issue = "未启用或不符合实体条件"
			continue
		var total = requests[id].reduce(func(sum,r):return sum+floori(r.requested),0)
		var item = place.items.get(id,{"since":year,"founder":place.facts.owner,"cells":PackedInt32Array()})
		var before = item.cells.size()
		var room = floori(region.area*d.limit/1000.0)-before
		var cells = Space.allocate(region,slots,defs,d,[],mini(total,room))
		if cells.size():
			item.cells.append_array(cells)
			item.idle = 0
			item.status = "active"
			place.items[id] = item
			place.events.append({"type":id,"year":year,"change":"area","before":before,"after":item.cells.size()})
		var cumulative = 0.0
		var paid = 0
		for row in requests[id]:
			cumulative += floori(row.requested)*float(cells.size())/maxi(1,total)
			row.actual = roundi(cumulative)-paid
			paid += row.actual
			if row.actual<floori(row.requested): row.issue = "可用地或覆盖上限不足"
			elif row.actual<row.requested: row.issue = "按整格向下取整"


func finish_nature(natural):
	for t in places:
		var place = natural.tiles[t]
		var f = places[t].facts
		f.water = roundi(place.nature.water/float(place.nature.area))
		f.cover = place.nature.cover
		f.rain = place.rain
	_index()
