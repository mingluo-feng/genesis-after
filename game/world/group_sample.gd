extends Control
## 轻量轮廓示意只读取形状偏好，不调用地图生成器。
var row
var variation = 0


func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("071e29"))
	for i in 3:
		var center = Vector2((i+0.5)*size.x/3,size.y/2)
		var points = PackedVector2Array()
		var ratio = row.ratio
		var phase = variation*2.13+i*2.6
		var vertical = row.direction==2 or (row.direction==0 and i==1)
		var radius = minf(size.y*0.36,size.x*0.126)
		var sides = 6 if row.shape=="规则多边" else 72
		for j in sides:
			var a = TAU*j/sides
			var v = Vector2.from_angle(a)
			var k = 1.0-0.42*(1-row.compact/100.0)
			v = Vector2(signf(v.x)*pow(absf(v.x),k),signf(v.y)*pow(absf(v.y),k))
			v.y = v.y/ratio*(1+row.rough*0.0012*(cos(6*a+phase)+0.6*sin(11*a)))+row.rough*0.002*sin(4*v.x+phase)
			if vertical: v = Vector2(v.y,v.x)
			points.append(center+v*radius)
		draw_colored_polygon(points,Color("24675f"))
		points.append(points[0])
		draw_polyline(points,Color("86ebcf"),1.5,true)
