extends Control
## 只画投影结果。地理视图使用试验包中的原始像素，其他布局没有地理含义。
const Views = preload("res://simulation/tiles/laws/views.gd")
const UI = preload("res://game/ui/observer_style.gd")
const DARK = Color("0c2226")
const INK = Color("eff3e7")
const MUTED = Color("a0c1bf")
var scene
var layout
var positions = {}
var texture
var extent
var centers = {}
var pixels = PackedInt32Array()
var region_names = [""]
var offset = Vector2.ZERO
var scale_factor = 1.0
var bounds = {}
var highlighted = ""
var pinned = ""
var live = false
var comparing = false
signal pointed(title)
signal chosen(title)


func setup(data,mode,space,large=false):
	scene = data
	layout = mode
	custom_minimum_size.y = 360 if large else 214
	if not large and (mode=="分区图" and space or data.get("nodes",{}).size()>8):
		custom_minimum_size.y = 336
	size_flags_vertical = SIZE_EXPAND_FILL
	clip_contents = true
	if layout=="分区图" and space and not scene.has("error"): _terrain(space)
	mouse_exited.connect(func(): pointed.emit(""))


func _terrain(space):
	var img = Image.create(Views.WIDTH,Views.HEIGHT,false,Image.FORMAT_RGBA8)
	var rect = Rect2i()
	pixels.resize(Views.WIDTH*Views.HEIGHT)
	var serial = 0
	var water = [false]
	for name in space:
		serial+=1
		region_names.append(name)
		water.append(live and scene.nodes.has(name) and scene.nodes[name].get("water",false))
		var center = Vector2.ZERO
		var count = 0
		var color = scene.nodes[name].color if scene.nodes.has(name) else Color("193437")
		var runs = space[name]
		for i in range(0,runs.size(),2):
			var start = int(runs[i])
			var length = int(runs[i+1])
			@warning_ignore("integer_division")
			var p = Vector2i(start%Views.WIDTH,start/Views.WIDTH)
			var span = Rect2i(p,Vector2i(length,1))
			rect = rect.merge(span) if rect.has_area() else span
			img.fill_rect(span,color)
			for j in range(start,start+length): pixels[j]=serial
			center+=(Vector2(p)+Vector2(length/2.0,0.5))*length
			count+=length
		centers[name] = center/count
		# 狭长或凹形地区的重心可能落在邻区。将定位点移回最近的区内像素。
		var center_pixel = Vector2i(centers[name])
		if pixels[center_pixel.y*Views.WIDTH+center_pixel.x]!=serial:
			var best = INF
			for i in range(0,runs.size(),2):
				var start = int(runs[i])
				var x = start%Views.WIDTH
				var p = Vector2(clampi(center_pixel.x,x,x+int(runs[i+1])-1)+0.5,floorf(start/float(Views.WIDTH))+0.5)
				var distance = p.distance_squared_to(center/count)
				if distance<best:
					best=distance
					centers[name]=p
	# 细分后再画边界，让小地区之间只有一条细线。
	var crop = img.get_region(rect)
	crop.resize(rect.size.x*3,rect.size.y*3,Image.INTERPOLATE_NEAREST)
	for y in rect.size.y:
		for x in rect.size.x:
			var i = (y+rect.position.y)*Views.WIDTH+x+rect.position.x
			if not pixels[i]: continue
			if x and pixels[i-1]!=pixels[i]:
				var coast = water[pixels[i-1]]!=water[pixels[i]]
				crop.fill_rect(Rect2i(x*3,y*3,2 if coast else 1,3),UI.DIM if coast else DARK)
			if y and pixels[i-Views.WIDTH]!=pixels[i]:
				var coast = water[pixels[i-Views.WIDTH]]!=water[pixels[i]]
				crop.fill_rect(Rect2i(x*3,y*3,3,2 if coast else 1),UI.DIM if coast else DARK)
	crop.generate_mipmaps()
	texture = ImageTexture.create_from_image(crop)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	extent = Rect2(rect)


