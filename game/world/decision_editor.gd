extends ConfirmationDialog
## 基底草稿的二级副本。表单和源码共用一份定义，校验成功才交还父窗口。
const UI = preload("../ui/observer_style.gd")
const Form = preload("action_form.gd")
const Model = preload("../../simulation/economy/world_basis.gd")
const Catalog = preload("../../simulation/decision/catalog.gd")
const Production = preload("../../simulation/economy/production.gd")
const MODES = {"legacy":"沿用旧流程","suggest":"仅生成建议","apply":"按供需行动"}
var editor
var pack
var data
var body
var note
var code
var source
var mode_picker
var controls = {}


func build(parent):
	editor = parent
	parent.add_child(self)
	title = "国家自动决策 · 供需试验"
	dialog_hide_on_ok = false
	ok_button_text = "应用到基底草稿"
	cancel_button_text = "取消"
	UI.dialog(self,20)
	UI.button(get_cancel_button())
	var host = editor.panel.host
	var box = host._box(self,true,true,12)
	var bar = host._box(box,false,false,10)
	host._label(bar,"决策方式",17,"text")
	mode_picker = Form._picker(bar,MODES,"legacy",func(v):data.mode=v)
	UI.action(bar,"加入工坊示例",example,145,16)
	source = UI.action(bar,"编辑源码",toggle,118,16)
	UI.rule(box)
	body = ScrollContainer.new()
	box.add_child(body)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.scroll(body.get_v_scroll_bar())
	code = CodeEdit.new()
	box.add_child(code)
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.add_theme_font_size_override("font_size",17)
	note = host._label(box,"",16,"text_dim",true)
	confirmed.connect(apply)


func edit():
	if not editor._leave(): return
	pack = editor.draft.duplicate(true)
	data = pack.get("decision",Model.Supply.defaults())
	if not pack.has("decision"):
		data.mode = "legacy"
		data.weights = "fixed"
	refresh()
	popup_centered(Vector2i(890,620))


func line(parent,text):
	var row = editor.panel.host._box(parent,false,false,8)
	if text: editor.panel.host._label(row,text,16,"text")
	return row


func heading(parent,text):
	UI.rule(parent)
	var label = editor.panel.host._label(parent,text,17,"text")
	label.add_theme_color_override("font_color",UI.MINT)


func hint(parent,text):
	editor.panel.host._label(parent,text,15,"text_dim",true)


