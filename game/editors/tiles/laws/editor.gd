extends PanelContainer
## 地块实验场的独立草稿。切回地图保留本次编辑，只有明确导出才写入文件。
const P = preload("res://simulation/tiles/laws/presets.gd")
const World = preload("res://simulation/tiles/laws/world.gd")
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const Trend = preload("../../../ui/tile_laws/trend.gd")
const Graph = preload("res://simulation/tiles/laws/graph.gd")
const Calendar = preload("res://simulation/tiles/laws/calendar.gd")
const Views = preload("res://simulation/tiles/laws/views.gd")
const ViewPanel = preload("../../../ui/tile_laws/view_panel.gd")
const Regional = preload("res://simulation/tiles/laws/regional.gd")
const SurfaceWorld = preload("res://simulation/tiles/laws/surface_world.gd")
const UI = preload("res://game/ui/observer_style.gd")
var chart_area
var chart
var comparison
var subject
var tabs = []
var page = 0
var trial_mode = false
var trial_header
var trial_map_panel
var trial_title
var trial_edit
var trial_toggle
var trial_tools
var trial_details
var editor_header
var editor_columns = []
var editor_tools = []
var setup_initial = Callable()
var trial_world
signal laws_applied(data)
signal cancel_requested
var map_source
var setup_mode = false
var view_only = false
var apply_button
var inspect = 0
const GROUPS = {"groups":"规则群","actions":"组合动作","views":"视图","objects":"对象","fields":"属性","links":"关系","species":"参考种族","rules":"规律"}
var view_index = 0
var neighborhood = {}
const BG = Color("0e2225")
const PANEL = Color("173134")
const INNER = Color("10272a")
const LINE = Color("335355")
const FG = Color("f4f0df")
const SOFT = Color("a1bdb7")
const GOLD = Color("f2ca87")
const MINT = Color("82e1c3")
const RED = Color("ffab95")
const EXPAND = Control.SIZE_EXPAND_FILL
var pack
var category = "rules"
var selected = 0
var dirty = false
var model
var frame = {}
var history = []
var sample = {}
var menu
var title_edit
var files = FileDialog.new()
var confirm = ConfirmationDialog.new()
var pending: Callable
var nav
var form
var results
var status
var tick_label
var scale_picker
var next_button
var fast_button
var back
var save_mode = false
var trend_box
var trend_field = ""


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",_box(BG,BG,18))
	theme = Theme.new()
	theme.default_font = get_parent().get_theme_default_font()
	theme.default_font_size = 16
	theme.set_stylebox("normal","LineEdit",_box(BG,LINE))
	theme.set_stylebox("focus","LineEdit",_box(BG,MINT))
	theme.set_color("font_color","LineEdit",FG)
	theme.set_stylebox("panel","PopupMenu",_box(INNER,LINE))
	theme.set_constant("v_separation","PopupMenu",12)
	_build()
	add_child(files)
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 地块法则"])
	files.file_selected.connect(_path)
	add_child(confirm)
	confirm.title = "地块法则"
	confirm.confirmed.connect(func(): pending.call())
	if not view_only and not setup_mode: _load(P.valley())


func _build():
	var outer = _col(self,13)
	if setup_mode:
		trial_header = _row(outer,16)
		_button(trial_header,"←  返回",cancel_requested.emit)
		trial_title = _label(trial_header,"",GOLD,25)
		trial_title.clip_text = true
		trial_title.size_flags_horizontal = EXPAND
		_label(trial_header,"只试算地表变化，不含国家耕作和采集。应用后从初值开局。",SOFT,16)
		trial_edit = _button(trial_header,"编辑法则",_switch_trial.bind(false))
	var top = _row(outer,12)
	editor_header = top
	_label(top,"地 块 法 则",GOLD,26)
	title_edit = LineEdit.new()
	title_edit.size_flags_horizontal = EXPAND
	title_edit.max_length = 40
	top.add_child(title_edit)
	title_edit.text_changed.connect(func(s): _change_value(pack,"name",s))
	_label(top,"时间尺度",SOFT)
	scale_picker = _pick(top,Calendar.UNITS,"年",_scale_changed)
	scale_picker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	scale_picker.custom_minimum_size.x = 76
	scale_picker.tooltip_text = "每期结算一次。切换后，随世界的规律改用新单位，固定周期保持不变。"
	menu = MenuButton.new()
	menu.text = "新建 / 预设  ▾"
	_style(menu)
	top.add_child(menu)
	for title in ["山谷水循环","浮岛与晶雨","空白世界","取自地图选区","晨雾聚散 · 产生与消亡","河谷族群 · 季度与年度","取自地图周边","全图 · 原生地表","全图 · 丰枯交替","全图 · 晶雨原野","全图 · 林草演替","全图 · 内陆洼地"]:
		menu.get_popup().add_item(title)
	menu.get_popup().id_pressed.connect(_preset)
	_button(top,"导入 JSON",_file.bind(false))
	_button(top,"导出 JSON",_file.bind(true))
	if setup_mode:
		trial_toggle = _button(top,"查看试算",_switch_trial.bind(true))
		trial_toggle.tooltip_text = "放大试算地图，保留当前试算进度"
		_button(top,"取消编辑",cancel_requested.emit)
	else: _button(top,"返回地图",hide)
	var body = _row(outer,14)
	body.size_flags_vertical = EXPAND
	var left = _card(body)
	left.get_parent().custom_minimum_size.x = 248
	_label(left,"世界构成",GOLD,20)
	var shortcuts = _row(left)
	_button(shortcuts,"规则群",func(): _select("groups",0)).size_flags_horizontal = EXPAND
	_button(shortcuts,"视图",func(): _select("views",view_index)).size_flags_horizontal = EXPAND
	_button(left,"地区与地表属性",_ports)
	nav = _scroll(left)
	var center = _card(body)
	center.get_parent().size_flags_horizontal = EXPAND
	center.get_parent().size_flags_stretch_ratio = 1.23
	form = _scroll(center)
	editor_columns = [left.get_parent(),center.get_parent()]
	if setup_mode:
		var display = _card(body)
		trial_map_panel = display.get_parent()
		trial_map_panel.size_flags_horizontal = EXPAND
		trial_map_panel.size_flags_stretch_ratio = 2.0
		trial_tools = _row(display,14)
		chart_area = _scroll(display)
		chart_area.size_flags_vertical = EXPAND
	var right = _card(body)
	right.get_parent().size_flags_horizontal = EXPAND
	var header = _row(right)
	_label(header,"演化试验",GOLD,20).size_flags_horizontal = EXPAND
	tick_label = _label(header,"",MINT,18)
	var bar = _row(right)
	_button(bar,"重置",_reset).size_flags_horizontal = EXPAND
	back = _button(bar,"上期",_previous)
	back.size_flags_horizontal = EXPAND
	next_button = _button(bar,"",advance.bind(1),true)
	next_button.size_flags_horizontal = EXPAND
	fast_button = _button(bar,"",func(): advance(12 if pack.time_unit=="月" else 10))
	fast_button.size_flags_horizontal = EXPAND
	if setup_mode:
		trial_details = _col(right)
		_build_inspection(trial_details)
		right.get_parent().custom_minimum_size.x = 435
	results = _scroll(right)
	var bottom = _row(outer,12)
	editor_tools.append(_button(bottom,"检查规则",_check))
	status = _label(bottom,"",MINT)
	status.clip_text = true
	status.size_flags_horizontal = EXPAND
	if setup_mode:
		editor_tools.append(_button(bottom,"恢复原生地表",_apply.bind(false)))
		_trial_layout(false)
		apply_button = _button(bottom,"应用地块法则",_apply.bind(true),true)
	else:
		_label(bottom,"独立试验  ·  不写回对局",SOFT,14)


func open_for(current,nearby={},source=null):
	map_source = source
	menu.get_popup().set_item_disabled(7,not source)
	menu.get_popup().set_item_disabled(8,not source)
	menu.get_popup().set_item_disabled(9,not source)
	menu.get_popup().set_item_disabled(10,not source)
	menu.get_popup().set_item_disabled(11,not source)
	sample = current
	neighborhood = nearby
	menu.get_popup().set_item_disabled(6,not nearby)
	menu.get_popup().set_item_text(6,"选区与邻地 · "+nearby.name if nearby else "选区与邻地 · 先点选陆地")
	menu.get_popup().set_item_disabled(3,sample.is_empty())
	menu.get_popup().set_item_text(3,"取自地图 · "+sample.name if sample else "请先在地图点选陆地")
	show()


