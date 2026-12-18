extends ConfirmationDialog
## 仅操作副本。树路径使用表达式数组下标，0 留给运算符。
const Pack = preload("res://simulation/genesis/package.gd")
const UI = preload("res://game/ui/observer_style.gd")
const SIGN = {"+":"＋","-":"−","*":"×","/":"÷","==":"＝","!=":"≠",">":"＞","<":"＜",">=":"≥","<=":"≤"}
const NAMES = {"+":"加","-":"减","*":"乘","/":"除","neg":"取负","abs":"绝对值","round":"四舍五入","floor":"向下取整","ceil":"向上取整",
	"sum":"求和","avg":"平均值","min":"最小值","max":"最大值","==":"等于","!=":"不等于",">":"大于","<":"小于",">=":"至少","<=":"至多",
	"and":"且","or":"或","not":"取反","concat":"拼接"}
const LEAVES = ["read","fact","actual"]
const SOURCES = ["数值","文本","真","假","无","目标属性","自身属性","目标读数","自身读数","前阶段实耗"]
var tree = Tree.new()
var preview = RichTextLabel.new()
var source = OptionButton.new()
var choice = OptionButton.new()
var literal = LineEdit.new()
var operator = OptionButton.new()
var hint = Label.new()
var focus_label = Label.new()
var p
var expr
var target_type
var phase
var path = []
var undo = []
var copied = []
var done
var remove_condition
var layout_mode = false
var sample = {}
var add_arg
var del_arg
var undo_button
var paste_button

func build(menu):
	UI.dialog(self,20)
	ok_button_text = "应用公式"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	confirmed.connect(_accept)
	var col = VBoxContainer.new()
	add_child(col)
	col.add_theme_constant_override("separation",13)
	col.add_child(preview)
	preview.custom_minimum_size = Vector2(860,88)
	UI.reading(preview,19)
	UI.rule(col)
	var body = menu.host._box(col,false,true,22)
	var left = menu.host._box(body,true,true,10)
	var row = menu.host._box(left,false,false,14)
	menu._text(row,"公式结构",19,menu.WHITE)
	row.add_spacer(false)
	undo_button = menu.plain_button(row,"撤销",_undo,16)
	menu.plain_button(row,"复制",func(): copied = [_current()]; paste_button.disabled = false,16)
	paste_button = menu.plain_button(row,"粘贴",func(): replace(_clone(copied[0])),16)
	left.add_child(tree)
	tree.custom_minimum_size = Vector2(426,352)
	tree.add_theme_constant_override("item_margin",25)
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.add_theme_font_size_override("font_size",17)
	tree.add_theme_constant_override("v_separation",3)
	tree.item_selected.connect(_picked)
	var right = menu.host._box(body,true,false,12)
	right.custom_minimum_size.x = 384
	right.add_child(focus_label)
	focus_label.add_theme_font_size_override("font_size",18)
	focus_label.clip_text = true
	row = menu.host._box(right,false,false,10)
	row.add_child(source)
	source.item_selected.connect(_source)
	for node in [choice,literal]:
		row.add_child(node)
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.fit_to_longest_item = false
	menu.plain_button(right,"替换选中项",_leaf,17,menu.MINT)
	UI.rule(right)
	row = menu.host._box(right,false,false,14)
	row.add_child(operator)
	operator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.plain_button(row,"外加一层",_wrap,17,menu.MINT)
	menu.plain_button(row,"改运算",_change_op,16)
	row = menu.host._box(right,false,false,16)
	add_arg = menu.plain_button(row,"追加参数",_append_arg,16)
	del_arg = menu.plain_button(row,"删除参数",_delete_arg,16)
	menu.plain_button(row,"交换前后",_swap,16)
	menu.plain_button(right,"只保留所选子式",func(): replace(_clone(_current()),[]),16)
	remove_condition = menu.plain_button(right,"取消这项条件",func(): done.call(null,true); hide(),16)
	col.add_child(hint)
	hint.clip_text = true
	hint.add_theme_font_size_override("font_size",16)

static func _clone(x):
	return x.duplicate(true) if x is Array else x

