extends RefCounted
## 独立轮廓只保存控制点。套用时按种子在内部采样，沿四邻域扩展，邻接取自真实共边。
const P = preload("partition.gd")

static func polygon(points):
	var poly = PackedVector2Array()
	if not points is Array or points.size()<3 or points.size()>128: return poly
	for pair in points:
		if not pair is Array or pair.size()!=2: return PackedVector2Array()
		for n in pair:
			if not (n is int or n is float) or not is_finite(n) or n<0 or n>1: return PackedVector2Array()
		poly.append(Vector2(pair[0],pair[1]))
	if Geometry2D.triangulate_polygon(poly).is_empty(): return PackedVector2Array()
	return poly

static func generate(key,points,count):
	var poly = polygon(points)
	if not poly or count<1 or count>255: return {"error":"轮廓或地区数无效"}
	var mask = PackedByteArray()
	mask.resize(P.SIZE)
	var pool = PackedInt32Array()
	for y in range(1,P.H-1):
		for x in range(1,P.W-1):
			if Geometry2D.is_point_in_polygon(Vector2(x+0.5,y+0.5)/Vector2(P.W,P.H),poly):
				var pos = y*P.W+x
				mask[pos] = 1
				pool.append(pos)
	if pool.size()<count: return {"error":"轮廓内空间不足"}
	var ids = PackedByteArray()
	ids.resize(P.SIZE)
	var rng = RandomNumberGenerator.new()
	rng.seed = key.hash()
	var anchors = PackedInt32Array()
	for i in count:
		var j = rng.randi_range(i,pool.size()-1)
		var pos = pool[j]
		pool[j] = pool[i]
		anchors.append(pos)
		ids[pos] = i+1
	var queue = Array(anchors)
	for pos in queue:
		for delta in P.Geo.CARDINAL:
			var other = pos+delta
			if not mask[other] or ids[other]: continue
			ids[other] = ids[pos]
			queue.append(other)
	if queue.size()!=pool.size(): return {"error":"轮廓过窄导致分区断开，请加宽连接处"}
	var space = P.measure(ids,anchors,true)
	if space.has("error"): return space
	var zones = {"separate":false,"zones":[["outline","轮廓"]],"members":[],"quotas":[]}
	var scale = {"area":1,"unit":"格","groups":[],"canvas":zones}
	var loc = []
	var running = 0
	var total = 0
	for i in count:
		loc.append(["区%03d"%(i+1),anchors[i]])
		scale.groups.append(["outline","轮廓"])
		zones.members.append(0)
		running += space.areas[i+1]
		var next = roundi(float(running)*P.SIZE/pool.size())
		zones.quotas.append(next-total)
		total = next
	var pairs = space.borders.keys()
	pairs.sort()
	for pair in pairs:
		ids.append(pair/256)
		ids.append(pair%256)
	var World = preload("region_world.gd")
	return {"format":World.FORMAT,"key":key,"locations":loc,"scale_data":scale,"waters":World.Deep.VERSION,
		"substrate":P.VERSION,"pixels":Marshalls.raw_to_base64(ids.compress(FileAccess.COMPRESSION_DEFLATE))}