# 快捷试算直接装载所选预设，原草稿由世界设定保管。
func open_trial(source,basin,bind_initial):
	setup_initial = bind_initial
	open_for({},{},source)
	_preview_surface(basin,true)


func open_setup(source,active,bind_initial=Callable()):
	_trial_layout(false)
	setup_initial = bind_initial
	open_for({},{},source)
	if active: _load(active.duplicate(true))
	else: _load(SurfaceWorld.Native.build(source),2)
	_ports()
	_status("应用地块法则 · 试验不含国家耕作和采集，正式局从初值开始")


func _apply(enable):
	if enable:
		var error = Regional.problem(pack,map_source)
		if error:
			_status(error,false)
			return
	laws_applied.emit(pack.duplicate(true) if enable else {})
	hide()


func _ports():
	nav.get_parent().set_deferred("scroll_vertical",0)
	_clear(form)
	trend_box = null
	form.get_parent().scroll_vertical = 0
	_label(form,"地区与地表属性",GOLD,21)
	_label(form,"对象、关系和规律共同定义地表。点右侧分区可选地块，在对象中指定范围。自定义属性随对象保存，可用于公式和视图。",SOFT,16,true)
	if not pack.objects.any(func(o):return o.get("scope","")!=""):
		_label(form,"尚无对象绑定地区。应用后将替换整套地表，地区不会自动降雨或生长。",GOLD,15,true)
	var row = _row(form)
	_label(row,"对象",SOFT)
	var names = _names("objects")
	var choose = _pick(row,names,names[0] if names else "",func(_s): pass)
	_button(row,"设置范围",func(): _select("objects",choose.selected)).disabled = not names
	_label(form,"供地图与生产使用",MINT,17)
	_label(form,"选择代表各项读数的自定义属性。水量用毫米，热量用指数，植被和旱涝损失用百分数，地力为 0～100。可按面积换算总量。",SOFT,15,true)
	var choices = ["（未指定）"]
	for f in pack.fields:
		if not f.has("input") and f.mode!="守恒量": choices.append(f.name)
	for role in P.ROLES+P.REPORTS+P.PLANTS+P.BASIN:
		if role==P.REPORTS[0]:
			_label(form,"可选统计",MINT,17)
			_label(form,"记录本地流量与损伤。水量填毫米乘格数，泥沙填百分之一地力点乘格数。统计项不会触发作用。",SOFT,14,true)
		var line = _row(form)
		_label(line,role,FG).custom_minimum_size.x=96
		_pick(line,choices,pack.outputs.get(role,choices[0]),func(s):
			if s==choices[0]: pack.outputs.erase(role)
			else: pack.outputs[role]=s
			_changed())
	if map_source: _button(form,"从当前全图新建 · 原生地表",_preset.bind(7))


func _status(text,ok=true):
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color",MINT if ok else RED)


func _ask(message,action):
	pending = action
	confirm.dialog_text = message
	confirm.popup_centered()


func _replace(next,start_view=0):
	if dirty: _ask("载入后会替换未导出的修改。确定继续？",_load.bind(next,start_view))
	else: _load(next,start_view)


func _preset(i):
	match i:
		0: _replace(P.valley())
		1: _replace(P.crystal())
		2: _replace(P.empty())
		3:
			if sample: _replace(sample.duplicate(true))
		4: _replace(P.mist())
		5: _replace(P.settlement())
		6:
			if neighborhood: _replace(neighborhood.duplicate(true))
		7:
			if map_source: _replace(SurfaceWorld.Native.build(map_source),2)
		8:
			if map_source: _replace(SurfaceWorld.Native.monsoon(map_source),2)
		9:
			if map_source: _replace(SurfaceWorld.Native.shards(map_source))
		10,11:
			_preview_surface(i==11)


func _preview_surface(basin,focus=false):
	if not map_source: return
	var preset = SurfaceWorld.Native.build(map_source,not basin,basin)
	if setup_initial.is_valid(): preset = setup_initial.call(preset)
	# 缺少树木种源时先展示草被分布，保留真实的林冠初值。
	var metric = "洼地水深" if basin else "林冠占比"
	if not basin and not preset.objects.any(func(o): return o.values.get("树量",0)>0):
		metric = "草被占比"
	var index = maxi(0,preset.views.find_custom(func(v): return v.name==metric))
	if focus: _load(preset,index,true)
	else: _replace(preset,index)


func _trial_layout(on):
	trial_mode = on
	trial_header.visible = on
	trial_details.visible = on
	trial_map_panel.visible = on
	if on:
		subject.clear()
		for o in pack.objects: subject.add_item(o.name+"  ·  "+o.kind)
		inspect = clampi(inspect,0,maxi(0,pack.objects.size()-1))
		trial_title.text = "地表试算  ·  "+pack.name
		page = 0
	else:
		_clear(chart_area)
		chart = null
	editor_header.visible = not on
	for node in editor_columns+editor_tools: node.visible = not on


func _switch_trial(on):
	if on:
		if not pack.views:
			_status("请先添加一个视图，再查看试算。",false)
			return
		if not frame and not _reset(): return
	_trial_layout(on)
	_preview()


func _trial_projection():
	_clear(trial_tools)
	_label(trial_tools,"观察指标",FG,18)
	var names = _names("views")
	view_index = clampi(view_index,0,names.size()-1)
	_pick(trial_tools,names,names[view_index],func(title):
		view_index = names.find(title)
		_preview())
	_label(trial_tools,"悬停看数值，点击查看详情",SOFT,15)
	_button(trial_tools,"并排对照",ViewPanel.compare.bind(self))
	_draw_projection()
	_details()


func _scale_controls():
	var annual = pack.time_unit=="年"
	scale_picker.select(Calendar.UNITS.find(pack.time_unit))
	back.text = "上一年" if annual else "上个月"
	next_button.text = "推进 1 年" if annual else "推进 1 个月"
	fast_button.text = "+ 10 年" if annual else "+ 12 个月"


func _scale_changed(unit):
	if pack.time_unit==unit: return
	pack.time_unit = unit
	_scale_controls()
	_changed()
	_form()
	for r in pack.rules:
		if not _group_enabled(r): continue
		var issue = Calendar.problem(r,unit)
		if issue:
			_status(r.name+" · "+issue,false)
			return
	_status("按"+unit+"结算 · 随世界的规律改用"+unit+"，固定周期和每次作用量保持原值。下次推进从开局开始。")


func _load(next,start_view=0,focus=false):
	inspect = 0
	frame = {}
	history.clear()
	trend_field = ""
	pack = P.upgrade(next)
	view_index = start_view
	_scale_controls()
	title_edit.text = pack.name
	dirty = false
	nav.get_parent().scroll_vertical = 0
	_select("rules" if pack.rules else "fields",0)
	if focus: _trial_layout(true)
	if not _reset() and focus:
		_trial_layout(false)
		_preview()


func _file(save):
	if save and not _check(): return
	save_mode = save
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	files.current_file = pack.name.validate_filename()+".json" if save else ""
	files.popup_centered_ratio(0.8)


func _path(path):
	if path.get_extension().to_lower() != "json":
		_status("请选择 JSON 文件",false)
		return
	if save_mode:
		if not _check(): return
		var payload = JSON.stringify(pack,"",false,true)
		if payload.to_utf8_buffer().size()>P.MAX_BYTES:
			_status("规则包超过 4 MiB，无法导出",false)
			return
		var file = FileAccess.open(path,FileAccess.WRITE)
		if not file:
			_status("无法写入所选位置",false)
			return
		file.store_string(payload)
		file.flush()
		var ok = file.get_error()==OK
		file.close()
		if ok: dirty = false
		_status("已导出初始世界和规律 · "+path if ok else "写入失败",ok)
	else:
		var file = FileAccess.open(path,FileAccess.READ)
		if not file or file.get_length()>P.MAX_BYTES:
			_status("文件无法读取或超过 4 MiB",false)
			return
		var next = JSON.parse_string(file.get_as_text())
		var old = next is Dictionary and next.get("format")=="tile-laws-5"
		next = P.upgrade(next)
		var error = World.new().prepare(next)
		if not error: error=Views.problem(next)
		if error: _status("导入失败 · "+error,false)
		elif old: _ask("将旧包作为独立规则导入，保留对象与规律。旧的倍率修正不再生效，请重新指定地表属性。",_load.bind(next))
		else: _replace(next)


func _box(color,edge,pad=8):
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(pad)
	return box


func _row(parent,gap=8):
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",gap)
	parent.add_child(row)
	return row


