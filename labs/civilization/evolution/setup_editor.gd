extends "res://game/editors/editor_base.gd"
## 只编辑下一局的副本。各项输入立即留在草稿里，应用、导入和导出都用同一份登记表校验。
signal applied(pack)
const Live = preload("res://simulation/evolution/live.gd")
const District = preload("res://simulation/evolution/district.gd")
const PackIO = preload("res://simulation/evolution/pack_io.gd")
const KINDS = {"country":"国家","tile":"地块","species":"种族","cohort":"地区族群"}
const PORTS = {"yield_percent":"产出率","food_capacity":"产粮上限","work_percent":"劳动效率",
	"need_percent":"需粮","deny_entry":"拒绝跨境迁入"}
const NOTES = {
	"yield_percent":"调整每块适用地区的产出率。混居时只计一次，实际收成仍受产粮上限约束。",
	"food_capacity":"提高或降低当地每年可产的粮食上限，不改变居住容量。",
	"work_percent":"调整适用族群的劳动效率。用工人数由当地分配。",
	"need_percent":"调整适用族群每人的需粮比例。各族需求在当地合计取整。",
	"deny_entry":"A 是目的国，B 是目的地。条件命中时，拒绝这笔跨境迁入。"}
const Menu = preload("res://game/ui/menu_style.gd")
const SCOPE = {
	"country":"在所选国家当年管辖的各个地区分别生效。",
	"tile":"只作用于选中的地块，易主后仍然保留。",
	"species":"跟随种族，在该种族居住的各地生效。",
	"cohort":"只作用于指定地区内的指定种族。"}
var registry = {}
var draft = {}
var dirty = false
var enabled = CheckBox.new()
var groups = VBoxContainer.new()
var traits = ItemList.new()
var rules = OptionButton.new()
var condition = LineEdit.new()
var amount = LineEdit.new()
var every = LineEdit.new()
var bindings = ItemList.new()
var unit = OptionButton.new()
var host = OptionButton.new()
var species = OptionButton.new()
var first = LineEdit.new()
var last = LineEdit.new()
var files = FileDialog.new()
var raw = AcceptDialog.new()
var code = CodeEdit.new()
var confirm = ConfirmationDialog.new()
var status
var group_label
var formula_title
var fields
var note
var host_label
var host_title
var remove
var source_error
var add
var binding = -1
var trait_id = ""
var serif = Menu.title_font()
var tabs = []
var overview
var formulas
var trait_title
var empty
var target_form
var go


func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var shade = ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.backdrop(shade,.84)
	var main = _box(self,false,24)
	main.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	main.offset_left = 55
	main.offset_right = -55
	main.offset_top = 46
	main.offset_bottom = -34
	var header = _box(main,true,24)
	var back = Menu.plain_button(header,"",hide)
	Menu.set_icon(back,"back",36)
	back.tooltip_text = "放弃本次修改，返回世界设定  ·  Esc"
	_heading(header,"附加规则",45)
	Menu.plain_button(header,"本局示例",func(): _replace(_example),18)
	Menu.plain_button(header,"JSON 原稿",_source,18)
	Menu.plain_button(header,"导入",func(): _replace(_dialog.bind(false)),18)
	Menu.plain_button(header,"导出",_dialog.bind(true),18)
	var body = _box(main,true,44)
	body.size_flags_vertical = FILL
	_choices(_section(body,.78))
	_laws(_section(body,1.15))
	_hosts(_section(body,1.07))
	UI.rule(main)
	var bottom = _box(main,true,28)
	_check_style(enabled,21)
	enabled.text = "下一局启用"
	enabled.toggled.connect(_enable)
	bottom.add_child(enabled)
	status = _paragraph(bottom,"",17)
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.max_lines_visible = 2
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Menu.plain_button(bottom,"检查规则",_check,18)
	Menu.plain_button(bottom,"取消",hide,18)
	go = Menu.plain_button(bottom,"应用到新局",_apply,30,Menu.MINT)
	go.add_theme_font_override("font",serif)
	Menu.set_icon(go,"forward",36)
	go.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	go.add_theme_constant_override("h_separation",18)
	go.add_theme_color_override("icon_normal_color",Menu.MINT)
	_dialogs()


