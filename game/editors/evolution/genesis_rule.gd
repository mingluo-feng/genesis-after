extends ConfirmationDialog
## 一条规律可包含多笔同阶段申请，跨阶段引用按规律及动作编号定位。
const K = preload("res://simulation/genesis/kernel.gd")
const UI = preload("res://game/ui/observer_style.gd")
const OPS = {"add":"加算","set":"赋值","mul":"乘算","consume":"消耗","remove":"移除","request":"地区申请","create":"创建","die":"消亡","attach":"装配","detach":"卸载"}
const EVENTS = {"tick":"周期","birth":"创建时","death":"消亡时","attach":"装配时","detach":"卸载时"}
const FormulaEditor = preload("genesis_formula.gd")
var formula = FormulaEditor.new()
var editing = ""
var when_button
var where_button
var event = OptionButton.new()
var query = preload("genesis_query.gd").new()
var branch = OptionButton.new()
var alternate = []
var port = OptionButton.new()
var ref = OptionButton.new()
const SCOPE = {"self":"自身","all":"全世界","near":"邻接地区","location":"所在地区","owner":"所属国家","territory":"管辖地区","residents":"居民种族"}
const MODES = {"independent":"独立消耗","ratio":"按比例消耗","full":"全额消耗"}
var parent_shelf
var p
var name_input = LineEdit.new()
var unit = OptionButton.new()
var every = SpinBox.new()
var phase = SpinBox.new()
var scope = OptionButton.new()
var consumption = OptionButton.new()
var attr = OptionButton.new()
var op = OptionButton.new()
var value = LineEdit.new()
var operand = OptionButton.new()
var pending = []
var rows = ItemList.new()
var hint = Label.new()
var receiver = OptionButton.new()
var library = OptionButton.new()
var transform = OptionButton.new()
var parameter = LineEdit.new()
const FUNCTIONS = {"":"原值","+":"加","-":"减","*":"乘","/":"除","min":"至多","max":"至少","not":"取反","concat":"拼接","abs":"绝对值","neg":"取负","round":"四舍五入"}