func _col(parent,gap=10):
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation",gap)
	col.size_flags_horizontal = EXPAND
	parent.add_child(col)
	return col


func _card(parent,color=PANEL,pad=14):
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_box(color,LINE,pad))
	parent.add_child(panel)
	return _col(panel)


func _scroll(parent):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = EXPAND
	parent.add_child(scroll)
	var body = _col(scroll,7)
	body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return body


func _label(parent,caption,color=FG,sz=16,wrap=false):
	var l = Label.new()
	l.text = caption
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",sz)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = EXPAND
	parent.add_child(l)
	return l


func _style(b,highlight=false):
	b.custom_minimum_size.y = 36
	b.add_theme_stylebox_override("normal",_box(GOLD if highlight else INNER,GOLD if highlight else LINE,6))
	b.add_theme_stylebox_override("hover",_box(LINE,MINT,6))
	b.add_theme_stylebox_override("pressed",_box(LINE,GOLD,6))
	b.add_theme_color_override("font_color",BG if highlight else FG)
	b.add_theme_color_override("font_hover_color",FG)
	b.add_theme_color_override("font_pressed_color",GOLD)
	b.add_theme_color_override("font_hover_pressed_color",GOLD)


func _button(parent,caption,action,highlight=false):
	var b = Button.new()
	b.text = caption
	_style(b,highlight)
	parent.add_child(b)
	b.pressed.connect(action)
	return b


func _line(parent,value,limit,change):
	var edit = LineEdit.new()
	edit.max_length = limit
	edit.text = str(value)
	edit.size_flags_horizontal = EXPAND
	edit.custom_minimum_size.y = 37
	edit.text_changed.connect(change)
	parent.add_child(edit)
	return edit


func _pick(parent,options,value,action):
	var pick = OptionButton.new()
	_style(pick)
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.size_flags_horizontal = EXPAND
	for option in options: pick.add_item(option)
	pick.select(options.find(value))
	if pick.selected < 0: pick.text = "请选择"
	pick.item_selected.connect(func(i): action.call(options[i]))
	parent.add_child(pick)
	return pick


func _number(parent,value,lo,hi,change,step=0.001):
	var spin = SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.value = value
	spin.custom_minimum_size = Vector2(110,36)
	spin.size_flags_horizontal = EXPAND
	spin.value_changed.connect(change)
	parent.add_child(spin)
	return spin


func _clear(parent):
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _select(group,index):
	category = group
	selected = index
	if group=="fields" and pack.fields: trend_field = pack.fields[index].name
	_navigation()

	form.get_parent().scroll_vertical = 0
	_form()
	if group=="views":
		view_index = index
		_preview()
	elif group=="objects" and pack.objects.size()>12:
		inspect = index
		_preview()


func _navigation():
	_clear(nav)
	for group in GROUPS:
		var head = _row(nav)
		_label(head,"%s   %d" % [GROUPS[group],pack[group].size()],SOFT).size_flags_horizontal = EXPAND
		var add = _button(head,"＋ 新建",_add.bind(group))
		add.disabled = pack[group].size() >= World.LIMITS[group]
		add.custom_minimum_size.y = 30
		add.add_theme_font_size_override("font_size",14)
		if pack[group].size()>24:
			var options = []
			for i in pack[group].size():
				options.append(str(i+1)+" · "+_caption(group,pack[group][i]))
			var picker = _pick(nav,options,options[selected if group==category else 0],func(s): _select(group,options.find(s)))
			picker.select(selected if group==category else -1)
			if group!=category: picker.text="选择"+GROUPS[group]
			continue
		for i in pack[group].size():
			var entry = pack[group][i]
			var title = _caption(group,entry)
			var b = _button(nav,title,_select.bind(group,i))
			b.set_meta("group",group)
			b.set_meta("index",i)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.tooltip_text = title
			b.custom_minimum_size.y = 31
			b.add_theme_font_size_override("font_size",15)
			if group==category and i==selected:
				b.add_theme_stylebox_override("normal",_box(Color("264c4b"),MINT,6))
				b.add_theme_color_override("font_color",MINT)
				_show_selected.call_deferred(b)


func _caption(group,entry):
	var mark = "" if entry.get("start",true) else "◇ "
	match group:
		"groups": return entry.name+" · "+("启用" if entry.enabled else "停用")
		"views": return entry.name+" · "+entry.layout
		"objects": return mark+entry.name+"  ·  "+entry.kind
		"links": return mark+entry.from+" → "+entry.to+"  /  "+entry.name
		"rules":
			var suffix = "" if entry.enabled and _group_enabled(entry) else " · 停用"
			return entry.name+" · "+_owner(entry)+suffix
	return entry.name


func _owner(r):
	return r.get("group",pack.groups[0].name)


func _group_enabled(r):
	for group in pack.groups:
		if group.name==_owner(r): return group.enabled
	return false


func _show_selected(button):
	if is_instance_valid(button) and button.get_parent()==nav:
		nav.get_parent().ensure_control_visible(button)


func _names(group):
	var names = []
	for item in pack[group]:
		if item.name not in names: names.append(item.name)
	return names


func _unique(group,base):
	var names = _names(group)
	var n = 1
	var title = base
	while title in names:
		title = base.left(9)+str(n)
		n += 1
	return title


func _add(group):
	var title = _unique(group,"新"+GROUPS[group])
	var entry
	match group:
		"groups": entry = P.group(title)
		"actions": entry = {"name":title,"effects":[_new_effect("自身")]}
		"views":
			entry = Views.network()
			entry.name = title
		"species": entry = P.species(title)
		"fields": entry = P.field(title)
		"objects": entry = P.object(title,"地块",{})
		"links":
			if pack.objects.size()<2:
				_status("先创建两个对象，再连接它们",false)
				return
			entry = P.link(title,pack.objects[0].name,pack.objects[1].name)
			if not _endpoints_ready(entry): entry.start = false
		"rules":
			if not pack.objects:
				_status("先添加对象，再创建规律",false)
				return
			var via = pack.links[0].name if pack.links else "自身"
			if not pack.objects.any(func(o): return o.get("start",true)): via = "世界"
			entry = P.rule(title,via,"全部","全部",[],[_new_effect(via)])
			entry.group = pack.groups[selected].name if category=="groups" else pack.groups[0].name
			if via not in ["自身","世界"] and not pack.links[0].get("start",true):
				entry.unlinked = true
				entry.effects = [{"op":"建立","edge":null}]
	pack[group].append(entry)
	if group=="views": _view_changed()
	else: _changed()
	_select(group,pack[group].size()-1)


func _duplicate():
	var copy = pack[category][selected].duplicate(true)
	copy.name = _unique(category,copy.name.left(9)+"副本")
	if category=="fields":
		var old = pack.fields[selected].name
		for o in pack.objects+pack.species: o.values[copy.name] = o.values.get(old,0)
	pack[category].append(copy)
	if category=="views": _view_changed()
	else: _changed()
	_select(category,pack[category].size()-1)


func _remove():
	var item = pack[category][selected]
	if category=="actions" and _callers(item.name):
		_status("请先替换或移除引用该动作的规律",false)
		return
	if category=="groups":
		if pack.groups.size()==1: return
		var replacement = pack.groups[1 if selected==0 else 0].name
		for r in pack.rules:
			if _owner(r)==item.name: r.group=replacement
		_remap_layer("实际转移",item.name,replacement)
	if category=="species" and pack.species.size()==1:
		_status("至少保留一个参考种族",false)
		return
	if category=="objects":
		pack.space.erase(item.name)
		pack.links = pack.links.filter(func(e): return e.from!=item.name and e.to!=item.name)
	elif category=="fields":
		for o in pack.objects+pack.species: o.values.erase(item.name)
		for key in pack.outputs.keys():
			if pack.outputs[key]!=item.name: continue
			pack.outputs.erase(key)
	pack[category].remove_at(selected)
	if category=="views":
		view_index = maxi(0,selected-1)
		_view_changed()
	else: _changed()
	_select(category,maxi(0,selected-1))


func _view_changed(rebuild=false):
	dirty = true
	if rebuild:
		_form()
		_navigation()
	_preview()
	_status("已更新视图 · 不影响演化记录，导出时随规则包保存")


func _remap_layer(mode,old,title):
	for v in pack.views:
		for l in v.layers:
			if l.mode==mode and l.value==old: l.value=title
			if mode=="关系" and l.via==old: l.via=title


