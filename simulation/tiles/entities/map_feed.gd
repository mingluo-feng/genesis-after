extends RefCounted
## 地图侧唯一依赖。只接收所查看的历史帧，不引用当前模拟器或全局画风。
const Geo = preload("res://map/geography.gd")
const FORMAT = "tile-layers-1"
const LAYERS = ["nature","land","route","settlement","facility"]
const STATUS = {"active":"使用中","fallow":"休耕","building":"施工","idle":"停运",
	"vacant":"空置","declining":"衰退","ruin":"遗址"}


static func snapshot(cycle):
	var view = {"format":FORMAT,"width":Geo.W,"height":Geo.H,"year":cycle.year,
		"types":{},"places":{},"routes":{}}
	for id in cycle.defs:
		var d = cycle.defs[id]
		view.types[id] = {"name":d.name,"layer":d.kind,"symbol":d.get("symbol",d.kind),
			"min_zoom":int(d.get("min_zoom",1)),"tags":d.get("tags",[]).duplicate()}
	for t in cycle.places:
		var p = cycle.places[t]
		var site = {"area":p.area.duplicate(),"events":p.events.duplicate(true),"items":{}}
		for id in p.items:
			var item = p.items[id].duplicate()
			item.uid = t.uri_encode()+"/"+id+"/"+str(item.since)
			item.cells = item.cells.duplicate()
			item.anchor = item.cells[0]
			site.items[id] = item
		view.places[t] = site
	for uid in cycle.routes:
		var edge = cycle.routes[uid].duplicate()
		edge.path = edge.path.duplicate()
		view.routes[uid] = edge
	return view


# bindings 为图符名到画风内笔刷编号的映射。未知图符回退到同类通用笔刷。
static func read(frame,visible=[],zoom=5.0,bindings={}):
	var data = frame.get("entities",{})
	if data.get("format") != FORMAT: return {}
	var out = {"format":FORMAT,"year":data.year,"width":data.width,"height":data.height,"layers":{}}
	for layer in LAYERS:
		if visible.is_empty() or layer in visible: out.layers[layer] = []
	for t in data.places:
		var place = data.places[t]
		for id in place.items:
			var d = data.types[id]
			if not out.layers.has(d.layer) or zoom < d.min_zoom: continue
			var row = place.items[id].duplicate()
			row.cells = row.cells.duplicate()
			row.tile = t
			row.type = id
			_append(out,row,d,bindings)
	if out.layers.has("route"):
		for uid in data.routes:
			var edge = data.routes[uid]
			var d = data.types[edge.type]
			if zoom < d.min_zoom: continue
			var row = edge.duplicate()
			row.uid = uid
			row.path = edge.path.duplicate()
			_append(out,row,d,bindings)
	return out


static func _append(out,row,d,bindings):
	row.name = d.name
	row.symbol = d.symbol
	row.tags = d.tags.duplicate()
	row.brush = bindings.get(d.symbol,bindings.get(d.layer,d.layer))
	out.layers[d.layer].append(row)


static func describe(data,t):
	var lines = []
	if not data.places.has(t): return lines
	var place = data.places[t]
	for id in place.items:
		var d = data.types[id]
		var q = place.items[id]
		if d.layer in ["nature","land"]:
			lines.append("%s　%.1f%%　%s" % [d.name,100.0*q.cells.size()/place.area.total,STATUS[q.status]])
		else:
			var name = d.name+" · "+q.tier if q.has("tier") else d.name
			var since = "第 %d 年建" % q.since if q.since else "建国时已有"
			lines.append("%s　%s　%s" % [name,STATUS[q.status],since])
	for edge in data.routes.values():
		if t == edge.a or t == edge.b:
			lines.append("%s → %s　%s" % [data.types[edge.type].name,edge.b if t==edge.a else edge.a,"通行" if edge.open else "跨境"])
	return lines
