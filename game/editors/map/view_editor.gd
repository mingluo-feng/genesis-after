extends Window
## 只在当前地图上预览。应用保留组合，取消恢复打开时的视图，另存的作品独立保留。
const UI = preload("res://game/ui/observer_style.gd")
const Views = preload("res://map/view_library.gd")
const Metrics = Views.Metrics
const Display = Views.Settings.Display
var display = Display.new()
var tabs = []
var scroll = ScrollContainer.new()
var controls = {}
var topics
var topic_form = preload("drawing_controls.gd").new()
var water_panel
var layer_page
var metric_page
var names_page
var subject_page
var subject_picker = preload("res://game/ui/entity_picker.gd").new()
var start_subject
var tint = HSlider.new()
var tint_label
var feature_list
var reset_layers
var tools
var before = {}
var draft = {}
var paused = false
var marks = {}
var category = OptionButton.new()
var catalog = {}
var source = OptionButton.new()
var choices = []
var stack = ItemList.new()
var add
var remove
var up
var down
var fields
var start = SpinBox.new()
var finish = SpinBox.new()
var fit_range
var low = ColorPickerButton.new()
var high = ColorPickerButton.new()
var opacity = HSlider.new()
var enabled = CheckBox.new()
var curve = OptionButton.new()
var blend = OptionButton.new()
var percent
var layer_name = LineEdit.new()
var view_name = LineEdit.new()
var note
var save
var apply
var cancel
var save_layer
var index = -1


func _init():
	visible = false
	transient = true
	exclusive = true
	unresizable = true
	title = "调整地图视图"
	close_requested.connect(_cancel)


