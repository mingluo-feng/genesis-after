extends Control
## 地块的年度状态只保留当前帧与可重开的初始快照。图层与演示疆域均只读。
const RegionWorld = preload("res://map/region_world.gd")
const LAYERS = ["原始地貌","年降雨","土壤水","地表水","植被","地力"]
const MAXIMA = [1,1200,180,4000,100,100]
const UNIT = ["","毫米","毫米","毫米","%",""]
var host
var initial = {}
var frame = {}
var remaining = 0
var layer = OptionButton.new()
var rain
var year_label
var legend
var maximum
var ramp = TextureRect.new()
var steps = []
var restart
var laws_button
var laws


func build(parent):
	host = parent
	host.chart.annotation.draw.connect(_draw_outlets)
	year_label = host._label(self,"",0,0,120,32,18,host.GOLD)
	for title in LAYERS:
		layer.add_item(title)
	layer.add_theme_stylebox_override("normal",host._box(host.NIGHT,host.STROKE))
	layer.add_theme_color_override("font_color",host.IVORY)
	layer.item_selected.connect(func(_id): refresh())
	host._put(self,layer,122,0,138,32)
	rain = host._slider("后续年降雨（%）",39,0,200,100,5,self)
	rain.tooltip_text = "100% 沿用地图与当年天气，50% 将之后推进的年份降雨减半"
	for i in 3:
		var amount = [1,10,100][i]
		steps.append(host._button(self,"+%d 年" % amount,i*89,96,82,34,begin.bind(amount)))
	restart = host._button(self,"回到首年",160,140,100,30,reset)
	laws_button = host._button(self,"地块法则编辑器",0,140,149,30,open_laws)
	laws_button.tooltip_text = "自定义地块、气象与相互作用。点选陆地后可复制选区试验。"
	legend = host._label(self,"",0,176,260,28,14,host.MUTED)
	maximum = host._label(self,"",158,176,102,28,14,host.MUTED)
	maximum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ramp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	host._put(self,ramp,22,185,131,9)
	locked(true)


func locked(value):
	laws_button.disabled = value
	for b in steps:
		b.disabled = value
	restart.disabled = value
	rain.editable = not value


func open_laws():
	if not laws:
		laws = preload("res://game/editors/tiles/laws/editor.gd").new()
		host.add_child(laws)
	var place = host.chart.world.regions[host.chart.selected].name if host.chart.selected else ""
	var sample = {}
	var nearby = {}
	if frame.state.tiles.has(place):
		sample = laws.P.region(frame,place,host.chart.world)
		nearby = laws.P.region(frame,place,host.chart.world,true)
	laws.open_for(sample,nearby,host.chart.world)


func install(map):
	var built = map.natural_world()
	if not built.ok:
		push_error(built.error)
		return
	initial = built.state
	reset()


func reset():
	rain.value = 100
	frame = RegionWorld.Nature.run(initial,{"ecology":true})
	refresh()


func begin(years):
	if remaining or host.busy or frame.is_empty():
		return
	remaining = years
	host._lock_settings(true)


func advance():
	# 每帧限制结算次数，百年快进时仍可移动地图、查看地块。
	for i in mini(remaining,3):
		var start = frame.state.duplicate()
		start.year += 1
		var result = RegionWorld.Nature.run(start,{"ecology":true,"rain_percent":int(rain.value)})
		if not result.ok:
			push_error(result.error)
			remaining = 0
			break
		frame = result
		remaining -= 1
	if not remaining:
		host._lock_settings(false)
	refresh()


func refresh():
	if frame.is_empty() or not host.chart.world:
		return
	var k = layer.selected if visible else 0
	year_label.text = "第 %d 年" % frame.state.year
	ramp.visible = k != 0
	maximum.visible = k != 0
	host.chart.annotation.queue_redraw()
	if not k:
		host.chart.show_tiles(null)
		legend.text = "选择右上图层，查看地块差异"
	else:
		var gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0,.35,.7,1])
		gradient.colors = PackedColorArray([Color("b4613b"),Color("efcd86"),Color("80c8b6"),Color("10558a")])
		if k >= 4:
			gradient.colors = PackedColorArray([Color("9c563b"),Color("e3bb72"),Color("95be76"),Color("175340")])
		var bar = GradientTexture1D.new()
		bar.gradient = gradient
		ramp.texture = bar
		legend.text = "0"
		maximum.text = "%d %s" % [MAXIMA[k],UNIT[k]]
		var palette = Image.create(256,1,false,Image.FORMAT_RGBA8)
		palette.fill(Color.TRANSPARENT)
		for t in frame.state.tiles:
			var tile = frame.state.tiles[t]
			var n = tile.nature
			var values = [0,frame.local[t].rain / float(n.area),n.water / float(n.area),
				n.pool / float(n.area),n.cover / 10.0,tile.land_state.soil]
			palette.set_pixel(host.chart.world.index[t],0,gradient.sample(clampf(values[k]/float(MAXIMA[k]),0,1)))
		host.chart.show_tiles(palette)
	host._inspect(host.chart.selected)


# 只在地图上按实际像素水路高亮。选中地块不改变分水和模拟进度。
func _draw_outlets():
	var chart = host.chart
	if not visible or not chart.selected or frame.is_empty():
		return
	var map = chart.world
	var t = map.regions[chart.selected].name
	var ink = chart.annotation
	var scale_factor = chart.root_map.scale.x
	for p in frame.local[t].flows:
		var line = PackedVector2Array([map.point(p)])
		var q = p
		while map.ids[q]:
			q = map.downstream[q]
			line.append(map.point(q))
		ink.draw_polyline(line,Color("134254"),4.0 / scale_factor,true)
		ink.draw_polyline(line,Color("98fff3"),2.2 / scale_factor,true)
		ink.draw_circle(line[0],3.5 / scale_factor,host.GOLD)


func summary():
	if frame.is_empty():
		return "正在生成地图…"
	var b = frame.world
	var area = float(host.chart.world.land_count)
	return "全图年降雨 %.1f 毫米\n平均蒸散 %.1f 毫米\n入海折合 %.1f 毫米\n\n点选陆地查看水流与地力" % [b.rain/area,b.evap/area,b.sea/area]


func describe(t):
	var tile = frame.state.tiles[t]
	var b = frame.local[t]
	var n = tile.nature
	var exits = []
	for edge in n.channels.values():
		var label = edge.to if edge.to else "海"
		if label not in exits:
			exits.append(label)
	var destinations = "、".join(exits.slice(0,4))
	if exits.size() > 4:
		destinations += "等"
	return "%s　年降雨 %d 毫米\n土壤水 %.1f　地表水 %.1f mm\n植被 %.1f%%　地力 %d\n流入 %d　流出 %d\n下游　%s" % [
		host.chart.world.land[t],roundi(b.rain/float(n.area)),n.water/float(n.area),n.pool/float(n.area),
		n.cover/10.0,tile.land_state.soil,b.incoming,b.runoff,destinations]