static func pretty(x,data):
	if x==null: return "无"
	if x is bool: return "真" if x else "假"
	if x is String: return "“"+x+"”"
	if not x is Array: return str(int(x)) if x==floor(x) and abs(x)<9e15 else str(x)
	var key = x[0]
	if key in ["read","fact"]:
		if key=="read" and data.get("layout",false): return "地块."+x[1]
		var label = Pack.FACTS[x[1]] if key=="fact" else data.defs[x[1]].name
		if key=="read" and data.defs.values().any(func(d):return d.name==label and not is_same(d,data.defs[x[1]])): label += "·"+x[1].left(6)
		return ("自身" if x.size()==3 and x[2]=="self" else "目标")+"."+label
	if key=="actual":
		var rid = Pack.source_of(data,x.slice(1))
		var rule = data.rules.get(rid,{})
		var what = ""
		for a in rule.get("actions",[])+rule.get("otherwise",[]):
			if a.op=="consume" and a.get("id")==x.back(): what = data.defs[a.attr].name
		return "实耗("+rule.get("name","")+"·"+what+"·"+x.back().left(6)+")"
	var args = []
	for part in x.slice(1): args.append(pretty(part,data))
	if key in ["and","or"] and args.size()>1: return "("+(" "+NAMES[key]+" ").join(args)+")"
	if SIGN.has(key): return "("+args[0]+" "+SIGN[key]+" "+args[1]+")"
	return NAMES[key]+"("+", ".join(args)+")"

func open(data,initial,expected,stage,callback,caption,condition=false,example={},layout=false):
	p = data
	expr = _clone(initial)
	target_type = expected
	phase = stage
	done = callback
	sample = example
	layout_mode = layout
	title = "公式编辑　·　"+caption
	remove_condition.visible = condition
	undo.clear()
	copied.clear()
	paste_button.disabled = true
	source.clear()
	operator.clear()
	for item in (["数值","地块读数"] if layout else SOURCES): source.add_item(item)
	for key in NAMES:
		if layout and key not in ["+","-","*","/","round","neg","abs","floor","min","max"]: continue
		operator.add_item((SIGN.get(key,"")+"  "+NAMES[key]).strip_edges())
		operator.set_item_metadata(operator.item_count-1,key)
	_refresh([])
	popup_centered(Vector2i(960,624))

func _source(index):
	choice.clear()
	literal.clear()
	literal.visible = index==0 or (index==1 and not layout_mode)
	literal.placeholder_text = "填数值" if index==0 else "允许空文本"
	choice.visible = not literal.visible and (index>=5 or layout_mode)
	if not choice.visible: return
	if index in [5,6] or layout_mode:
		for id in p.defs:
			_option(p.defs[id].name+("" if layout_mode else " · "+id.left(8)),["read",id,"self"] if index==6 else ["read",id])
	elif index in [7,8]:
		for k in Pack.FACTS: _option(Pack.FACTS[k],["fact",k,"self"] if index==8 else ["fact",k])
	else:
		for rid in p.rules:
			var r = p.rules[rid]
			if r.get("stage",1)>=phase: continue
			for a in r.actions+r.get("otherwise",[]):
				if a.op=="consume" and a.has("id"):
					var x = ["actual",rid,a.id]
					_option(pretty(x,p),x)

func _option(label,x):
	choice.add_item(label)
	choice.set_item_metadata(choice.item_count-1,x)

func _current(at=path):
	var result = expr
	for i in at: result = result[i]
	return result

func _picked():
	if not tree.get_selected(): return
	path = tree.get_selected().get_metadata(0)
	var x = _current()
	var composite = x is Array and x[0] not in LEAVES
	focus_label.text = "选中　"+(NAMES[x[0]] if composite else pretty(x,p))
	focus_label.tooltip_text = pretty(x,p)
	add_arg.disabled = layout_mode or not composite or x[0] not in Pack.F.GROUP
	del_arg.disabled = layout_mode or not path or _current(path.slice(0,-1))[0] not in Pack.F.GROUP
	if composite:
		for i in operator.item_count:
			if operator.get_item_metadata(i)==x[0]: operator.select(i)
	var index = 0
	if x is Array and not composite:
		if layout_mode: index = 1
		elif x[0]=="actual": index = 9
		else: index = (5 if x[0]=="read" else 7)+int(x.size()==3 and x[2]=="self")
	elif x is String: index = 1
	elif x is bool: index = 2 if x else 3
	elif x==null: index = 4
	source.select(index)
	_source(index)
	if literal.visible and not composite: literal.text = str(x)
	if choice.visible:
		for i in choice.item_count:
			var ref = choice.get_item_metadata(i)
			if ref==x or (x.size()==3 and x[2]=="target" and ref==x.slice(0,2)): choice.select(i)

func _draw_node(parent,x,at):
	var item = tree.create_item(parent)
	var composite = x is Array and x[0] not in LEAVES
	item.set_metadata(0,at)
	item.set_text(0,(NAMES[x[0]]+"   "+SIGN.get(x[0],"")) if composite else pretty(x,p))
	if composite:
		item.set_custom_color(0,Color("91e8cc"))
		for i in range(1,x.size()): _draw_node(item,x[i],at+[i])
	if path==at: item.select(0)

