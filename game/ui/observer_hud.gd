extends Control
## 边缘控件只覆盖各自的点击区域，地图继续接收其余位置的拖动和滚轮事件。

const ObserverStyle = preload("res://game/ui/observer_style.gd")
const MINT = ObserverStyle.MINT
const WHITE = ObserverStyle.WHITE
const Icons = preload("res://game/ui/ui_icons.gd")

var host
var layers_button
var settings_button
var evolution_button
var speed_button
var news_button
var canvas = Control.new()
var dock = preload("res://game/ui/observer_dock.gd").new()
var locate_button
var reset_map_button
var rail
var industry_button
var details
var region_card
var region = preload("res://game/ui/region_panel.gd").new()
var reports
var settings
var layers
var place_button
var landmark_button
var ground_row
var ground_mode = OptionButton.new()
var ground_hint
var metric_key
var metric_label
var metric_low
var metric_high
var ramp = TextureRect.new()
var entities = CheckBox.new()
var other_wonders = CheckBox.new()
var country_toggle = CheckBox.new()
var quick_layers = {}
var first_year
var wonder_button
var subject_panel
var subject_picker = preload("entity_picker.gd").new()
var wonder_history = preload("wonder_history.gd").new()
var speeds
var opened
var roster
var totals
var hover
var fade_timer = Timer.new()
var run_icon
var pause_icon
var divider
var take_button
var history_line


func _place(node,preset,x,y,w,h):
	node.set_anchors_and_offsets_preset(preset)
	node.offset_left = x
	node.offset_top = y
	node.offset_right = x+w
	node.offset_bottom = y+h


func _action(parent,key,hint,callback,px=24,title=""):
	var b = Button.new()
	b.focus_mode = FOCUS_NONE
	b.tooltip_text = hint
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(44,40)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.text = title
	if key:
		b.icon = Icons.icon(key,px)
		b.add_theme_constant_override("icon_max_width",px)
		if title:
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.add_theme_constant_override("h_separation",5)
			b.custom_minimum_size = Vector2(70,74)
	b.add_theme_font_size_override("font_size",18)
	for state in ["normal","disabled","hover","pressed","hover_pressed"]:
		var hot = state not in ["normal","disabled"]
		var tint = MINT if hot else WHITE
		if state == "disabled":
			tint = Color(WHITE,0.48)
		var suffix = "_color" if state == "normal" else "_"+state+"_color"
		b.add_theme_color_override("icon"+suffix,tint)
		b.add_theme_color_override("font"+suffix,tint)
		b.add_theme_stylebox_override(state,host._style("052831af" if hot else "00000000","00000000",3,12))
	parent.add_child(b)
	b.pressed.connect(callback)
	return b


func _floating(preset,x,y,w,h):
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel",ObserverStyle.surface(ObserverStyle.GLASS,16))
	canvas.add_child(p)
	_place(p,preset,x,y,w,h)
	p.hide()
	return p


func close():
	if opened:
		opened.hide()
		opened = null


func reveal(panel):
	close()
	opened = panel
	hover.hide()
	if panel == details or panel == region_card:
		# 让资料出现在所选地区对面，避免盖住刚刚点中的首都。
		var chart = host.map.chart
		var site = chart.world.regions[chart.world.index[host.selected]]
		var point = chart.root_map.position+site.center*chart.root_map.scale
		_position_card(panel,point.x < canvas.size.x/2)
	panel.show()


func _position_card(panel,right):
	var width = 370
	var height = 540
	if panel == details:
		width = clampi(int(canvas.size.x*0.34),374,426)
		height = mini(670,int(canvas.size.y)-154)
		host.country_panel.fit(height)
	_place(panel,PRESET_CENTER_RIGHT if right else PRESET_CENTER_LEFT,-106-width if right else 106,-height/2-10,width,height)


func _resize_card():
	if opened == details: _position_card(details,details.anchor_left==1.0)


func _switch(panel):
	if opened == panel:
		close()
	else:
		reveal(panel)


