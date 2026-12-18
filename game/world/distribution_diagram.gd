extends Control
## 以实测分区编号绘制简图。涂抹坐标相对区域外框，不修改地块资料。
const Plan = preload("res://map/group_plan.gd")
const Geo = Plan.Geo
const Rules = Plan.Distribution
const Zones = Plan.Zones
const COLORS = ["60c9af","e7b267","83a9ec","df909a","97c772","c69fe6","6bcada","c9a492"]
signal painted
signal picked(id)
var space
var slots
var bounds = []
var view = Rect2(Vector2.ZERO,Zones.SPAN)
var mode = "分组"
var only = -1
var texture
var focused = []
var brush
var transform_map = Transform2D.IDENTITY
var targets = []
var drawing = false
var zone_names = []
var area_scale = 0.0
var unit = ""


static func colors(data,items,kind,highlight=[],related=[]):
	var result = [Color.TRANSPARENT]
	var groups = []
	var tiles = []
	var largest = 1
	for item in items:
		if item.row.id not in groups: groups.append(item.row.id)
		if item.row.tile not in tiles: tiles.append(item.row.tile)
		largest = maxi(largest,item.pixels)
	groups.sort()
	tiles.sort()
	for i in items.size():
		var s = items[i]
		var index = groups.find(s.row.id)
		if kind=="地块": index = tiles.find(s.row.tile)
		elif kind=="区域": index = int(s.get("zone",0))
		var color = Color(COLORS[index%COLORS.size()]) if index<COLORS.size() else Color.from_hsv(fposmod(index*0.618,1),0.55,0.9)
		if kind=="面积": color = Color("1c526c").lerp(Color("f3db8e"),sqrt(float(s.pixels)/largest))
		if kind=="邻接": color = Color("1b5261").lerp(Color("a8ddc5"),minf(1,data.near[i+1].size()/10.0))
		if highlight:
			color = Color("77d9bb") if i+1 in related else Color("204354")
			if i+1 in highlight: color = Color("ff975b")
		result.append(color)
	return result


static func image(data,items,kind,highlight=[],region=-1,related=[]):
	var palette = colors(data,items,kind,highlight,related)
	var ids = data.ids
	var img = Image.create_empty(Geo.W,Geo.H,false,Image.FORMAT_RGBA8)
	for p in Geo.SIZE:
		var id = ids[p]
		if not id or (region>=0 and items[id-1].get("zone",0)!=region): continue
		var border = (p%Geo.W and ids[p-1]!=id) or (p>=Geo.W and ids[p-Geo.W]!=id)
		img.set_pixel(p%Geo.W,p/Geo.W,palette[id].darkened(0.56) if border else palette[id])
	return img


func install(plan,data,items):
	space = data
	slots = items
	area_scale = float(plan.area)/Geo.SIZE
	unit = plan.unit
	zone_names = plan.get("layout",{}).get("zones",[]).map(func(z):return z.name)
	bounds = [Rect2(Vector2.ZERO,Zones.SPAN)]
	if plan.has("layout") and not Zones.plain(plan.layout):
		var areas = []
		for z in plan.layout.zones: areas.append(0)
		for s in items: areas[s.zone]+=s.pixels
		bounds = Zones.frames(plan.layout,areas).map(func(f):return f.box)
	if only>=bounds.size(): only = -1
	refresh()


func refresh():
	if not space: return
	view = bounds[only] if only>=0 and only<bounds.size() else Rect2(Vector2.ZERO,Zones.SPAN)
	texture = ImageTexture.create_from_image(image(space,slots,mode,focused,only,targets))
	queue_redraw()


func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("071923"))
	if not texture or not space: return
	var k = minf((size.x-14)/view.size.x,(size.y-14)/view.size.y)
	if k<=0: return
	transform_map = Transform2D(0,Vector2.ONE*k,0,size*0.5-view.get_center()*k)
	draw_texture_rect_region(texture,transform_map*view,view)
	if mode=="邻接":
		for id in range(1,space.near.size()):
			if only>=0 and slots[id-1].get("zone",0)!=only: continue
			var p = transform_map*Geo.point(space.anchors[id-1])
			for j in space.near[id]:
				if j>id: draw_line(p,transform_map*Geo.point(space.anchors[j-1]),Color("163c50cd"),1.2,true)
			draw_circle(p,2.3,Color("fbefd0"))
	if brush and brush.mode=="涂抹范围":
		for i in bounds.size():
			if only>=0 and only!=i: continue
			var box = transform_map*bounds[i]
			var step = box.size/Vector2(Rules.COLS,Rules.ROWS)
			for p in brush.paint:
				var pos = Vector2(int(p)%Rules.COLS,int(p)/Rules.COLS)
				draw_rect(Rect2(box.position+pos*step,step),Color("ffed70ab"))


func _get_tooltip(pos):
	if not texture or not space or drawing: return ""
	var p = transform_map.affine_inverse()*pos
	if not view.has_point(p) or not Rect2(Vector2.ZERO,Zones.SPAN).has_point(p): return ""
	var id = space.ids[int(p.y)*Geo.W+int(p.x)]
	if not id: return ""
	var item = slots[id-1]
	var z = int(item.get("zone",0))
	if only>=0 and only!=z: return ""
	var region = zone_names[z]+" · " if z<zone_names.size() else ""
	return "%s%s\n%s %s · %d 个邻区" % [region,item.row.name,String.num(item.pixels*area_scale,3),unit,space.near[id].size()]


func _gui_input(event):
	if not texture or not space: return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion): return
	var p = transform_map.affine_inverse()*event.position
	if event is InputEventMouseButton and not event.pressed:
		if drawing:
			drawing = false
			painted.emit()
		return
	if not view.has_point(p) or not Rect2(Vector2.ZERO,Zones.SPAN).has_point(p): return
	if not brush or brush.mode!="涂抹范围":
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			var id = space.ids[int(p.y)*Geo.W+int(p.x)]
			if id: picked.emit(id)
		return
	if not event.button_mask&(MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT): return
	for i in bounds.size():
		if only>=0 and only!=i: continue
		var box = bounds[i]
		if not box.has_point(p): continue
		var uv = (p-box.position)/box.size
		var index = floori(uv.x*Rules.COLS)+floori(uv.y*Rules.ROWS)*Rules.COLS
		if event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			brush.paint.erase(index)
		elif index not in brush.paint: brush.paint.append(index)
		drawing = true
		queue_redraw()
		return
