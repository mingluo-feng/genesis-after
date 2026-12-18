extends HBoxContainer
const Plan = preload("res://map/group_plan.gd")
const Rules = Plan.Distribution
const Space = preload("res://map/group_space.gd")
const Diagram = preload("distribution_diagram.gd")
const UI = preload("res://game/ui/observer_style.gd")
const Library = preload("workshop_library.gd")
var ed
var plan
var types
var selected
var group = ""
var zone = ""
var library = false
var rows
var details
var source_picker
var scope_picker
var list_mode
var catalog
var pool
var scopes
var diagram = Diagram.new()
var feedback
var stats
var trial_button
var file = FileDialog.new()
var export_mode = false
var worker = Thread.new()
var token = 0
var running = 0
var timer = Timer.new()
var simulate = false
var dirty = false
var focus_rule = true


func build(editor):
	ed = editor
	plan = ed.draft
	types = ed.panel.world_tiles
	pool = Rules.choices(plan,types)
	scopes = Rules.zones(plan)
	var first = plan.rows.filter(func(r):return r.enabled)
	if first: group = "g/"+first[0].id
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",12)
	var left = ed._sheet(self,274)
	list_mode = ed._picker(left,["按分组查看","全部规律库"],0,0,_mode)
	scope_picker = ed._picker(left,scopes.values(),0,0,_scope)
	source_picker = ed._picker(left,pool.values(),maxi(0,pool.keys().find(group)),0,_source)
	var bar = ed.host._box(left)
	ed._label(bar,"分布规律",19,UI.MINT)
	bar.add_spacer(false)
	ed._button(bar,"＋ 新增",add_rule,86,16)
	rows = ed._scroll(left)
	UI.rule(left)
	catalog = ed._picker(left,["载入已保存的规律"],0,0,_load)
	_catalog()
	bar = ed.host._box(left)
	for entry in [["保存",_store],["导入",_file.bind(false)],["导出",_file.bind(true)]]:
		ed._button(bar,entry[0],entry[1],0,16).size_flags_horizontal = SIZE_EXPAND_FILL
	var center = ed._sheet(self)
	bar = ed.host._box(center)
	ed._label(bar,"分布预览",20,UI.MINT)
	bar.add_spacer(false)
	ed._picker(bar,["规律","分组","地块","区域","邻接"],0,104,func(i):
		focus_rule = i==0
		diagram.mode=["分组","分组","地块","区域","邻接"][i]
		_focus())
	trial_button = ed._button(bar,"重新试排",_trial,102,16)
	diagram.size_flags_vertical = SIZE_EXPAND_FILL
	diagram.clip_contents = true
	center.add_child(diagram)
	diagram.painted.connect(_changed)
	diagram.picked.connect(_picked)
	stats = ed._hint(center,"")
	stats.custom_minimum_size.y = 48
	UI.rule(center)
	bar = ed.host._box(center)
	ed._label(bar,"初始排列",16)
	ed._picker(bar,Plan.ORDER,plan.order,152,func(i):plan.order=i; _changed())
	bar.add_spacer(false)
	ed._button(bar,"换种子试排",_roll,112,16)
	feedback = ed._hint(center,"")
	feedback.custom_minimum_size.y = 42
	var right = ed._sheet(self,366)
	ed._label(right,"规律配置",20,UI.MINT)
	UI.rule(right)
	details = ed._scroll(right)
	add_child(timer)
	timer.one_shot = true
	timer.timeout.connect(_trial)
	add_child(file)
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.filters = PackedStringArray(["*.json ; 分布规律"])
	file.file_selected.connect(_transfer)
	if plan.get("distribution",[]):
		library = true
		list_mode.select(1)
	_choose_first()
	timer.start(0.4)


func _mode(index):
	library = index==1
	_choose_first()


func _scope(i):
	zone = scopes.keys()[i]
	_choose_first()


func _source(i):
	group = pool.keys()[i]
	_choose_first()


func _visible_rules():
	var result = []
	for r in plan.get("distribution",[]):
		if zone and r.zone and r.zone!=zone: continue
		if not library and group not in r.sources:
			var found = false
			for row in plan.rows:
				if Rules.matches([group],row) and Rules.matches(r.sources,row): found = true
			if not found: continue
		result.append(r)
	return result