func _changed():
	dirty = true
	var show_initial = model!=null or not frame.is_empty() or category!="rules"
	model = null
	frame = {}
	history.clear()
	if show_initial: _preview()
	_status("草稿已修改 · 推进时从初始值重新计算，离开程序前请导出")


func _change_value(item,key,value,refresh=false):
	item[key] = value
	_changed()
	if refresh:
		_form()
		_navigation()


func _rename(item,edit,key,group):
	var old = item[key]
	var title = edit.text.strip_edges()
	edit.text = title
	if old==title: return
	if not title or (title=="全部" and (key=="kind" or group=="groups")) or (key=="name" and ((title in ["自身","世界"] and group=="links") or (group!="links" and title in _names(group)))):
		edit.text = old
		_status("名称为空、重复或属于保留词，已还原",false)
		return
	if group=="fields":
		if not RegEx.create_from_string("^"+Formula.IDENT+"$").search(title):
			edit.text = old
			_status("属性名不能以数字开头，只能用汉字、字母、数字和下划线",false)
			return
		_remap_layer("属性",old,title)
		for port in pack.outputs:
			if pack.outputs[port]==old: pack.outputs[port]=title
		for v in pack.views:
			for l in v.layers:
				if l.mode=="公式": l.value=Formula.rename(l.value,old,title)
		for o in pack.objects+pack.species:
			if o.values.has(old):
				o.values[title] = o.values[old]
				o.values.erase(old)
		for r in pack.rules+pack.actions:
			for c in r.get("when",[]):
				for k in ["left","right"]: c[k] = Formula.rename(c[k],old,title)
			for e in r.effects:
				if e.op in Graph.OPS: continue
				if e.get("record")==old: e.record=title
				for k in ["src","dst","amount"]:
					if e.has(k): e[k] = Formula.rename(e[k],old,title)
	elif group=="actions":
		for r in pack.rules:
			for e in r.effects:
				if e.get("action")==old: e.action=title
	elif group=="groups":
		for r in pack.rules:
			if _owner(r)==old: r.group=title
		_remap_layer("实际转移",old,title)
	elif group=="objects" and key=="name":
		if pack.space.has(old):
			pack.space[title]=pack.space[old]
			pack.space.erase(old)
		for r in pack.rules+pack.actions:
			for e in r.effects:
				if e.get("target")==old: e.target=title
				if e.get("edge"):
					for k in ["from","to"]:
						if e.edge[k]==old: e.edge[k]=title
		for edge in pack.links:
			for k in ["from","to"]:
				if edge[k]==old: edge[k]=title
	elif group=="species":
		for r in pack.rules:
			if r.get("reference")==old: r.reference=title
	elif group=="links":
		_retarget(item,key,title)
	item[key] = title
	if group=="links" and old not in _names("links"):
		_remap_layer("关系",old,title)
		for r in pack.rules:
			if r.via==old: r.via=title
	if key=="kind" and not pack.objects.any(func(o): return o.kind==old):
		for v in pack.views:
			for l in v.layers:
				if l.kind==old: l.kind=title
		for r in pack.rules:
			for k in ["a","b"]:
				if r[k]==old: r[k]=title
	if group=="views": _view_changed()
	else: _changed()
	# 离开输入框时可能正在点击左栏，原地更新标题以保留按钮的点击事件。
	if view_only:
		_navigation()
		return
	for b in nav.get_children():
		if b.has_meta("group"):
			var section = b.get_meta("group")
			b.text = _caption(section,pack[section][b.get_meta("index")])
			b.tooltip_text = b.text


func _name_field(parent,item,key,limit):
	var edit = _line(parent,item[key],limit,func(_s): pass)
	edit.focus_exited.connect(_rename.bind(item,edit,key,category))
	edit.text_submitted.connect(func(_s): edit.release_focus())
	return edit


func _retarget(edge,key,value):
	for r in pack.rules+pack.actions:
		for e in r.effects:
			if e.get("edge")==Graph.identity(edge): e.edge[key]=value


func _endpoint(edge,key,value):
	_retarget(edge,key,value)
	edge[key] = value
	if not _endpoints_ready(edge): edge.start=false
	_change_value(edge,key,value,true)


func _endpoints_ready(edge):
	for o in pack.objects:
		if o.name in [edge.from,edge.to] and not o.get("start",true): return false
	return true


func _starting(item,on):
	if category=="objects" and not on:
		for edge in pack.links:
			if item.name in [edge.from,edge.to]: edge.start=false
	_change_value(item,"start",on,true)


func _place_species(profile):
	var title = _unique("objects",profile.name)
	pack.objects.append(P.object(title,"种族",profile.values.duplicate()))
	_changed()
	_select("objects",pack.objects.size()-1)


func _scope(item,value):
	if item.get("scope","")==value: return
	pack.space.erase(item.name)
	item.scope=value
	if map_source and value.begins_with("@"):
		var site=value.substr(1)
		var occupied=pack.objects.any(func(o):return o.get("scope","")==value and pack.space.has(o.name))
		if not occupied and map_source.land.has(site):
			pack.space[item.name]=Views.capture(map_source,[site])[site]
	_changed()
	_form()


