extends ConfirmationDialog
## 只编辑副本。国家依编号取偏好，编辑名称和显示顺序不改变引用。
const Model = preload("res://simulation/economy/production.gd")
const UI = preload("res://game/ui/observer_style.gd")
var resources = Model.RESOURCES.duplicate()
var panel
var draft
var selected
var list = ItemList.new()
var title_field = LineEdit.new()
var method = OptionButton.new()
var hint
var outputs
var notice
var preview
var add_button
var remove_button
var duplicate_button


func build(settings):
	panel = settings
	title = "世界产业"
	ok_button_text = "应用到世界"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	UI.dialog(self,22)
	UI.button(get_cancel_button())
	var host = panel.host
	var col = host._box(self,true,true,12)
	var body = host._box(col,false,true,22)
	var left = host._box(body,true,false,10)
	left.custom_minimum_size.x = 219
	var tools = host._box(left,false,false,6)
	add_button = UI.action(tools,"新增",_add.bind(false),68,17)
	duplicate_button = UI.action(tools,"复制",_add.bind(true),68,17)
	remove_button = UI.action(tools,"移除",_remove,68,17)
	left.add_child(list)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_font_size_override("font_size",18)
	list.add_theme_constant_override("v_separation",13)
	UI.index_list(list)
	list.item_selected.connect(_select)
	var nav = host._box(left)
	UI.action(nav,"上移",_move.bind(-1),93,16)
	UI.action(nav,"下移",_move.bind(1),93,16)
	var right = host._box(body,true,true,10)
	right.custom_minimum_size.x = 493
	var head = host._box(right)
	host._label(head,"产业名称",17)
	head.add_child(title_field)
	title_field.max_length = 12
	title_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_field.add_theme_font_size_override("font_size",19)
	title_field.text_changed.connect(_rename)
	head.add_child(method)
	for label in Model.WORK.values(): method.add_item(label)
	UI.picker(method)
	method.item_selected.connect(_method)
	hint = host._label(right,"",16,"text_dim")
	hint.clip_text = true
	hint.custom_minimum_size.y = 49
	UI.rule(right)
	var bar = host._box(right)
	host._label(bar,"定额产出　·　每百人每年",18,"text",true)
	UI.action(bar,"＋ 添加产物",_append,118,16)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.scroll(scroll.get_v_scroll_bar())
	right.add_child(scroll)
	outputs = host._box(scroll,true,true,8)
	var note = host._label(right,"粮食和物料按地区取整，粮食受仓储限制。自定义产物计入国家库存。",15,"text_dim")
	note.clip_text = true
	UI.rule(col)
	preview = host._label(col,"",16,"text",true)
	preview.add_theme_color_override("font_color",UI.MINT)
	notice = host._label(col,"",16,"text_dim",true)
	confirmed.connect(apply)


func edit():
	if panel.entry=="play": return
	resources = Model.RESOURCES.duplicate()
	for id in panel.basis_pack.stores:
		if id not in panel.Simulation.WorldBasis.STORES: resources.append(panel.basis_pack.stores[id].name)
	draft = panel.production.duplicate(true)
	_select(0)
	popup_centered(Vector2i(855,558))


func _select(i):
	selected = i
	list.clear()
	for r in draft.rows: list.add_item(r.name)
	list.select(i)
	list.ensure_current_is_visible()
	var r = draft.rows[i]
	title_field.text = r.name
	method.select(Model.WORK.keys().find(r.work))
	add_button.disabled = draft.rows.size()>=Model.LIMIT
	duplicate_button.disabled = add_button.disabled
	remove_button.disabled = draft.rows.size()==1
	for child in outputs.get_children():
		outputs.remove_child(child)
		child.queue_free()
	for k in r.outputs: _output(k,r.outputs[k])
	_refresh()


func _rename(s):
	draft.rows[selected].name = s.strip_edges()
	list.set_item_text(selected,s)
	_refresh()