func _choose_first():
	var list = _visible_rules()
	_select(list[0] if list else null)


func _list():
	ed._clear(rows)
	source_picker.visible = not library
	var list = _visible_rules()
	if not list:
		var tip = "沿用现有分区。启用规律会重新划界。" if Plan.Drawing.active(plan,ed.seed_text) else "当前筛选下没有规律。"
		ed._hint(rows,tip+"点「＋ 新增」为所选对象设置规律。")
	for r in list:
		var button = ed._button(rows,("停用 · " if not r.enabled else ("强制 · " if r.hard else ""))+r.name,_select.bind(r),0,16)
		button.clip_text = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UI.button(button,r==selected,true)
		button.tooltip_text = scopes.get(r.zone,"区域已删除")+" · "+r.mode


func add_rule():
	if not group:
		ed.message.text = "请先添加并启用地块分组"
		return
	if plan.get("distribution",[]).size()>=Rules.LIMIT: return
	var r = Rules.make(group,zone)
	r.name = "聚集 %d" % (plan.get("distribution",[]).size()+1)
	plan.get_or_add("distribution",[]).append(r)
	_select(r)
	_changed()


func _copy():
	if plan.distribution.size()>=Rules.LIMIT: return
	var copy = selected.duplicate(true)
	copy.id = Rules.new_id()
	copy.name = copy.name.left(20)+" 副本"
	plan.distribution.append(copy)
	_select(copy)
	_changed()


func _remove():
	plan.distribution.erase(selected)
	if not plan.distribution: plan.erase("distribution")
	_choose_first()
	_changed()


func _picked(id):
	if not diagram.slots or id>diagram.slots.size(): return
	var key = "g/"+diagram.slots[id-1].row.id
	if not pool.has(key): return
	group = key
	library = false
	list_mode.select(0)
	source_picker.select(pool.keys().find(key))
	_choose_first()


func _select(rule):
	selected = rule
	_list()
	_detail()
	_focus()


func _focus():
	diagram.brush = selected
	diagram.focused = []
	diagram.targets = []
	var target = selected.zone if selected and selected.zone else zone
	diagram.only = scopes.keys().find(target)-1 if target else -1
	if diagram.space:
		stats.text = "试排完成  ·  %d 块  ·  %d 对相邻" % [diagram.slots.size(),diagram.space.edges]
		feedback.text = "种子  "+ed.seed_text
		var report = diagram.space.get("checks",{})
		var rows_checked = report.get("rows",[])
		for row in rows_checked:
			if not dirty and selected and row.id==selected.id:
				stats.text = "%s  ·  %.1f 分  ·  %s" % [row.name,row.score,row.reason if row.reason else "全部达标"]
				if focus_rule:
					diagram.focused = row.misses if row.misses else row.sources
					diagram.targets = row.targets
					feedback.text = "橙色为"+("未达标地块" if row.misses else "作用对象")
					if row.targets: feedback.text+="，绿色为目标"
				break
		diagram.refresh()
		if dirty: stats.text = "配置已变更，点击「重新试排」更新预览。"
	diagram.queue_redraw()


func _pair(text):
	var row = ed.host._box(details)
	ed._label(row,text,16)
	row.add_spacer(false)
	return row


func _num(title,key,low,high):
	ed._number(_pair(title),selected[key],149,low,high,1,func(v):selected[key]=int(v); _changed())


func _text(title,key,maximum):
	ed._label(details,title,16,UI.DIM)
	var value = ed._line(details,selected[key],0,maximum)
	value.text_changed.connect(func(s):selected[key]=s; _changed())


