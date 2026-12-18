extends Control
## 地图与地块实验场。正式局与实验场共用底图和地块建局逻辑，年度快照独立。
const Geo = preload("res://map/region_world.gd")
const NaturePanel = preload("res://labs/map/nature_panel.gd")
const Chart = preload("res://map/chart.gd")
const NIGHT = Color("112627")
const PANEL = Color("1a3333")
const STROKE = Color("395452")
const MUTED = Color("a1b9b1")
const IVORY = Color("f6ecd2")
const GOLD = Color("efc57f")
var chart = Chart.new()
var side = Control.new()
var nature = NaturePanel.new()
var behavior = preload("res://labs/map/behavior_panel.gd").new()
var tab_behavior
var demo = Control.new()
var tab_nature
var tab_demo
var footer = Control.new()
var mask_toggle = CheckButton.new()
var mask_controls = Control.new()
var landmark_toggle = CheckButton.new()
var naming_button
var opacity = HSlider.new()
var nation_count = SpinBox.new()
var roster_list = VBoxContainer.new()
var roster_note
var seed_field = LineEdit.new()
var sea
var hills
var count
var expansion
var make_button
var random_button
var reset_button
var counters = []
var heading
var details
var footnote
var scale_text
var settings = []
var job = Thread.new()
var busy = false
var export_button
var spinner
var ornaments = Control.new()
var serif = SystemFont.new()
var regional = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas())).world_maps.regional


func _ready():
	get_window().min_size = Vector2i(960,600)
	theme = Theme.new()
	var font = SystemFont.new()
	font.font_names = ["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"]
	theme.default_font = font
	theme.default_font_size = 16
	serif.font_names = ["STKaiti","KaiTi","SimSun","Noto Serif CJK SC"]
	add_child(chart)
	chart.load_demo_countries()
	add_child(side)
	add_child(footer)
	chart.picked.connect(_inspect)
	_header()
	_controls()
	_bottom()
	chart.magnification.connect(func(k): scale_text.text = "%d%%" % roundi(k*100))
	add_child(ornaments)
	ornaments.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ornaments.draw.connect(_decoration)
	spinner = _label(self,"正在绘制山河…",0,0,260,54,20,GOLD)
	spinner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spinner.add_theme_stylebox_override("normal",_box(NIGHT,GOLD))
	resized.connect(_layout)
	_layout()
	_mask(false)
	_generate()


func _layout():
	export_button.position.x = size.x-157
	var w = size.x-340
	var h = size.y-152
	var fit = minf(w/Geo.W,h/Geo.H)
	chart.size = Chart.SPAN * fit
	chart.position = Vector2(18+(w-chart.size.x)/2,83+(h-chart.size.y)/2)
	side.position = Vector2(size.x-284,84)
	side.size = Vector2(260,800)
	footer.position = Vector2(20,size.y-57)
	footer.size = Vector2(w,48)
	footnote.position.x = w-408
	spinner.position = chart.position+(chart.size-spinner.size)/2
	ornaments.size = size
	ornaments.queue_redraw()
	queue_redraw()


func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
	draw_rect(Rect2(0,0,size.x,68),Color("172e2f"))
	draw_rect(Rect2(size.x-304,68,304,size.y-68),PANEL)
	draw_line(Vector2(0,68),Vector2(size.x,68),Color(GOLD,0.5),1)
	draw_line(Vector2(size.x-304,68),Vector2(size.x-304,size.y),STROKE,1)
	for y in [350,616]:
		draw_line(side.position+Vector2(0,y),side.position+Vector2(260,y),STROKE,1)
	_rose(self,Vector2(42,34),22,GOLD,NIGHT)


func _rose(node,center,r,light,dark):
	node.draw_circle(center,r*0.68,dark,false,1.0,true)
	node.draw_circle(center,r*0.61,light,false,1.0,true)
	for i in 8:
		var u = Vector2.UP.rotated(i*PI/4)
		var v = u.orthogonal()
		var top = center+u*r*(1.0 if i%2 == 0 else 0.58)
		var base = center+u*r*0.19
		node.draw_colored_polygon([center,top,base+v*r*0.17],light)
		node.draw_colored_polygon([center,top,base-v*r*0.17],dark)
		node.draw_polyline([base+v*r*0.17,top,base-v*r*0.17],dark,0.8,true)
	node.draw_circle(center,r*0.1,light,true,-1,true)


