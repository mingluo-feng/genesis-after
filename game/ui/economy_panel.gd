extends ColorRect
## 河谷国独立对照实验，不改变原世界的进度。
const C = preload("res://game/history/chronicle.gd")
const Economy = preload("res://simulation/economy/economy.gd")
const METRICS = {"food":"存粮","ore":"矿产","research":"研究","pop":"人口","waste":"溢出粮"}
const HEADERS = ["路线","农工研 %","产粮","吃粮","增长耗粮","存粮","存矿","研究","人口","累计减员","累计溢出"]

var host
var econ
var palette
var rows = []
var cells = []
var buttons = {}
var graph
var marker
var weather
var detail
var slider
var stress = false
var metric = "food"


func build(parent):
	host = parent
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas()))
	econ = Economy.new(cfg)
	palette = cfg.economy.chart_colors.duplicate()
	palette.append(host.colors.gold)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(host.colors.ink)
	var margin = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,28)
	var col = host._box(margin,true,true,14)
	var title = host._box(col)
	host._label(title,"河谷国   /   经济推演",27,"gold",true)
	weather = host._btn(title,"",_change_weather,212)
	host._btn(title,"返回地图",hide,126)
	var p = econ.p
	var start = econ.initial()
	host._label(col,"独立试验    ·    %d 人起步，上限 %d 人    /    %d 粮、%d 矿    /    %d 平原、%d 山地    /    不贸易、不加点，达到人口上限后采用目标比例" % [
		p.population,p.limit,start.food,start.ore,p.plains,p.mountains],17,"text_dim")
	var sheet = host._panel(col,18)
	sheet.size_flags_vertical = SIZE_EXPAND_FILL
	var area = host._box(sheet,true,true,12)
	var bar = host._box(area)
	marker = host._label(bar,"",22,"gold",true)
	for key in METRICS:
		buttons[key] = host._btn(bar,METRICS[key],_metric.bind(key),84)
	graph = Control.new()
	graph.size_flags_vertical = SIZE_EXPAND_FILL
	graph.custom_minimum_size.y = 125
	graph.draw.connect(_draw_chart)
	area.add_child(graph)
	var controls = host._box(area)
	host._btn(controls,"起点",_move.bind(0),72)
	host._btn(controls,"上一年",func(): slider.value -= 1,82)
	slider = HSlider.new()
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.max_value = p.turns
	slider.step = 1
	slider.value = p.turns
	slider.value_changed.connect(_refresh)
	controls.add_child(slider)
	host._btn(controls,"下一年",func(): slider.value += 1,82)
	host._btn(controls,"末年",_move.bind(p.turns),72)
	var grid = GridContainer.new()
	grid.columns = HEADERS.size()
	grid.add_theme_constant_override("v_separation",8)
	grid.add_theme_constant_override("h_separation",15)
	host._panel(col,18).add_child(grid)
	for header in HEADERS:
		var label = host._label(grid,header,16,"text_dim",true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in p.routes.size():
		var line = []
		for key in HEADERS:
			var label = host._label(grid,"",17,"text",true)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if line.is_empty():
				label.add_theme_color_override("font_color",Color(palette[i]))
			line.append(label)
		cells.append(line)
	detail = host._label(col,"",16,"text")
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host._label(col,"每单位科研投入消耗 %s 矿，产 %d 研究。累计达到 %s 点时，下一年起每单位用矿农业增产 %s 粮，效果可叠加。\n增长消耗当前人口 × %d 粮，还需本年收支不亏且留足增长后全体人口一年口粮。每人可存 %d 粮，满仓后溢出。" % [
		p.orePerResearch,p.outputPerResearch,"、".join(p.discoveries.map(func(v): return str(int(v)))),p.foodPerDiscovery,
		p.growthPerPerson,p.storagePerPerson],16,"text_dim")
	_rebuild()


func _move(turn):
	slider.value = turn


func _change_weather():
	stress = not stress
	_rebuild()


func _rebuild():
	var p = econ.p
	weather.text = "%s旱灾  ·  恢复常年" % C.period(p.droughtStart,p.droughtStart+p.droughtLength-1) if stress else "常年  ·  点击模拟旱灾"
	host._paint_button(weather,stress)
	rows = econ.run(stress)
	_metric(metric)


func _metric(key):
	metric = key
	for k in buttons:
		host._paint_button(buttons[k],key == k)
	_refresh(slider.value)


func _refresh(value):
	var n = int(value)
	marker.text = "%s    ·    %s" % [C.date(n),METRICS[metric]]
	var notices = []
	if rows[0][n].dry:
		notices.append("旱灾期间每单位农业减产至多 %d 粮" % econ.p.droughtPenalty)
	for i in rows.size():
		var s = rows[i][n]
		var route = econ.p.routes[i].name
		var plan = Economy.format_shares(s.shares) if n else "—"
		cells[i][1].tooltip_text = "目标 %s  ·  农业、工业、科研" % Economy.format_shares(econ.p.routes[i].shares)
		var values = [route,plan,s.harvest,s.eat,s.paid,s.food,s.ore,s.research,s.pop,s.deaths,s.waste]
		for j in values.size():
			cells[i][j].text = String.num(values[j]).trim_suffix(".0") if values[j] is float else str(values[j])
		if s.lost:
			notices.append("%s缺粮 %s，损失 %s 人" % [route,s.short,s.lost])
		if s.switched:
			notices.append("工业国临时转耕，保留口粮")
		if n and s.level > rows[i][n-1].level:
			notices.append("%s路线取得第 %d 项农业技术" % [route,s.level])
	detail.text = "    /    ".join(notices) if notices else "工业转耕仅在预计存粮不足一年时调高农业占比。人口不足上限时，六条路线都优先恢复人口。"
	graph.queue_redraw()


func _draw_chart():
	var box = Rect2(54,12,graph.size.x-80,graph.size.y-43)
	var font = get_theme_default_font()
	var dim = Color(host.colors.text_dim)
	var high = 1.0
	for line in rows:
		for s in line:
			high = maxf(high,s[metric])
	var dx = box.size.x/econ.p.turns
	if stress:
		var start = box.position + Vector2((econ.p.droughtStart-0.5)*dx,0)
		graph.draw_rect(Rect2(start,Vector2(dx*econ.p.droughtLength,box.size.y)),Color(host.colors.red,0.19))
	for frac in [0.0,0.5,1.0]:
		var pt = box.position + Vector2(0,(1-frac)*box.size.y)
		graph.draw_line(pt,pt+Vector2(box.size.x,0),Color(host.colors.line))
		graph.draw_string(font,Vector2(0,pt.y+5),String.num(high*frac),HORIZONTAL_ALIGNMENT_RIGHT,45,14,dim)
	for tick in 7:
		var turn = roundi(econ.p.turns*tick/6.0)
		graph.draw_string(font,Vector2(box.position.x+turn*dx-20,box.end.y+23),str(turn),HORIZONTAL_ALIGNMENT_CENTER,40,15,dim)
	var cursor = box.position + Vector2(slider.value*dx,0)
	graph.draw_line(cursor,cursor+Vector2(0,box.size.y),Color(host.colors.gold),1.5)
	for i in rows.size():
		var points = PackedVector2Array()
		for s in rows[i]:
			points.append(box.position+Vector2(s.turn*dx,box.size.y*(1.0-s[metric]/high)))
		graph.draw_polyline(points,Color(palette[i]),2.6,true)
		graph.draw_circle(points[int(slider.value)],4.5,Color(palette[i]))