func build(shelf):
	parent_shelf = shelf
	title = "组合动作与规律"
	UI.dialog(self,18)
	ok_button_text = "加入规律"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	confirmed.connect(_commit)
	var menu = shelf.menu
	var body = VBoxContainer.new()
	add_child(body)
	body.add_theme_constant_override("separation",10)
	add_child(formula)
	formula.build(menu)
	var line = menu.host._box(body,false,false,16)
	menu._text(line,"已有规律",17,menu.WHITE)
	line.add_child(library)
	library.fit_to_longest_item = false
	library.custom_minimum_size.x = 242
	menu.plain_button(line,"编辑原规律",_load_rule,17,menu.MINT)
	menu.plain_button(line,"复用动作",_reuse,16)
	menu.plain_button(line,"新建规律",func(): open(p),16)
	var header = menu.host._box(body,false,false,12)
	name_input.placeholder_text = "规律名称"
	name_input.custom_minimum_size.x = 185
	header.add_child(name_input)
	header.add_child(event)
	for s in EVENTS.values(): event.add_item(s)
	event.item_selected.connect(func(i):
		unit.disabled = i!=0
		every.editable = i==0)
	for control in [every,phase]:
		control.min_value = 1
		control.max_value = 999999
		control.value = 1
		control.custom_minimum_size.x = 115
	menu._text(header,"每",17,menu.WHITE)
	header.add_child(every)
	header.add_child(unit)
	menu._text(header,"阶段",17,menu.WHITE)
	header.add_child(phase)
	var group = menu.host._box(body,false,false,14)
	menu._text(group,"查找范围",17,menu.WHITE)
	group.add_child(scope)
	for s in SCOPE.values(): scope.add_item(s)
	group.add_child(consumption)
	for s in MODES.values(): consumption.add_item(s)
	var advanced = menu.plain_button(group,"筛选与排序",_expand,16,menu.MINT)
	advanced.tooltip_text = "多段路径、类别、特性、比较、距离和目标数量"
	where_button = menu.plain_button(group,"候选公式",_test_formula.bind("where"),16,menu.MINT)
	when_button = menu.plain_button(group,"条件公式",_test_formula.bind("when"),16,menu.MINT)
	group.add_child(branch)
	branch.add_item("成立时")
	branch.add_item("否则")
	branch.item_selected.connect(_show_rows)
	body.add_child(query)
	query.build(menu)
	query.hide()
	UI.rule(body)
	var action = menu.host._box(body,false,false,12)
	action.add_child(receiver)
	receiver.add_item("目标")
	receiver.add_item("自身")
	action.add_child(op)
	action.add_child(attr)
	action.add_child(port)
	action.add_child(ref)
	port.custom_minimum_size.x = 190
	port.fit_to_longest_item = false
	ref.custom_minimum_size.x = 185
	ref.fit_to_longest_item = false
	for label in K.Pack.PORTS.values(): port.add_item(label)
	attr.custom_minimum_size.x = 180
	attr.fit_to_longest_item = false
	for s in OPS.values(): op.add_item(s)
	op.item_selected.connect(_operation)
	action.add_child(operand)
	operand.custom_minimum_size.x = 202
	operand.fit_to_longest_item = false
	action.add_child(value)
	value.custom_minimum_size.x = 135
	value.placeholder_text = "数值或文本"
	operand.item_selected.connect(func(i):value.editable = i==0)
	menu.plain_button(action,"添加",_add,17,menu.MINT)
	menu.plain_button(action,"用公式添加",_action_formula.bind(true),16,menu.MINT)
	rows.custom_minimum_size = Vector2(810,112)
	body.add_child(rows)
	UI.index_list(rows)
	var tools = menu.host._box(body,false,false,12)
	menu.plain_button(tools,"移除所选",_erase,16)
	tools.add_child(transform)
	for item in FUNCTIONS.values(): transform.add_item(item)
	parameter.placeholder_text = "常量"
	parameter.custom_minimum_size.x = 107
	tools.add_child(parameter)
	menu.plain_button(tools,"套用公式",_transform,16,menu.MINT)
	menu.plain_button(tools,"编辑公式",_action_formula,17,menu.MINT)
	rows.item_activated.connect(func(_index): _action_formula())
	rows.auto_height = false
	rows.add_theme_font_size_override("font_size",16)
	hint.clip_text = true
	body.add_child(hint)

func _expand():
	query.visible = not query.visible
	_resize()


func _show_rows(i):
	rows.clear()
	var commands = alternate if i else pending
	for a in commands:
		var field = ""
		if a.has("attr"): field = p.defs[a.attr].name+"·"+a.attr.left(6)
		if a.has("port"): field = K.Pack.PORTS[a.port]
		if a.has("template"): field = p.templates[a.template].get("name",a.template.left(6))
		if a.has("trait"): field = p.traits[a.trait].get("name",a.trait.left(6))
		var label = ("自身" if a.get("to")=="self" else "目标")+"　"+field+"　"+OPS[a.op]
		if a.has("expr"): label += "　"+FormulaEditor.pretty(a.expr,p)
		rows.add_item(label)
		rows.set_item_tooltip(rows.item_count-1,label)


func _operation(i):
	var key = OPS.keys()[i]
	ref.visible = key in ["attach","detach","create"]
	ref.clear()
	if ref.visible:
		var items = p.templates if key=="create" else p.traits
		for id in items:
			ref.add_item(items[id].get("name","定义")+" · "+id.left(8))
			ref.set_item_metadata(ref.item_count-1,id)
	port.visible = key=="request"
	attr.visible = not ref.visible and key not in ["die","request"]
	operand.visible = key not in ["remove","die"] and not ref.visible
	value.visible = operand.visible
	operand.set_item_disabled(1,not attr.visible)
	if not attr.visible and operand.selected==1:
		operand.select(0)
		value.editable = true