func build(target,host):
	tools = target
	UI.window_frame(self)
	var panel = UI.sheet(self,16)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page = host._box(panel,true,false,10)
	var nav = host._box(page)
	for caption in ["地表","指标","标注","实体","专题"]:
		var button = UI.action(nav,caption,_tab.bind(tabs.size()),0,16)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.append(button)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.scroll(scroll.get_v_scroll_bar())
	page.add_child(scroll)
	topics = host._box(scroll,true,true,8)
	topic_form.update = _preview
	subject_page = host._box(scroll,true,true,12)
	start_subject = UI.action(subject_page,"单独观察一种实体",_start_subject,0,18)
	subject_page.add_child(subject_picker)
	subject_picker.build(host)
	subject_picker.changed.connect(_choose_subject)
	subject_picker.leave.connect(_leave_subject)
	var help = host._label(subject_page,"分布显示所选实体的当前位置。活动箭头连接本年实际经过的地区，合并同向重复路径。标记位于地区中心。",16,"text_dim")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layer_page = host._box(scroll,true,true,4)
	var row = host._box(layer_page)
	_check(row,"original","原始地貌")
	row.add_spacer(false)
	reset_layers = UI.action(row,"全部自动",_reset_layers,92,15)
	for group in Display.GROUPS:
		UI.rule(layer_page)
		host._label(layer_page,group,15,"text_dim")
		for key in Display.GROUPS[group]: _level(layer_page,key,Display.SPEC[key][0])
		if "features" in Display.GROUPS[group]:
			feature_list = host._box(layer_page,true,false,3)
	_level(layer_page,"other_wonders","实体 · 副层")
	row = host._box(layer_page)
	_check(row,"entities","实体")
	water_panel = host._box(layer_page,true,false,4)
	names_page = host._box(scroll,true,true,9)
	host._label(names_page,"国家疆域",17,"text",true)
	row = host._box(names_page)
	_check(row,"mask","疆域填色")
	tint.custom_minimum_size.x = 195
	tint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tint.scrollable = false
	row.add_child(tint)
	tint_label = host._label(row,"",16,"text_dim")
	tint_label.custom_minimum_size.x = 54
	tint.value_changed.connect(func(v):
		draft.strength = v
		_preview())
	for key in ["borders","capitals"]: _level(names_page,key,Display.SPEC[key][0])
	UI.rule(names_page)
	host._label(names_page,"地图标注",17,"text",true)
	row = host._box(names_page)
	_check(row,"labels","国名")
	_check(row,"places","地名")
	_check(row,"landmarks","山河名")
	metric_page = host._box(scroll,true,true,9)
	var body = metric_page
	host._label(body,"地区着色  ·  后加的颜色叠在上面",17)
	row = host._box(body)
	row.add_child(category)
	for group in Metrics.GROUPS+["本世界"]: category.add_item(group)
	UI.picker(category)
	category.item_selected.connect(_group)
	source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.fit_to_longest_item = false
	source.clip_text = true
	source.get_popup().max_size.y = 400
	row.add_child(source)
	UI.picker(source)
	add = UI.action(row,"添加图层",_add,98,16)
	UI.button(add,true)
	stack.custom_minimum_size.y = 102
	stack.add_theme_stylebox_override("panel",UI.surface(Color("061c26"),6,6))
	stack.item_selected.connect(_select)
	body.add_child(stack)
	row = host._box(body)
	up = UI.action(row,"上移",_move.bind(-1),70,16)
	down = UI.action(row,"下移",_move.bind(1),70,16)
	enabled.text = "显示"
	UI.check(enabled)
	row.add_child(enabled)
	enabled.toggled.connect(_edit)
	for title in Metrics.BLENDS.values(): blend.add_item(title)
	row.add_child(blend)
	UI.picker(blend)
	blend.item_selected.connect(_edit)
	row.add_spacer(false)
	remove = UI.action(row,"移除",_remove,70,16)
	fields = host._box(body,true,false,9)
	row = host._box(fields)
	for pair in [[low,start],[high,finish]]:
		var swatch = pair[0]
		var box = pair[1]
		row.add_child(swatch)
		swatch.edit_alpha = false
		swatch.custom_minimum_size.x = 52
		swatch.color_changed.connect(_edit)
		box.max_value = 100000000
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(box)
		box.value_changed.connect(_edit)
		if box==start: host._label(row,"→")
	row = host._box(fields)
	for title in Metrics.CURVES.values(): curve.add_item(title)
	row.add_child(curve)
	UI.picker(curve)
	curve.item_selected.connect(_edit)
	host._label(row,"不透明度")
	opacity.scrollable = false
	opacity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opacity.value_changed.connect(_edit)
	row.add_child(opacity)
	percent = host._label(row,"",16)
	percent.custom_minimum_size.x = 46
	fit_range = UI.action(row,"按当前范围",_fit_range,104,15)
	fit_range.tooltip_text = "用本年最小值和最大值设定色带，切换年份时保留该范围"
	row = host._box(fields)
	_name(row,layer_name,"单独保存这一层的名称")
	save_layer = UI.action(row,"存入本世界",_save_layer,144,16)
	UI.rule(page)
	note = host._label(page,"",15,"text_dim")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.y = 44
	row = host._box(page)
	_name(row,view_name,"图层组合名称")
	save = UI.action(row,"保存图层组合",_save,144,16)
	UI.button(save,true)
	row = host._box(page)
	cancel = host._btn(row,"取消",_cancel)
	apply = host._btn(row,"应用视图",_apply)
	apply.add_theme_stylebox_override("normal",UI.surface(UI.MINT,7,7))
	apply.add_theme_color_override("font_color",Color("092632"))
	for button in [cancel,apply]: button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _tab(i):
	if i==1 and draft.rows: _refresh(clampi(index,0,draft.rows.size()-1))
	topics.visible = i==4
	if i==4: _topics()
	layer_page.visible = i==0
	metric_page.visible = i==1
	names_page.visible = i==2
	subject_page.visible = i==3
	for j in tabs.size(): UI.button(tabs[j],i==j,true)
	scroll.scroll_vertical = 0
	_info()


