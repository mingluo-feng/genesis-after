extends Control
## 只读预览。选中一块显示它的逻辑邻居，再点另一块请求切换关系。
const P = preload("res://map/partition.gd")
const UI = preload("res://game/ui/observer_style.gd")
const COLORS = ["65bda7","d4b675","6f95cc","b98abd","86b96d","d18466","6bbccf","c8c88c",
	"7a80b8","c27088","4a968e","b08b5f","9580ac","c7a891","99b9cf","8caa8e"]
signal toggle_pair(a,b)
signal describe(text)
var world
var texture
var selected = 0
var colors = {}
var by_type = false


func _ready():
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_exited.connect(func(): _describe(selected))


func install(map,mode):
	world = map
	by_type = mode
	selected = 0
	colors.clear()
	var keys = world.frozen.biomes.types.keys()
	keys.sort()
	for i in keys.size(): colors[keys[i]] = Color(COLORS[i%COLORS.size()])
	paint()
	_describe(0)


func paint():
	var ids = world.district_ids
	var palette = [Color.BLACK]
	for t in world.index:
		var id = world.index[t]
		var tint = colors[world.frozen.biomes.sites[t]] if by_type else Color("438c8e").lerp(Color("9ed5bd"),(id*43%97)/100.0)
		if selected:
			if id==selected: tint = Color("ffcf78")
			elif id in world.partition_space.near[selected]: tint = UI.MINT
			else: tint = tint.darkened(0.62)
		palette.append(tint)
	var img = Image.create_empty(P.W,P.H,false,Image.FORMAT_RGB8)
	for p in P.SIZE:
		var id = ids[p]
		var edge = (p%P.W and ids[p-1]!=id) or (p>=P.W and ids[p-P.W]!=id)
		img.set_pixel(p%P.W,p/P.W,Color("123342") if edge else palette[id])
	texture = ImageTexture.create_from_image(img)
	queue_redraw()


func bounds():
	var extent = Vector2(P.W,P.H)*minf(size.x/P.W,size.y/P.H)
	return Rect2((size-extent)*0.5,extent)


func _draw():
	if not texture: return
	var box = bounds()
	draw_texture_rect(texture,box,false)
	if selected:
		var graph = world.partition_space
		var center = box.position+P.Geo.point(graph.anchors[selected-1])*box.size.x/P.W
		for n in graph.near[selected]:
			var target = box.position+P.Geo.point(graph.anchors[n-1])*box.size.x/P.W
			draw_line(center,target,Color("ffe2a3"),1.7,true)
			draw_circle(target,3,Color("124549"))
		draw_circle(center,4,Color("704924"))


func _gui_input(event):
	if not world or not (event is InputEventMouseMotion or event is InputEventMouseButton): return
	var box = bounds()
	if not box.has_point(event.position): return
	var p = Vector2i((event.position-box.position)*P.W/box.size.x)
	var id = world.district_ids[p.y*P.W+p.x]
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT or selected==id: selected = 0
		elif event.button_index!=MOUSE_BUTTON_LEFT: return
		elif selected:
			toggle_pair.emit(selected,id)
		else: selected = id
		paint()
	_describe(id)


func _describe(id):
	if not world: return
	if not id:
		describe.emit("点击一块查看邻居，再点另一块可建立或断开连接。")
		return
	var t = world.regions[id].name
	var line = "%s　%s　·　面积 %d　·　%d 个邻居" % [t,world.Types.label(world,t),world.cells[t].area,world.partition_space.near[id].size()]
	if selected:
		if selected==id: line+="　·　右键取消选择"
		else: line+="　·　点击"+("断开" if id in world.partition_space.near[selected] else "连接")+" %03d" % selected
	describe.emit(line)
