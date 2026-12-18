extends Control
## 编辑几何草图。拖动只改变画布坐标或轮廓控制点。
const Zones = preload("res://map/zone_layout.gd")
const UI = preload("res://game/ui/observer_style.gd")
var editor
var transform_map = Transform2D.IDENTITY
var drag_index = -1
var handle = -1
var grab = Vector2.ZERO


func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("071923"))
	var frames = editor.allocation.get("frames",[])
	if not frames:
		var help = "完成地块分配后显示区域轮廓" if editor.allocation else "请先完成第一步的地块配置"
		draw_string(get_theme_default_font(),Vector2(0,size.y*0.5+6),help,HORIZONTAL_ALIGNMENT_CENTER,size.x,17,UI.DIM)
		return
	var current = editor.current
	var layout = editor.layout
	var view = frames[current].box if layout.separate else Rect2(Vector2.ZERO,Zones.SPAN)
	var scale = minf((size.x-24)/view.size.x,(size.y-24)/view.size.y)
	if scale<=0: return
	transform_map = Transform2D(0,Vector2.ONE*scale,0,size*0.5-view.get_center()*scale)
	var paper = transform_map*view
	draw_rect(paper,Color("0c2430"))
	for i in range(1,10):
		var x = paper.position.x+paper.size.x*i/10
		draw_line(Vector2(x,paper.position.y),Vector2(x,paper.end.y),Color("163541"))
	for i in range(1,6):
		var y = paper.position.y+paper.size.y*i/6
		draw_line(Vector2(paper.position.x,y),Vector2(paper.end.x,y),Color("163541"))
	draw_rect(paper,Color("37606a"),false,1)
	for i in frames.size():
		if layout.separate and i!=current: continue
		var frame = frames[i]
		var poly = transform_map*frame.poly
		var color = editor.tint(i)
		draw_colored_polygon(poly,Color(color,0.32 if i==current else 0.15))
		draw_polyline(poly+PackedVector2Array([poly[0]]),color,2.4 if i==current else 1.2,true)
		var center = transform_map*frame.box.get_center()
		var title = layout.zones[i].name
		var font = get_theme_default_font()
		if font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>frame.box.size.x*scale-10: title = str(i+1)
		draw_string(font,Vector2(center.x-150,center.y+5),title,HORIZONTAL_ALIGNMENT_CENTER,300,16,UI.WHITE)
		if i==current and layout.zones[i].shape==4:
			for p in poly:
				draw_circle(p,5,Color("09212c"))
				draw_circle(p,3.5,color)


func _gui_input(event):
	var frames = editor.allocation.get("frames",[])
	if not frames: return
	var layout = editor.layout
	var at = transform_map.affine_inverse()*event.position
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		drag_index = -1
		handle = -1
		if not event.pressed: return
		var index = editor.current
		if layout.zones[index].shape==4:
			for j in Zones.HANDLES:
				if (transform_map*frames[index].poly[j]).distance_to(event.position)<10:
					handle = j
					drag_index = index
					return
		if layout.separate or frames.size()==1: return
		for i in frames.size():
			if Geometry2D.is_point_in_polygon(at,frames[i].poly):
				grab = at-frames[i].box.get_center()
				drag_index = i
				editor.select(i)
				break
	elif event is InputEventMouseMotion and drag_index>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		var box = frames[drag_index].box
		if handle>=0:
			var v = (at-box.get_center())*2/box.size
			layout.zones[drag_index].radii[handle] = snappedf(clampf(v.dot(Vector2.from_angle(TAU*handle/Zones.HANDLES)),0.25,1),0.01)
		else:
			if not layout.centers:
				for frame in frames:
					var c = frame.box.get_center()
					layout.centers.append([c.x,c.y])
			var pad = box.size*0.5+Vector2.ONE*2
			var pos = (at-grab).round().clamp(pad,Zones.SPAN-pad)
			layout.centers[drag_index] = [pos.x,pos.y]
		editor.ed._update()
