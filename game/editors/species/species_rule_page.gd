extends HBoxContainer
## 需求和响应共用目录，只有需求会申请库存。每次打开草稿时重新匹配来源。
const UI = preload("res://game/ui/observer_style.gd")
const Menu = preload("res://game/ui/menu_style.gd")
const Responses = preload("res://simulation/tiles/habitat/responses.gd")
signal edited
signal edit_attributes
signal edit_tiles
var attributes = {}
var attribute_button
var reactions = false
var catalog
var search = LineEdit.new()
var reserve = Button.new()
var choices = {}
var source_tabs = []
var source_terms = ["",""]
var own_choices = {}
var own_library
var own_source = false
var rows = []
var library
var list
var empty
var heading
var hint
var adding
const RULE_HINT = "从左侧选属性新建规律。点「添加条件」可组合多个条件，全部满足才触发。"


func build(is_response):
	reactions = is_response
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",34)
	var left = _column(self,10)
	left.size_flags_stretch_ratio = 34
	if reactions:
		var tabs = HBoxContainer.new()
		left.add_child(tabs)
		for title in ["地块属性","自身属性"]:
			var tab = Menu.plain_button(tabs,title,_source.bind(source_tabs.size()),20)
			tab.size_flags_horizontal = SIZE_EXPAND_FILL
			source_tabs.append(tab)
	else:
		_label(left,"地块属性库",23)
	search.placeholder_text = "搜索本世界的属性或地块"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 46
	search.add_theme_font_size_override("font_size",18)
	search.add_theme_stylebox_override("normal",UI.surface(Color("081c27"),9,5))
	search.text_changed.connect(_filter)
	left.add_child(search)
	library = _scroll(left)
	if reactions:
		own_library = _scroll(left)
		own_library.add_theme_constant_override("separation",7)
		own_library.get_parent().hide()
	reserve.pressed.connect(_reserve)
	reserve.add_theme_font_size_override("font_size",17)
	UI.button(reserve,true)
	left.add_child(reserve)
	var right = _column(self,14)
	right.size_flags_stretch_ratio = 66
	var top = HBoxContainer.new()
	right.add_child(top)
	heading = _label(top,"",23)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	if reactions:
		attribute_button = UI.action(top,"管理种族属性",edit_attributes.emit,140,18)
		attribute_button.focus_mode = FOCUS_ALL
		UI.button(attribute_button,true)
	hint = _label(right,RULE_HINT if reactions else "低于最低值会增加环境负担。年耗按每百人折算，填 0 不消耗。只读属性仅可设最低值。",17,UI.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if reactions:
		visibility_changed.connect(func():
			if not is_visible_in_tree(): _pick_condition(null))
	UI.rule(right)
	empty = _label(right,"从左侧选择地块或自身属性作为触发条件。\n再选择要改变的种族属性，填写变化量。" if reactions else "从左侧选择需要的地块属性。\n不需要额外资源的种族可以留空。",20,UI.DIM)
	empty.add_theme_constant_override("line_spacing",10)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.size_flags_vertical = SIZE_EXPAND_FILL
	list = _scroll(right)


func _column(parent,gap):
	var col = VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",gap)
	parent.add_child(col)
	return col


func _scroll(parent):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	UI.scroll(scroll.get_v_scroll_bar())
	parent.add_child(scroll)
	return _column(scroll,10)


func _label(parent,text,px,tint=UI.WHITE):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label


func _clear(parent):
	for node in parent.get_children():
		parent.remove_child(node)
		node.queue_free()
	parent.get_parent().scroll_vertical = 0


func load_fields(source,profile):
	if reactions: _pick_condition(null)
	_clear(list)
	rows.clear()
	search.clear()
	refresh_catalog(source)
	if reactions:
		attributes = profile.get("attributes",{}).duplicate(true)
		_rebuild_own()
		source_terms = ["",""]
		_source(0)
		for rule in profile.get("responses",[]): _add(Responses.conditions(rule)[0].field,rule,false)
	else:
		for key in profile.get("minimums",{}).merged(profile.get("consumption",{})):
			_add(key,profile,false)
	_sync()
	_filter()


func refresh_catalog(source):
	catalog = source
	_clear(library)
	choices.clear()
	if not own_source: search.placeholder_text = "搜索本世界的属性或地块"
	for key in catalog.entries:
		var item = catalog.entries[key]
		var button = UI.action(library,key,_add.bind(key),0,19)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.custom_minimum_size.y = 44
		button.focus_mode = FOCUS_ALL
		button.tooltip_text = "、".join(item.sources)
		var origin = _label(library,item.sources[0]+(" 等 %d 处" % item.sources.size() if item.sources.size()>1 else "")+("　只读" if not item.stock else ""),15,UI.DIM)
		origin.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		origin.clip_text = true
		UI.rule(library)
		choices[key] = {"button":button,"origin":origin,"line":library.get_child(-1)}
	for row in rows:
		if reactions:
			for c in row.conditions: _mark_condition(c)
		else: _mark_need(row)
	_sync()
	_filter()




func _source(index):
	source_terms[int(own_source)] = search.text
	own_source = index==1
	Menu.select_tab(source_tabs,[library.get_parent(),own_library.get_parent()],index)
	search.placeholder_text = "搜索本族属性" if own_source else "搜索本世界的属性或地块"
	search.text = source_terms[index]
	_filter()


func _rebuild_own():
	_clear(own_library)
	own_choices.clear()
	for key in Responses.targets(attributes):
		var spec = attributes.get(key,Responses.BUILTINS.get(key))
		var name = spec.name if spec.name else "未命名属性"
		var button = UI.action(own_library,"＋　"+name,_add.bind(key,{"source":"species"}),0,19)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.custom_minimum_size.y = 44
		button.focus_mode = FOCUS_ALL
		button.disabled = not spec.name
		var detail = "内置 · "+spec.get("reading","")
		if attributes.has(key):
			detail = "初值 %d　·　%s" % [spec.initial,"逐年累积" if spec.carry else "每年重算"]
		var origin = _label(own_library,detail,15,UI.DIM)
		origin.clip_text = true
		UI.rule(own_library)
		own_choices[key] = {"button":button,"origin":origin,"line":own_library.get_child(-1)}


func _filter(_text=""):
	var term = search.text.strip_edges().to_lower()
	var options = own_choices if own_source else choices
	for key in options:
		var item = options[key]
		var name = item.button.text if own_source else key
		var found = term.is_empty() or term in name.to_lower() or term in item.button.tooltip_text.to_lower()
		item.button.visible = found
		item.origin.visible = found
		item.line.visible = found
	if own_source:
		own_library.get_parent().scroll_vertical = 0
		reserve.hide()
		return
	library.get_parent().scroll_vertical = 0
	reserve.show()
	reserve.text = "编辑本世界基础地块"


func _reserve():
	edit_tiles.emit()


func _number(parent,lo,hi,value,step=1):
	var spin = SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.value = value
	spin.update_on_text_changed = true
	spin.value_changed.connect(func(_value): edited.emit())
	spin.custom_minimum_size = Vector2(110,40)
	spin.size_flags_horizontal = SIZE_EXPAND_FILL
	spin.get_line_edit().add_theme_font_size_override("font_size",18)
	parent.add_child(spin)
	return spin


func _select(parent,options,current):
	var choice = OptionButton.new()
	_fill_choice(choice,options,current)
	choice.item_selected.connect(func(_index): edited.emit())
	UI.picker(choice)
	choice.add_theme_font_size_override("font_size",17)
	parent.add_child(choice)
	return choice


func _fill_choice(choice,options,current):
	choice.clear()
	for key in options:
		choice.add_item(options[key] if options[key] else "未命名属性")
		choice.set_item_metadata(choice.item_count-1,key)
	choice.select(options.keys().find(current))


func update_targets(definitions):
	attributes = definitions
	_rebuild_own()
	if own_source: _filter()
	var options = Responses.targets(attributes)
	for row in rows:
		for c in row.conditions:
			if c.own: c.label.text = "自身 · "+options.get(c.key,"未选择属性")
		_fill_choice(row.effect,options,row.effect.get_selected_metadata())
		_preview(0,row)


func _pick_condition(row):
	if adding:
		adding.add_condition.text = "＋ 添加条件"
		adding.title.text = _title(adding)
	adding = row
	if adding:
		adding.add_condition.text = "取消选择"
		adding.title.text = "请从左侧选择属性"
		hint.text = "正在添加条件。请在左侧选择一个地块属性或自身属性，加入当前规律。"
		hint.add_theme_color_override("font_color",UI.MINT)
	else:
		hint.text = RULE_HINT
		hint.add_theme_color_override("font_color",UI.DIM)


func _title(row):
	var label = "同时满足 %d 个条件" % row.conditions.size() if row.conditions.size()>1 else "触发条件"
	return label+"　·　"+row.origin if row.has("origin") else label


func _condition(row,key,values):
	var own = Responses.is_species(values)
	var line = HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	row.inputs.add_child(line)
	var name = "自身 · "+Responses.targets(attributes)[key] if own else "地块 · "+key
	var label = _label(line,name,19,UI.MINT)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = 1.65
	label.clip_text = true
	var c = {"key":key,"own":own,"label":label,"line":line}
	_mark_condition(c)
	c.sign = _select(line,Responses.SIGNS,values.get("sign",">=" if own else "<"))
	c.threshold = _number(line,-Responses.BOUND,Responses.BOUND,values.get("threshold",1))
	c.remove = UI.action(line,"移除条件",_remove_condition.bind(row,c),92,16)
	c.remove.focus_mode = FOCUS_ALL
	c.sign.item_selected.connect(_preview.bind(row))
	c.threshold.value_changed.connect(_preview.bind(row))
	row.conditions.append(c)


func _mark_condition(c):
	if c.own: return
	var missing = not catalog.entries.has(c.key)
	c.label.tooltip_text = "本世界缺少此属性" if missing else ""
	c.label.add_theme_color_override("font_color",Color("ffb19b") if missing else UI.MINT)


func _remove_condition(row,c):
	_pick_condition(null)
	row.conditions.erase(c)
	row.inputs.remove_child(c.line)
	c.line.queue_free()
	_conditions_updated(row)
	edited.emit()


func _conditions_updated(row):
	row.title.text = _title(row)
	for c in row.conditions: c.remove.visible = row.conditions.size()>1
	_preview(0,row)


func _response(row,col,head,key,values):
	row.conditions = []
	row.title = _label(head,"触发条件",19)
	row.title.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_condition = UI.action(head,"＋ 添加条件",func():
		_pick_condition(null if adding and adding.card==row.card else row),120,17)
	row.add_condition.focus_mode = FOCUS_ALL
	UI.button(row.add_condition,true)
	row.inputs = _column(col,6)
	for c in Responses.conditions(values): _condition(row,c.get("field",key),c)
	UI.rule(col)
	var line = HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	col.add_child(line)
	_label(line,"影响属性",17,UI.DIM)
	var options = Responses.targets(attributes)
	var first = options.keys().front()
	var own = row.conditions[0].own
	if own and first==key: first = options.keys()[1]
	row.effect = _select(line,options,values.get("effect",first))
	row.effect.custom_minimum_size.x = 175
	row.effect.size_flags_horizontal = SIZE_EXPAND_FILL
	row.effect.fit_to_longest_item = false
	row.effect.clip_text = true
	row.effect.get_popup().max_size.y = 360
	_label(line,"变化量",17,UI.DIM)
	var target = attributes.get(row.effect.get_selected_metadata(),{})
	var default_amount = 10 if own or (target and target.initial==target.min) else -10
	row.amount = _number(line,-Responses.BOUND,Responses.BOUND,values.get("amount",default_amount))
	row.note = _label(col,"",16,UI.DIM)
	row.note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.effect.item_selected.connect(_preview.bind(row))
	row.amount.value_changed.connect(_preview.bind(row))
	_conditions_updated(row)


func _add(key,values={},focus=true):
	if reactions and adding and focus:
		var active = adding
		_pick_condition(null)
		_condition(active,key,values)
		_conditions_updated(active)
		edited.emit()
		_reveal(active.conditions.back().line)
		return
	if not reactions and rows.any(func(r):return r.key==key): return
	var card = UI.sheet(list,14,Color("10303e"))
	var col = _column(card,8)
	var head = HBoxContainer.new()
	col.add_child(head)
	var row = {"card":card}
	if reactions:
		_response(row,col,head,key,values)
	else:
		row.key = key
		_label(head,key,21,UI.MINT).size_flags_horizontal = SIZE_EXPAND_FILL
		row.state = _label(head,"",16,UI.MARGIN_NOTE)
		var line = HBoxContainer.new()
		line.add_theme_constant_override("separation",12)
		col.add_child(line)
		for spec in [["limit","最低值","minimums",0],["consumption","每百人年耗","consumption",0],["absorption","吸收能力","absorption",1]]:
			var field = _column(line,6)
			_label(field,spec[1],16,UI.DIM)
			row[spec[0]] = _number(field,0,1000000,values.get(spec[2],{}).get(key,spec[3]),0.001 if spec[0]=="absorption" else 1)
		_mark_need(row)
		row.absorption.editable = row.consumption.value>0
		row.absorption.tooltip_text = "按吸收能力分配时，权重为人数 × 能力。默认 1，填 0 无法吸收。"
		row.consumption.value_changed.connect(func(n): row.absorption.editable = n>0)
	var remove = UI.action(head,"移除规律" if reactions else "移除",_remove.bind(card),60,16)
	remove.focus_mode = FOCUS_ALL
	rows.append(row)
	if focus:
		_sync()
		edited.emit()
		_reveal(card)


func _mark_need(row):
	var known = catalog.entries.get(row.key,{})
	row.state.text = "" if known.get("stock",true) else "只读"
	if not known: row.state.text = "本世界缺少来源"
	row.state.visible = not row.state.text.is_empty()
	row.consumption.editable = known.get("stock",false) or row.consumption.value>0


func _reveal(control):
	await get_tree().process_frame
	if is_instance_valid(control) and control.is_inside_tree():
		list.get_parent().ensure_control_visible(control)


func _remove(card):
	if reactions: _pick_condition(null)
	rows = rows.filter(func(r):return r.card!=card)
	list.remove_child(card)
	card.queue_free()
	_sync()
	edited.emit()


func _sync():
	heading.text = ("响应规律" if reactions else "生存需求")+"　%d 项" % rows.size()
	empty.visible = rows.is_empty()
	list.get_parent().visible = not empty.visible
	for key in choices:
		var used = not reactions and rows.any(func(r):return r.key==key)
		choices[key].button.disabled = used
		choices[key].button.text = ("已选　" if used else "＋　")+key


func _rule(row):
	var items = []
	for c in row.conditions:
		var item = {"field":c.key,"sign":c.sign.get_selected_metadata(),"threshold":c.threshold.value}
		if c.own: item.source = "species"
		items.append(item)
	var rule = {"conditions":items} if items.size()>1 else items[0]
	rule.effect = row.effect.get_selected_metadata()
	rule.amount = row.amount.value
	return rule


func _preview(_value,row):
	var rule = _rule(row)
	var issue = Responses.problem([rule],attributes)
	row.note.text = issue if issue else Responses.describe(rule,attributes)
	row.note.add_theme_color_override("font_color",Color("ffb19b") if issue else UI.DIM)


func problem():
	if reactions: return Responses.problem(rows.map(_rule),attributes)
	for row in rows:
		if not row.limit.value and not row.consumption.value:
			return row.key+" 的最低值和每百人年耗至少一项须大于 0"
	return ""


func write_to(profile):
	for row in rows:
		if reactions:
			profile.get_or_add("responses",[]).append(_rule(row))
		else:
			if row.limit.value: profile.get_or_add("minimums",{})[row.key] = row.limit.value
			if row.consumption.value:
				profile.get_or_add("consumption",{})[row.key] = row.consumption.value
				if row.absorption.value!=1: profile.get_or_add("absorption",{})[row.key] = row.absorption.value
