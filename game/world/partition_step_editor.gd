extends VBoxContainer
## 每行是一段可独立启停的地图操作。公式和操作随草稿保存，试算摘要不进入方案。
const S = preload("res://map/partition_steps.gd")
const UI = preload("res://game/ui/observer_style.gd")
var editor
var steps = []
var index = -1
var add = OptionButton.new()
var list = ItemList.new()
var enabled = CheckBox.new()
var title = LineEdit.new()
var op = OptionButton.new()
var expression = LineEdit.new()
var condition = LineEdit.new()
var hint
var summary
var up
var down
var duplicate_button
var remove
var updating = false
var trace = {}
var fields = []
var inputs = []
var attributes = []


func build(owner_editor):
	editor = owner_editor
	var host = editor.host
	var menu = editor.menu
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",9)
	var bar = host._box(self,false,false,6)
	var labels = S.OPS.values().map(func(spec):return spec[0])
	editor._picker(bar,add,["＋ 添加步骤"]+labels,157)
	add.item_selected.connect(func(i):
		add.select(0)
		if i: insert(S.OPS.keys()[i-1]))
	bar.add_spacer(false)
	duplicate_button = UI.action(bar,"复制",copy_step,65,17)
	up = UI.action(bar,"上移",move.bind(-1),65,17)
	down = UI.action(bar,"下移",move.bind(1),65,17)
	remove = UI.action(bar,"删除",erase_step,65,17)
	add_child(list)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.custom_minimum_size.y = 132
	list.add_theme_font_size_override("font_size",17)
	list.add_theme_constant_override("v_separation",9)
	list.allow_reselect = true
	UI.index_list(list)
	list.item_selected.connect(select_step)
	UI.rule(self)
	var row = host._box(self)
	row.add_child(enabled)
	UI.check(enabled)
	enabled.text = "启用"
	enabled.toggled.connect(_change.bind("enabled"))
	editor._picker(row,op,labels,198)
	op.item_selected.connect(_switch_op)
	editor._line(row,title,"步骤名称",20)
	title.text_changed.connect(_change.bind("name"))
	for type in ["when","expr"]:
		row = host._box(self)
		var is_gate = type=="when"
		menu._text(row,"条件" if is_gate else "公式",17,UI.TEXT)
		var field = condition if is_gate else expression
		editor._line(row,field,"大于 0 执行，留空对全部地块执行" if is_gate else "填写数值公式",240)
		field.text_changed.connect(_change.bind(type))
		var picker = OptionButton.new()
		editor._picker(row,picker,["插入字段"],116)
		picker.get_popup().max_size.y = 360
		picker.item_selected.connect(_insert_field.bind(picker,field))
		fields.append(picker)
	hint = editor._info(self,"")
	summary = menu._text(self,"",16,UI.MINT)
	summary.clip_text = true


func load_steps(data):
	steps = data.duplicate(true)
	trace = {}
	_refresh(0,false)


func _refresh(pos,changed=true):
	if changed: trace = {}
	list.clear()
	for i in steps.size():
		list.add_item("")
		_label(i)
	select_step(clampi(pos,0,steps.size()-1) if steps else -1)
	if changed: editor._queue()


func _label(i):
	var s = steps[i]
	var info = S.OPS[s.op][0] if s.name!=S.OPS[s.op][0] and s.op!="value" else s.expr
	var suffix = "　·　"+info if info else ""
	list.set_item_text(i,"%02d　%s%s%s" % [i+1,"" if s.enabled else "已停用　",s.name,suffix])
	list.set_item_tooltip(i,s.name+"　"+trace.get(s.id,"")+("\n条件　"+s.when if s.when else "")+"\n"+s.expr)
	list.set_item_custom_fg_color(i,UI.TEXT if s.enabled else UI.DIM.darkened(0.28))


func select_step(i):
	index = i
	up.disabled = i<=0
	down.disabled = i<0 or i==steps.size()-1
	remove.disabled = i<0
	add.disabled = steps.size()>=S.LIMIT
	duplicate_button.disabled = i<0 or add.disabled
	title.get_parent().visible = i>=0
	condition.get_parent().hide()
	expression.get_parent().hide()
	if i<0:
		hint.text = "添加布点、划界和相邻等操作，按列表顺序执行。"
		summary.text = ""
		return
	list.select(i)
	list.ensure_current_is_visible()
	var s = steps[i]
	updating = true
	title.text = s.name
	title.tooltip_text = "后续公式使用 A."+s.name if s.op=="value" else "步骤名称"
	enabled.set_pressed_no_signal(s.enabled)
	op.select(S.OPS.keys().find(s.op))
	condition.text = s.when
	expression.text = s.expr
	condition.get_parent().visible = s.op in S.OBJECT_OPS
	expression.get_parent().visible = not S.OPS[s.op][1].is_empty()
	var available = S.TILE.duplicate()
	for j in i:
		if steps[j].enabled: S.outputs(available,steps[j])
	for attr in attributes: available.append("图_"+attr)
	inputs = S.inputs(s.op,available)
	for picker in fields:
		picker.clear()
		picker.add_item("插入字段")
		for name in inputs: picker.add_item("A."+name)
	hint.text = S.OPS[s.op][2]
	if s.op in S.OBJECT_OPS:
		hint.text+=" 可用 A.图_属性名 读取作品初值，缺项取 0。"
	if s.expr or s.op in S.OBJECT_OPS:
		hint.text+=" 支持四则、min、max、abs、round、floor。"
	updating = false
	_summary()


func _insert_field(i,picker,field):
	if not i: return
	var token = picker.get_item_text(i)
	picker.select(0)
	field.grab_focus()
	field.insert_text_at_caret(token)
	_change(field.text,"when" if field==condition else "expr")


func _change(value,key):
	if updating or index<0: return
	steps[index][key] = value
	_label(index)
	trace = {}
	_summary()
	editor._queue()


func _switch_op(i):
	if updating or index<0: return
	var s = steps[index]
	var key = S.OPS.keys()[i]
	if key==s.op: return
	var fresh = S.make(key,s.id)
	fresh.enabled = s.enabled
	if s.name!=S.OPS[s.op][0] and s.op!="value": fresh.name = s.name
	steps[index] = fresh
	_refresh(index)


func insert(key):
	if steps.size()>=S.LIMIT: return
	steps.insert(index+1,S.make(key))
	_refresh(index+1)


func copy_step():
	if index<0 or steps.size()>=S.LIMIT: return
	var s = steps[index].duplicate(true)
	s.id = Crypto.new().generate_random_bytes(8).hex_encode()
	s.name = s.name.left(18)+"副本"
	steps.insert(index+1,s)
	_refresh(index+1)


func move(delta):
	var dest = index+delta
	if index<0 or dest<0 or dest>=steps.size(): return
	var row = steps.pop_at(index)
	steps.insert(dest,row)
	_refresh(dest)


func erase_step():
	if index<0: return
	steps.remove_at(index)
	_refresh(index)


func results(data):
	trace = data
	for i in steps.size(): _label(i)
	_summary()


func _summary():
	if index<0: return
	var s = steps[index]
	summary.text = "第 %d 步　·　%s" % [index+1,trace.get(s.id,"等待试算") if s.enabled else "已停用"]