func _form():
	_clear(form)
	trend_box = null
	var head = _row(form)
	_label(head,"编辑"+GROUPS[category],GOLD,21).size_flags_horizontal = EXPAND
	if view_only:
		_button(head,"新建",_add.bind("views")).disabled = pack.views.size()>=World.LIMITS.views
	if not pack[category]:
		_label(form,"从左侧新建属性和对象，再用关系与规律把它们联系起来。",SOFT,16,true)
		_button(form,"＋ 新建"+GROUPS[category],_add.bind(category))
		return
	var item = pack[category][selected]
	_button(head,"复制",_duplicate).disabled = pack[category].size()>=World.LIMITS[category]
	var warning = "移除「"+item.name+"」？引用它的规律或视图可能需要调整。"
	if category=="views": warning="移除视图「"+item.name+"」？演化记录会保留。"
	if category=="groups" and pack.groups.size()>1:
		warning="移除规则群「"+item.name+"」？所属规律和转移图层将改归「"+pack.groups[1 if selected==0 else 0].name+"」。"
	if category=="objects": warning += "同时移除与它相连的关系。"
	var remove = _button(head,"移除",_ask.bind(warning,_remove))
	remove.add_theme_color_override("font_color",RED)
	remove.disabled = (view_only or category in ["species","groups"]) and pack[category].size()==1
	if remove.disabled: remove.tooltip_text = "每个世界至少保留一个"+GROUPS[category]
	var row = _row(form)
	_label(row,"关系类型" if category=="links" else "名称",SOFT)
	_name_field(row,item,"name",12 if category in ["fields","links"] else 24)
	if category in ["objects","links"]:
		var start = CheckBox.new()
		start.text = "开局存在" if category=="objects" else "开局建立"
		start.button_pressed = item.get("start",true)
		start.disabled = category=="links" and not _endpoints_ready(item)
		start.tooltip_text = "两端都存在时才可在开局建立" if start.disabled else "取消勾选后，可让规律决定何时出现"
		start.toggled.connect(func(on): _starting(item,on))
		row.add_child(start)
	match category:
		"actions":
			_action_form(item)
			return
		"views":
			ViewPanel.form(self,item)
			return
		"groups":
			_group_form(item)
			return
		"species":
			_label(form,"在规律中用 R.属性名 读取基准值。参考种族不占用库存。放入世界后会生成独立的种族对象，采用此处的初值。",SOFT,15,true)
			_button(form,"作为对象放入世界",_place_species.bind(item)).disabled = pack.objects.size()>=World.LIMITS.objects
			_section(form,"参考值","属性",_add.bind("fields"))
			for f in pack.fields:
				var line = _row(form)
				_label(line,f.name+"   "+f.unit,FG,16,true)
				_number(line,item.values.get(f.name,0),-World.MAX_VALUE if f.mode=="指数" else 0,World.MAX_VALUE,_initial.bind(item,f.name),0.000001)
		"objects":
			var kinds = _row(form)
			_label(kinds,"类别",SOFT)
			var kind = _name_field(kinds,item,"kind",12)
			var choices = _kinds().slice(1)
			for preset in ["地块","气象"]:
				if preset not in choices: choices.append(preset)
			_pick(kinds,choices,item.kind,func(s):
				kind.text = s
				_rename(item,kind,"kind","objects"))
			_label(form,"可输入新类别，或从右边选择已有类别。" if item.get("start",true) else "由规律产生，守恒量须从零开始。消亡时会断开所有关联。",SOFT,14,true)
			_section(form,"初始属性","添加属性",_add.bind("fields"))
			var scope = _row(form)
			_label(scope,"正式局范围",MINT)
			var ranges = ["（不接入）"]+P.ZONES
			if map_source:
				for t in map_source.land: ranges.append("@"+t)
			var current = item.get("scope","")
			if current and current not in ranges: ranges.append(current)
			_pick(scope,ranges,current if current else ranges[0],func(s):
				_scope(item,"" if s==ranges[0] else s))
			for f in pack.fields:
				var line = _row(form)
				if f.has("input") and current:
					_label(line,f.name+"   "+f.unit,FG,16,true)
					_label(line,"读取 · "+f.input,SOFT,15)
					continue
				_label(line,f.name+"   "+f.unit,FG,16,true)
				var spin = _number(line,item.values.get(f.name,0),-World.MAX_VALUE if f.mode=="指数" else 0,World.MAX_VALUE,_initial.bind(item,f.name),0.000001)
				if f.name in pack.outputs.values() and not f.has("input"):
					var enabled = CheckBox.new()
					enabled.text = "赋初值"
					enabled.tooltip_text = "未赋初值时不参与该项输出，规律写入后开始参与。赋值为 0 也会参与。"
					enabled.button_pressed = item.values.has(f.name)
					spin.editable = enabled.button_pressed
					enabled.toggled.connect(func(on):
						if on: item.values[f.name] = spin.value
						else: item.values.erase(f.name)
						spin.editable = on
						_changed())
					line.add_child(enabled)
		"fields":
			var line = _row(form)
			_label(line,"类型",SOFT)
			_pick(line,World.MODES,item.mode,func(s): _change_value(item,"mode",s,true))
			_label(line,"单位",SOFT)
			_line(line,item.unit,8,func(s): _change_value(item,"unit",s))
			_label(form,"存量最低为零，可增减、转移、转化。守恒量只能在对象间转移。指数允许负值，适合温度等数值。单位仅用于显示。",SOFT,15,true)
			var port = _row(form)
			_label(port,"正式局取值",MINT)
			var options = ["自定义"]+P.INPUTS
			options.append_array(P.SAMPLES)
			_pick(port,options,item.get("input","自定义"),func(s):
				if s=="自定义": item.erase("input")
				else:
					item.input=s
					item.erase("reset")
					item.erase("seed")
					item.erase("per_area")
				_changed()
				_form())
			if item.has("input"):
				_label(form,"只读本年种子样本或上年地表，跨区取等权均值。可用于条件、公式和视图。",SOFT,14,true)
			elif item.mode!="守恒量":
				var reset = CheckBox.new()
				reset.text = "每年开始恢复初值（适合年度累计量）"
				reset.button_pressed = item.get("reset",false)
				reset.toggled.connect(func(on): _change_value(item,"reset",on))
				form.add_child(reset)
			if not item.has("input"):
				var binding = _row(form)
				_label(binding,"初值取自",MINT)
				var scale = CheckBox.new()
				scale.text = "乘地区面积"
				scale.disabled = not item.has("seed")
				scale.button_pressed = item.get("per_area",false)
				scale.toggled.connect(func(on): _change_value(item,"per_area",on))
				var source = _line(binding,item.get("seed",""),10,func(s):
					var key = s.strip_edges()
					scale.disabled = not key
					if key: item.seed = key
					else:
						item.erase("seed")
						item.erase("per_area")
						scale.set_pressed_no_signal(false)
					_changed())
				source.placeholder_text = "地块属性名，留空沿用对象初值"
				binding.add_child(scale)
				for key in ["total","discrete"]:
					var toggle=CheckBox.new()
					toggle.text="输出时除以地区面积，按单位面积读数" if key=="total" else "支出按整份分配，余量留在来源"
					toggle.button_pressed=item.get(key,false)
					toggle.toggled.connect(func(on): _change_value(item,key,on))
					form.add_child(toggle)
			_label(form,"各对象初始值",MINT,18)
			if pack.objects.size()>24:
				_label(form,"全图对象较多，选择对象后可单独设置初值。",SOFT,14,true)
				_pick(form,_names("objects"),"",func(s): _select("objects",_names("objects").find(s)))
				return
			for o in pack.objects:
				var line2 = _row(form)
				_label(line2,o.name,FG,16,true)
				_number(line2,o.values.get(item.name,0),-World.MAX_VALUE,World.MAX_VALUE,_field_value.bind(o,item),0.000001)
		"links":
			var edge = _row(form)
			_label(edge,"A",MINT)
			_pick(edge,_names("objects"),item.from,func(s): _endpoint(item,"from",s))
			_label(edge,"→   B",MINT)
			_pick(edge,_names("objects"),item.to,func(s): _endpoint(item,"to",s))
			_label(form,"每条关系都有方向。多个对象可使用同一种关系，例如让同一朵云分别覆盖两块土地。规律会沿每条匹配的关系执行一次。",SOFT,16,true)
			_label(form,"相关规律",GOLD,18)
			for i in pack.rules.size():
				if pack.rules[i].via==item.name: _button(form,pack.rules[i].name,_select.bind("rules",i))
		"rules": _rule_form(item)
	trend_box = _col(form,5)
	_trend()


func _initial(value,o,key):
	_change_value(o.values,key,value)


func _field_value(value,o,f):
	_initial(value,o,f.name)


func _kinds():
	var kinds = ["全部"]
	for o in pack.objects:
		if o.kind not in kinds: kinds.append(o.kind)
	return kinds


func _refs(via):
	var refs = []
	if via=="世界": return refs
	for key in _names("fields"):
		refs.append("A."+key)
		if via!="自身": refs.append("B."+key)
	return refs


func _section(parent,caption,action,callback):
	var row = _row(parent)
	_label(row,caption,MINT,17).size_flags_horizontal = EXPAND
	return _button(row,"＋ "+action,callback)


func _new_effect(via):
	var writable = pack.fields.filter(func(f): return not f.has("input"))
	if via=="世界" or not writable or (via=="自身" and writable.all(func(f): return f.mode=="守恒量")):
		return _structure_default("产生",via)
	var key = writable[0].name
	if via!="自身":
		for f in writable:
			if f.mode!="指数": return P.effect("转移","A."+f.name,"B."+f.name,"1")
	for f in writable:
		if f.mode!="守恒量": key=f.name; break
	return P.effect("增加","","A."+key,"1")


func _group_form(group):
	var toggle = CheckBox.new()
	toggle.text = "启用整个规则群"
	toggle.button_pressed = group.enabled
	toggle.toggled.connect(func(on): _change_value(group,"enabled",on,true))
	form.add_child(toggle)
	_label(form,"按阶段从小到大结算，各群同阶段共享库存。对象和关系的增删在期末生效。",SOFT,15,true)
	_section(form,"群内规律","新建规律",_add.bind("rules")).disabled = pack.rules.size()>=World.LIMITS.rules
	for i in pack.rules.size():
		var r = pack.rules[i]
		if _owner(r)!=group.name: continue
		var row = _row(form)
		_button(row,str(int(r.get("phase",1)))+"  ·  "+r.name+(" · 停用" if not r.enabled else ""),_select.bind("rules",i)).size_flags_horizontal=EXPAND
		_pick(row,_names("groups"),group.name,func(s): _change_value(r,"group",s,true))
	var others = pack.rules.filter(func(r): return _owner(r)!=group.name)
	if others:
		_label(form,"从其他群移入",GOLD,17)
		for r in others:
			_button(form,r.name+" · "+_owner(r),_change_value.bind(r,"group",group.name,true))


func _callers(title):
	var found=[]
	for i in pack.rules.size():
		if pack.rules[i].effects.any(func(e):return e.get("action")==title): found.append(i)
	return found


func _action_form(item):
	_label(form,"可在多条规律中复用。A、B 和参考种族 R 由调用它的规律指定。使用 B 时须匹配一条关系。",SOFT,15,true)
	var r={"via":"对象对","effects":item.effects}
	_section(form,"基本操作 · 同步结算","操作",_clause.bind(r,false)).disabled = r.effects.size()>=8
	var writable=pack.fields.filter(func(f):return not f.has("input")).map(func(f):return f.name)
	var refs=_refs(r.via).filter(func(s):return s.substr(2) in writable)
	for i in r.effects.size(): _effect_form(r,i,refs)
	_label(form,"公式支持四则运算、min、max、round、floor、abs。可用 A.属性、B.属性、R.属性和 T.年份等时间读数。",SOFT,14,true)
	_label(form,"引用此动作的规律",MINT,17)
	var callers=_callers(item.name)
	if not callers: _label(form,"在规律的作用列表中选择「组合」，即可调用这个动作。",SOFT,15,true)
	for i in callers:
		var rule=pack.rules[i]
		_button(form,"阶段 %d  ·  %s  /  %s" % [rule.get("phase",1),_owner(rule),rule.name],_select.bind("rules",i))
	_label(form,"可用属性",MINT,17)
	_label(form,"   ".join(_names("fields")),SOFT,14,true)