func _topics():
	for node in topics.get_children():
		topics.remove_child(node)
		node.queue_free()
	var f = topic_form
	f.label(topics,"图层顺序　·　由下到上",17).modulate = UI.MINT
	var order = Views.Settings.stack_for(draft)
	var counts = {"D":0,"M":0,"R":0,"L":0}
	for pos in order.length():
		var key = order[pos]
		var i = counts[key]
		counts[key]+=1
		var item
		var caption
		if key=="D":
			item = draft.draws[i]
			caption = item.name
		elif key=="M":
			item = draft.rows[i]
			caption = Metrics.spec(item.source,catalog)[0]
		elif key=="R":
			item = draft.relations[i]
			caption = "关系 · "+item.edge
		else:
			item = draft.get_or_add("lettering",{"enabled":true,"opacity":100,"blend":"normal"})
			caption = "文字标注"
		var line = f.row(topics)
		f.toggle(line,item,"enabled",caption.left(12))
		line.add_spacer(false)
		UI.action(line,"下移",_order_ink.bind(pos,-1),60,15).disabled = pos==0
		UI.action(line,"上移",_order_ink.bind(pos,1),60,15).disabled = pos==order.length()-1
		line = f.row(topics)
		if key=="D":
			f.number(line,item,"opacity","不透明度",0,1,.01)
			f.pick(line,f.R.BLENDS,item.blend,func(v):item.blend=v; _preview())
			f.legend(topics,item.band)
			continue
		f.number(line,item,"opacity","强度 %",0,100)
		f.pick(line,Metrics.BLENDS,item.get("blend","normal"),func(v):item.blend=v; _preview())
		if key=="R":
			line = f.row(topics)
			f.color(line,item,"color","线色")
			UI.action(line,"移除关系",_remove_edge.bind(i,pos),98,15)
	if tools.world_mode:
		var line = f.row(topics)
		var name_input = LineEdit.new()
		name_input.placeholder_text = "关系编号"
		name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_input)
		UI.action(line,"添加关系线",func():
			var edge = name_input.text.strip_edges()
			if not edge or draft.get("relations",[]).size()>=Metrics.LIMIT: return
			Views.Settings.insert_layer(draft,"R")
			draft.get_or_add("relations",[]).append({"edge":edge,"opacity":85,"enabled":true,"color":"ffc779"})
			_topics()
			_preview(),112,15)

func _remove_edge(i,pos):
	draft.stack = Views.Settings.stack_for(draft).erase(pos,1)
	draft.relations.remove_at(i)
	_topics()
	_preview()

func _order_ink(pos,delta):
	var order = Views.Settings.stack_for(draft)
	var code = order[pos]
	if code==order[pos+delta]:
		var items = draft.rows if code=="M" else (draft.draws if code=="D" else draft.relations)
		var i = order.left(pos).count(code)
		var item = items.pop_at(i)
		items.insert(i+delta,item)
	else:
		draft.stack = order.erase(pos,1).insert(pos+delta,code)
	_refresh(0)
	_topics()
	_preview()

func _start_subject():
	var subject = draft.duplicate(true)
	subject.original = false
	subject.subject = Views.presets()["实体分布"].subject
	_replace(subject)


func _leave_subject():
	var view = draft.duplicate(true)
	view.erase("subject")
	_replace(view)


func _replace(data):
	draft = data.duplicate(true)
	_water_controls()
	for key in marks: marks[key].set_pressed_no_signal(draft[key])
	_refresh(0)
	_preview()


func _choose_subject(subject):
	draft.subject = subject
	_preview()