func open(data):
	p = data
	editing = ""
	ok_button_text = "加入规律"
	title = "组合动作与规律"
	attr.clear()
	operand.clear()
	rows.clear()
	pending.clear()
	alternate.clear()
	branch.select(0)
	scope.select(0)
	consumption.select(0)
	receiver.select(0)
	event.select(0)
	unit.disabled = false
	every.editable = true
	every.value = 1
	phase.value = 1
	query.reset(p,parent_shelf.hosts,parent_shelf.panel)
	query.hide()
	name_input.clear()
	value.clear()
	value.editable = true
	for id in p.defs: attr.add_item(p.defs[id].name+" · "+id.left(6))
	operand.add_item("固定值")
	operand.add_item("该属性快照值")
	for key in K.Pack.FACTS:
		operand.add_item("目标 · "+K.Pack.FACTS[key])
		operand.set_item_metadata(operand.item_count-1,["fact",key])
	for id in p.defs:
		operand.add_item("目标 · "+p.defs[id].name+" · "+id.left(6))
		operand.set_item_metadata(operand.item_count-1,["read",id])
		operand.add_item("自身 · "+p.defs[id].name+" · "+id.left(6))
		operand.set_item_metadata(operand.item_count-1,["read",id,"self"])
	op.select(0 if p.defs else 5)
	_operation(op.selected)
	unit.clear()
	library.clear()
	transform.select(0)
	parameter.clear()
	for key in p.units: unit.add_item("年" if key=="year" else key)
	for rid in p.rules:
		var rule = p.rules[rid]
		library.add_item(rule.get("name","")+" · "+rid.left(6))
		library.set_item_metadata(library.item_count-1,rid)
		for a in rule.actions+rule.get("otherwise",[]):
			if a.op!="consume" or not a.has("id"): continue
			operand.add_item("实耗 · "+rule.get("name",rid.left(6))+" · "+p.defs[a.attr].name)
			operand.set_item_metadata(operand.item_count-1,["actual",rid,a.id])
	hint.text = "选中动作后点「编辑公式」，可逐层修改子式。实耗在后续阶段使用。"
	_test_labels()
	_resize()

func _add(with_formula=false):
	var key = OPS.keys()[op.selected]
	var action = {"op":key,"id":K.A.uuid(),"to":"self" if receiver.selected else "target"}
	var kind = "int"
	var field = ""
	if key=="request":
		action.port = K.Pack.PORTS.keys()[port.selected]
		field = K.Pack.PORTS[action.port]
	elif key in ["attach","detach","create"]:
		if ref.selected<0:
			hint.text = "请先创建实体定义或特性。"
			return
		action["template" if key=="create" else "trait"] = ref.get_selected_metadata()
		field = ref.get_item_text(ref.selected)
	elif key!="die":
		if attr.selected<0:
			hint.text = "请先加入属性。"
			return
		action.attr = p.defs.keys()[attr.selected]
		kind = p.defs[action.attr].type
		field = p.defs[action.attr].name
		if key not in ["set","remove"] and kind not in K.A.NUMBER:
			hint.text = "非数值属性只能赋值或移除。"
			return
	var label = ""
	if key in ["add","set","mul","consume","request"]:
		label = operand.get_item_text(operand.selected)
		if with_formula:
			action.expr = null
		elif operand.selected==0:
			var v = value.text if kind is Array or kind=="text" else JSON.parse_string(value.text)
			if not K.A.accepts("real" if key=="mul" else kind,v) or (key=="consume" and v<0):
				hint.text = "请检查属性类型和值，布尔值填写 true 或 false。"
				return
			action.expr = v
			label = JSON.stringify(v)
		elif operand.selected==1:
			if not action.has("attr"): return
			action.expr = ["read",action.attr,action.to]
		else: action.expr = operand.get_selected_metadata()
	var commands = alternate if branch.selected else pending
	commands.append(action)
	_show_rows(branch.selected)
	rows.select(commands.size()-1)
	value.clear()


