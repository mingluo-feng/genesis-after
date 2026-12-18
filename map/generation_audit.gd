extends RefCounted
## 验收使用实测栅格、最终共边与封存的面积配额。只读结果，不消耗随机序列。
const Geo = preload("geography.gd")


static func inspect(plan,space,slots):
	var ids = space.ids
	var boxes = []
	var lengths = PackedInt32Array()
	lengths.resize(slots.size()+1)
	for i in slots.size()+1: boxes.append(Rect2i())
	for p in Geo.SIZE:
		var id = ids[p]
		if not id: continue
		var x = p%Geo.W
		var y = p/Geo.W
		var rect = Rect2i(x,y,1,1)
		boxes[id] = boxes[id].merge(rect) if boxes[id].has_area() else rect
		if x==0 or ids[p-1]!=id: lengths[id]+=1
		if x==Geo.W-1 or ids[p+1]!=id: lengths[id]+=1
		if y==0 or ids[p-Geo.W]!=id: lengths[id]+=1
		if y==Geo.H-1 or ids[p+Geo.W]!=id: lengths[id]+=1
	var canvas = space.scale_data.get("canvas",{})
	var total = 0
	var seen = {}
	var score = 0.0
	var mismatch = []
	for i in slots.size():
		var id = i+1
		var row = slots[i].row
		var size = boxes[id].size
		var actual = float(size.x)/size.y
		if row.direction==2 or (not row.direction and actual<1): actual=1.0/actual
		var aspect = minf(actual/row.ratio,row.ratio/actual)
		var compactness = clampf(4*PI*space.areas[id]/(lengths[id]*lengths[id]),0,1)
		var fit = 100*(0.65*aspect+0.35*(1-absf(compactness-row.compact*0.01)))
		score+=fit
		if fit<60: mismatch.append(id)
		total+=int(canvas.quotas[i]) if canvas else space.areas[id]
		seen[int(canvas.members[i]) if canvas else 0] = true
	return {"count":space.anchors.size(),"area":float(total)*plan.area/Geo.SIZE,"zones":seen.size(),
		"shape":score/slots.size(),"misses":mismatch,"checks":space.get("checks",{"rows":[],"hard":0,"passed":0,"score":-1,"error":""})}