func _gui_input(event):
	var clicked = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed
	if not clicked and not event is InputEventMouseMotion: return
	var hit = ""
	if texture:
		var pos = Vector2i(((event.position-offset)/scale_factor+extent.position).floor())
		if Rect2i(Vector2i.ZERO,Vector2i(Views.WIDTH,Views.HEIGHT)).has_point(pos):
			hit = region_names[pixels[pos.y*Views.WIDTH+pos.x]]
			if not scene.nodes.has(hit): hit=""
	for title in bounds:
		if bounds[title].has_point(event.position): hit=title
	pointed.emit(hit)
	tooltip_text = ""
	if hit:
		var node = scene.nodes[hit]
		tooltip_text = hit+" · "+node.kind
		for row in node.notes: tooltip_text+="\n"+row[0]+"  "+row[1]+" "+row[2]
		if clicked: chosen.emit(hit)


func highlight(title):
	if highlighted==title: return
	highlighted=title
	queue_redraw()


func _text(s,at,width,sz=14,color=INK):
	draw_string(get_theme_default_font(),at-Vector2(width/2.0,0),s,HORIZONTAL_ALIGNMENT_CENTER,width,sz,color)


func _marker(title):
	if not positions.has(title): return
	var pt = positions[title]
	draw_circle(pt,9,UI.GLASS,true,-1,true)
	draw_circle(pt,7,UI.WHITE,false,2.5,true)
	draw_circle(pt,3,UI.MINT,true,-1,true)
	var caption = title
	var notes = scene.nodes[title].notes
	if notes and (comparing or highlighted==title):
		caption += "  "+notes.back()[1]+" "+notes.back()[2]
	var width = minf(size.x-8,get_theme_default_font().get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+20)
	var label = Vector2(clampf(pt.x,width/2+4,size.x-width/2-4),pt.y+(-29 if pt.y>46 else 29))
	draw_style_box(UI.surface(UI.GLASS,0,7,UI.LINE),Rect2(label-Vector2(width/2,14),Vector2(width,28)))
	_text(caption,label+Vector2(0,5),width-12,15,UI.WHITE)


