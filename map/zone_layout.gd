extends RefCounted
## 只处理分组数量的去向与轮廓。地块的面积和形状由第一步给出。
const Geo = preload("geography.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const SPAN = Vector2(Geo.W,Geo.H)
const SHAPES = ["矩形","圆形","椭圆形","不规则","自定义"]
const HANDLES = 12


static func zone(title):
	return {"id":Crypto.new().generate_random_bytes(8).hex_encode(),"name":title,"shape":0,
		"ratio":1.6,"radii":[1,1,1,1,1,1,1,1,1,1,1,1]}


static func initial():
	return {"separate":false,"zones":[zone("区域 1")],"counts":{},"centers":[]}


static func _valid(n,lo,hi):
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and n>=lo and n<=hi


static func problem(layout,rows):
	if not layout is Dictionary or not layout.get("separate") is bool or not layout.get("zones") is Array:
		return "空间配置无效"
	var n = layout.zones.size()
	if not n or n>240 or not layout.get("counts") is Dictionary or not layout.get("centers") is Array:
		return "请检查区域数量和分配表"
	var ids = {}
	for z in layout.zones:
		if not z is Dictionary or not z.get("id") is String or z.id.length()!=16 or not z.id.is_valid_hex_number() or ids.has(z.id):
			return "区域编号无效或重复"
		ids[z.id] = true
		if not z.get("name") is String or z.name.length()>24 or z.name.strip_escapes()!=z.name:
			return "区域名称无效"
		if not Types.whole(z.get("shape"),0,SHAPES.size()-1) or not _valid(z.get("ratio"),0.25,4):
			return "请检查轮廓与宽高比"
		if not z.get("radii") is Array or z.radii.size()!=HANDLES: return "自定义轮廓无效"
		for r in z.radii:
			if not _valid(r,0.25,1): return "轮廓点超出范围"
	if layout.centers and layout.centers.size()!=n: return "区域位置缺失"
	for pair in layout.centers:
		if not pair is Array or pair.size()!=2 or not _valid(pair[0],0,Geo.W) or not _valid(pair[1],0,Geo.H):
			return "区域位置无效"
	for id in layout.counts:
		var row = layout.counts[id]
		if not rows.has(id) or not row is Array or row.size()!=n: return "请检查分组与区域的对应关系"
		for v in row:
			if not Types.whole(v,0,255): return "分配数量必须为非负整数"
	return ""


# 未编辑的行自动均分，余数轮流分给后续区域。手填行保留原数，第一步变动后提示重新分配。
static func allocation(layout,result,items):
	var n = layout.zones.size()
	var rows = {}
	var totals = []
	var areas = []
	var issue = ""
	var offset = 0
	var by_group = {}
	for i in n:
		totals.append(0)
		areas.append(0)
		var title = layout.zones[i].name.strip_edges()
		if not title: issue = "请填写区域名称"
		for j in i:
			if layout.zones[j].name.strip_edges()==title: issue = "请为各区域设置不同的名称"
	for g in result.rows:
		var count = result.counts[g.id]
		var manual = layout.counts.get(g.id,[])
		var row = []
		var targets = []
		for i in n:
			var value = int(manual[i]) if manual else count/n+int(posmod(i-offset,n)<count%n)
			row.append(value)
			totals[i]+=value
			for j in mini(value,count-targets.size()): targets.append(i)
		var diff = count-row.reduce(func(a,b):return a+b,0)
		if diff and not issue:
			issue = "「%s」%s %d 块，请修改数量或点「恢复均分」" % [g.name,"还需分配" if diff>0 else "多分了",absi(diff)]
		offset=(offset+count)%n
		rows[g.id] = row
		by_group[g.id] = targets
	for slot in items:
		var targets = by_group[slot.row.id]
		if not targets: continue
		slot.zone = targets.pop_front()
		areas[slot.zone]+=slot.pixels
	for i in n:
		if not totals[i] and not issue: issue = "「%s」尚无地块，请分配地块或移除该区域" % layout.zones[i].name
	var out = {"rows":rows,"totals":totals,"areas":areas,"issue":issue,"frames":[]}
	if not issue:
		out.frames = frames(layout,areas)
		for i in n:
			var box = out.frames[i].box
			if box.get_area()<totals[i]:
				out.issue = "「%s」绘图空间不足，请减少地块或调整轮廓" % layout.zones[i].name
			if not Rect2(Vector2.ONE,SPAN-Vector2.ONE*2).encloses(box):
				out.issue = "区域超出画布，请拖回或自动排列"
			for j in i:
				if box.grow(1).intersects(out.frames[j].box):
					out.issue = "区域外框重叠，请拖开或自动排列"
	return out


static func outline(z):
	if z.shape==0: return PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	var points = PackedVector2Array()
	var count = HANDLES if z.shape==4 else 96
	for i in count:
		var angle = TAU*i/count
		var radius = 1.0
		if z.shape==3: radius = 0.81+0.1*sin(angle*3)+0.07*cos(angle*5)+0.04*sin(angle*9)
		if z.shape==4: radius = z.radii[i]
		points.append(Vector2.ONE*0.5+Vector2.from_angle(angle)*radius*0.5)
	return points


# 选定每行的区域数后按实际轮廓面积缩放，统一留出间距。独立画布分别适配视口。
static func frames(layout,areas):
	var n = areas.size()
	var shapes = []
	var sizes = []
	for i in n:
		var z = layout.zones[i]
		var poly = outline(z)
		shapes.append(poly)
		var portion = 0.0
		for j in poly.size(): portion+=poly[j-1].cross(poly[j])*0.5
		var ratio = 1.0 if z.shape==1 else z.ratio
		# 切换画布只改变查看方式，保留相同的分区精度与内部共边。
		var area = areas[i]/portion
		sizes.append(Vector2(ratio,1)*sqrt(area/ratio))
	var best = 0.0
	var best_rows = []
	for columns in range(1,n+1):
		var rows = []
		var extent = Vector2.ZERO
		for i in n:
			if i%columns==0: rows.append(Vector2.ZERO)
			var k = rows.size()-1
			rows[k].x+=sizes[i].x+6
			rows[k].y=maxf(rows[k].y,sizes[i].y+6)
			extent.x=maxf(extent.x,rows[k].x)
		for row in rows: extent.y+=row.y
		var fit = minf((SPAN.x-8)/extent.x,(SPAN.y-8)/extent.y)
		if fit>best:
			best = fit
			best_rows = [columns,rows,extent]
	var scale = best*(0.88 if n>1 else 1.0)
	var y = (SPAN.y-best_rows[2].y*scale)*0.5
	var x = 0.0
	var result = []
	for i in n:
		var row = best_rows[1][i/best_rows[0]]
		if i%best_rows[0]==0:
			x = (SPAN.x-row.x*scale)*0.5
			if i: y+=best_rows[1][i/best_rows[0]-1].y*scale
		var center = Vector2(x+(sizes[i].x+6)*scale*0.5,y+row.y*scale*0.5).round()
		if layout.centers and not layout.separate: center = Vector2(layout.centers[i][0],layout.centers[i][1])
		var size = (sizes[i]*scale).floor().max(Vector2.ONE)
		var box = Rect2((center-size*0.5).round(),size)
		result.append({"box":box,"poly":Transform2D(0,size,0,box.position)*shapes[i]})
		x+=(sizes[i].x+6)*scale
	return result


static func plain(layout):
	var z = layout.zones[0]
	return layout.zones.size()==1 and z.shape==0 and is_equal_approx(z.ratio,1.6)


static func raster(frame):
	var points = PackedInt32Array()
	var rect = Rect2i(frame.box)
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			if Geometry2D.is_point_in_polygon(Vector2(x+0.5,y+0.5),frame.poly): points.append(y*Geo.W+x)
	return points
