extends Window
## 预览在独立的规则副本上识别。开局的副本随地图方案封存，对局中的临时改动不写回世界。
const Rules = preload("res://map/landmark_rules.gd")
const UI = preload("res://game/ui/observer_style.gd")
var chart
var clock
var paused_before
var shown_before
var draft = {}
var index = 0
var picker = OptionButton.new()
var scroll = ScrollContainer.new()
var form = VBoxContainer.new()
var report = Label.new()
var files = FileDialog.new()
var add_button
var copy_button
var delete_button
var up
var down
var dirty = false
var preview_button
var apply_button
var cancel_button
var inputs = {}


func _init():
	visible = false
	transient = true
	exclusive = true
	unresizable = true
	title = "山河命名"
	close_requested.connect(_close.bind(false))


func _row(parent):
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	return row


func _label(parent,text,color=UI.TEXT):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label


func _button(parent,text,action,primary=false):
	var button = UI.action(parent,text,action,0,16)
	button.custom_minimum_size.y = 34
	if primary:
		UI.button(button,true)
		button.add_theme_stylebox_override("normal",UI.surface(Color("154648"),6,7,UI.MINT))
	return button


func _ready():
	for key in ["embedded_border","embedded_unfocused_border"]:
		var frame = get_theme_stylebox(key,"Window").duplicate()
		if frame is StyleBoxFlat:
			frame.bg_color = Color("10323e")
			frame.border_color = Color("42616a")
			frame.set_border_width_all(1)
			frame.set_corner_radius_all(10)
			add_theme_stylebox_override(key,frame)
	add_theme_color_override("title_color",UI.WHITE)
	var panel = UI.sheet(self,15)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page = VBoxContainer.new()
	panel.add_child(page)
	page.add_theme_constant_override("separation",8)
	var row = _row(page)
	UI.picker(picker)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.item_selected.connect(_show_rule)
	row.add_child(picker)
	up = _button(row,"上移",_move.bind(-1))
	down = _button(row,"下移",_move.bind(1))
	up.tooltip_text = "排在前面的规则优先取名和放置标注"
	down.tooltip_text = up.tooltip_text
	add_button = _button(row,"新建",_insert.bind(false))
	copy_button = _button(row,"复制",_insert.bind(true))
	delete_button = _button(row,"删除",_remove)
	UI.rule(page)
	page.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.scroll(scroll.get_v_scroll_bar())
	scroll.add_child(form)
	form.add_theme_constant_override("separation",9)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.rule(page)
	report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report.custom_minimum_size.y = 48
	report.max_lines_visible = 2
	report.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	report.add_theme_font_size_override("font_size",15)
	page.add_child(report)
	row = _row(page)
	_button(row,"恢复内置",_reset)
	_button(row,"导入",_choose.bind(false))
	_button(row,"导出",_choose.bind(true))
	preview_button = _button(row,"预览",_preview)
	cancel_button = _button(row,"取消",_close.bind(false))
	apply_button = _button(row,"应用",_close.bind(true),true)
	for b in row.get_children(): b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.add_filter("*.json","山河命名方案")
	files.file_selected.connect(_file)
	add_child(files)


func open(target,timer=null):
	chart = target
	shown_before = chart.show_landmarks
	clock = timer
	if clock:
		paused_before = clock.paused
		clock.paused = true
	draft = chart.name_recipe.duplicate(true) if chart.name_recipe else Rules.defaults()
	dirty = false
	_show_rule(0)
	_note("应用后随地图方案保存。预览会显示命中数量与名称。" if chart.setup_preview else "仅改变当前地图的标注。导出 JSON 可在其他地图中复用。")
	var view = chart.get_viewport().get_visible_rect().size
	var extent = Vector2i(508,mini(772,int(view.y)-76))
	popup(Rect2i(int(view.x)-extent.x-22,(int(view.y)-extent.y)/2,extent.x,extent.y))


func _note(text,error=false):
	report.text = text
	report.tooltip_text = text
	report.add_theme_color_override("font_color",Color("ffb29d") if error else UI.MINT)


func _edited():
	dirty = true
	_note("草稿已修改。点「预览」查看当前规则的识别结果。")


