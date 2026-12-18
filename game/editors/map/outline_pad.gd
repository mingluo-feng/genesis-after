extends Control
var points = []

func _gui_input(event):
	if not event is InputEventMouseButton or not event.pressed: return
	if event.button_index==MOUSE_BUTTON_RIGHT and points: points.pop_back()
	if event.button_index==MOUSE_BUTTON_LEFT and points.size()<128:
		var pos = event.position/size
		points.append([pos.x,pos.y])
	queue_redraw()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("0a2634"))
	var poly = PackedVector2Array()
	for pair in points: poly.append(Vector2(pair[0],pair[1])*size)
	if poly.size()>=3 and Geometry2D.triangulate_polygon(poly):
		draw_colored_polygon(poly,Color("25695c"))
		draw_line(poly[-1],poly[0],Color("e5c68b"),2,true)
	if poly.size()>=2: draw_polyline(poly,Color("73dabf"),2,true)
	for v in poly: draw_circle(v,4,Color("fff1cf"))
