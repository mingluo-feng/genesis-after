extends HBoxContainer
## 类别只负责筛选。草稿的选择顺序独立于搜索结果和滚动位置。
signal editing(active)
signal selection_changed

const Species = preload("res://simulation/species/species_profile.gd")
var host
var menu
var browser
var wide = false
var shortcuts
var filters
var header
var right
var search
var family
var count_label
var library_list
var no_results
var selected_list
var empty_label
var selected_title
var clear_button
var create_button
var rows = {}
var chosen = {}
var composition = {}
var selected = []
var custom = {}
var pool = {}
var normal_style
var active_style
var selected_style
var hover_style
var creator
var trait_name
var trigger
var stat
var amount
var preview
var add_button


func build(editor):
	host = editor.host
	menu = editor.menu
	active_style = host._style("184241db","93e8cf88",9,4)
	selected_style = host._style("0d313bc9","7cbdb64d",10,4)
	hover_style = host._style("93e8cf12","93e8cf70",0,3)
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",38)
	browser = editor._column(self,60)
	header = host._box(browser,false,false,14)
	header.custom_minimum_size.y = 72
	editor._caption(header,"特性库",24)
	count_label = host._label(header,"",17,"text_dim",true)
	create_button = menu.plain_button(header,"＋ 新建特性",_create,19,menu.MINT)
	editor._line(browser)
	editor._gap(browser,14)
	filters = host._box(browser,false,false,16)
	search = editor._field(filters,"搜索名称、条件或效果")
	search.max_length = 0
	search.clear_button_enabled = true
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.size_flags_vertical = SIZE_SHRINK_CENTER
	search.add_theme_font_size_override("font_size",18)
	search.add_theme_stylebox_override("normal",host._style("071e29bf","afcec95c",10,4))
	search.add_theme_stylebox_override("focus",host._style("0b2732","93e8cf",10,4))
	search.text_changed.connect(_filter)
	family = editor._choice(filters,[])
	family.size_flags_horizontal = SIZE_FILL
	family.custom_minimum_size.x = 118
	family.item_selected.connect(_filter)
	shortcuts = host._box(browser,false,false,6)
	editor._gap(browser,14)
	no_results = _hint(browser,"没有匹配的特性，试试其他关键词或类别。")
	library_list = _list(browser)
	_build_creator(editor)
	right = editor._column(self,40)
	var heading = host._box(right)
	heading.custom_minimum_size.y = 72
	selected_title = editor._caption(heading,"已选特性",23)
	selected_title.size_flags_horizontal = SIZE_EXPAND_FILL
	clear_button = menu.plain_button(heading,"清空",_clear,17)
	editor._line(right)
	editor._gap(right,14)
	empty_label = _hint(right,"点击左侧特性即可添加。\n同类可多选，也可以留空。")
	selected_list = _list(right)


func _list(parent):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	parent.add_child(scroll)
	var list = host._box(scroll,true,false,5)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	return list


func _hint(parent,message):
	var label = host._label(parent,message,18,"text_dim")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing",6)
	return label


func open(profile,profiles):
	close_creator()
	if wide:
		normal_style = host._style("00000000","8dbabe38",9,0)
		normal_style.set_border_width_all(0)
		normal_style.border_width_bottom = 1
	else:
		normal_style = host._style("071c28b0","8dbabe21",9,4)
	right.size_flags_stretch_ratio = 29 if wide else 40
	filters.visible = not wide
	shortcuts.visible = wide
	var search_parent = header if wide else filters
	if search.get_parent() != search_parent:
		search.reparent(search_parent)
		search_parent.move_child(search,2 if wide else 0)
	composition = profile.get("组合",{})
	selected = profile.traits.duplicate()
	custom.clear()
	for source in profiles.values():
		custom.merge(source.get("custom_traits",{}))
	pool = Species.available()
	for id in custom:
		pool[id] = Species.custom_skill(custom[id])
	for list in [library_list,selected_list]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
		list.get_parent().scroll_vertical = 0
	rows.clear()
	chosen.clear()
	family.clear()
	family.add_item("全部类别")
	family.add_item("自定义")
	var categories = []
	for id in pool:
		var category = _category(pool[id])
		if category != "自定义" and category not in categories:
			categories.append(category)
			family.add_item(category)
		rows[id] = _row(library_list,id)
	for button in shortcuts.get_children():
		shortcuts.remove_child(button)
		button.queue_free()
	if wide:
		for index in family.item_count:
			var label = family.get_item_text(index) if index else "全部"
			var button = menu.plain_button(shortcuts,label,_select_category.bind(index),17)
			button.size_flags_horizontal = SIZE_EXPAND_FILL
			button.toggle_mode = true
			button.add_theme_stylebox_override("pressed",host._style("1c484b","508d84",3,4))
			button.add_theme_stylebox_override("hover",host._style("1c484b","508d84",3,4))
	search.clear()
	family.select(0)
	_filter()
	_sync()