func build(screen):
	host = screen
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	canvas.mouse_filter = MOUSE_FILTER_IGNORE
	host.map.chart.fullscreen_hud = true
	canvas.add_child(host.map)
	host.map.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	host.map.chart.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close())
	# 缩放后控件可能落在浅色陆地上，边缘渐暗以保证文字对比度。
	var shade = ColorRect.new()
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	canvas.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shader = Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 edge = min(UV,1.-UV);
	float sides = .54*(1.-smoothstep(.0,.115,edge.x));
	float bars = .64*(1.-smoothstep(.0,.135,edge.y));
	COLOR = vec4(.0,.063,.095,max(sides,bars));
}"""
	shade.material = ShaderMaterial.new()
	shade.material.shader = shader
	_header()
	canvas.resized.connect(_update_date)
	_edges()
	_footer()
	_build_metric_key()
	_drawers()
	host.map.chart.place_obstacles = [host.home_button,host.date_label,host.mode_label,host.play.get_parent(),
		layers_button,settings_button,roster,rail,locate_button.get_parent(),news_button,history_line,metric_key,subject_panel]
	host.status = host._label(canvas,"",16)
	host.status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.status.add_theme_stylebox_override("normal",host._style("061c27ed","335360",9,12))
	host.status.mouse_filter = MOUSE_FILTER_IGNORE
	_place(host.status,PRESET_CENTER_TOP,-380,73,760,40)
	host.status.hide()
	add_child(fade_timer)
	fade_timer.one_shot = true
	fade_timer.timeout.connect(host.status.hide)


func notify(message):
	host.status.text = message
	host.status.show()
	fade_timer.start(4.0)


func _header():
	host.home_button = _action(canvas,"menu","主菜单  ·  Esc",host._home)
	_place(host.home_button,PRESET_TOP_LEFT,16,10,46,44)
	host.date_label = host._label(canvas,"",23)
	host.date_label.add_theme_color_override("font_color",WHITE)
	host.date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(host.date_label,PRESET_TOP_LEFT,87,10,342,44)
	host.mode_label = host._label(canvas,"",16)
	_place(host.mode_label,PRESET_TOP_LEFT,87,53,210,26)
	layers_button = _action(canvas,"layers","视图 · 图层、标注与实体观察",func():
		host.terrain_tools.reload_views()
		_switch(layers))
	_place(layers_button,PRESET_TOP_RIGHT,-122,10,46,44)
	settings_button = _action(canvas,"gear","保存、读取、关系管理与经济推演",func(): _switch(settings))
	_place(settings_button,PRESET_TOP_RIGHT,-62,10,46,44)
	var center = CenterContainer.new()
	canvas.add_child(center)
	_place(center,PRESET_CENTER_TOP,-110,12,220,44)
	center.grow_horizontal = GROW_DIRECTION_BOTH
	var bar = PanelContainer.new()
	bar.add_theme_stylebox_override("panel",host._style("12313bc9","68859352",2,24))
	center.add_child(bar)
	var row = host._box(bar,false,false,10)
	row.add_spacer(false).custom_minimum_size.x = 4
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	host.play = _action(row,"play","开始演化  ·  空格",host._toggle,19)
	run_icon = host.play.icon
	pause_icon = Icons.icon("pause",20)
	host.advance = _action(row,"step","推进一年  ·  →",host._step,19)
	for b in [host.play,host.advance]:
		b.add_theme_color_override("icon_normal_color",MINT)
		b.add_theme_color_override("icon_hover_color",WHITE)
	divider = host._label(row,"│",16,"text_dim")
	speed_button = _action(row,"down","演化速度",func(): _switch(speeds),16,"")
	speed_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_button.custom_minimum_size.x = 78
	speed_button.add_theme_constant_override("h_separation",6)
	take_button = _action(row,"","接管本国，亲自决定下一年的行动",host._request_turn,0,"接管本国")
	take_button.add_theme_color_override("font_color",MINT)
	host.previous_year = _action(row,"","上一年  ·  ←",host._browse_year.bind(-1),0,"‹ 上一年")
	host.viewed_year = host._label(row,"",18)
	host.next_year = _action(row,"","下一年  ·  →",host._browse_year.bind(1),0,"下一年 ›")
	host.branch_button = _action(row,"","另存原世界并进入分支",host._ask_branch,0,"从此年分支")
	host.branch_button.add_theme_color_override("font_color",MINT)
	host.latest = _action(row,"","回到当下  ·  Esc",host._scrub.bind(-1))
	host.latest.add_theme_color_override("font_color",MINT)
	row.add_spacer(false).custom_minimum_size.x = 4
	speeds = _floating(PRESET_CENTER_TOP,-104,68,208,70)
	var options = host._box(speeds)
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	for speed in host.menu.settings.SPEEDS:
		host.rates[speed] = host._btn(options,str(speed)+"×",host._set_speed.bind(speed),52)


func _edges():
	roster = ScrollContainer.new()
	roster.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	roster.mouse_filter = MOUSE_FILTER_STOP
	canvas.add_child(roster)
	host.country_list = host._box(roster,true,true,24)
	host.country_list.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(dock)
	rail = host._box(self,true,false,18)
	rail.alignment = BoxContainer.ALIGNMENT_CENTER
	_place(rail,PRESET_CENTER_RIGHT,-82,-129,74,258)
	host.book_button = _action(rail,"book","翻阅史书",dock.toggle.bind("book"),31,"史书")
	industry_button = _action(rail,"industry","查看产业",dock.toggle.bind("industry"),31,"产业")
	wonder_button = _action(rail,"book","逐年查看实体、灾害与内化世界",wonder_history.open,31,"实体录")
	subject_panel = _floating(PRESET_TOP_LEFT,20,84,328,0)
	subject_panel.add_theme_stylebox_override("panel",ObserverStyle.surface(Color("041c27eb"),12,12,ObserverStyle.LINE))
	subject_panel.add_child(subject_picker)
	subject_panel.minimum_size_changed.connect(func(): subject_panel.size.y = subject_panel.get_combined_minimum_size().y)
	subject_picker.build(host)
	subject_picker.changed.connect(host.terrain_tools.choose_subject)
	subject_picker.leave.connect(_toggle_subject)
	canvas.add_child(wonder_history)
	_place(wonder_history,PRESET_CENTER,-412,-283,824,566)
	wonder_history.build(self)
	dock.build(self)
	var tools = host._box(canvas,true,false,2)
	_place(tools,PRESET_BOTTOM_RIGHT,-62,-109,44,82)
	locate_button = _action(tools,"pin","定位首都",_locate_capital,25)
	reset_map_button = _action(tools,"atlas","复位全图  ·  Home",host.map.reset,25)


func _toggle_subject():
	close()
	hover.hide()
	host.terrain_tools.toggle_subject()


func _locate_capital():
	var capital = host.sim.capital_site(host.focus)
	var chart = host.map.chart
	if chart.zoom < 2.2:
		host.map.zoom_at(host.map.size/2,2.2/chart.zoom)
	host.map.center(capital)
	host.selected = capital
	host._refresh()


func build_roster():
	var count = host.sim.order.size()+host.sim.entity_countries.filter(func(row): return row.id not in host.sim.order).size()
	var height = maxi(1,mini(count,9)*78-24)
	_place(roster,PRESET_CENTER_LEFT,24,-height/2-36,60,height)
	# 国徽来自文明包，也允许玩家导入方形图片。仅在按钮内做圆形裁切。
	var mask = Shader.new()
	mask.code = """
