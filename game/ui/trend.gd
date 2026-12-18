extends Control
## 截至当前所选年份的领地趋势。使用国别一致的颜色，所选国加粗。

var world
var focus
var index
var palette


func show_until(w, turn_index, cid, colors):
	world = w
	index = turn_index
	focus = cid
	palette = colors
	visible = index > 0
	queue_redraw()


# 每个横向像素保留最小与最大值，按发生顺序连线。首尾单列，避免长局漏掉短暂峰值。
func _samples(cid, width):
	var points = PackedVector2Array([Vector2(0,world.history[0].nations[cid].land.size())])
	var stride = maxi(1,ceili(float(index-1)/width))
	for start in range(1,index,stride):
		var low = Vector2(start,world.history[start].nations[cid].land.size())
		var high = low
		for i in range(start+1,mini(start+stride,index)):
			var area = world.history[i].nations[cid].land.size()
			if area < low.y: low = Vector2(i,area)
			if area > high.y: high = Vector2(i,area)
		if high.x < low.x: points.append(high)
		points.append(low)
		if high.x > low.x: points.append(high)
	points.append(Vector2(index,world.history[index].nations[cid].land.size()))
	return points


func _plot(graph):
	var peak = 0
	var lines = {}
	for cid in world.order:
		var samples = _samples(cid,int(graph.size.x))
		for point in samples: peak = maxi(peak,int(point.y))
		lines[cid] = samples
	var current = int(lines[focus][-1].y)
	var scale = graph.size/Vector2(index,maxi(1,peak))
	for points in lines.values():
		for i in points.size():
			points[i] = graph.position+Vector2(points[i].x*scale.x,graph.size.y-points[i].y*scale.y)
	return {"peak":peak,"current":current,"lines":lines}


func _draw():
	if not world or not index or focus not in world.order or size.x < 9 or size.y <= 35:
		return
	var graph = Rect2(4,29,size.x-8,size.y-35)
	var plot = _plot(graph)
	var text = Color(world.cfg.theme.text_dim)
	var font = get_theme_default_font()
	draw_circle(Vector2(5,12),4,palette[focus])
	draw_string(font,Vector2(16,17),"领土变化  ·  %d 区" % plot.current,HORIZONTAL_ALIGNMENT_LEFT,-1,15,palette[focus])
	draw_string(font,Vector2(0,17),"各国历年最高 %d 区" % plot.peak,HORIZONTAL_ALIGNMENT_RIGHT,size.x,15,text)
	for j in [0.0,0.5,1.0]:
		var p = graph.position + Vector2(0,graph.size.y*j)
		draw_line(p,p+Vector2(graph.size.x,0),Color(world.cfg.theme.line))
	# 所选国最后绘制，重合的线段和末年标记仍然清晰。
	for cid in world.order:
		if cid != focus: _draw_line(plot.lines[cid],cid)
	_draw_line(plot.lines[focus],focus)


func _draw_line(points,cid):
	draw_polyline(points,palette[cid],3 if cid == focus else 1.25,true)
	draw_circle(points[-1],3,palette[cid])