func refresh():
	code.hide()
	body.show()
	source.text = "编辑源码"
	mode_picker.disabled = false
	mode_picker.select(MODES.keys().find(data.mode))
	controls.clear()
	note.text = "仅影响新开局。需求与生产在三种模式下都照常结算。"
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var box = editor.panel.host._box(body,true,false,10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading(box,"产业分配与居民需求")
	Form._picker(line(box,"世界产业权重"),{"fixed":"固定份额","target":"参考目标"},data.get("weights","fixed"),func(v):data.weights=v)
	hint(box,"口粮沿用地区规则。下列补给品按每百人每年计算，设为零可取消需求。")
	var goods = {}
	for id in pack.stores:
		if id in Model.STORES: continue
		var title_text = pack.stores[id].name
		goods[id] = title_text
		var bar = line(box,title_text)
		controls[id] = Form._spin(bar,data.needs.get(id,0),0,10000,func(n):
			if n: data.needs[id] = n
			else: data.needs.erase(id))
		hint(bar,id)
	if not goods: hint(box,"可在「资源与成长点」新增资源，或加入工坊示例。")
	heading(box,"工坊与生产权")
	hint(box,"每个工班从国库消耗 1 单位原料。先扣动员，再安排工班，其余人手分给普通产业。默认工坊在首都以外，限境内或相邻。")
	var scopes = {"owner":"正式归属"}
	scopes.merge(data.relations)
	for id in data.relations:
		var name_edit = LineEdit.new()
		line(box,"关系 · "+id).add_child(name_edit)
		name_edit.text = data.relations[id]
		name_edit.max_length = 12
		name_edit.text_changed.connect(func(v):data.relations[id]=v)
	for id in data.recipes:
		var r = data.recipes[id]
		var bar = line(box,"每班")
		Form._spin(bar,r.workers,1,10000,func(v):r.workers=v)
		hint(bar,"人")
		Form._picker(bar,goods,r.input,func(v):r.input=v)
		hint(bar,"制成")
		Form._spin(bar,r.yield,1,10000,func(v):r.yield=v)
		Form._picker(bar,goods,r.output,func(v):r.output=v)
		bar = line(box,"生产条件")
		Form._picker(bar,scopes,r.scope,func(v):r.scope=v)
		UI.action(bar,"移除工坊",func():
			data.recipes.erase(id)
			refresh(),110,16)
	var add = line(box,"")
	UI.action(add,"新增关系",func():
		data.relations[_id("link")] = "使用权"+str(data.relations.size()+1)
		refresh(),114,16)
	UI.action(add,"新增工坊",func():
		data.recipes[_id("shop")] = {"input":goods.keys()[0],"output":goods.keys()[1],"workers":1,"yield":1,"scope":"owner","sites":[]}
		refresh(),114,16).disabled = goods.size()<2
	heading(box,"边地行动成功后")
	hint(box,"费用、判定与迁入人数上限在行动模板调整。建立关系不改变归属。")
	for id in pack.templates:
		if pack.templates[id].type!="expand": continue
		var bar = line(box,pack.templates[id].name)
		var options = {"owner":"易主","migrate":"迁入"}
		for key in data.relations: options["right/"+key] = "建立"+data.relations[key]
		var ops = Model.Templates.sequence(pack.templates[id],id,data)
		var grid = GridContainer.new()
		grid.columns = 3
		bar.add_child(grid)
		for key in options:
			var check = CheckBox.new()
			grid.add_child(check)
			check.text = options[key]
			check.button_pressed = key in ops
			check.toggled.connect(func(on):
				if on: ops.append(key)
				else: ops.erase(key)
				data.operations[id] = options.keys().filter(func(k):return k in ops))
	heading(box,"国家指令")
	hint(box,"依次设置指定行动、同分偏好与禁令。指定行动受阻时停在该环节。源码中的 shares 可按产业编号指定份额。")
	var actions = {"":"自主选择"}
	for id in pack.templates: actions[id] = pack.templates[id].name
	for cid in editor.panel.bundled:
		if not editor.panel.Packs.needs_capital(editor.panel.bundled[cid]): continue
		var row = line(box,editor.panel.bundled[cid].name)
		Form._picker(row,actions,data.get("countries",{}).get(cid,{}).get("action",""),func(v):
			var country = data.get_or_add("countries",{}).get_or_add(cid,{})
			if v: country.action = v
			else: country.erase("action"))
		var prefs = actions.merged({"":"无偏好"},true)
		Form._picker(row,prefs,data.get("countries",{}).get(cid,{}).get("prefer",""),func(v):
			var country = data.get_or_add("countries",{}).get_or_add(cid,{})
			if v: country.prefer = v
			else: country.erase("prefer"))
		var bans = MenuButton.new()
		row.add_child(bans)
		bans.tooltip_text = cid
		var blocked = data.get("countries",{}).get(cid,{}).get("ban",[]).duplicate()
		bans.text = "禁止 %d 项"%blocked.size()
		var popup = bans.get_popup()
		popup.hide_on_checkable_item_selection = false
		for id in pack.templates:
			popup.add_check_item(actions[id])
			popup.set_item_checked(popup.item_count-1,id in blocked)
		popup.index_pressed.connect(func(i):
			var action = pack.templates.keys()[i]
			if action in blocked: blocked.erase(action)
			else: blocked.append(action)
			popup.set_item_checked(i,action in blocked)
			bans.text = "禁止 %d 项"%blocked.size()
			data.get_or_add("countries",{}).get_or_add(cid,{}).ban = blocked)
	UI.action(box,"查看依据",explain,120,16)


func _id(prefix):
	return prefix+"_"+Crypto.new().generate_random_bytes(5).hex_encode()


func example():
	if code.visible:
		note.text = "请先校验源码。"
		return
	if pack.stores.has("custom_tide") or pack.stores.has("custom_salt") or pack.templates.has("act_lease") or pack.templates.has("act_claim") or data.relations.has("lease") or data.recipes.has("mill"):
		note.text = "示例编号已存在，原稿未改动。"
		return
	pack.stores.custom_tide = Model.store_row("潮露")
	pack.stores.custom_tide.change = "1"
	pack.stores.custom_salt = Model.store_row("盐晶")
	pack.stores.custom_salt.start = 100
	data.needs.custom_tide = 20
	data.relations.lease = "使用权"
	data.recipes.mill = {"input":"custom_salt","output":"custom_tide","workers":1,"yield":2,"scope":"lease","sites":[]}
	for id in ["act_lease","act_claim"]:
		var a = Model.Templates.row("expand")
		a.name = "签约" if id=="act_lease" else "划界"
		a.mode = "always"
		a.explored = false
		a.area = "land"
		a.costs = {}
		pack.templates[id] = a
	data.operations.act_lease = ["right/lease"]
	data.operations.act_claim = ["owner"]
	data.mode = "apply"
	refresh()


func toggle():
	if code.visible:
		var parsed = JSON.parse_string(code.text)
		var issue = Model.problem(pack.merged({"decision":parsed},true),editor.recipes)
		if issue:
			note.text = issue
			return
		data = parsed
		refresh()
		return
	code.text = JSON.stringify(data,"  ",false)
	code.show()
	body.hide()
	source.text = "校验并返回"
	mode_picker.disabled = true


func explain():
	var preview = pack.merged({"decision":data},true)
	var issue = Model.problem(preview,editor.recipes)
	if issue:
		note.text = issue
		return
	var index = Catalog.new(Model.new(preview),Production.new(editor.recipes),data)
	var lines = []
	for id in ["food"]+data.needs.keys():
		var result = index.opportunities(id)
		var names = result.actions.map(func(k):return pack.templates[k].name)
		lines.append(pack.stores[id].name+" → "+("、".join(names) if names else "没有关联行动"))
	note.text = "可能影响供给，仍须核对现场条件。"+"　".join(lines)


func apply():
	if code.visible:
		toggle()
		if code.visible: return
	var next = pack.merged({"decision":data},true)
	if data.get("weights","fixed")=="fixed": next.decision.erase("weights")
	if data==Model.Supply.defaults().merged({"mode":"legacy"},true): next.erase("decision")
	var issue = Model.problem(next,editor.recipes)
	if issue:
		note.text = issue
		return
	editor.draft = next.duplicate(true)
	editor._page(3)
	hide()