func _erase():
	if not rows.is_anything_selected(): return
	var i = rows.get_selected_items()[0]
	var commands = alternate if branch.selected else pending
	commands.remove_at(i)
	_show_rows(branch.selected)


func _reuse():
	if library.selected<0: return
	var r = p.rules[library.get_selected_metadata()]
	consumption.select(MODES.keys().find(r.get("mode","independent")))
	var commands = alternate if branch.selected else pending
	for item in r.actions:
		var a = item.duplicate(true)
		a.id = K.A.uuid()
		commands.append(a)
		var field = p.defs[a.attr].name if a.has("attr") else K.Pack.PORTS.get(a.get("port",""),"")
	_show_rows(branch.selected)
	hint.text = "已复制动作与消耗方式。目标、周期和条件使用当前设置。"


func _transform():
	if not rows.is_anything_selected():
		hint.text = "请先选取一项已添加的动作。"
		return
	var i = rows.get_selected_items()[0]
	var a = (alternate if branch.selected else pending)[i]
	var fn = FUNCTIONS.keys()[transform.selected]
	if not a.has("expr") or not fn: return
	var expr = [fn,a.expr]
	if fn not in K.Pack.F.UNARY:
		var v = parameter.text if fn=="concat" else JSON.parse_string(parameter.text)
		if fn!="concat" and (not K.A.numeric(v) or (fn=="/" and v==0)):
			hint.text = "请填写数值常量，除数不能为零。"
			return
		expr.append(v)
	if not K.Pack.expression(expr,p):
		hint.text = "公式嵌套过深。"
		return
	a.expr = expr
	_show_rows(branch.selected)
	rows.select(i)


func _resize():
	var dimensions = Vector2i(1000,692 if query.visible else 550)
	if visible:
		size = dimensions
		move_to_center()
	else: popup_centered(dimensions)


func _load_rule():
	if library.selected<0: return
	editing = library.get_selected_metadata()
	var r = p.rules[editing]
	title = "编辑规律　·　"+editing.left(8)+"　　所有引用这条规律的持有者共用修改"
	ok_button_text = "更新规律"
	name_input.text = r.get("name","")
	phase.max_value = maxf(999999,r.get("stage",1))
	phase.value = r.get("stage",1)
	every.max_value = maxf(999999,r.get("every",1))
	every.value = r.get("every",1)
	unit.select(p.units.keys().find(r.get("unit","year")))
	event.select(EVENTS.keys().find(r.get("on","tick")))
	event.item_selected.emit(event.selected)
	consumption.select(MODES.keys().find(r.get("mode","independent")))
	scope.select(0)
	query.reset(p,parent_shelf.hosts,parent_shelf.panel)
	query.restore(r,scope,SCOPE)
	query.visible = r.has("select")
	pending = r.actions.duplicate(true)
	alternate = r.get("otherwise",[]).duplicate(true)
	branch.select(0)
	_show_rows(0)
	if pending: rows.select(0)
	_test_labels()
	hint.text = "保留原规律和已有动作编号。双击动作可以修改公式。"
	_resize()


func _test_labels():
	for pair in [[where_button,"where","候选公式"],[when_button,"when","条件公式"]]:
		var present = query.tests.has(pair[1])
		pair[0].text = ("✓ " if present else "")+pair[2]
		pair[0].tooltip_text = FormulaEditor.pretty(query.tests[pair[1]],p) if present else "点击编写公式"


func _sample():
	if not parent_shelf.editing and parent_shelf.kind!="entity": return {}
	var initial = parent_shelf.holder(p.duplicate(true)).get("initial",{})
	return {"self":initial,"target":initial if not scope.selected and not query.path.text and not query.exact.selected else {}}


