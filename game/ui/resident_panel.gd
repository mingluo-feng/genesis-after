extends VBoxContainer
## 预览中的建国人口分配，独立于产业滑杆和当前浏览的种族。
const Residents = preload("res://simulation/populations/founding_population.gd")
const Scenarios = Residents.Scenarios
signal inspected(id)
signal removed(id)
signal adjusted(id,weight)
var menu
var title
var bar
var list
var rows = {}
var tints


func build(editor):
	menu = editor.menu
	tints = editor.TINTS
	custom_minimum_size.y = 265
	add_theme_constant_override("separation",6)
	var header = menu.host._box(self)
	header.custom_minimum_size.y = 40
	title = editor._caption(header,"",21)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	menu.host._label(header,"合计 100%",17,"text_dim")
	bar = menu.host._box(self,false,false,2)
	bar.custom_minimum_size.y = 8
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	add_child(scroll)
	list = menu.host._box(scroll,true,true,0)
	hide()


func _build_rows(mix,profiles):
	for parent in [bar,list]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	rows.clear()
	for id in mix:
		var tint = tints[rows.size()%tints.size()]
		var segment = ColorRect.new()
		segment.color = Color(tint)
		segment.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.add_child(segment)
		var row = menu.host._box(list,false,false,10)
		row.custom_minimum_size.y = 49
		var label = menu.plain_button(row,profiles[id].name,inspected.emit.bind(id),18)
		label.icon = menu.Icons.icon("knob",8,tint)
		label.alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.clip_text = true
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.add_theme_constant_override("h_separation",10)
		label.tooltip_text = "查看「%s」的种族概览" % profiles[id].name
		var input = SpinBox.new()
		input.min_value = 1
		input.max_value = 100
		input.step = 0.01
		input.custom_arrow_step = 1
		input.suffix = "%"
		input.editable = mix.size() > 1
		input.custom_minimum_size.x = 124
		input.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_CENTER
		input.get_line_edit().add_theme_font_size_override("font_size",17)
		input.get_line_edit().add_theme_stylebox_override("normal",menu.host._style("10293299","93e8cf33",3,5))
		input.tooltip_text = "直接输入百分比，回车确认。差额优先由末尾的其他种族补足。"
		row.add_child(input)
		input.value_changed.connect(_change.bind(id))
		var count = menu.host._label(row,"",17)
		count.custom_minimum_size.x = 74
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var remove_button = menu.plain_button(row,"移出",removed.emit.bind(id),16,Color("e5b6ac"))
		remove_button.disabled = mix.size() == 1
		remove_button.tooltip_text = "至少保留一个种族" if remove_button.disabled else "移出后，份额交给人数最多的剩余种族"
		rows[id] = {"label":label,"input":input,"count":count,"segment":segment,"remove_button":remove_button}


func _change(value,id):
	adjusted.emit(id,roundi(value*100))


func refresh(mix,profiles,total,selected):
	if rows.keys() != mix.keys():
		_build_rows(mix,profiles)
	title.text = "初始人口　%d 人" % total
	var people = Scenarios._allocate(mix,total,profiles)
	for id in mix:
		var row = rows[id]
		row.label.add_theme_color_override("font_color",menu.MINT if id == selected else menu.WHITE)
		row.input.set_value_no_signal(mix[id]/100.0)
		row.count.text = "%d 人" % people.get(id,0)
		row.segment.size_flags_stretch_ratio = mix[id]
		row.segment.tooltip_text = "%s　%s　%d 人" % [profiles[id].name,Residents.percent(mix[id]),people.get(id,0)]