func _method(i):
	draft.rows[selected].work = Model.WORK.keys()[i]
	_refresh()


func _add(copy):
	var row = draft.rows[selected].duplicate(true) if copy else {"work":"direct","outputs":{"粮食":100}}
	row.id = "p_"+Crypto.new().generate_random_bytes(8).hex_encode()
	var name_list = draft.rows.map(func(r):return r.name)
	var n = 1
	while "新产业%d"%n in name_list: n+=1
	row.name = "新产业%d"%n
	draft.rows.append(row)
	_select(draft.rows.size()-1)
	title_field.grab_focus()
	title_field.select_all()


func _remove():
	if draft.rows.size()<2: return
	draft.rows.remove_at(selected)
	_select(mini(selected,draft.rows.size()-1))


func _move(step):
	var i = selected+step
	if i<0 or i>=draft.rows.size(): return
	draft.rows.insert(i,draft.rows.pop_at(selected))
	_select(i)


func _append():
	if outputs.get_child_count()>=12: return
	var existing = draft.rows[selected].outputs
	var choices = resources.filter(func(k):return not existing.has(k))
	_output(choices.front() if choices else "",100)
	_refresh()


func _output(k,n):
	var row = panel.host._box(outputs,false,false,8)
	var pick = OptionButton.new()
	row.add_child(pick)
	for label in resources+["自定义"]: pick.add_item(label)
	UI.picker(pick)
	pick.select(resources.find(k) if k in resources else resources.size())
	var field = LineEdit.new()
	field.max_length = 12
	field.placeholder_text = "产物名"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	field.text = k if k not in resources else "每百人年产量"
	field.editable = k not in resources
	var amount = SpinBox.new()
	row.add_child(amount)
	amount.min_value = 1
	amount.max_value = 10000
	amount.value = n
	amount.custom_minimum_size.x = 116
	pick.item_selected.connect(func(i):
		field.editable = i==resources.size()
		field.text = "" if field.editable else "每百人年产量"
		if field.editable: field.grab_focus()
		_refresh())
	field.text_changed.connect(_refresh)
	amount.value_changed.connect(_refresh)
	UI.action(row,"移除",func():
		outputs.remove_child(row)
		row.queue_free()
		_refresh(),56,16)


func _refresh(_value=null):
	var r = draft.rows[selected]
	var data = {}
	var repeated = false
	for row in outputs.get_children():
		var picker = row.get_child(0)
		var key = row.get_child(1).text.strip_edges() if picker.selected==resources.size() else resources[picker.selected]
		if data.has(key): repeated = true
		data[key] = int(row.get_child(2).value)
	r.outputs = data
	hint.text = {"field":"居民依地力和农具收粮，在适宜地形放牧。","mine":"按地块矿藏采矿，其余人手按当地资源制材。","lab":"按矿产储备和当地研究效率推进研究。","direct":"直接按投入人数生产下列产物。"}[r.work]
	if r.work!="direct": hint.text += "\n可为同一批人手追加定额产物。"
	preview.text = "每百人　"+Model.recipe(r)
	preview.tooltip_text = preview.text
	var issue = "同一产业的产物不能重名" if repeated else Model.problem(draft)
	notice.text = issue if issue else "国家按产业编号保留偏好。新增项初始为零，原有偏好全部移除时均分。"
	notice.add_theme_color_override("font_color",Color("ffa58b") if issue else UI.DIM)
	get_ok_button().disabled = not issue.is_empty()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE if repeated else Control.MOUSE_FILTER_STOP
	for button in [add_button,duplicate_button]: button.disabled = repeated or draft.rows.size()>=Model.LIMIT


func apply():
	_refresh()
	if get_ok_button().disabled: return
	var ids = draft.rows.map(func(row):return row.id)
	for id in panel.basis_pack.weights.keys():
		if id not in ids: panel.basis_pack.weights.erase(id)
	panel.set_production(draft)
	panel._refresh()
	hide()