func _multi(title,key):
	var b = MenuButton.new()
	b.custom_minimum_size.y = 36
	b.clip_text = true
	b.add_theme_font_size_override("font_size",16)
	UI.button(b,true,true)
	details.add_child(b)
	var popup = b.get_popup()
	popup.hide_on_checkable_item_selection = false
	popup.max_size.y = 390
	for ref in pool: popup.add_check_item(pool[ref])
	var refresh = func():
		var names = []
		for i in pool.size():
			var checked = pool.keys()[i] in selected[key]
			popup.set_item_checked(i,checked)
			if checked: names.append(pool.values()[i].get_slice(" · ",1))
		b.text = title+"   "+("、".join(names) if names else "点击选择")+"  ▾"
		b.tooltip_text = b.text
	refresh.call()
	popup.index_pressed.connect(func(i):
		var ref = pool.keys()[i]
		selected[key] = selected[key].filter(func(k):return pool.has(k))
		if ref in selected[key]: selected[key].erase(ref)
		else: selected[key].append(ref)
		refresh.call()
		if key=="sources" and not library and group not in selected[key]:
			library = true
			list_mode.select(1)
		_changed())


func _set_kind(i):
	_set_mode(Rules.MODES[i][0])


func _set_mode(mode):
	if selected.name.begins_with(selected.mode): selected.name=mode
	selected.mode = mode
	if mode=="被包围": selected.threshold=100
	if mode in Rules.RELATIONS and not selected.targets:
		selected.targets = selected.sources.duplicate()
	if mode!="公式" and (mode not in Rules.RELATIONS or mode=="相互连接"):
		selected.targets = []
		selected.filter = ""
	_detail()
	_changed()
	if mode=="涂抹范围" and not diagram.space: _trial()


func _change_zone(i):
	selected.zone = scopes.keys()[i]
	zone = ""
	scope_picker.select(0)
	_changed()


func _detail():
	ed._clear(details)
	if not selected:
		ed._hint(details,"可以配置自身分布、位置偏好、相邻关系或公式。不同分组的规律会一起参与试排。")
		return
	var row = ed.host._box(details)
	var flag = CheckBox.new()
	flag.text = "启用"
	flag.button_pressed = selected.enabled
	UI.check(flag)
	row.add_child(flag)
	flag.toggled.connect(func(on):selected.enabled=on; _changed())
	row.add_spacer(false)
	ed._button(row,"复制",_copy,64,16)
	ed._button(row,"删除",_remove,64,16)
	_text("规律名称","name",24)
	ed._picker(_pair("作用区域"),scopes.values(),scopes.keys().find(selected.zone),177,_change_zone)
	_multi("作用对象","sources")
	var kind = Rules.kind(selected.mode)
	ed._picker(_pair("规律类型"),Rules.KINDS,kind,177,_set_kind)
	if kind!=3:
		var options = Rules.MODES[kind]
		ed._picker(_pair("分布方式"),options,options.find(selected.mode),177,func(i):_set_mode(options[i]))
	if kind in [2,3] and selected.mode!="相互连接":
		_multi("目标对象","targets")
		_text("目标条件 · 大于 0 生效，留空不限","filter",240)
		ed._hint(details,"例  B.海拔 - 50   仅选择海拔超过 50 的目标")
	if selected.mode=="聚集": _num("聚集中心数 · 0 自动","centers",0,24)
	if selected.mode in ["聚集","环状","带状"]: _num("分散程度","spread",0,100)
	if selected.mode=="带状": _num("方向角 °","angle",0,360)
	if selected.mode=="指定坐标":
		_num("横坐标 %","x",0,100)
		_num("纵坐标 %","y",0,100)
	if selected.mode=="涂抹范围":
		ed._hint(details,"按住左键涂抹，右键擦除。范围按区域内的相对位置记录。")
		ed._button(details,"清空范围",func():selected.paint.clear(); _changed())
	if kind==3:
		_text("评分公式 · 结果限制在 0～100","formula",240)
		ed._hint(details,"A 是当前地块，B 是区域内最近的合格目标。支持 + - × ÷（输入 * /）、min、max、abs、floor 和 round。")
		var variables = Rules.fields(plan,types).keys()
		ed._picker(details,["查看并插入变量"]+variables,0,0,func(i):
			if i:
				selected.formula+=variables[i-1]
				_detail()
				_changed())
	UI.rule(details)
	ed._picker(_pair("约束"),["偏好","强制"],int(selected.hard),149,func(i):selected.hard=bool(i); _changed())
	_num("影响强度","weight",1,100)
	_num("达标分数","threshold",1,100)
	ed._hint(details,"偏好按强度加权。强制要求每块达标。作用对象和分布方式相同时，本区域的规律优先。")
	if selected.mode=="相互连接": ed._hint(details,"作用对象在每个区域内分别连成一片。")