func _rule_form(r):
	var owner = _row(form)
	_label(owner,"规则群",SOFT)
	_pick(owner,_names("groups"),_owner(r),func(s): _change_value(r,"group",s,true))
	_label(owner,"阶段",SOFT)
	_number(owner,r.get("phase",1),1,99,func(n): _change_value(r,"phase",int(n)),1)
	_label(form,"按阶段从小到大执行。同阶段读取同一份库存，下一阶段可用本阶段的产出。",SOFT,14,true)
	if not _group_enabled(r): _label(owner,"该群已停用",GOLD)
	var time = _row(form)
	var enabled = CheckBox.new()
	enabled.text = "启用"
	enabled.button_pressed = r.enabled
	enabled.toggled.connect(func(on): _change_value(r,"enabled",on,true))
	time.add_child(enabled)
	_label(time,"每",SOFT)
	var interval = _number(time,r.every,1,999,func(n): _change_value(r,"every",int(n)),1)
	interval.size_flags_stretch_ratio = 0.76
	var choices = [pack.time_unit+" · 随世界","年","月"]
	var period_unit = _pick(time,choices,choices[Calendar.PERIODS.find(r.get("unit","随世界"))],
		func(s): _change_value(r,"unit",Calendar.PERIODS[choices.find(s)],true))
	period_unit.size_flags_stretch_ratio = 1.2
	period_unit.tooltip_text = "随世界使用顶部时间尺度。固定为年时按年末执行，固定为月时按累计月数执行。"
	_label(time,"参照 R",MINT)
	_pick(time,_names("species"),r.get("reference",pack.species[0].name),func(s): _change_value(r,"reference",s))
	var timing = _label(form,Calendar.problem(r,pack.time_unit),RED,14,true)
	timing.visible = not timing.text.is_empty()
	interval.value_changed.connect(func(_n):
		timing.text = Calendar.problem(r,pack.time_unit)
		timing.visible = not timing.text.is_empty())
	var pair = _row(form)
	if r.via!="世界":
		_label(pair,"A",MINT)
		_pick(pair,_kinds(),r.a,func(s): _change_value(r,"a",s,true))
	_label(pair,"关系",SOFT)
	_pick(pair,["自身","世界"]+_names("links"),r.via,func(s):
		if s in ["自身","世界"]:
			r.b="全部"
			r.unlinked=false
		if s=="世界": r.a="全部"
		_change_value(r,"via",s,true))
	if r.via not in ["自身","世界"]:
		_label(pair,"B",MINT)
		_pick(pair,_kinds(),r.b,func(s): _change_value(r,"b",s,true))
		var toggle = _row(form)
		_label(toggle,"两端存在时",SOFT)
		_pick(toggle,["仅已连接","仅未连接"],"仅未连接" if r.get("unlinked",false) else "仅已连接",func(s): _change_value(r,"unlinked",s=="仅未连接"))
	var pairs = []
	if r.via=="世界":
		pairs.append("按世界周期执行一次，无需已有对象")
	elif r.via=="自身":
		for o in pack.objects:
			if r.a in ["全部",o.kind]: pairs.append(o.name)
	else:
		var kinds = {}
		for o in pack.objects: kinds[o.name]=o.kind
		for e in pack.links:
			if e.name==r.via and r.a in ["全部",kinds.get(e.from)] and r.b in ["全部",kinds.get(e.to)]:
				pairs.append(e.from+" → "+e.to)
	var summary = "   /   ".join(pairs.slice(0,6))
	if pairs.size()>6: summary+="  等 %d 项" % pairs.size()
	_label(form,"候选   "+summary if pairs else "未匹配，请检查关系与类别",SOFT if pairs else RED,14,true)
	var refs = _refs(r.via)
	var inputs = refs.duplicate()
	for f in pack.fields: inputs.append("R."+f.name)
	inputs.append_array(Calendar.REFS)
	_section(form,"条件 · 全部满足时","条件",_clause.bind(r,true)).disabled = r.when.size()>=8 or not inputs
	if not r.when: _label(form,"无条件限制，每逢周期触发。",SOFT,14)
	for i in r.when.size():
		var c = r.when[i]
		var row = _row(form)
		_pick(row,inputs,c.left,func(s): _change_value(c,"left",s))
		_pick(row,World.SIGNS,c.op,func(s): _change_value(c,"op",s)).size_flags_stretch_ratio = 0.52
		_line(row,c.right,240,func(s): _change_value(c,"right",s))
		_button(row,"－",_drop.bind(r.when,i))
	_section(form,"作用 · 同步结算","作用",_clause.bind(r,false)).disabled = r.effects.size()>=8
	var writable = pack.fields.filter(func(f):return not f.has("input")).map(func(f):return f.name)
	for i in r.effects.size(): _effect_form(r,i,refs.filter(func(s):return s.substr(2) in writable))
	if r.effects.any(func(e): return e.op not in Graph.OPS):
		_label(form,"公式可用阶段初值、四则运算、min、max、round、floor、abs。R 是参考种族，T 是本期时间。",SOFT,14,true)
	var attributes = inputs.slice(0,inputs.size()-Calendar.REFS.size())
	var hint = _label(form,("可用   "+"   ".join(attributes)+"\n" if attributes else "")+"时间   "+"   ".join(Calendar.REFS),MINT,14,true)
	hint.tooltip_text = "T.时间尺度为每期月数，按年为 12，按月为 1。按年在 12 月末结算，按月从第 1 年 1 月开始。"


func _effect_form(r,i,refs):
	var e = r.effects[i]
	var box = _card(form,INNER,9)
	var row = _row(box)
	var ops = World.OPS if refs else Graph.OPS
	if r.has("when") and pack.actions: ops=ops+["组合"]
	_pick(row,ops,e.op,func(s): _operation(r,i,s,refs)).size_flags_stretch_ratio = 0.74
	if e.op=="组合":
		_pick(row,_names("actions"),e.action,func(s):_change_value(e,"action",s,true))
		var idx=_names("actions").find(e.action)
		_button(row,"编辑动作",_select.bind("actions",idx)).disabled=idx<0
		_button(row,"－",_drop.bind(r.effects,i)).disabled = r.effects.size()==1
		if idx>=0:
			for part in pack.actions[idx].effects:
				var path=[]
				for key in ["src","dst"]:
					if part.get(key,""): path.append(part[key])
				_label(box,part.op+"  "+" → ".join(path)+"   "+part.get("amount",""),MINT,14,true)
		return
	if e.op in Graph.OPS:
		_structure_form(row,box,r,e,i)
		return
	if e.op!="增加":
		_pick(row,refs,e.src,func(s):
			e.src=s
			if e.op=="转移": e.dst=_opposite(s)
			if e.get("record")==s.substr(2): e.erase("record")
			_change_value(e,"src",s,true))
	if e.op in ["转移","转化"]: _label(row,"→",MINT)
	if e.op=="转移":
		_label(row,e.dst,FG,16,true)
	elif e.op!="减少":
		_pick(row,refs,e.dst,func(s): _change_value(e,"dst",s))
	_button(row,"－",_drop.bind(r.effects,i)).disabled = r.effects.size()==1
	var amount = _row(box)
	_label(amount,"投入量公式" if e.op=="转化" else "作用量公式",MINT).size_flags_horizontal=EXPAND
	if e.op=="转化":
		_label(amount,"产出倍率",SOFT)
		_number(amount,e.ratio,0.000001,10000,func(n): _change_value(e,"ratio",n),0.000001)
	var expr=TextEdit.new()
	expr.text=e.amount
	expr.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	expr.custom_minimum_size.y=90
	expr.text_changed.connect(func():_change_value(e,"amount",expr.text))
	box.add_child(expr)
	if e.src:
		var track=_row(box)
		_label(track,"在来源记录实际用量",SOFT,14)
		var choices=["（不记录）"]
		for f in pack.fields:
			if f.mode=="存量" and not f.has("input") and f.name!=e.src.substr(2): choices.append(f.name)
		_pick(track,choices,e.get("record",choices[0]),func(s):
			if s==choices[0]: e.erase("record")
			else: e.record=s
			_changed())