func _heading(parent,title,px=23):
	var label = _label(parent,title,px,Menu.WHITE)
	label.add_theme_font_override("font",serif)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _paragraph(parent,text,px=17,tint=UI.DIM):
	var label = _label(parent,text,px,tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false
	label.add_theme_constant_override("line_spacing",5)
	return label


func _section(parent,ratio):
	var col = _box(parent,false,12)
	col.size_flags_horizontal = FILL
	col.size_flags_stretch_ratio = ratio
	return col


func _scroll(parent,content):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = FILL
	UI.scroll(scroll.get_v_scroll_bar())
	parent.add_child(scroll)
	scroll.add_child(content)
	content.size_flags_horizontal = FILL
	content.add_theme_constant_override("separation",10)
	return scroll


func _check_style(check,px):
	UI.button(check)
	check.add_theme_stylebox_override("pressed",StyleBoxEmpty.new())
	check.add_theme_font_size_override("font_size",px)
	check.add_theme_constant_override("h_separation",12)
	check.add_theme_icon_override("checked",UI.Icons.icon("participate",11,"#93e8cf"))
	check.add_theme_icon_override("unchecked",UI.Icons.icon("exclude",11,"#a2bfc6"))
	check.add_theme_color_override("font_pressed_color",Menu.MINT)


func _choices(col):
	var title = _label(col,"选择特性",22,Menu.WHITE)
	title.custom_minimum_size.y = 54
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.rule(col)
	_list(col,traits)
	traits.add_theme_constant_override("v_separation",24)
	traits.add_theme_font_size_override("font_size",19)
	traits.size_flags_stretch_ratio = 1.35
	traits.item_selected.connect(_pick_trait)
	UI.rule(col)
	_label(col,"规则组开关",21,Menu.WHITE)
	_paragraph(col,"同一组的特性一起开启或停用。",16)
	_scroll(col,groups)


func _laws(col):
	var rail = _box(col,true,38)
	rail.custom_minimum_size.y = 54
	for title in ["效果说明","编辑公式"]:
		tabs.append(Menu.plain_button(rail,title,_tab.bind(tabs.size()),22))
	UI.rule(col)
	trait_title = _heading(col,"",31)
	group_label = _label(col,"",17,Menu.MINT)
	overview = VBoxContainer.new()
	_scroll(col,overview)
	formulas = VBoxContainer.new()
	_scroll(col,formulas)
	var row = _box(formulas,true,14)
	var selector = _label(row,"选择规律",17,Menu.WHITE)
	selector.clip_text = false
	selector.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_field(row,rules)
	rules.item_selected.connect(_pick_rule)
	_label(formulas,"条件公式  ·  结果大于零时生效",17)
	_field(formulas,condition)
	condition.text_changed.connect(_edit_rule.bind("when"))
	condition.placeholder_text = "留空则始终生效"
	formula_title = _label(formulas,"",17)
	_field(formulas,amount)
	amount.text_changed.connect(_edit_rule.bind("amount"))
	_label(formulas,"执行间隔  ·  从开局起算",17)
	var interval = _box(formulas,true)
	_field(interval,every)
	every.text_changed.connect(_edit_rule.bind("every"))
	_field(interval,unit)
	for u in ["年","月","随世界"]: unit.add_item(u)
	unit.item_selected.connect(func(i): _edit_rule(unit.get_item_text(i),"unit"))
	UI.rule(formulas)
	fields = _paragraph(formulas,"",16)
	_paragraph(formulas,"按年结算，月数须为 12 的倍数。作用量须为整数，可用四则运算、括号、min、max、round、floor 和 abs。",16)
	note = _paragraph(formulas,"",16,Menu.MINT)


func _tab(index):
	Menu.select_tab(tabs,[overview.get_parent(),formulas.get_parent()],index)
	if index == 0: _describe()


func _hosts(col):
	var row = _box(col,true,18)
	row.custom_minimum_size.y = 54
	host_title = _label(row,"",22,Menu.WHITE)
	add = Menu.plain_button(row,"新增",_add,18,Menu.MINT)
	Menu.set_icon(add,"plus",17)
	add.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	remove = Menu.plain_button(row,"移除",_remove,18)
	UI.rule(col)
	empty = _paragraph(col,"",18)
	empty.size_flags_vertical = FILL
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_list(col,bindings)
	bindings.add_theme_constant_override("v_separation",20)
	bindings.add_theme_font_size_override("font_size",18)
	bindings.item_selected.connect(_pick_binding)
	target_form = _box(col,false,11)
	UI.rule(target_form)
	host_label = _label(target_form,"",18,Menu.WHITE)
	_field(target_form,host)
	_field(target_form,species)
	host.item_selected.connect(_host_change)
	species.item_selected.connect(_host_change)
	_label(target_form,"生效年份  ·  包含起止年",17)
	var dates = _box(target_form,true,14)
	_field(dates,first)
	first.placeholder_text = "第 1 年"
	first.text_changed.connect(_date.bind("start"))
	var separator = _label(dates,"至")
	separator.size_flags_horizontal = SIZE_SHRINK_BEGIN
	separator.clip_text = false
	_field(dates,last)
	last.placeholder_text = "不限"
	last.text_changed.connect(_date.bind("until"))
	_paragraph(target_form,"留空时从第 1 年起生效，持续到本局结束。",16)


# 按当前草稿翻译常用条件，自定义表达式保留原文，避免沿用示例含义。
func _trigger(rule):
	var expr = rule.get("when","")
	match expr:
		"", "1": return "无额外条件"
		"B.人口": return "当地有人居住时"
		"B.旱损": return "当地遭受旱损时"
		"B.地力": return "当地地力大于零时"
		"B.迁入 - 5": return "单批跨境迁入超过 5 人时"
		"1 - B.涝损 - B.旱损": return "当地没有旱损和涝损时"
		"B.族数 - 1": return "当地有两个或更多种族时"
	return "当（"+expr+"）大于零时"


func _change(rule):
	if rule.port == "deny_entry": return "拒绝这批跨境迁入"
	var value = rule.amount
	if value.is_valid_int():
		value = "%+d" % value.to_int()
	else:
		value = "（"+value+"）"
	return PORTS[rule.port]+"  "+value+(" 粮" if rule.port == "food_capacity" else " 个百分点")


func _describe():
	for child in overview.get_children():
		overview.remove_child(child)
		child.queue_free()
	overview.get_parent().scroll_vertical = 0
	if not trait_id: return
	var item = draft.traits[trait_id]
	_paragraph(overview,SCOPE[item.kind],18,UI.TEXT)
	for id in item.rules:
		var rule = item.rules[id]
		var period = _numeric(rule.get("every",1))
		var suffix = "个月" if rule.get("unit") == "月" else "年"
		var frequency = "每年" if period == "1" and suffix == "年" else "每 "+period+" "+suffix
		var heading = _paragraph(overview,id+"  ·  "+frequency,19,Menu.WHITE)
		heading.custom_minimum_size.y = 46
		heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_paragraph(overview,_trigger(rule))
		_paragraph(overview,_change(rule),21,Menu.MINT)
		UI.rule(overview)


func _dialogs():
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 附加规则包"])
	files.file_selected.connect(_path)
	add_child(files)
	confirm.title = "替换附加规则"
	confirm.dialog_text = "将替换已修改的草稿，是否继续？"
	add_child(confirm)
	raw.title = "JSON 原稿 · 附加规则"
	UI.dialog(raw,14)
	raw.dialog_hide_on_ok = false
	raw.ok_button_text = "检查并替换草稿"
	raw.add_cancel_button("取消")
	var box = _box(raw)
	code.size_flags_vertical = FILL
	code.gutters_draw_line_numbers = true
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.text_changed.connect(func(): source_error.text = "")
	box.add_child(code)
	source_error = _label(box,"",16,UI.MARGIN_NOTE)
	raw.confirmed.connect(_accept_source)
	add_child(raw)


func _info(text,error=false):
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color",UI.MARGIN_NOTE if error else UI.TEXT)


func edit(hosts: Dictionary,current: Dictionary):
	registry = hosts.duplicate(true)
	trait_id = ""
	_load(current.duplicate(true) if current else Live.preset(registry),not current.is_empty())
	move_to_front()
	show()
	enabled.grab_focus()


func _enable(on):
	_update_action()
	_group_info()
	_info("应用后，新局将使用已开启的规则组。" if on else "关闭后，新局不会使用本页的特性。")


func _update_action():
	go.text = "应用到新局" if enabled.button_pressed else "不启用并返回"


func _load(data,on):
	draft = data
	dirty = false
	enabled.set_pressed_no_signal(on)
	_update_action()
	for child in groups.get_children():
		groups.remove_child(child)
		child.queue_free()
	var members = {}
	for id in draft.traits:
		members.get_or_add(draft.traits[id].group,[]).append(id)
	for group in draft.groups:
		var check = CheckBox.new()
		_check_style(check,18)
		check.clip_text = true
		check.text = group
		check.tooltip_text = "、".join(members[group]) if group in members else "组内暂无特性"
		if group.length() <= 4:
			var names = _label(check,check.tooltip_text,15)
			names.mouse_filter = MOUSE_FILTER_IGNORE
			names.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			names.offset_left = 56 + group.length()*18
			names.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			names.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		check.button_pressed = draft.groups[group]
		check.toggled.connect(_toggle.bind(group))
		groups.add_child(check)
	traits.clear()
	var selected = 0
	for id in draft.traits:
		if trait_id == id: selected = traits.item_count
		var index = traits.add_item(id+"　·　"+KINDS[draft.traits[id].kind])
		traits.set_item_metadata(index,id)
		traits.set_item_tooltip(index,id+" · "+KINDS[draft.traits[id].kind])
	if traits.item_count: traits.select(selected)
	Menu.select_tab(tabs,[overview.get_parent(),formulas.get_parent()],0)
	_pick_trait(selected if traits.item_count else -1)
	if not on:
		_info("正在预览本局示例。勾选「下一局启用」后可应用。")
	else:
		_check()


func _touch():
	dirty = true
	_info("已修改草稿，应用前将统一检查。" if enabled.button_pressed else "已修改草稿。请勾选「下一局启用」后再应用。")


func _toggle(on,group):
	draft.groups[group] = on
	_group_info()
	_touch()


func _group_info():
	if not trait_id:
		group_label.text = "可在 JSON 原稿中添加特性"
		return
	var key = draft.traits[trait_id].group
	var state = "已开启" if enabled.button_pressed else "预览中"
	if not draft.groups[key]: state = "已停用，整组不生效"
	group_label.text = "所属规则组  ·  "+key+"（"+state+"）"
	group_label.add_theme_color_override("font_color",Menu.MINT if draft.groups[key] else UI.MARGIN_NOTE)
	group_label.tooltip_text = group_label.text


func _fill_options(picker,items):
	picker.clear()
	for id in items:
		var i = picker.item_count
		picker.add_item(str(items[id]))
		picker.set_item_metadata(i,id)
		picker.set_item_tooltip(i,str(items[id])+"  ·  "+id)


func _pick_trait(i):
	trait_id = traits.get_item_metadata(i) if i >= 0 else ""
	trait_title.text = trait_id if trait_id else "暂无特性"
	trait_title.tooltip_text = trait_id
	tabs[1].disabled = not trait_id
	if overview.get_parent().visible: _describe()
	formulas.get_parent().scroll_vertical = 0
	_group_info()
	rules.clear()
	var kind = draft.traits[trait_id].kind if trait_id else ""
	if trait_id:
		for id in draft.traits[trait_id].rules: rules.add_item(id)
	rules.disabled = not trait_id
	_pick_rule(rules.selected)
	host_label.text = "更改地区与种族" if kind == "cohort" else ("更改"+KINDS[kind] if kind else "")
	species.visible = kind == "cohort"
	_fill_options(host,registry.get("tile" if kind == "cohort" else kind,{}))
	_fill_options(species,registry.species if kind == "cohort" else {})
	add.disabled = host.item_count == 0 or (kind == "cohort" and species.item_count == 0)
	_binding_list()


func _pick_rule(i):
	for control in [condition,amount,every]: control.editable = i >= 0
	unit.disabled = i < 0
	if i < 0:
		for node in [condition,amount,every,fields,formula_title,note]: node.text = ""
		return
	var rule = draft.traits[trait_id].rules[rules.get_item_text(i)]
	condition.text = rule.get("when","")
	amount.text = rule.amount
	every.text = _numeric(rule.get("every",1))
	unit.select(["年","月","随世界"].find(rule.get("unit","随世界")))
	var port = Live.PORTS[rule.port]
	var suffix = " 粮" if rule.port == "food_capacity" else " 个百分点"
	formula_title.text = "拒绝跨境迁入  ·  作用量填 1" if rule.port == "deny_entry" else PORTS[rule.port]+"变化  ·  %d 至 %d%s" % [port.low,port.high,suffix]
	note.text = NOTES.get(rule.port,"")
	fields.text = "可读属性    " + "   ".join(port.fields) + "   T.年份"


func _edit_rule(value,key):
	var row = draft.traits[trait_id].rules[rules.get_item_text(rules.selected)]
	value = value.strip_edges()
	if key == "when" and value.is_empty():
		row.erase(key)
	else:
		row[key] = value.to_int() if key == "every" and value.is_valid_int() else value
	_touch()


func _name(kind,id):
	if kind != "cohort": return registry[kind].get(id,"失效 · "+id)
	var pair = id.split("/")
	if pair.size()!=2: return "失效 · "+id
	return _name("tile",pair[0].uri_decode())+" / "+_name("species",pair[1].uri_decode())


func _numeric(value):
	return str(int(value)) if value is float else str(value)


func _caption(b):
	var span = "第 "+_numeric(b.get("start",1))
	span += (" 至 "+_numeric(b.until)+" 年") if b.has("until") else " 年起"
	return _name(b.kind,b.id)+"    "+span


func _binding_list(preferred=-1):
	bindings.clear()
	var selected = 0
	for i in draft.bindings.size():
		var b = draft.bindings[i]
		if b.trait_id != trait_id: continue
		var j = bindings.add_item(_caption(b))
		if i == preferred: selected = j
		bindings.set_item_metadata(j,i)
		bindings.set_item_tooltip(j,_caption(b)+"  ·  "+b.id)
	var kind = KINDS[draft.traits[trait_id].kind] if trait_id else "对象"
	host_title.text = "适用%s  ·  %d" % [kind,bindings.item_count]
	bindings.visible = bindings.item_count > 0
	target_form.visible = bindings.visible
	empty.visible = not bindings.visible
	if not trait_id: empty.text = "请先添加特性。"
	elif add.disabled: empty.text = "本局没有可选的"+kind
	else: empty.text = "尚未指定"+kind+"，这项特性暂不生效。\n点「新增」选择对象和生效年份。"
	if bindings.item_count:
		bindings.select(selected)
		bindings.ensure_current_is_visible()
	_pick_binding(selected if bindings.item_count else -1)


func _match(picker,id):
	picker.select(-1)
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)
			break