func _level(parent,key,title):
	var row = tools.owner_screen._box(parent,false,false,7)
	var check = CheckBox.new()
	UI.check(check)
	check.text = title
	check.clip_text = true
	check.custom_minimum_size.x = 172
	check.add_theme_font_size_override("font_size",16)
	check.tooltip_text = title
	row.add_child(check)
	var slider = HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.scrollable = false
	slider.add_theme_stylebox_override("slider",UI.surface(UI.LINE,2,2,Color.TRANSPARENT))
	for state in ["grabber_area","grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state,UI.surface(UI.MINT,2,2,Color.TRANSPARENT))
	for state in ["grabber","grabber_highlight"]:
		slider.add_theme_icon_override(state,UI.Icons.icon("knob",7,"#56f6d2"))
	row.add_child(slider)
	var value = tools.owner_screen._label(row,"",15,"text_dim")
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x = 46
	var auto = UI.action(row,"自动",_set_level.bind(key,-1),56,15)
	auto.custom_minimum_size.y = 29
	auto.tooltip_text = "跟随视图模式。点击恢复自动设置。"
	if key in ["capitals","other_wonders"]:
		slider.hide()
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls[key] = {"row":row,"check":check,"slider":slider,"value":value,"auto":auto,"last":100}
	check.toggled.connect(func(on): _set_level(key,controls[key].last if on else 0))
	slider.value_changed.connect(func(n): _set_level(key,n))


func _water_controls():
	for child in water_panel.get_children():
		water_panel.remove_child(child)
		child.queue_free()
	var ink = draft.get("water",{}).duplicate()
	var f = preload("drawing_controls.gd").new()
	f.update = func():
		draft.water = ink.duplicate()
		_preview()
	UI.rule(water_panel)
	var line = f.row(water_panel)
	f.label(water_panel,"地块自带覆盖色带时，请在该地块的地貌中调色。",15)
	f.toggle(line,ink,"margin","向地图外延伸海面")
	UI.action(line,"恢复水色",func():
		draft.erase("water")
		_water_controls()
		_preview(),98,15)
	for k in Display.Water.COLORS:
		if k in ["shallow","coast","sparkle","foam","pool","rim","ripple","bank"]:
			line = f.row(water_panel)
		var field = Display.Water.COLORS[k]
		f.color(line,ink,k,field[0],field[1])
		if k in Display.Water.POWER: f.number(line,ink,k+"_power","强度 %",0,100,1,100)


func _features():
	for child in feature_list.get_children():
		feature_list.remove_child(child)
		child.queue_free()
	for key in controls.keys():
		if key.begins_with(Display.FEATURE): controls.erase(key)
	var chart = tools.atlas.chart
	var names = chart.paint.feature_names
	for id in names:
		var key = Display.FEATURE+id
		_level(feature_list,key,"    ·  "+names[id])
		controls[key].check.tooltip_text = names[id]+"  ·  "+id+"，强度乘以地表要素总强度"
	var defs = chart.wonder_layer.definitions
	var mixed = preload("res://simulation/entities/wonders.gd").grouped(defs)
	controls.other_wonders.row.visible = mixed
	marks.entities.text = "实体 · 主层" if mixed else "实体"


func _sync_layers():
	display.configure(draft)
	display.linked_features = tools.atlas.chart.display.linked_features
	var observing = draft.has("subject")
	start_subject.visible = not observing
	subject_picker.visible = observing
	marks.entities.disabled = observing
	marks.original.disabled = observing or not draft.rows.is_empty()
	tint.set_value_no_signal(draft.strength)
	tint.editable = draft.mask
	tint_label.text = "%d%%" % draft.strength if draft.mask else "隐藏"
	reset_layers.disabled = display.overrides.is_empty()
	for key in controls:
		var control = controls[key]
		var n = display.level(key)
		var automatic = not display.overrides.has(key)
		var disabled = (display.mode==1 and key in Display.ANNUAL) or (key.begins_with(Display.FEATURE) and not display.level("features"))
		if observing and key in ["activity","other_wonders"]: disabled = true
		control.check.disabled = disabled
		control.slider.editable = not disabled
		control.row.modulate.a = .5 if disabled else 1.
		control.check.set_pressed_no_signal(n>0)
		control.slider.set_value_no_signal(n)
		if n>0: control.last = n
		control.value.text = ("%d%%" % n if control.slider.visible else "显示") if n else "隐藏"
		if key=="settlements" and automatic and n: control.value.text = "近景"
		UI.button(control.auto,automatic)
		control.auto.text = "自动" if automatic else "恢复"


func _reset_layers():
	draft.erase("visibility")
	_preview()


func _set_level(key,n):
	display.change(key,n)
	_store_levels()
	_preview()


func _store_levels():
	if display.overrides: draft.visibility = display.overrides.duplicate()
	else: draft.erase("visibility")


func _check(row,key,label):
	var box = CheckBox.new()
	box.text = label
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.check(box)
	row.add_child(box)
	marks[key] = box
	box.toggled.connect(func(on):
		if key=="entities":
			display.set_entities(on,controls.other_wonders.row.visible)
			_store_levels()
		draft[key] = on
		_preview())


func _name(row,field,placeholder):
	field.placeholder_text = placeholder
	field.max_length = 24
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)


func _group(i):
	category.select(i)
	_sources()


func _sources():
	source.clear()
	choices.clear()
	if category.selected==Metrics.GROUPS.size():
		var saved = tools.local_views.get("metric",{})
		for label in saved:
			var entry = saved[label].duplicate(true)
			if not Metrics.valid(entry) or Views.missing_attribute([entry],tools.atlas.chart.attribute_defs): continue
			source.add_item(label)
			choices.append(entry)
	else:
		for key in Metrics.SOURCES.keys()+catalog.keys():
			var info = Metrics.spec(key,catalog)
			if info[3]!=category.selected: continue
			source.add_item(info[0])
			source.get_popup().set_item_tooltip(choices.size(),info[0]+"  ·  "+key)
			choices.append(Metrics.preset(key))
	if not choices: source.add_item("暂无已存指标")
	source.disabled = choices.is_empty()
	add.disabled = not choices or draft.rows.size()>=Metrics.LIMIT