shader_type canvas_item;
void fragment(){
	if (TEXTURE_PIXEL_SIZE.x < .5) {
		COLOR.a *= 1.-smoothstep(.467,.49,length(UV-.5));
	}
}"""
	var material = ShaderMaterial.new()
	material.shader = mask
	for cid in host.sim.order:
		var b = _action(host.country_list,"","",host._country_clicked.bind(cid))
		b.custom_minimum_size = Vector2(54,54)
		b.size_flags_horizontal = SIZE_SHRINK_CENTER
		b.icon = host.map.seals[cid]
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.material = material
		b.add_theme_constant_override("icon_max_width",50)
		b.add_theme_color_override("icon_hover_color",WHITE)
		var hot = host._style("122632",MINT,2,27)
		hot.set_border_width_all(2)
		b.add_theme_stylebox_override("hover",hot)
		host.cards[cid] = [b,host._style("122632",host.map.palette[cid].lightened(.35),2,27),hot]
	for entry in host.sim.world_setup.get("entity_countries",[]):
		if entry.rules.country.id in host.sim.order: continue
		var title = entry.rules.country.name
		var b = _action(host.country_list,"",title+"　·　无国土，查看起始地区",_locate_entity.bind(entry.place))
		b.custom_minimum_size = Vector2(54,54)
		b.size_flags_horizontal = SIZE_SHRINK_CENTER
		if entry.has("template"):
			b.icon = host.menu.pack_crest(entry.template)
			b.material = material
			b.add_theme_constant_override("icon_max_width",50)
		else: b.text = title.left(2)
		b.add_theme_stylebox_override("normal",host._style("122632",MINT,2,27))


func _locate_entity(t):
	var chart = host.map.chart
	if chart.zoom < 2.2: host.map.zoom_at(host.map.size/2,2.2/chart.zoom)
	chart.center_region(chart.world.index[t])
	host.map.picked.emit(t)
	region.open(true)


func _footer():
	news_button = _action(canvas,"","世界年报",func(): host._show_news(false))
	_place(news_button,PRESET_BOTTOM_LEFT,20,-78,286,48)
	news_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	news_button.clip_text = true
	news_button.icon = Icons.icon("knob",11,"#56f6d2")
	news_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	news_button.add_theme_constant_override("icon_max_width",11)
	news_button.add_theme_constant_override("h_separation",10)
	var line = host._box(canvas,false,false,14)
	history_line = line
	_place(line,PRESET_BOTTOM_WIDE,302,-78,-412,48)
	first_year = host._label(line,"",18)
	host.slider = HSlider.new()
	var slider = host.slider
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 34
	slider.step = 1
	slider.focus_mode = FOCUS_NONE
	slider.scrollable = false
	slider.tooltip_text = "拖动回看已记录的年份，演化会暂停"
	for key in ["slider","grabber_area","grabber_area_highlight"]:
		var color = "b3d2dc80" if key == "slider" else "ebf7f8de"
		slider.add_theme_stylebox_override(key,host._style(color,color,1,1))
	for key in ["grabber","grabber_highlight","grabber_disabled"]:
		var knob = Icons.icon("knob",9 if key == "grabber_highlight" else 8,"#56f6d2")
		slider.add_theme_icon_override(key,knob)
	slider.add_theme_icon_override("tick",ImageTexture.create_from_image(_tick()))
	slider.value_changed.connect(host._scrub)
	line.add_child(slider)
	totals = host._label(line,"",18)
	totals.custom_minimum_size.x = 78
	hover = host._label(canvas,"",16)
	hover.add_theme_stylebox_override("normal",host._style("041c27cd","00000000",7,10))
	hover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover.mouse_filter = MOUSE_FILTER_IGNORE
	hover.grow_vertical = GROW_DIRECTION_BEGIN
	hover.grow_horizontal = GROW_DIRECTION_BOTH
	_place(hover,PRESET_CENTER_BOTTOM,0,-84,0,0)
	hover.hide()


func _tick():
	var tick = Image.create_empty(1,7,false,Image.FORMAT_RGBA8)
	tick.fill(Color("e3f4f6bb"))
	return tick


func _toggle_places():
	host.map.show_places = not host.map.show_places
	host.map.chart.annotation.queue_redraw()
	host.terrain_tools.sync_name()


func _toggle_landmarks():
	var chart = host.map.chart
	chart.show_landmarks = not chart.show_landmarks
	host.terrain_tools.sync_name()


func _mark(row,title,on,callback):
	var b = CheckBox.new()
	b.text = title
	b.button_pressed = on
	b.focus_mode = FOCUS_NONE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	ObserverStyle.check(b)
	b.pressed.connect(callback)
	row.add_child(b)
	return b


func _change_ground(index):
	var view = host.map.chart.ground
	if index==1: host.map.chart.display.subject = {}
	view.mode = index
	host.terrain_tools.sync_name()
	host.map.refresh_view()
	sync_layers()


func _build_metric_key():
	metric_key = _floating(PRESET_TOP_LEFT,22,84,0,0)
	metric_key.add_theme_stylebox_override("panel",ObserverStyle.surface(Color("041c27e6"),8,9,Color.TRANSPARENT))
	var box = host._box(metric_key)
	metric_label = host._label(box,"",16)
	metric_low = host._label(box,"",15)
	box.add_child(ramp)
	ramp.custom_minimum_size = Vector2(90,10)
	ramp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ramp.size_flags_vertical = SIZE_SHRINK_CENTER
	ramp.texture = GradientTexture1D.new()
	ramp.texture.gradient = Gradient.new()
	metric_high = host._label(box,"",15)
	for control in [metric_key,box,ramp]: control.mouse_filter = MOUSE_FILTER_IGNORE


func sync_metric():
	if not ground_hint: return
	var layer = host.map.chart.subject_layer
	subject_panel.visible = layer.visible
	roster.visible = not layer.visible
	if layer.visible:
		subject_picker.sync(layer)
		subject_panel.size.y = subject_panel.get_combined_minimum_size().y
	var view = host.map.chart.ground
	metric_key.position.y = subject_panel.position.y+subject_panel.size.y+8 if layer.visible else 84
	ground_hint.text = view.hint(host.map.frame.get("round",0))
	var active = view.rows().filter(func(r): return r.opacity>0 and r.get("enabled",true))
	metric_key.visible = not active.is_empty()
	if not active: return
	var row = active.back()
	var info = view.Metrics.spec(row.source,view.names)
	var has_data = not view.columns.get(row.source,{}).is_empty()
	metric_label.text = ("顶层 · " if active.size()>1 else "")+info[0]
	if not has_data:
		metric_label.text += " · 首年结算后显示" if row.source=="rain" else " · 本年无记录"
	for item in [metric_low,ramp,metric_high]: item.visible = has_data
	if has_data:
		metric_low.text = str(int(row.start))
		metric_high.text = str(int(row.end))+info[2]
		ramp.texture.gradient.colors = PackedColorArray([Color(row.low),Color(row.high)])
	metric_key.reset_size()


func sync_layers():
	sync_metric()
	var display = host.map.chart.display
	entities.disabled = not display.subject.is_empty()
	if display.subject and not host.map.chart.ground.rows(): ground_mode.select(-1)
	for key in quick_layers:
		var b = quick_layers[key]
		b.set_pressed_no_signal(display.level(key)>0)
		b.disabled = (display.mode==1 and key in display.ANNUAL) or (display.subject and key in ["activity","other_wonders"])
		if key=="settlements":
			var auto_zoom = not display.overrides.has(key) and display.level(key)>0
			b.text = "聚落·近景" if auto_zoom else "聚落"
			b.tooltip_text = "自动随缩放显示，手动勾选可固定显示" if auto_zoom else "显示聚落与遗迹"


func _quick(parent,key,title,b=CheckBox.new()):
	quick_layers[key] = b
	parent.add_child(b)
	ObserverStyle.check(b)
	b.text = title
	b.focus_mode = FOCUS_NONE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.toggled.connect(func(on):
		var display = host.map.chart.display
		display.toggle(key,on)
		host.map.refresh_view()
		host.terrain_tools.sync_name()
		sync_layers())


func _drawers():
	settings = _floating(PRESET_TOP_RIGHT,-220,68,196,158)
	var menu = host._box(settings,true)
	host.save_button = host._btn(menu,"保存",host._save)
	host._btn(menu,"读取",host._choose)
	evolution_button = host._btn(menu,"关系管理",host._open_evolution)
	host._btn(menu,"经济推演",host._open_trial)
	# 右边给史书、产业的常驻按钮留出位置。
	layers = _floating(PRESET_TOP_RIGHT,-462,68,366,0)
	layers.grow_horizontal = GROW_DIRECTION_BEGIN
	layers.add_theme_stylebox_override("panel",ObserverStyle.surface(Color("061f2bfc"),18))
	var tools = host._box(layers,true,false,12)
	var row = host._box(tools)
	host._label(row,"地图视图",21,"text",true)
	host.zoom_label = host._label(row,"100%",16,"text_dim")
	ObserverStyle.action(row,"复位全图",host.map.reset,82,16).tooltip_text = "Home"
	ObserverStyle.rule(tools)
	tools.add_child(host.terrain_tools)
	host.terrain_tools.build(host,host.map)
	host.terrain_tools.hud = self
	row = host._box(tools)
	host.legend = _mark(row,"国名",host.map.labels,host._labels)
	place_button = _mark(row,"地名",host.map.show_places,_toggle_places)
	place_button.tooltip_text = "显示各地区的名称，放大地图可查看密集处的地名"
	landmark_button = _mark(row,"山河名",host.map.chart.show_landmarks,_toggle_landmarks)
	landmark_button.tooltip_text = "显示地理名称，放大可见更多标注"
	ObserverStyle.action(row,"命名规则",host.map.chart.edit_names.bind(host.timer),0,15)
	ground_row = host._box(tools,true,false,10)
	ObserverStyle.rule(ground_row)
	row = host._box(ground_row)
	host._label(row,"功能图层",17)
	row.add_child(ground_mode)
	for mode in host.map.chart.ground.MODES:
		ground_mode.add_item(mode)
	ground_mode.get_popup().max_size.y = 410
	ground_mode.fit_to_longest_item = false
	ground_mode.clip_text = true
	ground_mode.size_flags_horizontal = SIZE_EXPAND_FILL
	ground_mode.custom_minimum_size.y = 36
	ground_mode.focus_mode = FOCUS_NONE
	ObserverStyle.picker(ground_mode)
	ground_mode.item_selected.connect(_change_ground)
	ground_hint = host._label(ground_row,"",15,"text_dim")
	ground_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row = host._box(ground_row)
	_quick(row,"rivers","河流")
	_quick(row,"settlements","聚落")
	_quick(row,"features","地表要素")
	row = host._box(ground_row)
	row.add_child(entities)
	ObserverStyle.check(entities)
	entities.text = "实体"
	entities.focus_mode = FOCUS_NONE
	entities.button_pressed = host.map.chart.display.entities
	entities.tooltip_text = "显示地图上的实体实例。"
	entities.toggled.connect(func(on):
		host.map.chart.display.set_entities(on,other_wonders.visible)
		host.terrain_tools.sync_name()
		host.map.refresh_view())
	_quick(row,"other_wonders","实体 · 副层",other_wonders)
	_quick(ground_row,"activity","国家活动与遗留物",country_toggle)
	sync_layers()
	ObserverStyle.rule(ground_row)
	var view = ObserverStyle.action(ground_row,"地块视图",host._open_laws,0,18,"chevron")
	ObserverStyle.button(view,true)
	view.alignment = HORIZONTAL_ALIGNMENT_LEFT
	view.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	view.add_theme_stylebox_override("normal",ObserverStyle.surface(Color("56f6d214"),9,8,Color.TRANSPARENT))
	host._label(ground_row,"查看各地降雨、植被和地力，按年份对比。",15,"text_dim").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ground_row.hide()
	# 标签换行和实体开关都会改变内容高度。
	layers.minimum_size_changed.connect(func(): layers.size.y = layers.get_combined_minimum_size().y)
	details = _floating(PRESET_CENTER_LEFT,106,-345,426,670)
	canvas.resized.connect(_resize_card)
	region_card = _floating(PRESET_CENTER_LEFT,106,-270,370,540)
	region_card.add_child(region)
	region.build(host)
	reports = _floating(PRESET_CENTER_BOTTOM,-455,-432,910,338)
	reports.add_theme_stylebox_override("panel",ObserverStyle.surface(ObserverStyle.GLASS,23))


func _update_date():
	if not host.frame:
		return
	var branch = host.sim.journal.line != host.sim.journal.world
	var year = host.frame.round
	var full_date = ("分支   /   " if branch else "")+host.calendar.date(year)
	host.date_label.tooltip_text = full_date
	# 窄地图回看时给中央的年份导航留出空间。
	if canvas.size.x < 1170 and host.past >= 0 and full_date.length() > 5:
		host.date_label.text = ("分支 " if branch else "")+host.calendar.date(year,true)
		host.date_label.add_theme_font_size_override("font_size",18)
	else:
		host.date_label.text = full_date
		host.date_label.add_theme_font_size_override("font_size",23)


func update_controls(live,stopped):
	_update_date()
	evolution_button.visible = not host.sim.local_state.is_empty()
	settings.custom_minimum_size.y = 206 if evolution_button.visible else 158
	ground_row.visible = host.frame.has("surface")
	country_toggle.visible = host.frame.get("entity_countries",[]).any(func(r): return not r.get("surface",false))
	host.play.icon = run_icon if stopped else pause_icon
	host.play.tooltip_text = "开始演化  ·  空格" if stopped else "暂停  ·  空格"
	take_button.visible = live
	speed_button.visible = live
	divider.visible = live
	if not live and opened == speeds:
		close()
	for b in [host.previous_year,host.viewed_year,host.next_year,host.latest,host.branch_button]:
		b.visible = not live
	host.mode_label.visible = not live
	var n = host.sim.turn-1
	first_year.tooltip_text = host.calendar.date(0)
	totals.tooltip_text = host.calendar.date(n)
	var compact = canvas.size.x < 1280 or totals.tooltip_text.length()>8
	first_year.text = host.calendar.date(0,compact)
	totals.text = host.calendar.date(n,compact)
	host.slider.tick_count = (n+1 if n <= 24 else 21) if n > 1 else 0
	host.slider.ticks_on_borders = false
	entities.visible = host.frame.has("wonders")
	wonder_button.visible = entities.visible or host.frame.get("entity_countries",[]).any(func(row):return row.has("realm"))
	var definitions = host.sim.world_setup.get("wonders",{}).get("definitions",{})
	other_wonders.visible = preload("res://simulation/entities/wonders.gd").grouped(definitions)
	entities.text = "实体 · 主层" if other_wonders.visible else "实体"
	if opened==wonder_history: close()
	host.book_button.visible = not host.focus.is_empty()
	industry_button.visible = host.book_button.visible
	locate_button.visible = host.book_button.visible
	if not host.focus:
		news_button.hide()
		take_button.hide()
		evolution_button.hide()
		return
	var nation = host.frame.nations[host.focus]
	host.book_button.disabled = nation.has("awaiting")
	if nation.has("awaiting") and dock.mode=="book": dock.close()
	var headline
	if nation.has("awaiting"):
		headline = "待建国 · "+host.map.observed.place_name(nation.awaiting)
	elif nation.has("fell") and nation.fell<host.frame.round:
		headline = "已于"+host.calendar.date(nation.fell)+"灭亡"
	elif nation.get("established",-2)==host.frame.round:
		headline = "本年建国 · %d 人" % nation.pop
	elif nation.get("established",-2)+1==host.frame.round and not nation.has("fell"):
		headline = "首年收支 · %d 人" % nation.pop
	else:
		headline = host.C.headline(host.sim.journal.reports,host.focus,host.frame.round)
	var text = nation.name+"  "+headline
	news_button.text = text.left(12)+("…" if text.length()>12 else "")+"  ›"
	news_button.tooltip_text = text+"\n点击查看世界年报"
	for cid in host.cards:
		var card = host.cards[cid]
		var c = host.frame.nations[cid]
		card[0].tooltip_text = "%s　%d 区 / %d 人" % [c.name,c.land.size(),c.pop]
		card[0].self_modulate = Color("949494") if c.has("fell") else Color.WHITE
		if c.has("fell"): card[0].tooltip_text += " · "+host.calendar.date(c.fell)+"灭国"
		if c.has("awaiting"): card[0].tooltip_text += " · 待建国"
		if host.frame.get("country_base",{}).has(cid):
			card[0].tooltip_text += "\n"+host.sim.Packs.Base.describe(host.frame.country_base[cid])
		card[0].add_theme_stylebox_override("normal",card[2] if cid == host.focus else card[1])
	industry_button.tooltip_text = nation.name+" · 查看产业"
	locate_button.tooltip_text = ("定位故都　" if nation.has("fell") else "定位首都　")+host.map.observed.place_name(host.sim.capital_site(host.focus))
	if nation.has("awaiting"): locate_button.tooltip_text = "定位预定首都　"+host.map.observed.place_name(nation.awaiting)
	dock.refresh()

