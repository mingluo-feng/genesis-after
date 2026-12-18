extends Control
## 最近 20 期，在同一量程上比较各对象的同一属性。
const Calendar = preload("res://simulation/tiles/laws/calendar.gd")
const COLORS = [Color("81dfbd"),Color("f3c47e"),Color("8ec5f6"),Color("ef9894"),Color("d0adeb"),Color("d6dc84")]
const DIM = Color("9ab5af")
var series = []
var first
var last
var left_date
var right_date
var low
var high


func display(frames,objects,field):
	first = frames.front().tick
	last = frames.back().tick
	left_date = Calendar.label(frames.front().time)
	right_date = Calendar.label(frames.back().time)
	low = INF
	high = -INF
	series.clear()
	for i in mini(objects.size(),COLORS.size()):
		var name = objects[i].name
		var values = []
		for frame in frames:
			if not frame.state.has(name):
				values.append(null)
				continue
			var v = frame.state[name].get(field,0)
			values.append(v)
			low = minf(low,v)
			high = maxf(high,v)
		series.append(values)
	if low==INF:
		low = 0
		high = 1
	elif low==high:
		low -= 1
		high += 1
	custom_minimum_size.y = 106
	mouse_filter = MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw():
	if series.is_empty(): return
	var font = get_theme_default_font()
	var ink = Color("345355")
	var left = 64.0
	var width = size.x-left-14
	var height = size.y-39
	for i in 3:
		var y = 12+height*i/2
		draw_line(Vector2(left,y),Vector2(left+width,y),ink)
		var v = lerpf(high,low,i/2.0)
		var label = String.num(v,2) if absf(v)<10000 else str(snappedf(v/1000,0.1))+"k"
		draw_string(font,Vector2(0,y+5),label,HORIZONTAL_ALIGNMENT_RIGHT,left-8,13,DIM)
	draw_string(font,Vector2(left-5,size.y-4),left_date,HORIZONTAL_ALIGNMENT_LEFT,-1,13,DIM)
	if first!=last:
		draw_string(font,Vector2(left,size.y-4),right_date,HORIZONTAL_ALIGNMENT_RIGHT,width+6,13,DIM)
	for i in series.size():
		var points = PackedVector2Array()
		for j in series[i].size():
			if series[i][j]==null:
				_segment(points,COLORS[i])
				points.clear()
				continue
			var x = left+width*j/maxi(1,last-first)
			var y = 12+height*(high-series[i][j])/(high-low)
			points.append(Vector2(x,y))
		_segment(points,COLORS[i])


func _segment(points,color):
	if points.size()>1: draw_polyline(points,color,2.2,true)
	if points.size(): draw_circle(points[-1],3.6,color,true,-1,true)