func open():
	before = tools.snapshot()
	draft = before.duplicate(true)
	paused = tools.owner_screen.timer.paused
	tools.owner_screen.timer.paused = true
	save.get_parent().visible = tools.world_mode
	save_layer.get_parent().visible = tools.world_mode
	view_name.clear()
	catalog = Metrics.catalog(tools.atlas.chart)
	_group(Metrics.spec(draft.rows[0].source)[3] if draft.rows else (Metrics.Domain.ENTITY if draft.has("subject") else 0))
	_features()
	_water_controls()
	for key in controls: controls[key].last = Display.manual_level(key)
	for key in marks: marks[key].set_pressed_no_signal(draft[key])
	_sync_layers()
	_tab(3 if draft.has("subject") else 0)
	apply.text = "保存到本世界" if tools.world_mode else "本次试用"
	_refresh(0)
	_info()
	var view = tools.get_viewport_rect().size
	var h = mini(804,int(view.y)-76)
	popup(Rect2i(int(view.x)-520,(int(view.y)-h)/2,496,h))


func _info():
	var frame = tools.atlas.frame
	note.text = "视图包含底图、疆域、标注和图层。图层保存在所属世界。"
	if tools.world_mode:
		note.text = "应用后随世界保存。可另存为本世界的图层组合。"
	elif tools.hud:
		note.text = "应用只调整当前显示，可从视图列表切回开局视图。"
	if topics.visible:
		note.text = "在地图与图层中制作专题。此处按从下到上的顺序合成，关闭后保留参数。"
	elif subject_page.visible:
		if draft.has("subject"):
			subject_picker.sync(tools.atlas.chart.subject_layer)
			note.text = "保存后按实体编号识别。"
		else: note.text = "可在地区指标上叠加实体轨迹。退出时保留指标。"
	elif layer_page.visible:
		note.text = "自动图层随视图模式调整，聚落放大后显示。拖动滑块可固定强度，点「恢复」回到自动。"
	elif names_page.visible:
		note.text = "国界和首都默认跟随疆域填色。可单独开启，也可只保留国名。隐藏河流会同时隐藏河名。"
	elif metric_page.visible:
		if draft.has("subject"):
			note.text = "添加指标将退出实体观察，改为按地区着色。"
			return
		if index<0 or index>=draft.rows.size():
			note.text = "先选地块、国家、实体或地表要素，再添加指标。每个视图最多叠加 8 层。"
			return
		var key = draft.rows[index].source
		var values = tools.atlas.chart.ground.columns.get(key,{})
		fit_range.disabled = not values
		if key=="rain" and not frame.get("round",0):
			note.text = "年降雨在首年结算后显示。"
		elif not values:
			note.text = "本年没有这项记录，保留底图。可换用有相应数据的世界或年份。"
		else:
			var numbers = values.values()
			var info = Metrics.spec(key,catalog)
			var label = ["读取当年地区记录","按当年疆域显示全国数值","按地区汇总当年实体记录","独立于地表纹样开关","按当年各地区的种族记录统计"][info[3]]
			note.text = "%s。当前范围 %s 至 %s%s。" % [label,Metrics.number(numbers.min()),Metrics.number(numbers.max()),info[2]]


func _caption(i):
	var row = draft.rows[i]
	return "%d   %s    %d%%" % [i+1,Metrics.legend(row,tools.atlas.frame.get("round",0),catalog),row.opacity]


func _refresh(i):
	stack.clear()
	for j in draft.rows.size(): stack.add_item(_caption(j))
	add.disabled = not choices or draft.rows.size()>=Metrics.LIMIT
	marks.original.disabled = draft.has("subject") or not draft.rows.is_empty()
	fields.visible = not draft.rows.is_empty()
	remove.disabled = not fields.visible
	if draft.rows:
		stack.select(i)
		stack.ensure_current_is_visible()
		_select(i)
	else:
		index = -1
		stack.add_item("未叠加指标，显示地图底色")
		stack.set_item_disabled(0,true)
		up.disabled = true
		down.disabled = true