func _decoration():
	var box = Rect2(chart.position,chart.size)
	ornaments.draw_rect(box.grow(4),Color(GOLD,0.54),false,1)
	ornaments.draw_rect(box.grow(1),Color(GOLD,0.9),false,1)
	for dx in [-1,1]:
		for dy in [-1,1]:
			var p = box.get_center()+Vector2(dx,dy)*(box.size/2+Vector2(5,5))
			ornaments.draw_polyline([p-Vector2(dx*23,0),p,p-Vector2(0,dy*23)],GOLD,2)
	var rose = box.position+Vector2(62,76)
	_rose(ornaments,rose,41,Color("f4e5b7"),Color("253f3c"))
	var ink = IVORY
	ornaments.draw_string(serif,rose+Vector2(-9,-44),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,18,ink)
	ornaments.draw_string(serif,box.end-Vector2(110,19),"山 河 图 志",HORIZONTAL_ALIGNMENT_LEFT,-1,18,ink)


func _box(color: Color,edge: Color):
	var b = StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = edge
	b.set_border_width_all(1)
	b.set_corner_radius_all(5)
	return b


func _put(parent,node,x,y,w,h):
	parent.add_child(node)
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)
	return node


func _label(parent,title,x,y,w,h,sz=16,color=IVORY):
	var l = Label.new()
	l.text = title
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",sz)
	return _put(parent,l,x,y,w,h)


func _button(parent,title,x,y,w,h,action,accent=false):
	var b = Button.new()
	b.text = title
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	b.add_theme_stylebox_override("normal",_box(GOLD if accent else PANEL,GOLD if accent else STROKE))
	b.add_theme_stylebox_override("hover",_box(GOLD.lightened(0.22) if accent else STROKE,GOLD))
	b.add_theme_stylebox_override("pressed",_box(GOLD,GOLD))
	b.add_theme_color_override("font_color",NIGHT if accent else IVORY)
	b.add_theme_color_override("font_hover_color",NIGHT if accent else IVORY)
	b.add_theme_color_override("font_pressed_color",NIGHT)
	b.add_theme_color_override("font_hover_pressed_color",NIGHT)
	b.add_theme_stylebox_override("hover_pressed",_box(GOLD,GOLD))
	return _put(parent,b,x,y,w,h)


func _header():
	var title = _label(self,"山 河 图 志",79,9,210,48,31,GOLD)
	title.add_theme_font_override("font",serif)
	_label(self,"地图与地块",261,16,150,36,16,MUTED)
	mask_toggle.text = "国家疆域"
	mask_toggle.toggled.connect(_mask)
	mask_toggle.tooltip_text = "在当前底图叠加国家颜色、国界、国名与首都"
	_put(self,mask_controls,520,14,420,40)
	_put(mask_controls,mask_toggle,0,0,150,40)
	_label(mask_controls,"着色强度",150,0,76,40,16,MUTED)
	opacity.min_value = 0
	opacity.max_value = 100
	opacity.value = 55
	opacity.scrollable = false
	opacity.tooltip_text = "调低后更容易看清地貌，调到零只保留国界与标记"
	opacity.value_changed.connect(func(v): chart.shader.set_shader_parameter("tint_strength",v/100.0))
	_put(mask_controls,opacity,224,0,112,40)
	landmark_toggle.text = "山河名"
	landmark_toggle.button_pressed = chart.show_landmarks
	landmark_toggle.tooltip_text = "显示地理名称，放大可见更多标注"
	landmark_toggle.toggled.connect(func(on): chart.show_landmarks = on)
	_put(self,landmark_toggle,900,14,124,40)
	naming_button = _button(self,"命名规则",1184,14,88,40,chart.edit_names)
	export_button = _button(self,"导出地图  ↗",0,14,133,40,_save)
	export_button.tooltip_text = "把当前可见的地图保存为 PNG"


func _slider(title,y,lo,hi,initial,increment=1,parent=side):
	_label(parent,title,0,y,165,28)
	var readout = _label(parent,str(int(initial)),177,y,83,28,16,GOLD)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var s = HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = increment
	s.value = initial
	s.scrollable = false
	s.add_theme_stylebox_override("slider",_box(NIGHT,NIGHT))
	s.add_theme_stylebox_override("grabber_area",_box(GOLD,GOLD))
	s.add_theme_stylebox_override("grabber_area_highlight",_box(GOLD,GOLD))
	s.value_changed.connect(func(v): readout.text = str(int(v)))
	return _put(parent,s,0,y+27,260,22)