func _pick_binding(i):
	binding = bindings.get_item_metadata(i) if i >= 0 else -1
	remove.disabled = binding < 0
	host.disabled = binding < 0
	species.disabled = binding < 0
	first.editable = binding >= 0
	last.editable = binding >= 0
	first.text = ""
	last.text = ""
	if binding < 0:
		host.select(-1)
		species.select(-1)
		return
	var b = draft.bindings[binding]
	if b.kind == "cohort":
		var pair = b.id.split("/")
		_match(host,pair[0].uri_decode())
		_match(species,pair[1].uri_decode())
	else:
		_match(host,b.id)
	if b.has("start"): first.text = _numeric(b.start)
	if b.has("until"): last.text = _numeric(b.until)


func _host_change(_i):
	if binding < 0 or host.selected < 0: return
	var b = draft.bindings[binding]
	b.id = host.get_item_metadata(host.selected)
	if b.kind == "cohort":
		if species.selected < 0: species.select(0)
		b.id = District.cohort_id(b.id,species.get_item_metadata(species.selected))
	_binding_list(binding)
	_touch()


func _date(text,key):
	if binding < 0: return
	var b = draft.bindings[binding]
	text = text.strip_edges()
	if text.is_empty(): b.erase(key)
	else: b[key] = int(text) if text.is_valid_int() else text
	bindings.set_item_text(bindings.get_selected_items()[0],_caption(b))
	_touch()