func _line(row,owner,key,limit,placeholder=""):
	var field = LineEdit.new()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.x = 74
	field.max_length = limit
	field.placeholder_text = placeholder
	field.text = owner[key]
	field.add_theme_stylebox_override("normal",UI.surface(Color("051c26"),7,6))
	field.text_changed.connect(func(s):
		owner[key] = s
		if key=="title": _caption(index)
		_edited())
	row.add_child(field)
	inputs[key] = field
	return field


func _options(row,options,value,changed):
	var box = OptionButton.new()
	UI.picker(box)
	for label in options.values(): box.add_item(label)
	box.select(options.keys().find(value))
	box.item_selected.connect(func(i):
		changed.call(options.keys()[i])
		_edited())
	row.add_child(box)
	return box


func _number(row,owner,key,lo,hi,step=1.):
	var field = SpinBox.new()
	field.min_value = lo
	field.max_value = hi
	field.step = step
	field.value = owner[key]
	field.custom_minimum_size.x = 96
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.get_line_edit().add_theme_stylebox_override("normal",UI.surface(Color("051c26"),6,6))
	field.value_changed.connect(func(n):
		owner[key] = n
		_edited())
	row.add_child(field)
	inputs[key] = field


func _caption(i):
	var r = draft.rules[i]
	picker.set_item_text(i,("%d   " % (i+1))+r.title+("" if r.enabled else "  ·  已关闭"))


func _show_rule(i):
	index = i
	picker.clear()
	for n in draft.rules.size():
		picker.add_item("")
		_caption(n)
	picker.select(i)
	add_button.disabled = draft.rules.size()>=Rules.MAX_RULES
	copy_button.disabled = add_button.disabled
	delete_button.disabled = draft.rules.size()==1
	up.disabled = index==0
	down.disabled = index==draft.rules.size()-1
	scroll.scroll_vertical = 0
	_draw_form()
	if not dirty: _summary(chart.landmarks.features)