func _controls():
	_label(side,"绘制新图",0,0,195,33,21,GOLD)
	reset_button = _button(side,"重置参数",160,0,100,32,_defaults)
	seed_field.text = "云海"
	seed_field.max_length = 30
	seed_field.placeholder_text = "输入种子"
	seed_field.add_theme_stylebox_override("normal",_box(NIGHT,STROKE))
	seed_field.add_theme_color_override("font_color",IVORY)
	seed_field.text_submitted.connect(func(_value): _generate())
	_put(side,seed_field,48,53,135,40)
	_label(side,"种子",0,53,46,40,16,MUTED)
	random_button = _button(side,"随机",188,53,72,40,_random)
	sea = _slider("海平面",111,-14,14,regional.sea)
	hills = _slider("山势",173,35,85,regional.hills)
	count = _slider("地区数量",235,regional.counts.front(),regional.counts.back(),regional.default_count,10)
	make_button = _button(side,"生 成 地 图",0,293,260,42,_generate,true)
	tab_nature = _button(side,"地块演化",0,360,84,34,_tab.bind(true))
	tab_demo = _button(side,"演示国家",88,360,84,34,_tab.bind(false))
	tab_behavior = _button(side,"种族行为",176,360,84,34,_tab.bind(false,true))
	_put(side,behavior,0,402,260,210)
	behavior.build(self)
	_put(side,nature,0,402,260,210)
	nature.build(self)
	_put(side,demo,0,402,260,210)
	_label(demo,"国家数量",0,0,124,34,16,MUTED)
	nation_count.min_value = 0
	nation_count.max_value = count.value
	nation_count.value = mini(chart.roster_size,int(count.value))
	nation_count.suffix = "国"
	nation_count.value_changed.connect(_populate)
	nation_count.tooltip_text = "按内置阵容顺序取用，超过名单时补入临时国家。每个地区至多一座首都。"
	_put(demo,nation_count,144,0,116,34)
	roster_note = _label(demo,"",0,34,260,24,14,MUTED)
	expansion = _slider("扩张进度（%）",58,0,100,83,1,demo)
	expansion.value_changed.connect(_territory)
	var scroll = _put(demo,ScrollContainer.new(),0,112,260,96)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_list.add_theme_constant_override("separation",0)
	roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(roster_list)
	heading = _label(side,"地区志",0,620,260,34,20,GOLD)
	details = _label(side,"",0,660,264,134,15,IVORY)
	details.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	details.add_theme_constant_override("line_spacing",4)
	_tab(true)


func _tab(active,trial=false):
	nature.visible = active
	demo.visible = not active and not trial
	behavior.visible = trial
	mask_controls.visible = not trial
	behavior.show_controls(trial)
	_mask(mask_toggle.button_pressed and not trial)
	var current = tab_behavior if trial else (tab_nature if active else tab_demo)
	for b in [tab_nature,tab_demo,tab_behavior]:
		var chosen = b == current
		b.add_theme_stylebox_override("normal",_box(STROKE if chosen else PANEL,GOLD if chosen else STROKE))
		b.add_theme_color_override("font_color",GOLD if chosen else IVORY)
	nature.refresh()
	if trial and chart.world: behavior.install(chart.world)


func _bottom():
	_button(footer,"−",0,4,40,36,_zoom.bind(0.8))
	scale_text = _label(footer,"100%",41,4,72,36,16)
	scale_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(footer,"+",114,4,40,36,_zoom.bind(1.25))
	_button(footer,"全图",168,4,74,36,chart.reset)
	_label(footer,"滚轮缩放   ·   拖动平移   ·   点击查看地区",266,4,360,36,15,MUTED)
	footnote = _label(footer,"",0,4,408,36,15,GOLD)
	footnote.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _zoom(ratio):
	chart.zoom_at(chart.size*0.5,ratio)


func _defaults():
	seed_field.text = "云海"
	sea.value = regional.sea
	hills.value = regional.hills
	count.value = regional.default_count


func _random():
	seed_field.text = str(randi_range(100000,999999))
	_generate()


func _generate():
	if busy or nature.remaining > 0:
		return
	seed_field.text = seed_field.text.strip_edges()
	if seed_field.text.is_empty():
		seed_field.text = "云海"
	seed_field.release_focus()
	settings = [seed_field.text,int(sea.value),int(hills.value),int(count.value)]
	spinner.show()
	_lock_settings(true)
	busy = true
	job.start(_compute.bind(settings))


