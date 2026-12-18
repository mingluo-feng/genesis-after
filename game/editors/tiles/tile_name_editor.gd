extends VBoxContainer
## 编辑作品副本。没有 naming 的旧作品保留原名，空方案使用作品自带后缀。
const Names = preload("res://simulation/tiles/tile_names.gd")
const UI = preload("res://game/ui/observer_style.gd")
var studio
var mode = OptionButton.new()
var inputs = {}
var field = OptionButton.new()
var op
var threshold
var conflict
var form
var examples
var note
var reset
var custom = false


func _line(parent,key,caption,example):
	var row = studio.host._box(parent,false,false,12)
	studio.menu._text(row,caption,18,UI.TEXT).custom_minimum_size.x = 120
	var edit = LineEdit.new()
	row.add_child(edit)
	edit.placeholder_text = example
	edit.max_length = 32 if key=="pattern" else 128
	edit.custom_minimum_size.y = 39
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size",18)
	edit.text_changed.connect(studio._changed)
	inputs[key] = edit


func build(editor):
	studio = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",12)
	var bar = studio.host._box(self,false,false,16)
	studio.menu._text(bar,"地块命名",24,UI.WHITE)
	studio._picker(bar,mode,180)
	for item in ["沿用原名","作品词库","自定义"]: mode.add_item(item)
	mode.item_selected.connect(_switch)
	bar.add_spacer(false)
	reset = UI.action(bar,"重置为作品词库",_reset,164,17)
	note = studio.menu._text(self,"",16,UI.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.rule(self)
	form = studio.host._box(self,true,false,10)
	_line(form,"first","词根　{甲}","琉璃、碎晶、白晶")
	_line(form,"last","后缀　{乙}","原谷野")
	_line(form,"pattern","组合格式","{甲}{乙} 或 {甲}之地")
	studio.menu._text(form,"连写按单字取词，多字词用顿号分隔。只有一个多字词时，末尾也加顿号。",16,UI.DIM)
	var row = studio.host._box(form,false,false,12)
	studio.menu._text(row,"换词条件",18,UI.TEXT).custom_minimum_size.x = 120
	studio._picker(row,field,200)
	field.item_selected.connect(_condition)
	op = studio._choice(row,Names.Words.OPS,"<",88)
	threshold = studio._number(row,30,0,100)
	_line(form,"alt","条件词根","满足条件时替换 {甲}，例如 霜雪冰")
	row = studio.host._box(form,false,false,12)
	studio.menu._text(row,"遇到重名",18,UI.TEXT).custom_minimum_size.x = 120
	conflict = studio._choice(row,["先换词，耗尽后加序号","直接加序号"],"先换词，耗尽后加序号",260)
	examples = studio.menu._text(self,"",19,UI.MINT)
	examples.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _defaults():
	return Names.defaults("").merged({"last":studio.parameter_editor.suffix.text},true)


func _fields():
	return [""]+studio.Types.conditions()+studio._keys()


func _options(index):
	field.clear()
	field.add_item("不限")
	for title in _fields().slice(1): field.add_item(title if title else "待命名")
	field.select(maxi(0,index))
	threshold.max_value = 1000000 if index>studio.Types.conditions().size() else 100


func rename_fields(removed):
	var index = field.selected
	if removed>=0 and index>studio.Types.conditions().size()+1+removed: index-=1
	_options(index)


func uses(key):
	return mode.selected==2 and field.selected>0 and field.text==key


func _condition(index):
	threshold.max_value = 1000000 if index>studio.Types.conditions().size() else 100
	refresh()
	studio._changed()


func _fill(rule):
	inputs.first.text = rule.first
	inputs.last.text = rule.last
	inputs.pattern.text = rule.pattern
	conflict.select(0 if rule.retry else 1)
	var c = rule.condition
	_options(_fields().find(c.get("field","")))
	op.select(Names.Words.OPS.find(c.get("op","<")))
	threshold.set_value_no_signal(c.get("threshold",30))
	inputs.alt.text = c.get("first","")


func load_rule(d):
	custom = not d.get("naming",{}).is_empty()
	mode.select(2 if custom else (1 if d.has("naming") else 0))
	_fill(d.naming if custom else _defaults())
	refresh()


func _reset():
	_fill(_defaults())
	custom = true
	refresh()
	studio._changed()


func _switch(index):
	if index==2 and not custom: _reset()
	else:
		refresh()
		studio._changed()


func draft():
	if mode.selected!=2: return {}
	var rule = {"first":inputs.first.text,"last":inputs.last.text,"pattern":inputs.pattern.text,
		"condition":{},"retry":conflict.selected==0}
	if field.selected>0:
		rule.condition = {"field":field.text,"op":op.text,"threshold":int(threshold.value),"first":inputs.alt.text}
	return rule


func refresh():
	var editing = mode.selected==2
	reset.visible = editing
	form.visible = editing
	note.text = ["保留底图地名。修改地块作品名称不会改变地区名称。",
		"使用地块参数中填写的地名后缀。可切到「自定义」修改副本。",
		"开局分配地块后取名，仅使用开局环境和属性。地貌变化或易主后保留原名。"][mode.selected]
	op.visible = field.selected>0
	threshold.visible = op.visible
	inputs.alt.get_parent().visible = op.visible
	preview()


func preview():
	examples.text = ""
	if mode.selected<=0: return
	var rule = draft() if mode.selected==2 else _defaults()
	var issue = Names.problem(rule,_fields().slice(1))
	if issue:
		examples.text = issue
		return
	var env = studio.sample.get_selected_metadata()
	if not env: return
	var values = {}
	for item in studio.fields: values[item.key.text.strip_edges()] = item.amount.value
	var used = {}
	var labels = []
	for id in range(1,7): labels.append(Names.pick("样地",id,rule,env,values,used))
	var source = "条件词根" if Names.matches(rule.condition,env,values) else "默认词根"
	var summary = "词根　"+rule.first+"\n后缀　"+rule.last+"\n\n" if mode.selected==1 else ""
	examples.text = summary+"样地预览 · "+source+"　　"+"　".join(labels)
