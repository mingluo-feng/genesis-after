extends ConfirmationDialog
## 每项需求指定一个实际来源，确认后才写入世界草稿。
signal applied(links,allocation)
const Allocation = preload("res://simulation/tiles/habitat/resource_allocation.gd")
const UI = preload("res://game/ui/observer_style.gd")
const Links = preload("res://simulation/tiles/habitat/resource_links.gd")
const Responses = preload("res://simulation/tiles/habitat/responses.gd")
var rows = {}
var list = VBoxContainer.new()
var scroll = ScrollContainer.new()
var message
var sources = []
var selectors = {}
var formula_rows = {}
var expressions = {}
var allocation = {}
var consumers = []
var distribution = VBoxContainer.new()
var stocks = []


func _ready():
	title = "属性关联与分配"
	dialog_hide_on_ok = false
	ok_button_text = "应用到草稿"
	cancel_button_text = "取消"
	UI.dialog(self,22)
	UI.button(get_cancel_button())
	var col = VBoxContainer.new()
	add_child(col)
	col.custom_minimum_size.x = 660
	col.add_theme_constant_override("separation",12)
	_label(col,"最低值优先读取当地原值。年耗直接从关联的来源库存扣取。",17)
	_label(col,"每份库存只选一种分配法则，关联到它的种族共同参与。",16,UI.DIM)
	UI.rule(col)
	var head = _row(col)
	_label(head,"种族需求",16,UI.DIM,194)
	_label(head,"来源属性",16,UI.DIM,234)
	_label(head,"每单位来源折合",16,UI.DIM)
	col.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	list.add_child(distribution)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	UI.scroll(scroll.get_v_scroll_bar())
	message = _label(col,"",16,UI.MARGIN_NOTE,650)
	message.clip_text = false
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirmed.connect(_apply)


func _label(parent,words,px,tint=UI.TEXT,width=0):
	var l = Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	l.custom_minimum_size.x = width
	if width:
		l.clip_text = true
		l.tooltip_text = words
	parent.add_child(l)
	return l


func _row(parent):
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	parent.add_child(row)
	return row


func edit(fit,current,rules={}):
	list.remove_child(distribution)
	for node in list.get_children():
		list.remove_child(node)
		node.queue_free()
	rows.clear()
	sources = fit.sources
	var targets = {}
	stocks = fit.stocks
	consumers = fit.needs.filter(func(r):return r.rate>0)
	allocation = rules.duplicate(true)
	expressions.clear()
	for source in allocation:
		if allocation[source] is Dictionary: expressions[source] = allocation[source].formula
	var rates = {}
	for need in fit.needs:
		targets[need.field] = true
		if need.rate: rates[need.field] = true
	for row in fit.get("responses",[]):
		for c in Responses.conditions(row.rule):
			if not Responses.is_species(c): targets[c.field] = true
	for target in current:
		if not targets.has(target): targets[target] = 0
	for target in targets:
		_add(target,targets[target],current.get(target,{}),fit.stocks if rates.has(target) else sources)
	if not rows:
		_label(list,"当前参演居民没有设置资源需求。",19,UI.MINT)
		_label(list,"在种族编辑器的「生存需求」或「响应规律」选择地块属性，再将该种族加入参演国家。",16,UI.TEXT,615).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(distribution)
	distribution.add_theme_constant_override("separation",6)
	_rebuild_allocation()
	var extra = 0 if not consumers and not allocation else 286
	scroll.custom_minimum_size.y = clampi(rows.size()*106+extra,96,412)
	scroll.scroll_vertical = 0
	_refresh()
	popup_centered(Vector2i(720,280+int(scroll.custom_minimum_size.y)))