func _lock_settings(locked):
	tab_behavior.disabled = locked
	behavior.locked(locked)
	for b in [make_button,export_button,random_button,reset_button]:
		b.disabled = locked
	for s in [sea,hills,count]:
		s.editable = not locked
	seed_field.editable = not locked
	nation_count.editable = not locked
	nature.locked(locked)


func _compute(options):
	var data = Geo.new()
	data.build(options[0],options[1],options[2],options[3],regional)
	return data


func _process(_delta):
	if busy and not job.is_alive():
		var data = job.wait_to_finish()
		behavior.clear()
		chart.install(data)
		nature.install(data)
		nation_count.set_value_no_signal(mini(int(nation_count.value),data.regions.size()-1))
		nation_count.max_value = data.regions.size()-1
		_populate(nation_count.value)
		if behavior.visible: behavior.install(data)
		footnote.text = "%s   /   %d 地区   /   陆地 %d%%" % [data.key.left(12),data.regions.size()-1,roundi(100.0*data.land_count/Geo.SIZE)]
		spinner.hide()
		_lock_settings(false)
		busy = false
	elif nature.remaining > 0:
		nature.advance()


func _exit_tree():
	if job.is_started():
		job.wait_to_finish()


func _mask(enabled):
	chart.set_nations(enabled)
	opacity.editable = enabled
	opacity.modulate.a = 1.0 if enabled else 0.4
	if chart.world:
		_inspect(chart.selected)


func _populate(amount):
	if not chart.world:
		return
	chart.populate(int(amount),expansion.value)
	counters.clear()
	for row in roster_list.get_children():
		roster_list.remove_child(row)
		row.queue_free()
	var extra = maxi(0,int(amount)-chart.roster_size)
	roster_note.text = "内置阵容 %d 国" % mini(int(amount),chart.roster_size)
	if extra:
		roster_note.text += "   ·   临时补入 %d 国" % extra
	elif amount < chart.roster_size:
		roster_note.text = "使用内置阵容中的前 %d 国" % int(amount)
	if not amount:
		roster_note.text = "增加国家数量可预览疆域"
	for c in chart.world.capitals.size():
		var row = Control.new()
		row.custom_minimum_size.y = 24
		roster_list.add_child(row)
		var dot = ColorRect.new()
		dot.color = chart.dyes[c]
		_put(row,dot,2,6,12,12)
		_label(row,chart.countries[c],25,0,152,24,15)
		var counter = _label(row,"",172,0,66,24,15,MUTED)
		counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		counters.append(counter)
	_update_counts()


func _territory(progress):
	if not chart.world:
		return
	chart.preview(progress)
	_update_counts()


func _update_counts():
	var values = chart.owners.values()
	for c in counters.size():
		counters[c].text = "%d 区" % values.count(c)
	_inspect(chart.selected)


func _inspect(id):
	if behavior.visible:
		behavior.inspect(id)
		return
	if not id:
		heading.text = "地区志"
		details.text = nature.summary() if nature.visible else "点选陆地，查看地形与归属。\n再点一次即可取消选中。"
		return
	var r = chart.world.regions[id]
	var name = chart.countries[chart.owners[id]] if id in chart.owners else "无主地"
	heading.text = "%s   ·   %s" % [r.name,name] if chart.show_nations else r.name
	if nature.visible and nature.frame.has("state") and nature.frame.state.tiles.has(r.name):
		details.text = nature.describe(r.name)
		return
	var forest = roundi(100.0*r.forest/r.area)
	var mountain = roundi(100.0*r.mountain/r.area)
	forest = mini(100-mountain,forest)
	details.text = "%s   %s   相邻 %d 区\n平原 %d%%    森林 %d%%\n山地 %d%%    湿度 %d%%\n温度指数 %d    面积 %d 像素" % [
		"沿岸" if r.coast else "内陆","有河流" if r.river else "无河流",r.near.size(),
		100-forest-mountain,forest,mountain,roundi(100*r.wet/r.area),roundi(100*r.temp/r.area),r.area]


func _save():
	export_button.disabled = true
	await RenderingServer.frame_post_draw
	var path = "user://山河图志-%d.png" % int(Time.get_unix_time_from_system()*1000)
	var err = map_image().save_png(path)
	export_button.disabled = false
	if err == OK:
		OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))
	else:
		footnote.text = "导出失败，请检查保存目录"


func map_image() -> Image:
	var img = get_viewport().get_texture().get_image()
	var rect = get_viewport().get_screen_transform()*chart.get_global_rect()
	return img.get_region(Rect2i(rect))
