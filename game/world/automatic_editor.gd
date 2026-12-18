extends Window
## 高级入口只处理下一局的方案，校验失败保留原文。
signal applied(policy)
const Auto = preload("res://simulation/core/automatic.gd")
var code = CodeEdit.new()
var form = VBoxContainer.new()
var fields = {}
var priorities = []
var toggle
var syncing = false
var message = Label.new()


func _init():
	title = "自动演化偏好"
	visible = false
	transient = true
	exclusive = true
	close_requested.connect(hide)


func _ready():
	var bg = ColorRect.new()
	bg.color = Color("0e222a")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel = VBoxContainer.new()
	bg.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 24
	panel.offset_right = -24
	panel.offset_top = 20
	panel.offset_bottom = -18
	panel.add_theme_constant_override("separation",12)
	var top = HBoxContainer.new()
	panel.add_child(top)
	var lead = Label.new()
	lead.text = "从左到右比较选址条件，跳过的项不参与排序。"
	lead.add_theme_font_size_override("font_size",17)
	top.add_child(lead)
	top.add_spacer(false)
	toggle = _button(top,"编辑源码",_toggle)
	panel.add_child(form)
	form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation",16)
	var order = HBoxContainer.new()
	order.add_theme_constant_override("separation",16)
	form.add_child(order)
	for i in 3:
		var picker = OptionButton.new()
		order.add_child(picker)
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.add_item("跳过")
		for label in Auto.FACTORS.values(): picker.add_item(label)
		priorities.append(picker)
		picker.item_selected.connect(_write)
	for row in [["stress","择地负担门槛",1,100],["migration_pct","每年尝试迁居（%）",0,100],["ore_target","口粮安全时的储矿目标",0,9999]]:
		var bar = HBoxContainer.new()
		form.add_child(bar)
		var label = Label.new()
		label.text = row[1]
		label.custom_minimum_size.x = 285
		label.add_theme_font_size_override("font_size",18)
		bar.add_child(label)
		var number = SpinBox.new()
		number.min_value = row[2]
		number.max_value = row[3]
		number.custom_minimum_size.x = 170
		number.value_changed.connect(_write)
		bar.add_child(number)
		fields[row[0]] = number
	var help = Label.new()
	help.text = "主动迁居和环境评分需要启用环境适应。迁居比例填 0 仍会避荒。储矿目标填 0 时不额外储矿。"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(help)
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.gutters_draw_line_numbers = true
	code.text_changed.connect(func(): message.text = "")
	panel.add_child(code)
	panel.add_child(message)
	var row = HBoxContainer.new()
	panel.add_child(row)
	_button(row,"恢复默认",_load.bind({}))
	_button(row,"检查方案",_parse)
	row.add_spacer(false)
	_button(row,"取消",hide)
	_button(row,"应用到草稿",_apply)


func _button(row,label,fn):
	var b = Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(108,40)
	b.pressed.connect(fn)
	row.add_child(b)
	return b


func edit(policy):
	_load(policy)
	form.show()
	code.hide()
	toggle.text = "编辑源码"
	popup_centered_clamped(Vector2i(800,600),0.94)


func _write(_ignored):
	if syncing: return
	var data = Auto.defaults()
	for key in fields: data[key] = int(fields[key].value)
	data.site = []
	for picker in priorities:
		if picker.selected: data.site.append(Auto.FACTORS.keys()[picker.selected-1])
	code.text = JSON.stringify(data,"  ",false)
	message.text = Auto.problem(data)


func _toggle():
	if code.visible:
		var data = _parse()
		if not data: return
		_load(data)
	form.visible = code.visible
	code.visible = not form.visible
	toggle.text = "编辑源码" if form.visible else "返回表单"


func _load(policy):
	syncing = true
	var data = policy if policy else Auto.defaults()
	for key in fields: fields[key].value = data[key]
	for i in priorities.size():
		priorities[i].select(1+Auto.FACTORS.keys().find(data.site[i]) if i<data.site.size() else 0)
	syncing = false
	code.text = JSON.stringify(data,"  ",false)
	code.clear_undo_history()
	message.text = ""


func _parse():
	var parser = JSON.new()
	var result = parser.parse(code.text)
	var error = Auto.problem(parser.data) if result==OK else "第 %d 行 · %s" % [parser.get_error_line(),parser.get_error_message()]
	message.text = error if error else "方案检查通过"
	message.modulate = Color("ffb19b" if error else "83e5ca")
	return {} if error else parser.data


func _apply():
	var data = _parse()
	if not data: return
	applied.emit({} if data==JSON.parse_string(JSON.stringify(Auto.defaults())) else data)
	hide()


func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		hide()