func _select(i):
	index = i
	up.disabled = i==0
	down.disabled = i==draft.rows.size()-1
	var item = draft.rows[i]
	low.color = Color(item.low)
	high.color = Color(item.high)
	for box in [start,finish]:
		box.set_block_signals(true)
		box.min_value = 0 if Metrics.SOURCES.has(item.source) else -Metrics.Features.LIMIT
		box.max_value = 100000000 if Metrics.SOURCES.has(item.source) else Metrics.Features.LIMIT
		box.set_block_signals(false)
	start.set_value_no_signal(item.start)
	finish.set_value_no_signal(item.end)
	opacity.set_value_no_signal(item.opacity)
	enabled.set_pressed_no_signal(item.get("enabled",true))
	curve.select(Metrics.CURVES.keys().find(item.get("curve","linear")))
	blend.select(Metrics.BLENDS.keys().find(item.get("blend","normal")))
	percent.text = "%d%%" % item.opacity
	layer_name.clear()
	_info()


func _fit_range():
	var numbers = tools.atlas.chart.ground.columns.get(draft.rows[index].source,{}).values()
	if not numbers: return
	var a = floorf(numbers.min())
	var b = ceilf(numbers.max())
	if a==b:
		a = minf(a,0.)
		b = maxf(b,1.)
	start.set_value_no_signal(a)
	finish.set_value_no_signal(b)
	_edit(null)


func _edit(_v):
	var row = draft.rows[index]
	row.low = low.color.to_html(false)
	row.high = high.color.to_html(false)
	row.start = int(start.value)
	row.end = int(finish.value)
	row.opacity = int(opacity.value)
	if enabled.button_pressed: row.erase("enabled")
	else: row.enabled = false
	if curve.selected==0: row.erase("curve")
	else: row.curve = Metrics.CURVES.keys()[curve.selected]
	if blend.selected==0: row.erase("blend")
	else: row.blend = Metrics.BLENDS.keys()[blend.selected]
	percent.text = "%d%%" % row.opacity
	stack.set_item_text(index,_caption(index))
	_preview()


func _add():
	var row = choices[source.selected].duplicate()
	if draft.rows and row.opacity==100 and category.selected<Metrics.GROUPS.size(): row.opacity = 50
	Views.Settings.insert_layer(draft,"M")
	draft.rows.append(row)
	draft.original = false
	marks.original.set_pressed_no_signal(false)
	_refresh(draft.rows.size()-1)
	_preview()


func _remove():
	if draft.has("stack"):
		var count = 0
		for i in draft.stack.length():
			if draft.stack[i]!="M": continue
			if count==index:
				draft.stack = draft.stack.erase(i,1)
				break
			count += 1
	draft.rows.remove_at(index)
	_refresh(mini(index,draft.rows.size()-1))
	_preview()


func _move(step):
	var row = draft.rows.pop_at(index)
	draft.rows.insert(index+step,row)
	_refresh(index+step)
	_preview()


func _preview():
	_sync_layers()
	if not draft.rows.all(Metrics.valid):
		note.text = "范围两端需要不同的数值，请检查列表中的起止值。"
		return false
	tools.apply_view(draft)
	_info()
	return true


func _save_layer():
	if not _preview(): return
	var label = layer_name.text.strip_edges()
	var issue = tools.save_local("metric",label,draft.rows[index])
	if issue:
		note.text = issue
		return
	_group(Metrics.GROUPS.size())
	for i in source.item_count:
		if source.get_item_text(i)==label: source.select(i)
	note.text = "已保存图层「"+label+"」，可从「本世界」添加。"


func _save():
	if not _preview(): return
	if draft.has("subject"):
		var layer = tools.atlas.chart.subject_layer
		if layer.choices.has(layer.target):
			draft.subject.target = layer.target
			_preview()
	var label = view_name.text.strip_edges()
	var issue = tools.save_local("view",label,draft)
	if issue:
		note.text = issue
		return
	tools.reload_views()
	note.text = "已保存视图「"+label+"」，开局和对局中均可选择。"


func _apply():
	if not _preview(): return
	if draft.has("subject") and not before.has("subject"): tools.before_subject = before.duplicate(true)
	_close()


func _cancel():
	tools.apply_view(before)
	_close()


func _close():
	tools.owner_screen.timer.paused = paused
	hide()


func _unhandled_key_input(event):
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_cancel()