func _select_category(index):
	family.select(index)
	_filter()


func _category(item):
	match item.family:
		"叙事": return "文风"
		"原稿": return "事件"
		"特殊": return "族群能力"
	return item.family


func _row(list,id):
	var item = pool[id]
	var detail = Species.describe(item)
	var picked = list == selected_list
	var group = composition.get("技能",{}).get(id,"")
	if picked and group:
		var active = composition["特性"][group]
		detail = group+("　·　已启用" if active else "　·　已停用")+"\n"+detail
	var panel = PanelContainer.new()
	list.add_child(panel)
	var inline = wide and not picked
	var layout = host._box(panel,not inline,false,2)
	var line = layout if inline else host._box(layout)
	var title = host._label(line,item.name,20,"text",not inline)
	if inline:
		title.custom_minimum_size.x = 176
		title.clip_text = true
		line.add_theme_constant_override("separation",12)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var tag = host._label(line,"" if picked else _category(item),16,"text_dim")
	var action = host._label(line,"×" if picked else "＋",20)
	action.add_theme_color_override("font_color",menu.MINT)
	var effect = host._label(layout,detail,18 if wide else 16,"text_dim")
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if wide:
		effect.add_theme_color_override("font_color",Color("bed1da"))
	if inline:
		effect.size_flags_horizontal = SIZE_EXPAND_FILL
		layout.move_child(effect,1)
	var button = menu.plain_button(panel,"",_toggle.bind(id))
	button.tooltip_text = ("移除" if picked else "添加")+"「"+item.name+"」\n"+detail
	for state in ["hover","focus","pressed"]:
		button.add_theme_stylebox_override(state,hover_style)
	if picked:
		panel.add_theme_stylebox_override("panel",selected_style)
		title.add_theme_color_override("font_color",menu.MINT)
	return {"panel":panel,"button":button,"tag":tag,"action":action,"title":title,"effect":effect,
		"terms":(item.name+" "+item.family+" "+_category(item)+" "+detail+" "+Species.TRIGGERS.get(item.get("when"),"")).to_lower()}


func show_voices():
	for index in family.item_count:
		if family.get_item_text(index) == "文风":
			family.select(index)
			search.clear()
			_filter()
			return


func _show_tag(row):
	return not wide or family.selected == 0 or row.button.disabled


func _filter(_value=null):
	for button in shortcuts.get_children():
		button.set_pressed_no_signal(button.get_index() == family.selected)
	var terms = search.text.strip_edges().to_lower().split(" ",false)
	var matches = 0
	for id in rows:
		var row = rows[id]
		var show_row = family.selected == 0 or family.text == _category(pool[id])
		for term in terms:
			if term not in row.terms:
				show_row = false
				break
		row.panel.visible = show_row
		row.tag.visible = _show_tag(row)
		if show_row:
			matches += 1
	count_label.text = "%d 项" % matches
	no_results.visible = matches == 0
	library_list.get_parent().scroll_vertical = 0


func _clear():
	selected.clear()
	_sync()


func _toggle(id):
	if id in selected:
		selected.erase(id)
	elif not rows[id].button.disabled:
		selected.append(id)
	_sync()
	if id in chosen:
		await get_tree().process_frame
		if chosen.has(id):
			selected_list.get_parent().ensure_control_visible(chosen[id].panel)


