extends RefCounted
## 年度地表只读当前帧，显示植被、田地和聚落。积水由地块绘图的流体效果读取。
const Metrics = preload("res://map/map_metrics.gd")
var MODES = ["年度地表","原始地貌"] + Metrics.SOURCES.values().map(func(s): return s[0])
var CUSTOM = MODES.size()
var columns = {}
var names = {}
var last_frame
var overlays = []
var mode = 0
var places = {}
var world
var terrain_texture
var last_surface
var last_tiles
var last_mode = -1
var last_annual = []


func rows():
	if mode==CUSTOM: return overlays
	if mode<2: return []
	return [Metrics.preset(Metrics.SOURCES.keys()[mode-2])]


func set_layers(items,original=false):
	overlays = items.duplicate(true)
	for row in overlays:
		for key in ["start","end","opacity"]: row[key] = int(row[key])
	mode = 1 if original else 0
	if items:
		mode = CUSTOM
		if overlays.size()==1 and Metrics.SOURCES.has(overlays[0].source) and overlays[0]==Metrics.preset(overlays[0].source):
			mode = 2+Metrics.SOURCES.keys().find(overlays[0].source)
	last_mode = -1


func hint(round_number):
	if mode == 0: return "按当年记录显示地表，放大可查看聚落"
	if mode == 1: return "建局时的底图"
	var lines = rows().map(func(row): return Metrics.legend(row,round_number,names))
	if lines.size()==1 and not columns.get(rows()[0].source,{}) and rows()[0].source!="rain":
		return Metrics.spec(rows()[0].source,names)[0]+" · 本年无记录"
	if lines.size()>2: return "%s 等 %d 层 · 调整中查看范围" % [lines[0],lines.size()]
	return "　".join(lines)


func readings(t):
	var lines = []
	for row in rows():
		if not row.opacity or not row.get("enabled",true): continue
		var info = Metrics.spec(row.source,names)
		var n = columns.get(row.source,{}).get(t)
		var value = "无记录" if n==null else Metrics.number(n)+info[2]
		lines.append(info[0]+"  "+value)
	return lines


func present(chart,frame):
	if world != chart.world:
		world = chart.world
		last_mode = -1
	var surface = frame.get("surface")
	var tiles = frame.get("tiles")
	var display = chart.display
	var annual = display.ANNUAL.map(func(key): return display.level(key))
	if last_mode == mode and annual==last_annual and is_same(frame,last_frame) and is_same(surface,last_surface) and is_same(tiles,last_tiles):
		return
	last_frame = frame
	last_annual = annual
	last_surface = surface
	last_tiles = tiles
	last_mode = mode
	places = {}
	var enabled = surface != null and mode != 1
	var living = enabled and annual.any(func(n):return n>0)
	chart.shader.set_shader_parameter("annual_surface",living)
	chart.shader.set_shader_parameter("pool_opacity",display.alpha("pools"))
	chart.shader.set_shader_parameter("field_opacity",display.alpha("fields"))
	chart.shader.set_shader_parameter("vegetation_opacity",display.alpha("vegetation"))
	columns = {}
	if mode>=2:
		var items = rows()
		names = Metrics.catalog(chart)
		columns = Metrics.project(frame,items,chart.paint,chart.species_names)
		var order = display.stack
		if preload("view_settings.gd").matches(order,items.size(),display.relations.size(),chart.reality.overlays.size()):
			order = order.lstrip("D")
			items = items.slice(0,order.length()-order.lstrip("M").length())
		chart.show_tiles(Metrics.palette(world,columns,items) if items else null)
	else:
		chart.show_tiles(null)
	if not living: return
	var image = Image.create(256,1,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for t in tiles:
		var id = world.index[t]
		var tile = tiles[t]
		var count = 0
		for amount in tile.people.values(): count += amount
		if not surface.has(t):
			if count:
				places[id] = {"people":count,"vacant":0}
			continue
		var s = surface[t]
		# 保留像素的林地差异，区域平均覆盖率只移动林缘。
		var r = world.regions[id]
		var change = (s.get("canopy",s.cover)-roundi(100+700.0*r.forest/r.area))/1000.0
		# 平底模型只画封页中的实有积水。深度决定色深，不再按旧流域纹理推算面积。
		var water = .18+.82*minf(1,s.depth/600.) if s.get("flooded",0)>0 else 0.
		image.set_pixel(id,0,Color(.5+.5*change,s.fields/1000.0,minf(1,s.water/240.0),water))
		if count or (s.vacant and s.vacant <= 12):
			places[id] = {"people":count,"vacant":s.vacant}
	if not terrain_texture:
		terrain_texture = ImageTexture.create_from_image(image)
	else:
		terrain_texture.update(image)
	chart.shader.set_shader_parameter("year_data",terrain_texture)


func draw(chart,k):
	if places.is_empty(): return
	var ink = chart.settlements
	var outline = Color("f7e8ae").darkened(.25)
	var accent = Color("ffe0a1")
	ink.draw_set_transform(Vector2.ZERO,0,Vector2.ONE/k)
	for id in places:
		var s = places[id]
		var center = world.regions[id].center*k
		var capital = chart.display.level("capitals")>0 and (id in chart.capital_ids or id in chart.ruins)
		if capital and chart.zoom < 1.5: continue
		if capital: center += Vector2(0,27)
		if s.people:
			if world.land[world.regions[id].name] == "水域":
				var sail = PackedVector2Array([center+Vector2(-3,1),center+Vector2(1,-5),center+Vector2(1,1)])
				ink.draw_colored_polygon(sail,Color("fff1ca"))
				ink.draw_polyline(sail,outline,1.0,true)
				ink.draw_line(center+Vector2(-4,2),center+Vector2(4,2),outline,2.5,true)
				ink.draw_line(center+Vector2(-3,2),center+Vector2(3,2),accent,1.0,true)
				continue
			var houses = 1 + int(s.people >= 100) + int(s.people >= 300) + 2*int(s.people >= 500)
			var scale = clampf(.65+chart.zoom*.18,.8,1.5)
			for i in houses:
				var offset = [Vector2.ZERO,Vector2(-5,2),Vector2(5,2),Vector2(-3,-4),Vector2(3,-4)][i]
				var p = center+offset*scale
				ink.draw_rect(Rect2(p-Vector2(2.6,1)*scale,Vector2(5.2,5)*scale),outline)
				ink.draw_rect(Rect2(p-Vector2(1.7,.4)*scale,Vector2(3.4,3.5)*scale),Color("ffefbf"))
				var roof = PackedVector2Array([p+Vector2(-3,0)*scale,p-Vector2(0,3.6)*scale,p+Vector2(3,0)*scale])
				ink.draw_colored_polygon(roof,Color("aa482a"))
				ink.draw_polyline(roof,outline,1.2,true)
		elif s.vacant and s.vacant <= 12:
			var color = Color(accent,1.0-s.vacant/15.0)
			ink.draw_arc(center,4,.5,5,12,outline,3,true)
			ink.draw_arc(center,4,.5,5,12,color,1.5,true)
	ink.draw_set_transform(Vector2.ZERO)