func _opposite(s):
	return ("B" if s[0]=="A" else "A")+s.substr(1)


func _structure_default(op,via):
	if op in ["产生","消亡"]:
		if op=="消亡" and via!="世界": return {"op":op,"role":"A"}
		for o in pack.objects:
			if not o.get("start",true): return {"op":op,"target":o.name}
		return {"op":op,"target":pack.objects[0].name if pack.objects else ""}
	var edge = null
	if via in ["自身","世界"] and pack.links: edge = Graph.identity(pack.links[0])
	return {"op":op,"edge":edge}


func _structure_form(row,box,r,e,i):
	var labels = []
	var options = []
	if e.op in ["产生","消亡"]:
		if e.op=="消亡" and r.via!="世界":
			for role in (["A"] if r.via=="自身" else ["A","B"]):
				labels.append("当前对象 "+role)
				options.append({"op":e.op,"role":role})
		for o in pack.objects:
			labels.append("指定 · "+o.name)
			options.append({"op":e.op,"target":o.name})
	else:
		if r.via not in ["自身","世界"]:
			labels.append("当前匹配的关系")
			options.append({"op":e.op,"edge":null})
		for edge in pack.links:
			labels.append("%d · " % (options.size()+1)+Graph.caption(edge))
			options.append({"op":e.op,"edge":Graph.identity(edge)})
	if options:
		var at = options.find(e)
		_pick(row,labels,labels[at] if at>=0 else "",func(s):
			r.effects[i] = options[labels.find(s)]
			_changed()
			_form()).size_flags_stretch_ratio = 1.6
	else:
		_label(row,"请先新建目标对象或关系",RED,14,true)
	_button(row,"－",_drop.bind(r.effects,i)).disabled = r.effects.size()==1
	var hints = {"产生":"按初值产生一个具名对象，已存在时不重复产生。守恒量从零开始。",
		"消亡":"消亡时一并断开关系。剩余守恒量需要先转走。",
		"建立":"可与产生同时执行。两端就绪后建立，下一期开始匹配。",
		"断开":"保留两端对象，下一期不再沿这条关系执行。"}
	_label(box,hints[e.op],SOFT,14,true)


func _operation(r,i,op,refs):
	var e = r.effects[i]
	if op=="组合":
		r.effects[i]=P.invoke(pack.actions[0].name)
		_changed()
		_form()
		return
	if op in Graph.OPS:
		r.effects[i] = _structure_default(op,r.via)
		_changed()
		_form()
		return
	if e.op in Graph.OPS or e.op=="组合":
		e = P.effect("增加","",refs[0],"1")
		r.effects[i] = e
	var key = e.src if e.src else e.dst
	if key not in refs: key=refs[0]
	if op=="增加": e.erase("record")
	e.src = "" if op=="增加" else key
	e.dst = "" if op=="减少" else (_opposite(key) if op=="转移" else key)
	if op=="转化":
		for ref in refs:
			if ref.substr(2)!=key.substr(2): e.dst=ref; break
	_change_value(e,"op",op,true)


func _clause(r,is_condition):
	if is_condition:
		var left = "T.年份" if r.via=="世界" or not pack.fields else "A."+pack.fields[0].name
		r.when.append(P.condition(left,">","0"))
	else: r.effects.append(_new_effect(r.via))
	_changed()
	_form()


func _drop(arr,i):
	arr.remove_at(i)
	_changed()
	_form()


func _check():
	var candidate = World.new()
	var error = candidate.prepare(pack)
	if not error: error = Views.problem(pack)
	if error:
		_status(error,false)
		return false
	_status("检查通过 · %d 个规则群，%d 个视图，开局 %d 个对象，%d 条关系" % [pack.groups.size(),pack.views.size(),candidate.initial.size(),candidate.graph.initial_links.size()])
	return true


func _reset():
	trial_world=null
	model = World.new()
	var error = model.prepare(pack)
	var mapped = map_source and pack.objects.any(func(o):return o.get("scope","")!="")
	if not error and mapped: error = Regional.problem(pack,map_source)
	if error:
		model = null
		_status(error,false)
		return false
	history.clear()
	frame = model.start()
	if mapped:
		trial_world=SurfaceWorld.new(pack,map_source)
		frame=trial_world.current
	_preview()
	_status("开局 · 每"+pack.time_unit+"结算一次，推进后查看各项变化")
	return true


func advance(count):
	if not model and not _reset(): return
	for i in count:
		var next = trial_world.trial(frame) if trial_world else model.step(frame)
		if next.error:
			_preview()
			_status(Calendar.label(Calendar.date(frame.tick+1,pack.time_unit))+" 中止 · "+next.error,false)
			return
		history.append(frame)
		if history.size()>20: history.pop_front()
		frame = next
	_preview()
	_status("%s · 本期 %d 条明细，可回退至%s" % [Calendar.label(frame.time),frame.events.size(),Calendar.label(history[0].time)])


func _previous():
	if not history: return
	frame = history.pop_back()
	_preview()
	_status("已回到"+Calendar.label(frame.time))


func _fmt(n):
	return String.num(n,3)


func _preview():
	_clear(results)
	if setup_mode:
		apply_button.tooltip_text = "按初值开局，替换整套地表规律。"
		if not pack.objects.any(func(o):return o.get("scope","")!=""):
			apply_button.tooltip_text += "尚未绑定地区，不会自动运行原生地表。"
	_trend()
	results.get_parent().scroll_vertical = 0
	back.disabled = history.is_empty()
	var current = frame if frame else {"state":{},"links":{},"tick":0,"events":[],"time":Calendar.date(0,pack.time_unit)}
	tick_label.text = Calendar.label(frame.time) if frame else "待试验"
	if trial_mode:
		_trial_projection()
		return
	if not frame:
		_label(results,"以下为草稿初值，推进后显示实际变化。",SOFT,15,true)
		for o in pack.objects:
			if o.get("start",true): current.state[o.name] = o.values
		for edge in pack.links:
			if edge.get("start",true): current.links[Graph.key(edge)]=true
	ViewPanel.preview(self,current)
	var prior = history.back().state if history else current.state
	var present = []
	for edge in pack.links:
		if current.links.has(Graph.key(edge)): present.append(Graph.caption(edge))
	_label(results,"现存 %d 个对象  ·  %d 条关系" % [current.state.size(),present.size()],MINT)
	if present and present.size()<=12: _label(results,"    /    ".join(present),SOFT,14,true)
	for f in pack.fields:
		if f.mode!="守恒量": continue
		var total = 0.0
		for o in current.state.values(): total += o.get(f.name,0)
		_label(results,"守恒  ·  "+f.name+"合计   "+_fmt(total)+" "+f.unit,MINT,16,true)
	var shown = pack.objects
	if shown.size()>12:
		inspect=clampi(inspect,0,shown.size()-1)
		var details = _row(results)
		_label(details,"对象详情",SOFT)
		var names = _names("objects")
		_pick(details,names,shown[inspect].name,func(s):
			inspect = names.find(s)
			_preview())
		shown = [shown[inspect]]
	for o in shown:
		if not current.state.has(o.name):
			_label(results,"◇ "+o.name+"  ·  当前不存在",SOFT,15,true)
			continue
		var box = _card(results,INNER,9)
		box.add_theme_constant_override("separation",4)
		var head = _row(box)
		_label(head,o.name,FG,17,true)
		_label(head,o.kind if prior.has(o.name) else o.kind+" · 新产生",SOFT,14)
		var triggered=current.get("processes",{}).get(o.get("scope","").trim_prefix("@"),{}).get("触发",{})
		if triggered: _label(box,"地区过程 · "+"、".join(triggered.keys()),MINT,14,true)
		var table = GridContainer.new()
		table.columns = 3
		table.add_theme_constant_override("h_separation",8)
		box.add_child(table)
		for f in pack.fields:
			var now = current.state[o.name].get(f.name,0)
			var delta = now-prior.get(o.name,current.state[o.name]).get(f.name,0)
			var cell = _col(table,1)
			_label(cell,f.name+" "+f.unit,SOFT,13,true)
			var value = _fmt(now)
			if f.name in pack.outputs.values() and not current.state[o.name].has(f.name): value="—"
			if absf(delta)>=0.0005: value += "  "+("+" if delta>0 else "")+_fmt(delta)
			_label(cell,value,MINT if delta>0 else (GOLD if delta<0 else FG),15,true)
	if not frame: return
	_event_list(current)
	_recent_events()


