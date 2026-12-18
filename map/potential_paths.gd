extends RefCounted
## 纯绘图图。每个采样点至多一个后继，合流后只画一次。
var next = PackedInt32Array()
var visits = PackedInt32Array()
var ink = PackedFloat32Array()
var w:int
var zones:PackedInt32Array
var values:PackedFloat64Array
var offsets:PackedInt32Array

func build(field,rows,pen):
	w = field.w
	zones = field.domains
	values = field.surface
	offsets = PackedInt32Array([-w,1,w,-1,-w+1,w+1,w-1,-w-1])
	for buf in [next,visits,ink]: buf.resize(values.size())
	next.fill(-1)
	visits.fill(0)
	ink.fill(0.)
	if pen.mode=="off": return
	if pen.mode=="target": _connect(field.ids,rows,pen.group)
	else: _direct(1. if pen.mode=="down" else -1.)
	_accumulate()
	_stroke(pen)

func _direct(direction:float):
	for p in zones.size():
		if not zones[p]: continue
		visits[p] = 1
		var best = 0.
		for i in 8:
			var q = p+offsets[i]
			if q<0 or q>=zones.size() or zones[p]!=zones[q] or absi(q%w-p%w)>1: continue
			var gain = direction*(values[p]-values[q])*(1. if i<4 else .70710678)
			if gain>best:
				best = gain
				next[p] = q

# 每个画布单独归一化，再按沿途最高势值从低到高扩展，无出口的域保持未连接。
func _connect(ids,rows,target):
	var bounds = {}
	var queue = []
	for i in 1025: queue.append([])
	for p in zones.size():
		if not zones[p]: continue
		var v = values[p]
		var span = bounds.get_or_add(zones[p],[v,v])
		span[0] = minf(span[0],v)
		span[1] = maxf(span[1],v)
		if rows[ids[p]].group==target:
			queue[0].append(p)
			visits[p] = 1
	for level in queue.size():
		var bucket = queue[level]
		var i = 0
		while i<bucket.size():
			var p:int = bucket[i]
			i+=1
			var span = bounds[zones[p]]
			for delta in offsets:
				var q = p+delta
				if q<0 or q>=zones.size() or visits[q] or zones[p]!=zones[q] or absi(q%w-p%w)>1: continue
				var rank = 1024.*(values[q]-span[0])/maxf(1e-12,span[1]-span[0])
				queue[clampi(roundi(rank),level,1024)].append(q)
				next[q] = p
				visits[q] = 1

func _accumulate():
	var degree = PackedInt32Array()
	degree.resize(next.size())
	for q in next:
		if q>=0: degree[q]+=1
	for p in next.size():
		if degree[p] or next[p]<0: continue
		var i = p
		while next[i]>=0:
			var q = next[i]
			visits[q]+=visits[i]
			degree[q]-=1
			if degree[q]: break
			i = q

func _stroke(pen):
	var points = PackedVector2Array()
	points.resize(next.size())
	var prev = PackedInt32Array()
	prev.resize(next.size())
	prev.fill(-1)
	var lines = PackedInt32Array()
	for p in next.size():
		var q = next[p]
		if q<0 or visits[p]<pen.count: continue
		lines.append(p)
		points[p] = Vector2(p%w,p/w)
		points[q] = Vector2(q%w,q/w)
		if prev[q]<0 or visits[prev[q]]<visits[p]: prev[q] = p
	for pass_index in int(pen.smooth):
		var out = points.duplicate()
		for p in lines:
			if prev[p]>=0: out[p] = points[p]*.5+(points[prev[p]]+points[next[p]])*.25
		points = out
	for p in lines:
		var r = minf(3.,pen.width*(.35+.04*sqrt(visits[p])))
		var radius = ceili(r+1.5)
		var a = points[p]
		var b = points[next[p]]
		var direction = b-a
		var norm = maxf(direction.length_squared(),.00001)
		for y in range(maxi(0,p/w-radius),mini(zones.size()/w,p/w+radius+1)):
			for x in range(maxi(0,p%w-radius),mini(w,p%w+radius+1)):
				var q = y*w+x
				if zones[q]!=zones[p]: continue
				var diff = Vector2(x,y)-a
				var dist = (diff-direction*clampf(diff.dot(direction)/norm,0,1)).length()
				ink[q] = maxf(ink[q],1.-smoothstep(r-.55,r+.55,dist))
