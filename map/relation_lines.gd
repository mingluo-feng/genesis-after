extends RefCounted
## 用当前帧的地区、首都与位置关系定位。没有空间位置的端点不绘制。
static func project(world,frame,rows):
	var lines = []
	if not rows or not world: return lines
	var points = {}
	for tid in world.index: points["tile/"+tid] = world.index[tid]
	for cid in frame.get("nations",{}):
		var land = frame.nations[cid].get("land",[])
		if land and world.index.has(land[0]): points["country/"+cid] = world.index[land[0]]
	var edges = {}
	var objects = frame.get("genesis",{}).get("objects",{})
	var keys = objects.keys()
	keys.sort()
	for id in keys:
		var h = objects[id]
		if h.kind=="relation": edges.get_or_add(h.edge,[]).append(h)
	var changed = true
	while changed:
		changed = false
		for h in edges.get("location",[]):
			if not points.has(h.from) and points.has(h.to):
				points[h.from] = points[h.to]
				changed = true
	for i in rows.size():
		var row = rows[i]
		if not row.enabled or not row.opacity: continue
		var ink = Color(Color(row.color),row.opacity/100.0)
		for h in edges.get(row.edge,[]):
			if points.has(h.from) and points.has(h.to): lines.append([points[h.from],points[h.to],ink,i])
	return lines