func _add(target,active,link,available):
	var row = _row(list)
	_label(row,target,20,UI.WHITE,194)
	var choice = OptionButton.new()
	row.add_child(choice)
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.custom_minimum_size = Vector2(234,42)
	choice.get_popup().max_size.y = 320
	choice.add_theme_font_size_override("font_size",18)
	UI.picker(choice)
	choice.add_item("不关联")
	var options = available.duplicate()
	var selected = link.get("source","")
	if selected and selected not in options: options.push_front(selected)
	for field in options:
		if field==target: continue
		choice.add_item(field if field in available else field+("（不可消耗）" if field in sources else "（本图缺失）"))
		choice.set_item_metadata(choice.item_count-1,field)
		if field==selected: choice.select(choice.item_count-1)
	var ratio = LineEdit.new()
	row.add_child(ratio)
	ratio.custom_minimum_size = Vector2(150,42)
	ratio.text = Links.number(link.get("ratio",1.0))
	ratio.placeholder_text = "例如 0.8"
	ratio.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ratio.add_theme_font_size_override("font_size",19)
	ratio.add_theme_stylebox_override("normal",UI.surface(Color("103541"),8,8))
	ratio.add_theme_stylebox_override("focus",UI.surface(Color("103541"),8,8,UI.MINT))
	ratio.select_all_on_focus = true
	var note = _label(list,"",16,UI.MINT,615)
	note.clip_text = false
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows[target] = {"choice":choice,"ratio":ratio,"note":note,"active":active,"available":available}
	UI.rule(list)
	choice.item_selected.connect(_source_changed)
	ratio.text_changed.connect(_refresh)


func _source_changed(_index):
	_rebuild_allocation()
	_refresh()


# 同一来源仅显示一次。改选来源时保留原库存的设置，不把法则转移到另一份库存。
func _rebuild_allocation():
	for node in distribution.get_children():
		distribution.remove_child(node)
		node.queue_free()
	selectors.clear()
	formula_rows.clear()
	distribution.visible = not consumers.is_empty() or not allocation.is_empty()
	if not distribution.visible: return
	var grouped = {}
	var samples = {}
	var links = _draft()
	for need in consumers:
		var linked = links.get(need.field,{}).get("source","")
		var source = linked if linked in sources else need.field
		if source not in stocks and source.begins_with(Links.PREFIX): source = source.trim_prefix(Links.PREFIX)
		samples.get_or_add(source,[]).append(need)
		var label = "%s %s" % [need.species,Links.number(need.absorption)]
		var names = grouped.get_or_add(source,[])
		if label not in names: names.append(label)
	for source in allocation: grouped.get_or_add(source,[])
	var heading = _row(distribution)
	_label(heading,"库存分配法则",18,UI.MINT)
	_label(heading,"按权重分配，每笔最多取得申请量，剩余额度继续分配。",16,UI.DIM)
	for source in grouped:
		var row = _row(distribution)
		_label(row,source,19,UI.WHITE,194)
		var pick = OptionButton.new()
		row.add_child(pick)
		pick.custom_minimum_size = Vector2(190,40)
		pick.tooltip_text = "按需求比例取申请量作权重。按吸收能力取本族人数 × 吸收能力作权重。"
		UI.picker(pick)
		for title_text in Allocation.MODES.values(): pick.add_item(title_text)
		var rule = allocation.get(source,"demand")
		pick.select(Allocation.MODES.keys().find("formula" if rule is Dictionary else rule))
		pick.item_selected.connect(_rule_changed.bind(source))
		selectors[source] = pick
		var note = "能力　"+"、".join(grouped[source]) if grouped[source] else "当前没有申请"
		if source not in stocks: note = "待有可用库存后生效"
		_label(row,note,16,UI.DIM,230)
		_add_formula(source,samples.get(source,[]),rule is Dictionary)


func _add_formula(source,samples,active):
	var box = VBoxContainer.new()
	distribution.add_child(box)
	box.visible = active
	box.add_theme_constant_override("separation",6)
	var row = _row(box)
	_label(row,"权重 =",17,UI.MINT)
	var edit_line = LineEdit.new()
	edit_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_line.custom_minimum_size.y = 42
	edit_line.text = expressions.get(source,Allocation.EXAMPLE)
	edit_line.placeholder_text = Allocation.EXAMPLE
	edit_line.add_theme_font_size_override("font_size",18)
	edit_line.add_theme_stylebox_override("normal",UI.surface(Color("103541"),8,8))
	edit_line.add_theme_stylebox_override("focus",UI.surface(Color("103541"),8,8,UI.MINT))
	row.add_child(edit_line)
	edit_line.text_changed.connect(_formula_changed.bind(source))
	UI.action(row,"恢复示例",func():
		edit_line.text = Allocation.EXAMPLE
		_formula_changed(edit_line.text,source),0,16)
	var tools = _row(box)
	_label(tools,"插入",16,UI.DIM)
	for key in Allocation.VARIABLES:
		UI.action(tools,key,_insert.bind(edit_line,key),0,16)
	_label(tools,"支持 +  −  *  /  ( )  min  max  abs  round  floor",15,UI.DIM)
	var preview = _label(box,"",16,UI.MINT,615)
	preview.clip_text = false
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	formula_rows[source] = {"box":box,"input":edit_line,"preview":preview,"samples":samples}