func _test_formula(key):
	if not query.capture():
		hint.text = query.issue
		return
	_test_labels()
	formula.open(p,query.tests.get(key,true),"bool",phase.value,_set_test.bind(key),
		"筛选候选对象" if key=="where" else "规律触发条件",true,_sample())


func _set_test(x,remove,key):
	if remove: query.tests.erase(key)
	else: query.tests[key] = x
	_test_labels()
	hint.text = "已清除条件" if remove else FormulaEditor.pretty(x,p)


func _action_formula(adding=false):
	var commands = alternate if branch.selected else pending
	var creating = adding or not rows.is_anything_selected()
	if creating:
		if OPS.keys()[op.selected] not in ["request","add","consume","mul","set"]:
			hint.text = "当前动作不需要数值公式。"
			return
		var n = commands.size()
		_add(true)
		if commands.size()==n: return
	var i = rows.get_selected_items()[0]
	var a = commands[i]
	if creating:
		commands.pop_back()
		_show_rows(branch.selected)
	if not a.has("expr"):
		hint.text = "该动作没有数值公式。"
		return
	var expected = "int" if a.op=="request" else ("real" if a.op=="mul" else p.defs[a.attr].type)
	var label = K.Pack.PORTS[a.port] if a.op=="request" else p.defs[a.attr].name
	formula.open(p,a.expr,expected,phase.value,_set_formula.bind(a,i,creating),OPS[a.op]+" · "+label,false,_sample())


func _set_formula(x,_remove,a,i,creating):
	a.expr = x
	if creating: (alternate if branch.selected else pending).append(a)
	_show_rows(branch.selected)
	rows.select(i)
	hint.text = FormulaEditor.pretty(x,p)


func _claim_source(rule):
	var inputs = [rule.get("when"),rule.get("select",{}).get("where")]
	for a in rule.actions+rule.get("otherwise",[]): inputs.append(a.get("expr"))
	for x in inputs:
		var claims = K.Pack.claims(x)
		if claims: return [K.Pack.source_of(p,claims[0]),claims[0].back()]
	return []


func _commit():
	if not pending and not alternate and not editing: _add()
	if not pending and not alternate:
		hint.text = "请至少保留一个动作。"
		return
	var rid = editing if editing else K.A.uuid()
	var rule = p.rules.get(rid,{}).duplicate(true)
	for field in ["on","when","select","otherwise"]: rule.erase(field)
	rule.merge({"name":name_input.text.strip_edges(),"unit":p.units.keys()[unit.selected],"every":int(every.value),
		"stage":int(phase.value),"mode":MODES.keys()[consumption.selected],"actions":pending.duplicate(true)},true)
	if event.selected: rule.on = EVENTS.keys()[event.selected]
	query.write(rule,SCOPE.keys()[scope.selected],SCOPE)
	if query.issue:
		hint.text = query.issue
		return
	if alternate:
		if not rule.has("when"):
			hint.text = "否则分支需要设置规律条件。"
			return
		rule.otherwise = alternate.duplicate(true)
	var q = rule.get("select",{})
	if not q.has("id") and not q.get("path",[]):
		var prior = _claim_source(p.rules[editing]) if editing else []
		var next = _claim_source(rule)
		# 只跟随由实耗表达式自动生成的目标。保留作者明确指定的独立范围。
		if (not editing or prior!=next) and q.get("receipt",[])==prior:
			q.erase("receipt")
			if next: q.receipt = next
			if q: rule.select = q
			else: rule.erase("select")
	var draft = p.duplicate(true)
	draft.rules[rid] = rule
	if not editing: parent_shelf.add_feature(draft,{"rules":[rid],"name":rule.name})
	var issue = K.Pack.problem(draft)
	if issue:
		hint.text = issue
		return
	parent_shelf._present(parent_shelf.title.text,draft)
	parent_shelf.note.text = "已更新原规律，引用保留。" if editing else "已加入规律。可试跑一年查看结果。"
	hide()
