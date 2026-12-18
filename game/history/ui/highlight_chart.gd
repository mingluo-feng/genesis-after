extends Control
## 图上每一点都来自本国建国记录或年末结算，横向按年份等距排列。
const C = preload("res://game/history/chronicle.gd")
signal locate(id)
var calendar
var series = []
var label = ""
var selected_year = -1
var confirmed = -1
var focused = -1
var maximum = 1.0
var colors


func _ready():
	custom_minimum_size.y = 130
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_exited.connect(func():
		focused = -1
		queue_redraw())


func present(data,item,palette):
	series = data.points
	label = data.label
	colors = palette
	selected_year = item.start
	confirmed = item.confirmed
	focused = -1
	maximum = 1.0
	for p in series:
		maximum = maxf(maximum,p.value)
	visible = series.size() > 1
	queue_redraw()


func _area():
	return Rect2(53,32,maxf(1,size.x-81),size.y-59)


func _nearest(pos):
	var area = _area()
	return clampi(roundi((pos.x-area.position.x)*(series.size()-1)/area.size.x),0,series.size()-1)


func _gui_input(event):
	if series.is_empty(): return
	if event is InputEventMouseMotion:
		focused = _nearest(event.position)
		queue_redraw()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		locate.emit(series[_nearest(event.position)].id)


func _draw():
	if series.size() < 2: return
	var area = _area()
	var font = get_theme_default_font()
	var dim = Color(colors.text_dim)
	var gold = Color(colors.gold)
	var green = Color(colors.green)
	var message = "点图中年份查原始记录"
	if focused >= 0:
		var point = series[focused]
		message = "%s    %s %s" % [calendar.date(point.year),label,C.num(point.value)]
	draw_string(font,Vector2(0,18),label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,gold)
	draw_string(font,Vector2(0,18),message,HORIZONTAL_ALIGNMENT_RIGHT,size.x,15,Color(colors.text))
	for side in [0,1]:
		var y = area.end.y-side*area.size.y
		draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color(colors.line),1)
		draw_string(font,Vector2(0,y+5),C.num(snappedf(maximum*side,0.01)),HORIZONTAL_ALIGNMENT_LEFT,-1,14,dim)
	var points = PackedVector2Array()
	for i in series.size():
		var x = area.position.x+i*area.size.x/(series.size()-1)
		points.append(Vector2(x,area.end.y-area.size.y*series[i].value/maximum))
	# 逐段填充，零值长平台不形成自交多边形。
	for i in range(1,points.size()):
		var a = points[i-1]
		var b = points[i]
		if a.y == area.end.y and b.y == area.end.y: continue
		var polygon = PackedVector2Array([a,b])
		if b.y < area.end.y: polygon.append(Vector2(b.x,area.end.y))
		if a.y < area.end.y: polygon.append(Vector2(a.x,area.end.y))
		draw_colored_polygon(polygon,Color(green,0.12))
	draw_polyline(points,green,2.3,true)
	for i in series.size():
		var pos = points[i]
		var year = series[i].year
		if i == 0 or i == series.size()-1:
			draw_string(font,Vector2(pos.x-28,size.y-4),calendar.date(year,true),HORIZONTAL_ALIGNMENT_CENTER,56,14,dim)
		if i == focused or year in [selected_year,confirmed] or series.size() < 18:
			if i == focused:
				draw_line(Vector2(pos.x,area.position.y),Vector2(pos.x,area.end.y),gold)
			draw_circle(pos,4.5 if i == focused or year in [selected_year,confirmed] else 2.8,
				gold if i == focused or year in [selected_year,confirmed] else green)