func _changed():
	token+=1
	dirty = true
	_list()
	ed._update()
	_focus()
	stats.text = "配置已变更，点击「重新试排」更新预览。"
	feedback.text = "左键涂抹，右键擦除" if selected and selected.mode=="涂抹范围" else "种子  "+ed.seed_text


func _roll():
	ed.seed_text = ed.panel._random_key()
	ed._update()
	_trial()


func _trial():
	timer.stop()
	token+=1
	if worker.is_started():
		simulate = true
		return
	if ed.result.has("error") or ed.allocation.get("issue",""):
		stats.text = "请先完成地块和空间配置。"
		return
	var snapshot = plan.duplicate(true)
	var issue = Rules.problem(snapshot,types)
	if issue: snapshot.erase("distribution")
	running = token
	trial_button.disabled = true
	stats.text = "正在试排…"
	feedback.text = "种子  "+ed.seed_text
	worker.start(compute.bind(snapshot,types.duplicate(true),ed.seed_text))


static func compute(snapshot,tiles,key):
	var data = Plan.instances(snapshot,tiles,key)
	if data.has("error"): return data
	var space = Space.new().build(key,snapshot,data.slots,tiles)
	if space.has("error"): return space
	return {"space":space,"items":data.slots,"snapshot":snapshot}


func _process(_delta):
	if not worker.is_started() or worker.is_alive(): return
	var out = worker.wait_to_finish()
	trial_button.disabled = false
	if simulate:
		simulate = false
		_trial()
		return
	if running!=token:
		if not diagram.space: _trial()
		return
	if out.has("error"):
		stats.text = out.error
		return
	diagram.install(out.snapshot,out.space,out.items)
	dirty = false
	_focus()
	if Rules.problem(plan,types): stats.text = "当前显示初始排列，修正规律后可重新试排。"


func _exit_tree():
	if worker.is_started(): worker.wait_to_finish()


func _catalog():
	catalog.clear()
	catalog.add_item("载入已保存的规律")
	for title in ed.panel.collection.get("distribution",{}): catalog.add_item(title)
	catalog.select(0)


func _store():
	if not selected or Rules.problem(plan,types): return
	var issue = Library.store_local(ed.panel.collection,"distribution",selected.name,Rules.portable(selected,plan,types))
	feedback.text = issue if issue else "已保存到本世界的规律库。"
	_catalog()


func _load(i):
	if not i: return
	var record = ed.panel.collection.distribution[catalog.get_item_text(i)]
	catalog.select(0)
	_import(record)


func _import(data):
	var parsed = Rules.import_rule(data,plan,types)
	if parsed.has("error"):
		feedback.text = parsed.error
		return
	plan.get_or_add("distribution",[]).append(parsed.rule)
	library = true
	list_mode.select(1)
	zone = ""
	scope_picker.select(0)
	_select(parsed.rule)
	_changed()


func _file(writing):
	if writing and (not selected or Rules.problem(plan,types)): return
	export_mode = writing
	file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if writing else FileDialog.FILE_MODE_OPEN_FILE
	file.title = "导出分布规律" if writing else "导入分布规律"
	if writing: file.current_file = "分布规律.json"
	file.popup_centered_ratio(0.7)


func _transfer(path):
	if export_mode:
		var stream = FileAccess.open(path,FileAccess.WRITE)
		if not stream:
			feedback.text = "无法写入文件"
			return
		stream.store_string(JSON.stringify(Rules.portable(selected,plan,types),"  ",false,true))
		stream.close()
		feedback.text = "已导出分布规律。"
	else:
		var stream = FileAccess.open(path,FileAccess.READ)
		if not stream or stream.get_length()>262144:
			feedback.text = "无法读取或文件过大"
			return
		_import(JSON.parse_string(stream.get_as_text()))
