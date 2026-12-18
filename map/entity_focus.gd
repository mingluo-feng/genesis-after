extends Node2D
## 只在地图上放置所选对象。地区中心是示意位置，箭头只连接封存的相邻两跳。
const Wonders = preload("res://map/wonder_layer.gd")
const INK = Color("031c28")
const LIVE = Color("60ffda")
const TRAIL = Color("ffcd70")
var geography
var choices = {}
var target = ""
var mode = ""
var marks = {}
var edges = {}
var summary = ""
var body = {}
var deposit = ""
var route_count = 0
var pinned = ""
var dense = false
var peak = 1


func _init():
	hide()


static func catalog(frame,definitions):
	var result = {}
	for row in frame.get("entity_countries",[]):
		var label = row.entity if row.entity else row.deposit
		result["country/"+row.id] = label+" · "+row.name if label and label!=row.name else row.name
	for id in definitions:
		result["wonder/"+id] = definitions[id].name+" · 实体"
	return result


static func resolve(key,options):
	if key.contains("/"): return key
	for candidate in options:
		if key=="auto" or candidate.begins_with(key+"/"): return candidate
	return ""


static func _report(journal,year,cid):
	if not journal or year<=0: return {}
	# 有领土国家和无领土实体分开封页。只取投放者本人的记录，避免重复统计他国报告。
	for pages in [journal.pages,journal.entity_pages]:
		if year>=pages.size(): continue
		for event in pages[year].get(cid,[]):
			for data in event.get("evidence",{}).get("inputs",{}).get("entities",[]):
				if data.id==cid and data.own: return data
	return {}


func present(map,frame,definitions,subject,journal):
	visible = not subject.is_empty()
	var previous = target
	var previous_mode = mode
	if map!=geography or not visible: pinned = ""
	dense = false
	peak = 1
	marks.clear()
	edges.clear()
	body = {}
	route_count = 0
	target = ""
	choices = {}
	summary = ""
	if not visible: return
	geography = map
	choices = catalog(frame,definitions)
	mode = subject.mode
	target = resolve(subject.target,choices)
	var id = target.get_slice("/",1)
	if not choices.has(target):
		summary = "本世界没有该实体" if target else "本世界没有这类实体"
	elif target.begins_with("wonder/"):
		body = definitions[id]
		_wonders(frame.get("wonders",{}),id)
	else:
		for row in frame.entity_countries:
			if row.id!=id: continue
			var report = _report(journal,frame.get("round",0),id) if mode=="activity" else {}
			_country(row,report)
			break
	dense = mode=="activity" and (edges.size()>24 or marks.size()>40)
	if previous!=target or previous_mode!=mode or not marks.has(pinned): pinned = ""
	if dense:
		for m in marks.values(): peak = maxi(peak,m.visits)
	queue_redraw()


func pin(t):
	if mode!="activity": return
	pinned = t if t!=pinned and marks.has(t) else ""
	queue_redraw()


func _mark(t):
	return marks.get_or_add(t,{"count":0,"units":0,"visits":0,"births":0,"ends":0,"ids":[]})


func _hop(a,b):
	if a==b or not geography.index.has(a) or not geography.index.has(b): return
	var pair = Vector2i(geography.index[a],geography.index[b])
	edges[pair] = edges.get(pair,0)+1
	_mark(a).visits += 1
	_mark(b).visits += 1


func _country(row,report):
	deposit = row.deposit
	var strength = 0
	var units = 0
	for t in row.sites:
		var s = row.sites[t]
		if mode!="deposits" and s.strength>0:
			_mark(t).count = s.strength
			strength += s.strength
		if mode!="activity" and s.units>0:
			_mark(t).units = s.units
			units += s.units
	if mode=="activity":
		for birth in row.births: _mark(birth.place).births += 1
		for fact in row.get("conversions",[]):
			var mark = _mark(fact.place)
			mark.converted = mark.get("converted",0)+fact.count
		for fact in row.get("losses",[]):
			var mark = _mark(fact.place)
			mark.losses = mark.get("losses",0)+1
		for t in report.get("visits",{}):
			_mark(t).first = (int(report.visits[t])-1)%365+1
		for route in report.get("routes",[]):
			var via = route.via
			if via.is_empty(): continue
			route_count += 1
			for i in range(1,via.size()): _hop(via[i-1],via[i])
			if route.done: _mark(via.back()).ends += 1
		summary = "%d 批活动  ·  %d 处  ·  当前强度 %d" % [route_count,marks.size(),strength]
		if not report: summary = "本年无轨迹记录  ·  当前强度 %d" % strength
		if not row.entity: summary = "本年作用 %d 处  ·  无移动实体" % marks.size()
	elif mode=="deposits":
		summary = "%s  %d 份  ·  %d 处" % [deposit if deposit else "遗留物",units,marks.size()]
	else:
		summary = "当前强度 %d  ·  遗留物 %d 份  ·  %d 处" % [strength,units,marks.size()]