func _event_list(current):
	_label(results,Calendar.label(frame.time)+" · 明细",GOLD,18)
	if not current.events:
		_label(results,"推进后显示实际变化与资源分配。" if not current.tick else "本期没有变化。",SOFT,15,true)
	var details_events=current.events
	if pack.objects and (view_only or trial_mode or (pack.objects.size()>12 and current.events.size()>100)):
		var focus=pack.objects[inspect].name
		details_events=current.events.filter(func(e):return e.op in Graph.OPS or e.from==focus or e.to==focus)
		_label(results,"显示 "+focus+" 参与的变化和全局结构变化。",SOFT,14,true)
	for i in mini(details_events.size(),100):
		var e = details_events[i]
		var origin = "、".join(e.groups)+" / "+e.rule
		if e.has("phase"): origin="阶段 %d · " % e.phase+origin
		if view_only and pack.time_unit=="月": origin="%d 月 · " % e.time["月份"]+origin
		if e.op in Graph.OPS:
			var outcome = e.op+"  "+e.target
			if e.reason: outcome = "未"+outcome+"（"+e.reason+"）"
			_label(results,origin+"  ·  "+outcome,GOLD if e.reason else MINT,15,true)
			continue
		var path = []
		if e.from: path.append(e.from+"."+e.src)
		if e.to: path.append(e.to+"."+e.dst)
		var text = origin+"  ·  "+" → ".join(path)+"  "+e.op+" "+_fmt(e.actual)
		if e.op=="转化": text += "，产出 "+_fmt(e.gain)
		var limited = e.actual<e.requested
		if limited: text += "（申请 "+_fmt(e.requested)+"，按比例分配）"
		_label(results,text,GOLD if limited else FG,15,true)
	if details_events.size()>100: _label(results,"仅展示前 100 项，全部作用均已结算。",SOFT,14,true)


func _recent_events():
	var heading = false
	for i in range(history.size()-1,-1,-1):
		var past = history[i]
		if not past.events: continue
		if not heading:
			_label(results,"此前各期",GOLD,17)
			heading = true
		var names = []
		for e in past.events:
			if e.rule not in names: names.append(e.rule)
		_label(results,Calendar.label(past.time)+"    "+"、".join(names),SOFT,14,true)


func _trend():
	if not trend_box: return
	_clear(trend_box)
	if not frame or not pack.fields or not pack.objects: return
	var fields = _names("fields")
	if trend_field not in fields: trend_field = fields[0]
	var box = _card(trend_box,INNER,9)
	box.add_theme_constant_override("separation",4)
	var bar = _row(box)
	_label(bar,"变化趋势",GOLD,16)
	_pick(bar,fields,trend_field,func(s):
		trend_field = s
		_trend())
	var trend_chart = Trend.new()
	box.add_child(trend_chart)
	trend_chart.display(history+[frame],pack.objects,trend_field)
	var legend = HFlowContainer.new()
	legend.add_theme_constant_override("h_separation",16)
	box.add_child(legend)
	for i in trend_chart.series.size():
		_label(legend,"● "+pack.objects[i].name,Trend.COLORS[i],14)
	if pack.objects.size()>trend_chart.series.size(): _label(legend,"仅显示前 6 个对象",SOFT,14)


# 正式回看和独立试算只投影各自的帧，共用地区选择、指标和变化记录。
func _build_inspection(right):
	var head = _row(right,12)
	_label(head,"查看地区",UI.WHITE,19)
	subject = OptionButton.new()
	_style(subject)
	subject.size_flags_horizontal = EXPAND
	subject.fit_to_longest_item = false
	subject.clip_text = true
	subject.get_popup().max_size.y = 440
	subject.item_selected.connect(_inspect)
	head.add_child(subject)
	var sections = _row(right,0)
	for title in ["概况","全部指标","变化记录"]:
		var button = UI.action(sections,title,_show_page.bind(tabs.size()),0,17)
		button.size_flags_horizontal = EXPAND
		tabs.append(button)


func _draw_projection():
	_clear(chart_area)
	chart_area.get_parent().scroll_vertical = 0
	var view = pack.views[view_index]
	chart = ViewPanel._canvas(self,chart_area,view,history+[frame],true)
	if chart:
		chart.chosen.connect(func(title):
			var i = _names("objects").find(title)
			if i>=0: _inspect(i))
		_pin()


func _inspect(index):
	inspect = index
	_pin()
	_details()


func _pin():
	if chart and pack.objects:
		chart.pinned = pack.objects[inspect].name
		chart.queue_redraw()


func _show_page(index):
	page = index
	_details()


func _details():
	for i in tabs.size(): UI.button(tabs[i],i==page,true)
	_clear(results)
	results.get_parent().scroll_vertical = 0
	if not pack.objects:
		_label(results,"没有可查看的对象。",UI.DIM)
		return
	subject.select(inspect)
	var o = pack.objects[inspect]
	if not frame.state.has(o.name):
		_label(results,"本期没有该对象的记录。",UI.DIM)
		return
	if page==2:
		_records()
		return
	var now = frame.state[o.name]
	var prior = history.back().state.get(o.name,{}) if history else {}
	var common = []
	for role in P.PLANTS+P.BASIN+P.ROLES:
		var key = pack.outputs.get(role,"")
		if now.has(key) or prior.has(key): common.append(key)
	var active = []
	for layer in pack.views[view_index].layers:
		if layer.enabled and layer.mode=="属性" and layer.opacity>0: active.append(layer.value)
	if page==0:
		var node = chart.scene.nodes.get(o.name) if chart else null
		if node and node.notes:
			var reading = _row(results)
			var value = node.notes.back()
			_label(reading,value[0] if node.notes.size()>1 else pack.views[view_index].name,UI.DIM,17,true)
			_label(reading,value[1]+" "+value[2],UI.MINT,26)
			UI.rule(results)
		elif chart and chart.texture:
			_label(results,"该地区在当前图层没有读数。",UI.DIM,15,true)
	var table = GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override("h_separation",12)
	table.add_theme_constant_override("v_separation",10)
	results.add_child(table)
	_cell(table,"指标",UI.DIM,true)
	var monthly = pack.time_unit=="月" and not view_only
	_cell(table,("本月" if monthly else "当年") if history else "初始值",UI.DIM)
	if history: _cell(table,"比上月" if monthly else "比上年",UI.DIM)
	else: table.columns = 2
	var count = 0
	var fields = pack.fields
	if page==0:
		var featured = []
		for role in P.PLANTS+P.BASIN:
			var key = pack.outputs.get(role,"")
			if key: featured.append(key)
		if featured:
			fields = fields.filter(func(f): return f.name in featured)+fields.filter(func(f): return f.name not in featured)
	for f in fields:
		if not now.has(f.name) and not prior.has(f.name): continue
		if page==0 and f.name not in active and (f.name not in common if common else count>=9): continue
		count+=1
		_cell(table,f.name+("  "+f.unit if f.unit else ""),UI.MINT if f.name in active else UI.TEXT,true)
		_cell(table,_fmt(now[f.name]) if now.has(f.name) else "—",UI.WHITE)
		if not history: continue
		if not prior.has(f.name) or not now.has(f.name):
			_cell(table,"—",UI.DIM)
			continue
		var delta = snappedf(now[f.name]-prior[f.name],0.001)
		_cell(table,("+" if delta>0 else "")+_fmt(delta),UI.MINT if delta>0 else (UI.MARGIN_NOTE if delta<0 else UI.DIM))
	if not count: _label(results,"本期没有指标记录。",UI.DIM)
	if page==0:
		var triggers = frame.get("processes",{}).get(o.get("scope","").trim_prefix("@"),{}).get("触发",{})
		if triggers:
			UI.rule(results)
			_label(results,"本期发生的变化",UI.WHITE,17)
			_label(results,"、".join(triggers.keys()),UI.DIM,15,true)


func _records():
	_event_list(frame)
	_recent_events()
	UI.rule(results)
	_label(results,"全图共有 %d 个对象、%d 条关系" % [frame.state.size(),frame.links.size()],UI.DIM,15,true)
	for f in pack.fields:
		if f.mode!="守恒量": continue
		var total = 0.0
		for state in frame.state.values(): total += state.get(f.name,0)
		_label(results,f.name+"合计   "+_fmt(total)+" "+f.unit,UI.TEXT,16,true)


func _cell(table,caption,ink,left=false):
	var cell = _label(table,caption,ink,16,true)
	cell.size_flags_stretch_ratio = 1.9 if left else 1.0
	if not left: cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