func _refresh(at):
	path = at
	tree.clear()
	_draw_node(null,expr,[])
	_picked()
	tree.scroll_to_item(tree.get_selected())
	undo_button.disabled = not undo
	preview.clear()
	preview.add_text(pretty(expr,p))
	var issue = Pack.formula_problem(expr,p,target_type,phase)
	hint.text = issue
	if not issue:
		var f = Pack.F.new()
		f.lookup = func(id,who): return sample.get(who,{}).get(id,p.defs[id].base)
		f.fact = func(_field,_who): return null
		var result = f.evaluate(expr)
		hint.text = "示算　"+(f.error if f.error else pretty(result,p))+"　·　按初值和空基准，业务读数为无，实耗为零"
		if layout_mode: hint.text = "地形、环境和随机读数来自分布时的母图。"
	hint.tooltip_text = hint.text
	hint.add_theme_color_override("font_color",Color("ffbb87") if issue else UI.MINT)

func replace(x,at=path):
	var before = _clone(expr)
	if at: _current(at.slice(0,-1))[at.back()] = _clone(x)
	else: expr = _clone(x)
	if not Pack.expression(expr,p):
		expr = before
		hint.text = "公式嵌套过深或引用不存在"
		return
	undo.append([before,path])
	if undo.size()>64: undo.pop_front()
	_refresh(at)

func _undo():
	if not undo: return
	var step = undo.pop_back()
	expr = step[0]
	_refresh(step[1])

func _leaf():
	if choice.visible:
		if choice.selected<0:
			hint.text = "没有可用来源。请检查阶段与已有定义。"
			return
		replace(choice.get_selected_metadata())
	elif source.selected==0:
		if not literal.text.is_valid_float() or not is_finite(literal.text.to_float()):
			hint.text = "请填写有限数值。"
			return
		replace(literal.text.to_float())
	elif source.selected==1: replace(literal.text)
	else: replace([true,false,null][source.selected-2])

func _wrap():
	var op = operator.get_selected_metadata()
	var x = [op,_current()]
	if op not in Pack.F.UNARY: x.append(true if op in ["and","or"] else ("" if op=="concat" else 1.0))
	replace(x)

func _change_op():
	var x = _current()
	if not x is Array or x[0] in LEAVES:
		hint.text = "选中运算节点后更改，或用「外加一层」保留当前值。"
		return
	var op = operator.get_selected_metadata()
	if (op in Pack.F.UNARY and x.size()!=2) or ((op in Pack.F.BINARY or layout_mode) and op not in Pack.F.UNARY and x.size()!=3):
		hint.text = "参数数量不符。请先调整参数数量。"
		return
	replace([op]+x.slice(1))

func _append_arg():
	replace(_current()+[null])

func _delete_arg():
	var parent = path.slice(0,-1)
	var x = _current(parent).duplicate()
	x.remove_at(path.back())
	replace(x,parent)

func _swap():
	var at = path.slice(0,-1) if path else []
	var x = _current(at)
	if not x is Array or x[0] in LEAVES or x.size()<3: return
	x = x.duplicate()
	var i = path.back() if path else 1
	var j = i-1 if i>1 else 2
	var v = x[i]
	x[i] = x[j]
	x[j] = v
	replace(x,at)

func _accept():
	var issue = Pack.formula_problem(expr,p,target_type,phase)
	if issue:
		hint.text = issue
		return
	if layout_mode and not preload("res://map/tile_generator.gd").code(location_formula(expr)):
		hint.text = "位置评分公式无效或超过 240 字，请精简后再试。"
		return
	if not expr is Array and expr!=null and not Pack.A.accepts(target_type,expr):
		hint.text = "请检查整数范围或枚举选项。"
		return
	done.call(_clone(expr),false)
	hide()


# 地图库沿用地形求值器。后缀码还原为可编辑的树，提交时只写回原语法。
static func location_formula(x):
	if not x is Array: return str(x)
	match x[0]:
		"read": return "A."+x[1]
		"neg": return "(-"+location_formula(x[1])+")"
		"+","-","*","/": return "("+location_formula(x[1])+x[0]+location_formula(x[2])+")"
	var args = []
	for part in x.slice(1): args.append(location_formula(part))
	return x[0]+"("+",".join(args)+")"


func location(field,caption):
	var generator = preload("res://map/tile_generator.gd")
	var data = Pack.blank()
	data.layout = true
	for key in generator.INPUTS: data.defs[key] = {"name":key,"type":"real","base":null}
	var stack = []
	for token in generator.code(field.text):
		if token is Array: stack.append(["read",token[1]])
		elif token is float: stack.append(token)
		else:
			var last = stack.pop_back()
			if token in Pack.F.UNARY: stack.append([token,last])
			else: stack.append([token,stack.pop_back(),last])
	var start = stack.back() if stack else ["read","随机"]
	if not Pack.expression(start,data): start = ["read","随机"]
	open(data,start,"real",1,func(x,_clear):field.text = location_formula(x),caption,false,{},true)
	if not stack: hint.text = "当前输入无法解析，暂以随机值起草。取消会保留原文。"