func _sync():
	selection_changed.emit()
	selected_title.text = "已选特性（%d）" % selected.size()
	empty_label.visible = selected.is_empty()
	clear_button.disabled = selected.is_empty()
	for id in chosen.keys():
		if id not in selected:
			var panel = chosen[id].panel
			selected_list.remove_child(panel)
			panel.queue_free()
			chosen.erase(id)
	var items = []
	for id in selected:
		if not chosen.has(id):
			chosen[id] = _row(selected_list,id)
		items.append(pool[id])
	for id in rows:
		var row = rows[id]
		var item = pool[id]
		var active = chosen.has(id)
		var conflict = Species.conflict(item,items) if not active else ""
		if row.get("active") == active and row.get("conflict") == conflict:
			continue
		row.active = active
		row.conflict = conflict
		row.button.disabled = not conflict.is_empty()
		row.tag.visible = _show_tag(row)
		row.tag.text = "与「%s」互斥" % conflict if conflict else _category(item)
		row.tag.add_theme_color_override("font_color",Color("f5bf91") if conflict else Color("a4b7c0"))
		row.action.text = "" if conflict else ("已选" if active else "＋")
		row.title.add_theme_color_override("font_color",menu.MINT if active else menu.WHITE)
		row.button.tooltip_text = row.tag.text if conflict else ("移除" if active else "添加")+"「"+item.name+"」\n"+row.effect.text
		row.panel.add_theme_stylebox_override("panel",active_style if active else normal_style)


func _build_creator(editor):
	creator = editor._column(self,60)
	var header = host._box(creator)
	header.custom_minimum_size.y = 72
	editor._caption(header,"新建特性",24).size_flags_horizontal = SIZE_EXPAND_FILL
	menu.plain_button(header,"返回特性库",close_creator,18)
	editor._line(creator)
	trait_name = editor._entry(creator,"特性名称","最多十二个字",_preview)
	trait_name.max_length = Species.MAX_NAME
	trigger = editor._choice(editor._form_row(creator,"生效条件"),Species.TRIGGERS.values()+Species.TERRAIN.keys())
	stat = editor._choice(editor._form_row(creator,"影响属性"),Species.STATS.values())
	amount = SpinBox.new()
	amount.min_value = -100
	amount.max_value = 100
	amount.custom_minimum_size.x = 140
	amount.get_line_edit().add_theme_font_size_override("font_size",20)
	editor._form_row(creator,"变化量").add_child(amount)
	trigger.item_selected.connect(_preview)
	stat.item_selected.connect(_preview)
	amount.value_changed.connect(_preview)
	editor._gap(creator,22)
	preview = _hint(creator,"")
	preview.add_theme_color_override("font_color",menu.MINT)
	editor._gap(creator,16)
	_hint(creator,"特性随使用它的种族保存，其他种族也可从「自定义」中选用。")
	creator.add_spacer(false)
	add_button = menu.plain_button(creator,"创建并选用",_add,22,menu.MINT)
	creator.hide()


func _create():
	browser.hide()
	creator.show()
	editing.emit(true)
	trait_name.clear()
	trigger.select(0)
	stat.select(0)
	amount.value = -10
	_preview()
	trait_name.grab_focus()


func close_creator():
	creator.hide()
	browser.show()
	editing.emit(false)


func _spec():
	return {"name":trait_name.text.strip_edges(),"trigger":(Species.TRIGGERS.keys()+Species.TERRAIN.values())[trigger.selected],
		"stat":Species.STATS.keys()[stat.selected],"amount":amount.value}


func _preview(_value=null):
	var spec = _spec()
	amount.suffix = "%" if spec.stat.ends_with("_pct") else ""
	var issue = Species.trait_problem(spec)
	if not issue and pool.values().any(func(item): return item.name == spec.name):
		issue = "已有同名特性，请换一个名称。"
	add_button.disabled = not issue.is_empty()
	preview.text = issue if issue else spec.name+"　·　"+Species.describe(Species.custom_skill(spec))


func _add():
	amount.apply()
	_preview()
	if add_button.disabled:
		return
	var spec = _spec()
	var id = Species.trait_key(spec)
	custom[id] = spec
	pool[id] = Species.custom_skill(spec)
	rows[id] = _row(library_list,id)
	library_list.move_child(rows[id].panel,0)
	close_creator()
	search.clear()
	family.select(1)
	_filter()
	_toggle(id)