func _add():
	var kind = draft.traits[trait_id].kind
	var id = host.get_item_metadata(0)
	var taken = {}
	for b in draft.bindings:
		if b.trait_id == trait_id: taken[b.id] = true
	for i in host.item_count:
		var candidate = host.get_item_metadata(i)
		if kind == "cohort": candidate = District.cohort_id(candidate,species.get_item_metadata(0))
		id = candidate
		if not taken.has(id): break
	draft.bindings.append({"kind":kind,"id":id,"trait_id":trait_id})
	_binding_list(draft.bindings.size()-1)
	_touch()


func _remove():
	draft.bindings.remove_at(binding)
	_binding_list()
	_touch()


func _check():
	var error = Live.problem(registry,draft)
	if error:
		_info(error,true)
		return false
	_info("检查通过  ·  %d 个规则组，%d 项特性，%d 条对象设置" % [draft.groups.size(),draft.traits.size(),draft.bindings.size()])
	return true


func _apply():
	if enabled.button_pressed and not _check(): return
	applied.emit(draft.duplicate(true) if enabled.button_pressed else {})
	hide()


func _replace(callback):
	if not dirty:
		callback.call()
		return
	for connection in confirm.confirmed.get_connections():
		confirm.confirmed.disconnect(connection.callable)
	confirm.confirmed.connect(callback,CONNECT_ONE_SHOT)
	confirm.popup_centered()