func _draw_form():
	inputs.clear()
	for node in form.get_children():
		form.remove_child(node)
		node.queue_free()
	var r = draft.rules[index]
	var row = _row(form)
	_label(row,"规则名")
	_line(row,r,"title",12)
	var check = CheckBox.new()
	UI.check(check)
	check.text = "启用"
	check.button_pressed = r.enabled
	row.add_child(check)
	check.toggled.connect(func(v):
		r.enabled = v
		_caption(index)
		_edited())
	inputs.enabled = check
	row = _row(form)
	_label(row,"识别方式",UI.MARGIN_NOTE)
	inputs.shape = _options(row,Rules.SHAPES,r.shape,func(shape):
		if shape!=r.shape:
			r.shape = shape
			r.sizes = Rules.sizes(shape)
			_draw_form())
	_label(row,"数量上限")
	_number(row,r,"limit",1,24)
	var hints = {"area":"沿八个方向连接相邻陆地，在连片的长轴上排字。",
		"stream":"从河口逆流追踪，遇分支取汇水量较大的一支。",
		"lake":"先识别封闭水面，再在符合条件的离岸最远处标注。",
		"ocean":"外海按余宽与水深排序。跳过首处可为大洋留位。"}
	_label(form,hints[r.shape],UI.DIM)
	var spec = Rules.SIZES[r.shape]
	for i in spec.size():
		if i%2==0: row = _row(form)
		var key = spec.keys()[i]
		_label(row,spec[key][0])
		_number(row,r.sizes,key,spec[key][1],spec[key][2])
	UI.rule(form)
	row = _row(form)
	_label(row,"识别条件  ·  需全部满足",UI.MARGIN_NOTE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inputs.add_test = _button(row,"＋ 条件",func():
		r.conditions.append(Rules.condition())
		_draw_form()
		_edited())
	inputs.add_test.disabled = r.conditions.size()>=Rules.MAX_TESTS
	if not r.conditions: _label(form,"当前仅按空间形态识别。",UI.DIM)
	elif r.conditions.any(func(c):return c.field in ["terrain","tile","attribute"]):
		_label(form,"地貌填森林、山地等，地块名和属性名与编辑器一致。",UI.DIM)
	for i in r.conditions.size(): _condition(r,i)
	UI.rule(form)
	_label(form,"命名格式  ·  用 {甲} 和 {乙} 引用词库",UI.MARGIN_NOTE)
	row = _row(form)
	_label(row,"格式")
	_line(row,r,"pattern",32,"例如  {甲}{乙}之森")
	for pair in [["甲库","first"],["乙库","last"]]:
		row = _row(form)
		_label(row,pair[0])
		_line(row,r,pair[1],128)
	_label(form,"连写按单字取词。多字词用顿号分隔，如「晨雾、落日」。",UI.DIM)


func _condition(r,i):
	var row = _row(form)
	var c = r.conditions[i]
	inputs["field"+str(i)] = _options(row,Rules.FIELDS,c.field,func(field):
		if c.field!=field:
			r.conditions[i] = Rules.condition(field,"=" if field in ["terrain","tile"] else ">=",0)
			_draw_form())
	if c.field in ["terrain","tile","attribute"]:
		_line(row,c,"key",12,"属性名" if c.field=="attribute" else "填写名称")
	if c.field in Rules.BOUNDS:
		var ops = {}
		for op in Rules.OPS: ops[op] = op
		_options(row,ops,c.op,func(op): c.op = op)
		var bounds = Rules.BOUNDS[c.field]
		_number(row,c,"value",bounds[0],bounds[1],.001 if bounds[1]<=40 else 1.)
	_button(row,"移除",func():
		r.conditions.remove_at(i)
		_draw_form()
		_edited())


func _insert(copy):
	var r = draft.rules[index].duplicate(true) if copy else Rules.rule("林地","area","风月泉松",[Rules.condition("rain",">=",.56)])
	var labels = draft.rules.map(func(item): return item.title)
	var base = r.title.left(9)
	var n = 1
	while r.title in labels:
		n += 1
		r.title = base+str(n)
	draft.rules.insert(index+1,r)
	_show_rule(index+1)
	_edited()


func _move(step):
	var item = draft.rules.pop_at(index)
	draft.rules.insert(index+step,item)
	_show_rule(index+step)
	_edited()


func _remove():
	draft.rules.remove_at(index)
	_show_rule(mini(index,draft.rules.size()-1))
	_edited()


func _reset():
	draft = Rules.defaults()
	_show_rule(0)
	_preview()


func _valid():
	var issue = Rules.validate(draft)
	if issue: _note(issue,true)
	return not issue


func _summary(features):
	var rule = draft.rules[index]
	var names = []
	for f in features:
		if f.kind==rule.title: names.append(f.name)
	var text = "「%s」识别到 %d 处" % [rule.title,names.size()] if rule.enabled else "这条规则已关闭"
	if names: text += "  ·  "+"、".join(names.slice(0,5))
	_note(text+"\n靠前的规则优先标注。放大地图可查看更多名称。")


func _preview():
	if not _valid(): return false
	chart.landmarks.build(chart.world,draft,chart.name_fields)
	chart.show_landmarks = true
	dirty = false
	_summary(chart.landmarks.features)
	return true


func _close(apply):
	if apply:
		if not _preview(): return
		chart.name_recipe = {} if draft==Rules.defaults() else draft.duplicate(true)
		chart.naming_changed.emit()
	else:
		chart.rebuild_names()
	chart.show_landmarks = shown_before
	if clock: clock.paused = paused_before
	hide()


func _choose(save):
	if save and not _valid(): return
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	files.title = "导出山河命名" if save else "导入山河命名"
	files.current_dir = ProjectSettings.globalize_path("user://")
	files.current_file = "山河命名.json" if save else ""
	files.popup_centered_clamped(Vector2i(760,500))


func _file(path):
	if path.get_extension().to_lower()!="json":
		_note("请使用 .json 文件",true)
		return
	if files.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
		if not _valid(): return
		var output = FileAccess.open(path,FileAccess.WRITE)
		if not output or not output.store_string(JSON.stringify(draft,"  ")):
			_note("无法保存方案",true)
			return
		_note("已导出  "+path.get_file())
		return
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>65536:
		_note("无法读取文件或文件超过 64 KB",true)
		return
	var parser = JSON.new()
	if parser.parse(file.get_as_text().trim_prefix("\ufeff"))!=OK:
		_note("JSON 第 %d 行有误，已保留当前草稿" % (parser.get_error_line()+1),true)
		return
	var issue = Rules.validate(parser.data)
	if issue:
		_note(issue,true)
		return
	draft = parser.data
	_show_rule(0)
	_preview()


func _unhandled_key_input(event):
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_close(false)
