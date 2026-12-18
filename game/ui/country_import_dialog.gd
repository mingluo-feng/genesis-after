extends ConfirmationDialog
const Transfer = preload("res://game/world/country_import.gd")
const UI = preload("observer_style.gd")
var review
var summary
var result


static func request(parent,plan,items,accept):
	var model = Transfer.new(plan,items)
	if not model.rows:
		accept.call(items)
		return
	var dialog = new()
	parent.add_child(dialog)
	dialog.review = model
	dialog.build()
	dialog.confirmed.connect(func(): accept.call(dialog.result.items))
	dialog.visibility_changed.connect(func():
		if not dialog.visible: dialog.queue_free())
	dialog.popup_centered_clamped(Vector2i(676,mini(620,302+model.rows.size()*50)),.92)


func label(parent,text,color,size):
	var l = Label.new()
	l.text = text
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",size)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size.x = 320
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 2
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(l)
	return l


func build():
	title = "核对国家设定"
	UI.dialog(self,20)
	ok_button_text = "按预览加入"
	cancel_button_text = "取消"
	var body = VBoxContainer.new()
	body.custom_minimum_size.x = 554
	body.add_theme_constant_override("separation",10)
	add_child(body)
	label(body,"请为来源国家选择本世界的对应项。原作品会保留。",UI.TEXT,17).size.x = 554
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",6)
	scroll.add_child(rows)
	for row in review.rows:
		var h = HBoxContainer.new()
		rows.add_child(h)
		var source = label(h,row.name+"　·　"+row.reason,UI.WHITE,17)
		source.tooltip_text = row.name+" · "+row.id
		source.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var pick = OptionButton.new()
		h.add_child(pick)
		UI.picker(pick)
		pick.custom_minimum_size = Vector2(252,42)
		pick.fit_to_longest_item = false
		pick.add_theme_font_size_override("font_size",17)
		for key in row.options: pick.add_item(row.options[key])
		pick.select(row.options.keys().find(row.choice))
		pick.item_selected.connect(_select.bind(row))
	UI.rule(body)
	label(body,"导入预览",UI.MINT,17)
	summary = RichTextLabel.new()
	summary.custom_minimum_size.y = 106
	summary.add_theme_font_size_override("normal_font_size",16)
	body.add_child(summary)
	_refresh()


func _select(index,row):
	row.choice = row.options.keys()[index]
	_refresh()


func _refresh():
	result = review.resolve()
	get_ok_button().disabled = result.has("error")
	summary.text = result.get("error",result.get("summary",""))
	summary.scroll_to_line(0)