func _example():
	_load(Live.preset(registry),true)
	dirty = true


func _source():
	code.text = JSON.stringify(draft,"  ",false)
	code.clear_undo_history()
	source_error.text = ""
	raw.popup_centered_ratio(.85)


func _accept_source():
	if _validate_import(PackIO.parse(code.text)):
		dirty = true
		raw.hide()
	else:
		source_error.text = status.text
		source_error.tooltip_text = status.text


func _validate_import(parsed):
	var issue = Live.problem(registry,parsed.pack) if parsed.ok else parsed.error
	if issue:
		_info(issue,true)
		return false
	_load(parsed.pack,true)
	return true


func _dialog(save):
	if save and not _check(): return
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	files.current_file = "新局附加规则.json" if save else ""
	files.title = "导出附加规则包" if save else "导入附加规则包"
	files.popup_centered_ratio(.78)


func _path(path):
	if path.get_extension().to_lower() != "json":
		_info("请选择 JSON 文件",true)
		return
	if files.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		_validate_import(PackIO.load_pack(path))
		return
	var text = JSON.stringify(draft,"",false)
	var parsed = PackIO.parse(text)
	if not parsed.ok:
		_info(parsed.error,true)
		return
	var output = FileAccess.open(path,FileAccess.WRITE)
	if not output:
		_info("无法写入所选文件",true)
		return
	output.store_string(text)
	output.flush()
	var ok = output.get_error() == OK
	output.close()
	if ok: dirty = false
	_info("已导出规则包" if ok else "写入失败",not ok)