func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("061f2b") if live else DARK)
	if not scene: return
	if scene.has("error"):
		_text("请检查视图设置",size/2,size.x-12,16)
		return
	if layout=="趋势图":
		_plot()
		return
	var names = scene.nodes.keys()
	if not names:
		_text("当前没有可见对象",size/2,size.x-10,16,MUTED)
		return
	positions.clear()
	bounds.clear()
	var n = names.size()
	var area = Rect2(Vector2(8,8),size-Vector2(16,16))
	if texture:
		scale_factor = minf(area.size.x/extent.size.x,area.size.y/extent.size.y)
		offset = (size-extent.size*scale_factor)/2
		draw_texture_rect(texture,Rect2(offset,extent.size*scale_factor),false)
		for t in names: positions[t] = offset+(centers[t]-extent.position)*scale_factor
	elif layout=="分区图" or n>12:
		var cols = clampi(ceili(sqrt(n*area.size.x/area.size.y)),1,n)
		var step = area.size/Vector2(cols,ceili(n/float(cols)))
		for i in n:
			var tile = Rect2(area.position+Vector2(i%cols,floori(i/float(cols)))*step,step)
			var t = names[i]
			positions[t] = tile.get_center()
			if n>22: bounds[t] = tile
			if layout=="分区图": draw_rect(tile.grow(-2),scene.nodes[t].color)
	else:
		for i in n:
			var angle = TAU*i/n-(0 if n==2 else PI/2)
			positions[names[i]] = size/2+Vector2.from_angle(angle)*(size/2-Vector2(63,39))*(1 if n>1 else 0)
	var dense = n>10 and size.x<650 or n>22
	var shifted = {}
	for arrow in scene.arrows:
		if n>22 and scene.arrows.size()>100 and highlighted not in [arrow.from,arrow.to]: continue
		var d = positions[arrow.to]-positions[arrow.from]
		if d.length()<(10 if n>22 else 30): continue
		var pair = [arrow.from,arrow.to]
		pair.sort()
		var key = JSON.stringify(pair)
		var index = shifted.get(key,0)
		shifted[key] = index+1
		var u = d.normalized()
		var v = u.orthogonal()
		var bend = v*(1 if pair[0]==arrow.from else -1)*([0,29,-29,51,-51][index%5])
		var middle = (positions[arrow.from]+positions[arrow.to])/2+bend
		var end = positions[arrow.to].lerp(middle,clampf(38.0/maxf(1,middle.distance_to(positions[arrow.to])),0.14,0.85))
		if n>22: end = positions[arrow.to]-u*4
		var path = PackedVector2Array([positions[arrow.from],middle,end])
		draw_polyline(path,DARK,4,true)
		draw_polyline(path,arrow.color,2,true)
		var direction = (end-middle).normalized()
		draw_colored_polygon([end,end-direction*9+direction.orthogonal()*5,end-direction*9-direction.orthogonal()*5],arrow.color)
		if not dense and d.length()>112 and index<5 and (not texture or size.x>550):
			var w = minf(106,arrow.label.length()*13+13)
			draw_rect(Rect2(middle-Vector2(w/2,11),Vector2(w,21)),DARK)
			_text(arrow.label,middle+Vector2(0,5),w-4,13,arrow.color)
	if live and texture and n>22:
		_marker(highlighted if positions.has(highlighted) else pinned)
		return
	for t in names:
		var node = scene.nodes[t]
		var pt = positions[t]
		if n>22:
			if layout=="关系网": draw_circle(pt,5,node.color)
			if t!=highlighted and t!=pinned: continue
			draw_circle(pt,7,Color("fff0bc"),false,2)
			pt.y-=18
		var value = node.notes.back()[1] if node.notes else ""
		var h = 21 if dense or not value else 42
		var w = clampf(maxi(t.length()*15,value.length()*9)+14,46,112) if not dense else 61
		pt = pt.clamp(Vector2(w/2+2,h/2+2),size-Vector2(w/2+2,h/2+2))
		var rect = Rect2(pt-Vector2(w,h)/2,Vector2(w,h))
		if texture and n<=22:
			for attempt in 12:
				if not bounds.values().any(func(other):return rect.grow(2).intersects(other)): break
				var candidate = pt+Vector2.from_angle(attempt*TAU/6)*(h+3)*(1 if attempt<6 else 1.7)
				rect.position = candidate.clamp(rect.size/2,size-rect.size/2)-rect.size/2
			pt = rect.get_center()
		if n<=22: bounds[t] = rect
		draw_rect(rect,Color("0c2226ec"))
		var border = Color("fff0bc") if highlighted==t or pinned==t else node.color.lightened(0.25)
		draw_rect(rect,border,false,3 if highlighted==t else 1)
		if layout=="关系网": draw_rect(Rect2(rect.position,Vector2(5,h)),node.color)
		_text(t,pt+Vector2(0,5 if h==21 else -4),w-6,12 if dense else 14)
		if h>21: _text(value,pt+Vector2(0,15),w-5,14,Color("f4d897"))


func _plot():
	var lo = INF
	var hi = -INF
	for line in scene.lines:
		for v in line.values:
			if v==null: continue
			lo=minf(lo,v)
			hi=maxf(hi,v)
	if lo==INF:
		_text("所选时段没有数值",size/2,size.x-8,16,MUTED)
		return
	if lo==hi:
		lo-=1
		hi+=1
	var area = Rect2(Vector2(65,20),size-Vector2(83,60))
	for i in 5:
		var y = area.position.y+area.size.y*i/4
		draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("315052"))
		_text(String.num(lerpf(hi,lo,i/4.0),2),Vector2(32,y+5),62,13,MUTED)
	_text(scene.start,Vector2(73,size.y-12),130,13,MUTED)
	if scene.frames>1: _text(scene.end,Vector2(size.x-73,size.y-12),130,13,MUTED)
	for line in scene.lines:
		var last = null
		for i in scene.frames:
			var value = line.values[i]
			if value==null:
				last=null
				continue
			var pt = area.position+area.size*Vector2(i/float(maxi(1,scene.frames-1)),(hi-value)/(hi-lo))
			if last!=null: draw_line(last,pt,line.color,3.8 if highlighted==line.name else 2.2,true)
			draw_circle(pt,3,line.color,true,-1,true)
			if i==scene.frames-1: bounds[line.name]=Rect2(pt-Vector2(8,8),Vector2(16,16))
			last=pt
