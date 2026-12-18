extends Node2D
## 编辑、试验和世界共用图案。只读封存地区与外观。
const Files = preload("res://game/game_files.gd")
const Wonders = preload("res://simulation/entities/wonders.gd")
static var storm_texture: ImageTexture
static var storm_mask: ImageTexture
var definitions = {}
var rows = {}
var geography


func _init():
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# 原画保留烟尘和晶体的色差。自定义配色复用同一份带透明度的明暗图。
static func _storm(canvas,d,p,r):
	if not storm_texture:
		var image = Image.load_from_file(Files.artwork("assets/originium-storm.png"))
		if not image or image.is_empty(): return false
		image.convert(Image.FORMAT_RGBA8)
		image.fix_alpha_edges()
		image.generate_mipmaps()
		storm_texture = ImageTexture.create_from_image(image)
	var original = d.color.to_lower()==Wonders.STORM_COLOR
	if not original and not storm_mask:
		# 风带高光集中在红通道，按常规灰度转换会令改色后的风暴过暗。
		var source = storm_texture.get_image()
		source.resize(384,384,Image.INTERPOLATE_TRILINEAR)
		source.clear_mipmaps()
		var pixels = source.get_data()
		var light = PackedByteArray()
		light.resize(pixels.size()/2)
		for i in range(0,pixels.size(),4):
			light[i/2] = pixels[i]
			light[i/2+1] = pixels[i+3]
		var mask = Image.create_from_data(source.get_width(),source.get_height(),false,Image.FORMAT_LA8,light)
		mask.generate_mipmaps()
		storm_mask = ImageTexture.create_from_image(mask)
	var rect = Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2)
	canvas.draw_texture_rect(storm_texture if original else storm_mask,rect,false,Color.WHITE if original else Color(d.color))
	return true


func present(map,frame,enabled,others=true):
	geography = map
	rows = frame.get("wonders",{}).get("instances",{})
	if Wonders.grouped(definitions):
		var selection = {}
		for id in rows:
			var show_instance = enabled if definitions.get(rows[id].entity,{}).get("分组","主层")=="主层" else others
			if show_instance: selection[id] = rows[id]
		rows = selection
		enabled = enabled or others
	visible = enabled and not rows.is_empty()
	queue_redraw()


func _draw():
	var groups = {}
	for id in rows:
		var s = rows[id]
		if definitions.has(s.entity) and geography.index.has(s.region):
			groups.get_or_add(s.region,[]).append(id)
	for t in groups:
		var center = geography.regions[geography.index[t]].center
		var ids = groups[t]
		var k = maxf(.1,get_parent().scale.x)
		# 图标按屏幕尺寸显示，全图压小，放大后恢复定义尺寸。
		var scale_factor = lerpf(.64,1.,smoothstep(2.5,6.,k))/k
		for i in mini(4,ids.size()):
			var offset = Vector2.ZERO if ids.size()==1 else Vector2.RIGHT.rotated(TAU*i/mini(4,ids.size()))*17*scale_factor
			var body = definitions[rows[ids[i]].entity]
			paint(self,body,center+offset,body.size*scale_factor*(.72 if ids.size()>1 else 1.0))
		if ids.size()>4:
			draw_string(ThemeDB.fallback_font,center+Vector2(-7,6)/k,"×"+str(ids.size()),HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(8,int(15/k)),Color.WHITE)


static func paint(canvas,d,p,r):
	if d.shape=="风暴" and _storm(canvas,d,p,r): return
	var c = Color(d.color)
	var ink = Color("081926")
	canvas.draw_circle(p,r*1.25,Color(c,.16))
	canvas.draw_circle(p,r,Color(ink,.90))
	canvas.draw_arc(p,r,0,TAU,48,Color(c,.8),maxf(1,r*.045),true)
	match d.shape:
		"旋涡","风暴":
			for i in 3:
				var path = PackedVector2Array()
				for j in 26:
					var u = j/25.0
					path.append(p+Vector2.RIGHT.rotated(i*TAU/3+u*2.6)*r*(.22+.63*u))
				canvas.draw_polyline(path,c,r*.125,true)
			canvas.draw_circle(p,r*.12,Color.WHITE)
		"巨树":
			for side in [-1,1]:
				canvas.draw_line(p+Vector2(0,.12)*r,p+Vector2(side*.46,-.24)*r,c,r*.09,true)
				canvas.draw_line(p+Vector2(0,.42)*r,p+Vector2(side*.42,.63)*r,c,r*.08,true)
			canvas.draw_line(p,p+Vector2(0,.65)*r,c,r*.15,true)
			for v in [Vector2(-.37,-.2),Vector2(.37,-.2),Vector2(0,-.48)]:
				canvas.draw_circle(p+v*r,r*.32,c)
		"浮城":
			for i in [-1,0,1]:
				canvas.draw_rect(Rect2(p+Vector2(.36*i-.13,-.68+abs(i)*.3)*r,Vector2(.26,.72-abs(i)*.3)*r),c)
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(-.76,.15)*r,p+Vector2(.76,.15)*r,p+Vector2(0,.75)*r]),c)
		"手绘":
			for stroke in d.strokes:
				var line = PackedVector2Array()
				for xy in stroke: line.append(p+Vector2(xy[0],xy[1])*r*.009)
				if line.size()>1: canvas.draw_polyline(line,c,r*.09,true)