func _show_preview(preview):
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(preview) and preview.is_visible_in_tree():
		scroll.ensure_control_visible(preview)


func _insert(line,key):
	line.grab_focus()
	line.insert_text_at_caret(key)
	line.text_changed.emit(line.text)


func _formula_changed(text,source):
	expressions[source] = text
	allocation[source] = {"formula":text}
	_refresh()


func _rule_changed(index,source):
	var mode = Allocation.MODES.keys()[index]
	var panel = formula_rows[source]
	panel.box.visible = mode=="formula"
	if mode=="formula":
		_formula_changed(panel.input.text,source)
		panel.input.grab_focus()
		_show_preview(panel.preview)
		return
	if mode=="demand": allocation.erase(source)
	else: allocation[source] = mode
	_refresh()


# 使用当前草稿的关联与开局人数试算权重。余量和封顶统一由正式结算器在适配结果里计算。
func _preview_weights(draft):
	var issue = Allocation.problem(allocation)
	for source in formula_rows:
		var panel = formula_rows[source]
		if not panel.box.visible: continue
		var code = Allocation.compile_weight(panel.input.text)
		var examples = []
		var error = ""
		for need in panel.samples:
			var ratio = 1.0
			if draft.has(need.field) and draft[need.field].source in sources:
				ratio = draft[need.field].ratio
				if not is_finite(ratio) or ratio<=0:
					error = "请先检查换算比例"
					break
			var requested = float(need.people)*need.rate/100.0/ratio
			var result = Allocation.evaluate(code,need.absorption,need.people,requested)
			if result.error:
				error = need.species+" · "+result.error
				break
			examples.append("%s %s" % [need.species,Allocation.weight_text(result.weight)])
		if error and not issue: issue = source+" · "+error
		panel.preview.text = error if error else ("开局权重　"+"　／　".join(examples) if examples else "暂无申请，保留公式")
		panel.preview.add_theme_color_override("font_color",UI.MARGIN_NOTE if error else UI.MINT)
	return issue


func _draft():
	var draft = {}
	for target in rows:
		var r = rows[target]
		if r.choice.selected<=0: continue
		var text = r.ratio.text.strip_edges()
		draft[target] = {"source":r.choice.get_selected_metadata(),"ratio":text.to_float() if text.is_valid_float() else 0.0}
	return draft


func _refresh(_change=null):
	var draft = _draft()
	var issue = Links.problem(draft)
	var formula_error = _preview_weights(draft)
	if not issue: issue = formula_error
	for target in rows:
		var r = rows[target]
		var link = draft.get(target)
		r.ratio.editable = link!=null
		var note = "直接使用本地"+target if target in sources else "未关联 · 沿用世界的缺失资源设置"
		var tint = UI.DIM
		if link:
			var error = Links.problem({target:link})
			if error:
				note = error
				tint = UI.MARGIN_NOTE
			else:
				note = "1 %s = %s %s" % [link.source,Links.number(link.ratio),target]
				tint = UI.MINT
				if link.source not in sources:
					note += "　·　本图缺少来源，暂不生效"
					tint = UI.MARGIN_NOTE
				elif link.source not in r.available:
					note += "　·　该来源无法扣取，请改选可消耗库存"
					tint = UI.MARGIN_NOTE
				elif not r.active:
					note += "　·　当前没有使用者"
				else:
					note += "　·　100 %s 可折合 %s %s" % [link.source,Links.number(100*link.ratio),target]
		r.note.text = note
		r.note.add_theme_color_override("font_color",tint)
	message.text = "可在「查看适配结果」核对各族出生地的实际读数。"
	if allocation.values().any(func(rule):return rule is Dictionary):
		message.text = "人口为当地本族人数，需求量已折成来源库存单位。权重为 0 不参与。"
	if issue: message.text = issue
	message.add_theme_color_override("font_color",UI.MARGIN_NOTE if issue else UI.DIM)
	get_ok_button().disabled = (not rows and not selectors) or not issue.is_empty()


func _apply():
	var draft = _draft()
	if Links.problem(draft) or _preview_weights(draft): return
	hide()
	applied.emit(draft,allocation.duplicate(true))
