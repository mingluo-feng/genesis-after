extends VBoxContainer
## 编辑时用本族内部编号跟踪引用。名称、取值和结转方式都属于草稿。
signal edited
const UI = preload("res://game/ui/observer_style.gd")
const Rules = preload("res://simulation/tiles/habitat/responses.gd")
var reactions
var add_button
var rows = {}
var list = VBoxContainer.new()
var empty
var warning


func build(page):
	reactions = page
	add_theme_constant_override("separation",14)
	var head = HBoxContainer.new()
	add_child(head)
	_label(head,"种族属性",23,UI.WHITE).size_flags_horizontal = SIZE_EXPAND_FILL
	add_button = UI.action(head,"＋ 新增属性",_add,138,19)
	add_button.focus_mode = FOCUS_ALL
	UI.button(add_button,true)
	_label(self,"属性可作为响应条件或变化目标。每年重算从初值开始，逐年累积沿用本地该族上年的结果。",17)
	UI.rule(self)
	empty = _label(self,"还没有自定义属性\n例如，新增「灵力」，再让它随当地的灵气变化。",20)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.size_flags_vertical = SIZE_EXPAND_FILL
	empty.add_theme_constant_override("line_spacing",10)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.scroll(scroll.get_v_scroll_bar())
	add_child(scroll)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",12)
	scroll.add_child(list)
	warning = _label(self,"",17,Color("ffb19b"))
	UI.rule(self)
	_label(self,"内置属性　　"+"　·　".join(Rules.targets({}).values())+"　　由模拟计算，可在响应规律中调整。",17)
	visibility_changed.connect(func():
		if is_visible_in_tree(): _sync())


func _label(parent,text,px,tint=UI.DIM):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label


func _column(parent,title,weight):
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation",7)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = weight
	parent.add_child(col)
	_label(col,title,16)
	return col


func load_fields(data):
	for card in list.get_children():
		list.remove_child(card)
		card.queue_free()
	rows.clear()
	for id in data: _row(id,data[id])
	list.get_parent().scroll_vertical = 0
	_sync()


func _add():
	var n = 1
	while rows.has("attr_"+str(n)): n+=1
	var id = "attr_"+str(n)
	_row(id,{"name":"","initial":0,"min":0,"max":100,"carry":true})
	_changed()
	rows[id].title.grab_focus()
	# 新卡片的实际高度要等容器布局完成后才能取得。
	await get_tree().process_frame
	if rows.has(id): list.get_parent().ensure_control_visible(rows[id].card)


func _row(id,spec):
	var card = UI.sheet(list,16,Color("10303e"))
	var line = HBoxContainer.new()
	line.add_theme_constant_override("separation",18)
	card.add_child(line)
	var title = LineEdit.new()
	title.max_length = 12
	title.text = spec.name
	title.placeholder_text = "输入属性名称"
	title.custom_minimum_size.y = 44
	title.add_theme_font_size_override("font_size",19)
	_column(line,"名称",2).add_child(title)
	title.text_changed.connect(_changed)
	var row = {"card":card,"title":title}
	for key in ["initial","min","max"]:
		var field = SpinBox.new()
		field.min_value = -Rules.BOUND
		field.max_value = Rules.BOUND
		field.value = spec[key]
		field.update_on_text_changed = true
		field.custom_minimum_size = Vector2(116,44)
		field.get_line_edit().add_theme_font_size_override("font_size",18)
		_column(line,{"initial":"初值","min":"下限","max":"上限"}[key],1).add_child(field)
		field.value_changed.connect(_changed)
		row[key] = field
	var mode = OptionButton.new()
	mode.add_item("每年重算")
	mode.add_item("逐年累积")
	mode.select(int(spec.carry))
	mode.custom_minimum_size.y = 44
	mode.add_theme_font_size_override("font_size",18)
	UI.picker(mode)
	_column(line,"年度变化",1.25).add_child(mode)
	mode.item_selected.connect(_changed)
	row.mode = mode
	var remove = UI.action(line,"移除",_remove.bind(id),58,17)
	remove.size_flags_vertical = Control.SIZE_SHRINK_END
	remove.focus_mode = FOCUS_ALL
	row.remove = remove
	rows[id] = row


func _remove(id):
	for rule in reactions.rows:
		if rule.conditions.any(func(c):return c.own and c.key==id):
			warning.text = "「%s」仍在使用中，请先移除引用它的触发条件或规律。" % rows[id].title.text
			return
		if rule.effect.get_selected_metadata()==id:
			warning.text = "「%s」仍在使用中，请先更换响应目标或移除该条规律。" % rows[id].title.text
			return
	var card = rows[id].card
	rows.erase(id)
	list.remove_child(card)
	card.queue_free()
	_changed()


func _sync():
	empty.visible = rows.is_empty()
	list.get_parent().visible = not empty.visible
	warning.text = Rules.attribute_problem(draft())


func _changed(_value=null):
	_sync()
	edited.emit()


func draft():
	var attributes = {}
	for id in rows:
		var row = rows[id]
		attributes[id] = {"name":row.title.text.strip_edges(),"initial":row.initial.value,
			"min":row.min.value,"max":row.max.value,"carry":row.mode.selected==1}
	return attributes
