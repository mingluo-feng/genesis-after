extends "res://game/editors/editor_base.gd"
## 三类来源共用同一份规则格式。取消、校验失败均不触碰上层草稿。
const Rules = preload("res://simulation/tiles/feedback.gd")
const PLACES = {"种族":"本族有居民的地区","国家":"本国当前管辖的地区","实体":"留有遗留物或活动强度的地区"}
const EXAMPLES = {"种族":["森林共生","增加属性","植被","A.本族人口 * 0.01","100 - B.植被"],
	"国家":["涵养土壤","增加属性","地力","min(3, A.人口 / 100)","95 - B.地力"],
	"实体":["沉积侵蚀","减少属性","地力","min(2, A.遗留量 * 0.01)","B.地力 - 20"]}
var kind
var draft
var selected = -1
var callback
var title
var items = ItemList.new()
var form
var guide
var notice
var copy_button
var delete_button
var fields = {}


func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg = PanelContainer.new()
	bg.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),24,0,Color.TRANSPARENT))
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = _box(bg,false,16)
	title = _label(page,"地块影响",26,UI.WHITE)
	var body = _box(page,true,14)
	body.size_flags_vertical = FILL
	var left = _column(body,0.82)
	_label(left,"年末规律",20,UI.WHITE)
	_list(left,items)
	items.item_selected.connect(_select)
	var tools = _box(left,true)
	_action(tools,"新增",_add.bind(false))
	copy_button = _action(tools,"复制",_add.bind(true))
	delete_button = _action(tools,"删除",_remove)
	form = _column(body,1.21)
	var right = _column(body,1.0)
	_label(right,"公式与结算",20,UI.WHITE)
	guide = _label(right,"",17)
	guide.clip_text = false
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.add_theme_constant_override("line_spacing",6)
	var footer = _box(page,true,12)
	notice = _label(footer,"",17,UI.MINT)
	_action(footer,"取消",cancel)
	_action(footer,"检查",_validate)
	_action(footer,"应用到草稿",_apply,"forward")


func edit(source,rows,done):
	kind = source
	callback = done
	draft = rows.duplicate(true)
	title.text = kind+" · 地块影响　 /　"+PLACES[kind]
	show()
	move_to_front()
	_refresh(0)


func cancel():
	hide()
	callback = Callable()


func _refresh(index):
	items.clear()
	for r in draft: items.add_item(("●  " if r.enabled else "○  ")+r.name)
	_select(mini(index,draft.size()-1))


func _add(copy):
	if draft.size()>=Rules.LIMIT:
		notice.text = "每个来源最多 8 条规律"
		return
	var ex = EXAMPLES[kind]
	var r = draft[selected].duplicate(true) if copy else {"name":ex[0],"enabled":true,"every":1,
		"until":0,"condition":ex[4],"op":ex[1],"field":ex[2],"to":"","amount":ex[3]}
	var stem = r.name.left(20)
	var n = 1
	while draft.any(func(other):return other.name==r.name):
		n += 1
		r.name = stem+str(n)
	draft.append(r)
	_refresh(draft.size()-1)


func _remove():
	draft.remove_at(selected)
	_refresh(selected)


func _line(key,label):
	_label(form,label)
	var input = LineEdit.new()
	input.text = str(draft[selected][key])
	_field(form,input)
	fields[key] = input
	input.text_changed.connect(func(value):
		draft[selected][key] = value.strip_edges()
		_validate())


func _years(parent,key,label):
	var col = _box(parent)
	col.size_flags_horizontal = FILL
	_label(col,label)
	var n = SpinBox.new()
	n.min_value = int(key=="every")
	n.max_value = 9999
	n.value = draft[selected][key]
	_field(col,n)
	fields[key] = n
	n.value_changed.connect(func(value):
		draft[selected][key] = int(value)
		_validate())


func _select(index):
	selected = index
	fields.clear()
	for node in form.get_children():
		form.remove_child(node)
		node.queue_free()
	copy_button.disabled = index<0
	delete_button.disabled = index<0
	guide.text = "每到指定年份，在%s执行一次。截止年填 0 表示一直有效。\n\n可用读数\n%s\n\nB.植被、B.地力和 B.灵气等读取本地属性。缺少读数会跳过并记录原因。\n\n条件结果大于 0 时提交申请。公式可用四则运算和 min、max、floor、round、abs。\n\n同年申请共用地块余额，新增量从下一年起可用。实际变化可在地区详情查看。" % [PLACES[kind],"、".join(Rules.fields(kind).map(func(k):return "A."+k))]
	if index<0:
		_label(form,"还没有地块影响",21,UI.WHITE)
		var tip = _label(form,"点「新增」从「"+EXAMPLES[kind][0]+"」示例开始。",17)
		tip.clip_text = false
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_action(form,"添加示例",_add.bind(false))
		notice.text = "没有规律时，地块按原有方式演化。"
		return
	items.select(index)
	var r = draft[index]
	var head = _box(form,true)
	_label(head,"作用设置",20,UI.WHITE)
	var enabled = CheckButton.new()
	enabled.text = "启用"
	enabled.button_pressed = r.enabled
	enabled.toggled.connect(func(on):
		r.enabled = on
		_validate())
	head.add_child(enabled)
	_line("name","规律名称")
	var years = _box(form,true)
	_years(years,"every","周期（年）")
	_years(years,"until","截止年（含）")
	_line("condition","触发条件　·　填 1 表示始终执行")
	_label(form,"基本操作")
	var mode = OptionButton.new()
	for op in Rules.OPS: mode.add_item(op)
	mode.select(Rules.OPS.find(r.op))
	UI.picker(mode)
	_field(form,mode)
	fields.op = mode
	mode.item_selected.connect(_operation)
	_line("field","自然实体编号" if r.op=="产生实体" else ("来源库存" if r.op=="转移资源" else "地块属性"))
	if r.op=="转移资源": _line("to","目标库存")
	_line("amount","申请数量公式")
	var hint = "可填写植被、地力或当地普通存量名称。植被和地力范围为 0～100。"
	if r.op=="转移资源": hint = "同区等量转移两项普通库存，或在地下水和土壤水之间转移（毫米·格）。"
	if r.op=="产生实体": hint = "填写用地与设施定义中的自然覆盖编号，如 grove（自然林）。每单位占一格。"
	var note = _label(form,hint,16,UI.MINT)
	note.clip_text = false
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_validate()


func _operation(index):
	var r = draft[selected]
	var old = r.op
	r.op = Rules.OPS[index]
	r.to = ""
	if r.op=="转移资源":
		r.field = "地下水"
		r.to = "土壤水"
	elif r.op=="产生实体": r.field = "grove"
	elif old in ["转移资源","产生实体"]: r.field = "植被"
	_select(selected)


func _validate():
	if selected>=0:
		var r = draft[selected]
		items.set_item_text(selected,("●  " if r.enabled else "○  ")+r.name)
	var issue = Rules.problem(draft,kind)
	notice.text = issue if issue else "已检查 %d 条规律　·　仅随%s草稿保存" % [draft.size(),kind]
	notice.add_theme_color_override("font_color",Color("ffaf98") if issue else UI.MINT)
	return not issue


func _apply():
	if not _validate(): return
	callback.call(draft.duplicate(true))
	cancel()