func _wonders(page,id):
	var count = 0
	for uid in page.get("instances",{}):
		var s = page.instances[uid]
		if s.entity!=id: continue
		var mark = _mark(s.region)
		mark.count += 1
		mark.ids.append(uid)
		count += 1
	summary = "当前 %d 个  ·  分布于 %d 处" % [count,marks.size()]
	if mode!="activity": return
	var starts = 0
	var ends = 0
	for event in page.get("audit",[]):
		if event.entity!=id or event.actual<=0: continue
		match event.target:
			"邻区评分":
				if event.has("to"):
					_hop(event.region,event.to)
					route_count += 1
			"诞生":
				_mark(event.region).births += 1
				starts += 1
			"消亡":
				_mark(event.region).ends += 1
				ends += 1
	summary = "迁移 %d 次  ·  诞生 %d  ·  消亡 %d  ·  现存 %d" % [route_count,starts,ends,count]


func describe(t):
	var m = marks.get(t)
	if not m: return "此处没有所选实体的记录"
	var lines = [choices[target]]
	if m.ids:
		var text = "、".join(m.ids.slice(0,4))
		lines.append("%d 个  ·  %s%s" % [m.count,text,"…" if m.count>4 else ""])
	elif m.count: lines.append("当前强度 %d" % m.count)
	if m.units: lines.append("%s %d 份" % [deposit,m.units])
	if m.has("first"): lines.append("本年第 %d 日首次经过" % m.first)
	if m.births: lines.append("诞生 %d" % m.births)
	if m.ends: lines.append(("消亡 %d" if body else "消散 %d 批") % m.ends)
	if m.visits: lines.append("迁入或迁出 %d 次" % m.visits)
	if m.has("converted"): lines.append("转化 %d 人" % m.converted)
	if m.has("losses"): lines.append("损毁 %d 处" % m.losses)
	return "\n".join(lines)


func hit(pos):
	# 地区中心靠近边界时，图案本身优先于底图命中。
	var best = 0
	var distance = 324. if body else 144.
	var parent = get_parent()
	for t in marks:
		if not geography.index.has(t): continue
		var id = geography.index[t]
		var p = parent.position+geography.regions[id].center*parent.scale
		var d = pos.distance_squared_to(p)
		if d<distance:
			distance = d
			best = id
	return best


func _draw():
	if not geography or not marks: return
	var k = get_parent().scale.x
	if k<=0: return
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE/k)
	var focus = geography.index.get(pinned,-1)
	var nearby = {}
	for pair in edges:
		if focus<0 and dense: break
		if focus>=0 and focus!=pair.x and focus!=pair.y: continue
		nearby[pair.x] = true
		nearby[pair.y] = true
		var a = geography.regions[pair.x].center*k
		var b = geography.regions[pair.y].center*k
		if a.distance_to(b)<10: continue
		var dir = a.direction_to(b)
		var side = dir.orthogonal()
		var offset = side*3 if edges.has(Vector2i(pair.y,pair.x)) else Vector2.ZERO
		var width = minf(2.25,1.35+.22*log(edges[pair]))
		draw_line(a+offset,b+offset,Color(INK,.86),width+2.5,true)
		draw_line(a+offset,b+offset,TRAIL,width,true)
		var tip = a.lerp(b,.58)+offset
		draw_colored_polygon(PackedVector2Array([tip+dir*4,tip-dir*4+side*3.6,tip-dir*4-side*3.6]),TRAIL)
	for t in marks:
		if not geography.index.has(t): continue
		var id = geography.index[t]
		var p = geography.regions[id].center*k
		var m = marks[t]
		if dense:
			var radius = 2.2+4.8*sqrt(float(m.visits)/peak)
			var muted = focus>=0 and id!=focus and not nearby.has(id)
			draw_circle(p,radius+1.5,Color(INK,.35 if muted else .85),true,-1,true)
			draw_circle(p,radius,Color(LIVE if m.count else TRAIL,.27 if muted else .94),true,-1,true)
		else: _symbol(p,m)
		if id==focus:
			draw_arc(p,20,0,TAU,36,INK,4.,true)
			draw_arc(p,20,0,TAU,36,Color.WHITE,2.,true)
	draw_set_transform(Vector2.ZERO)


func _symbol(p,m):
	var radius = 3.
	if m.units:
		radius = minf(13.,(8. if marks.size()<30 else 4.)+log(1.+m.units))
		draw_circle(p,radius+2,INK,true,-1,true)
		var r = radius
		draw_colored_polygon(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r]),TRAIL)
	elif mode=="activity":
		draw_circle(p,4.5,INK,true,-1,true)
		draw_circle(p,2.6,TRAIL,true,-1,true)
	if m.count:
		if body:
			radius = 14.
			Wonders.paint(self,body,p,radius)
		else:
			radius = maxf(radius+2,minf(13.,6.+sqrt(m.count)))
			draw_circle(p,radius,INK,true,-1,true)
			draw_circle(p,radius-2,LIVE,true,-1,true)
			draw_circle(p,radius*.45,INK,true,-1,true)
			if m.units: draw_circle(p,2.2,TRAIL)
		if m.count>1 and (marks.size()<40 or get_parent().scale.x>5):
			var pos = p+Vector2(radius+2,-radius*.65)
			draw_string_outline(ThemeDB.fallback_font,pos,str(m.count),HORIZONTAL_ALIGNMENT_LEFT,-1,14,4,INK)
			draw_string(ThemeDB.fallback_font,pos,str(m.count),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
	if m.births:
		draw_arc(p,radius+3,0,TAU,32,LIVE,2.,true)
	if m.ends:
		var q = p+Vector2(-radius,-radius) if m.count else p
		for x in [-3,3]: draw_line(q-Vector2(x,3),q+Vector2(x,3),Color("ff8576"),2.3,true)
