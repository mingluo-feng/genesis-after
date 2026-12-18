extends "res://game/editors/editor_base.gd"
## 独立草稿。试验只用两个临时地区，不读写正在进行的世界。
const Trial = preload("res://simulation/entities/instance.gd")
const Rules = Trial.Behavior
const Base = Rules.Base
const SECTIONS = ["属性","特性","规律"]
var host
var accept_work = Callable()
var pack
var original
var draft
var sources = OptionButton.new()
var library = OptionButton.new()
var templates = []
var tabs = []
var items = ItemList.new()
var section
var selected
var form
var status
var guide = RichTextLabel.new()
var file = FileDialog.new()


var combinations = preload("res://game/editors/evolution/template_traits.gd").new()


func _ready():
	combinations.mount(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg = PanelContainer.new()
	bg.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),24,0,Color.TRANSPARENT))
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = _box(bg,false,16)
	var bar = _box(page,true,12)
	_label(bar,"实体基底",26,UI.WHITE)
	_field(bar,sources)
	_field(bar,library)
	sources.item_selected.connect(func(_i): _library())
	_action(bar,"复制到草稿",_copy)
	_action(bar,"导入",_dialog.bind(false))
	_action(bar,"导出",_dialog.bind(true))
	_action(bar,"清空",_replace.bind(Base.blank()))
	var body = _box(page,true,14)
	body.size_flags_vertical = FILL
	var left = _column(body,0.8)
	var row = _box(left,true)
	for key in SECTIONS:
		var tab = _action(row,key,_switch.bind(key))
		tab.toggle_mode = true
		tab.size_flags_horizontal = FILL
		tabs.append(tab)
	_list(left,items)
	items.item_selected.connect(func(i): _select(items.get_item_metadata(i)))
	var tools = _box(left,true)
	_action(tools,"新增",_add.bind(false))
	_action(tools,"复制",_add.bind(true))
	_action(tools,"删除",_remove)
	form = _column(body,1.2)
	var right = _column(body,1.05)
	var title = _box(right,true)
	_label(title,"双区试验",20,UI.WHITE)
	_action(title,"40 天",_trial,"play")
	_action(title,"10 年",_trial.bind(10*365),"play")
	guide.size_flags_vertical = FILL
	guide.custom_minimum_size.y = 220
	UI.reading(guide,16)
	right.add_child(guide)
	var footer = _box(page,true,12)
	status = _label(footer,"",16,UI.MINT)
	_action(footer,"特性组合",_combinations)
	_action(footer,"取消",cancel)
	_action(footer,"检查",_validate)
	_action(footer,"应用到特性草稿",_apply,"forward")
	add_child(file)
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.filters = PackedStringArray(["*.json ; 实体基底"])
	file.file_selected.connect(_transfer)


func edit(owner_form,rules):
	host = owner_form
	pack = rules
	var standard = Base.standard(pack,Rules.entity_trait(pack).get("entity",{}))
	original = pack.get("entity_base",standard)
	sources.clear()
	templates = [standard]
	sources.add_item("当前配置 · 默认规律")
	for p in (host.editor.roster.values() if host else []):
		if not p.has("entity_rules"): continue
		var other = Rules.from_country(p)
		sources.add_item("国家 · "+p.name)
		templates.append(other.get("entity_base",Base.standard(other,Rules.entity_trait(other).get("entity",{}))))
	_library()
	_load(original)
	move_to_front()
	show()
	_trial()


func _library():
	library.clear()
	library.add_item("整套基底（替换）")
	for group in SECTIONS:
		for key in templates[sources.selected][group]:
			library.add_item(group+" · "+key)
			library.set_item_metadata(library.item_count-1,[group,key])


func _copy():
	var source = templates[sources.selected]
	if library.selected==0:
		_replace(source)
		return
	var ref = library.get_selected_metadata()
	var result = Base.reuse(draft,source,ref[0],ref[1])
	if not result.ok:
		_info(result.error,true)
		return
	draft = result.data
	_switch(ref[0],ref[1])
	_info("已复制「"+ref[1]+"」及其引用项。")


func _replace(data):
	if draft!=Base.blank() and host:
		host.editor.ask_discard(_load.bind(data),"替换整套实体基底草稿吗？国家和居民设定会保留。")
	else: _load(data)


func _load(data):
	draft = data.duplicate(true)
	_switch("规律")
	_info("编辑完成后应用到作品草稿。" if not host else "独立副本 · 保存国家后随名单生效。")


func _dialog(save):
	if save and not _validate(): return
	file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	file.title = "导出实体基底" if save else "导入实体基底"
	file.current_file = "实体基底.json" if save else ""
	file.popup_centered_ratio(0.72)


func _transfer(path):
	var save = file.file_mode==FileDialog.FILE_MODE_SAVE_FILE
	var stream = FileAccess.open(path,FileAccess.WRITE if save else FileAccess.READ)
	if not stream:
		_info("文件无法打开。",true)
		return
	if save:
		stream.store_string(JSON.stringify(draft,"  "))
		stream.flush()
		var failed = stream.get_error()!=OK
		_info("写入失败。" if failed else "已导出 "+path,failed)
		return
	if stream.get_length()>524288:
		_info("文件超过 512 KiB，保留原稿。",true)
		return
	var json = JSON.new()
	if json.parse(stream.get_as_text())!=OK:
		_info("第 %d 行格式错误，保留原稿。" % json.get_error_line(),true)
		return
	var result = Base.compile_pack(json.data)
	if result.ok: _replace(json.data)
	else: _info(result.error,true)


func cancel():
	if draft!=original and host: host.editor.ask_discard(hide,"放弃本次实体基底调整吗？")
	else: hide()


func _info(text,error=false):
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color",Color("ffae92") if error else UI.MINT)


func _validate():
	var result = Base.compile_pack(draft)
	_info("校验通过。未配置的活动、遗留物和接触等部件不会执行。" if result.ok else result.error,not result.ok)
	return result.ok


func _apply():
	if not _validate(): return
	if accept_work.is_valid():
		accept_work.call(draft.duplicate(true))
		hide()
		return
	host.form.entity_base = draft.duplicate(true)
	host.form.baseline = templates.front().duplicate(true)
	host.notice.text = "已应用实体基底，确认使用后保存国家。"
	hide()


func _switch(group,pick=""):
	section = group
	for tab in tabs: tab.set_pressed_no_signal(tab.text==group)
	items.clear()
	for key in draft[group]:
		items.add_item(key)
		items.set_item_metadata(items.item_count-1,key)
	if not draft[group].has(pick): pick = items.get_item_metadata(0) if items.item_count else ""
	_select(pick)


func _changed():
	for i in items.item_count:
		var key = items.get_item_metadata(i)
		var value = draft[section][key]
		var suffix = ""
		if section=="属性": suffix = "　"+str(value["初值"])+(" · "+draft["归属"][key] if draft.get("归属",{}).has(key) else "")
		elif section=="特性": suffix = "　· 关闭" if not value else ""
		elif not value.get("启用",true) or not draft["特性"].get(value.get("特性",""),true): suffix = "　· 关闭"
		items.set_item_text(i,key+suffix)
	guide.text = "用 40 天检查日常活动，或用 10 年观察慢生长和接触转化。\n\n"+_help()


func _add(copy):
	if copy and not selected: return
	var rows = draft[section]
	var prefix = selected.left(18)+"副本" if copy else "新"+section
	var key = prefix
	var i = 1
	while rows.has(key):
		i += 1
		key = prefix+str(i)
	if copy:
		rows[key] = rows[selected] if section=="特性" else rows[selected].duplicate(true)
		if section=="规律" and rows[key]["目标"] in Base.PORTS: rows[key]["启用"] = false
	elif section=="属性": rows[key] = {"初值":0,"上限":100}
	elif section=="特性": rows[key] = true
	else: rows[key] = {"目标":_targets().front(),"公式":"1","阶段":5}
	_switch(section,key)


func _remove():
	if not selected: return
	for name in draft["规律"]:
		var law = draft["规律"][name]
		if section=="特性" and law.get("特性")==selected or section=="属性" and (law["目标"]==selected or _uses(law,selected)):
			_info("请先移除「"+name+"」的引用。",true)
			return
	Base.Traits.rename(draft,section,selected)
	draft[section].erase(selected)
	_switch(section)


func _uses(law,key):
	for field in ["条件","公式"]:
		var text = law.get(field,"")
		if Base.Formula.rename(text,key,"")!=text: return true
	return false


func _rename(entry,group,old):
	var key = entry.text.strip_edges()
	entry.text = key
	if old==key or not draft[group].has(old): return
	if not Base.valid_name(key) or draft[group].has(key) or (group=="属性" and (key in Base.FIELDS or key in Base.PORTS)):
		entry.text = old
		_info("名称重复、保留或无效。",true)
		return
	draft[group][key] = draft[group][old]
	draft[group].erase(old)
	Base.Traits.rename(draft,group,old,key)
	for law in draft["规律"].values():
		if group=="特性" and law.get("特性")==old: law["特性"] = key
		if group=="属性":
			if law["目标"]==old: law["目标"] = key
			for field in ["条件","公式"]:
				if law.has(field): law[field] = Base.Formula.rename(law[field],old,key)
	if selected==old and section==group:
		selected = key
		for i in items.item_count:
			if items.get_item_metadata(i)==old: items.set_item_metadata(i,key)
	_changed()


func _line(title,value):
	_label(form,title)
	var line = LineEdit.new()
	line.text = str(value)
	_field(form,line)
	return line


func _number(row,key,default_value,title):
	var line = _line(title,row.get(key,default_value))
	line.text_changed.connect(func(text):
		row[key] = text.to_int() if text.is_valid_int() and text.length()<=13 else text
		_changed())


func _choice(title,options,value,fn):
	_label(form,title)
	var choice = OptionButton.new()
	for key in options: choice.add_item(key if key else "始终生效")
	choice.select(options.find(value))
	_field(form,choice)
	choice.item_selected.connect(func(i):
		fn.call(options[i])
		_changed())


func _toggle(label,value,fn):
	var check = CheckBox.new()
	check.text = label
	check.button_pressed = value
	UI.check(check)
	form.add_child(check)
	check.toggled.connect(func(on):
		fn.call(on)
		_changed())


func _targets():
	return draft["属性"].keys()+Base.STOCKS+Base.PORTS.keys()


func _select(key):
	selected = key
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	_changed()
	if not key:
		_label(form,"还没有"+section+"，可新增或从上方复制。")
		return
	for i in items.item_count:
		if items.get_item_metadata(i)==key: items.select(i)
	var entry = _line(section+"名称",key)
	entry.max_length = 24
	var group = section
	entry.focus_exited.connect(func(): _rename(entry,group,entry.get_meta("key")); entry.set_meta("key",entry.text.strip_edges()))
	entry.set_meta("key",key)
	var row = draft[section][key]
	if section=="属性":
		_number(row,"初值",0,"首次出现时的存量")
		_number(row,"上限",100,"上限（下限为零）")
	elif section=="特性":
		_toggle("启用所关联的规律",row,func(on): draft["特性"][selected] = on)
		_label(form,"关联规律",17,UI.MINT)
		for name in draft["规律"]:
			if draft["规律"][name].get("特性")==key: _action(form,name,_switch.bind("规律",name))
	else:
		_toggle("启用规律",row.get("启用",true),func(on): row["启用"] = on)
		_choice("所属特性",[""]+draft["特性"].keys(),row.get("特性",""),func(v): row["特性"] = v)
		_choice("作用目标",_targets(),row["目标"],func(v):
			row["目标"] = v
			row["阶段"] = Base.PORTS.get(v,5)
			_select(selected))
		if row["目标"] in Base.PORTS:
			_label(form,"固定阶段 · "+("到期" if row["目标"]=="到期转化" else Base.STAGES[Base.PORTS[row["目标"]]-1]),16,UI.MINT)
		else:
			_choice("生效阶段",Base.STAGES.slice(0,5),Base.STAGES[int(row.get("阶段",5))-1],func(v): row["阶段"] = Base.STAGES.find(v)+1)
		_number(row,"周期",1,"每隔几天执行")
		for field in ["条件","公式"]:
			_expression(row,field)


func _expression(row,field):
	var line = _line("条件（大于零时执行）" if field=="条件" else "公式",row.get(field,"1"))
	line.text_changed.connect(func(text):
		row[field] = text
		_changed())


func _help():
	var lines = ["按日执行 · 同一阶段读取同一份数值"," → ".join(Base.STAGES),
		"存量按公式增减。接触延迟为天数，孕育消耗和能量以千分之一为单位。到期转化先按人数结算，再按实际人数计算遗留和收纳。损毁和收纳在结果为正时生效。",
		"接触人数按批次登记易感者，接触延迟决定到期日。占地、生物转化、尘量输送和内界规律由正式世界在年结时读取，周期填 365 表示每年。",
		"\nA. 本区可读属性","、".join(draft["属性"].keys()+Base.FIELDS),"T.日 为累计天数。",
		"\nB. 邻区评分与邻区沉积公式可用","、".join(Base.EDGE),"迁移选择最高分，首日留在原地。邻区沉积向正分最高的邻区申请放置一份遗留物。"]
	return "\n".join(lines)


func _trial(days=40):
	if not _validate(): return
	var rules = pack.duplicate(true)
	rules.entity_base = draft
	var frozen = Rules.freeze(rules)
	if not frozen.ok:
		_info(frozen.error,true)
		return
	var board = {}
	for key in ["起点","邻区"]:
		var first = key=="起点"
		board[key] = {"area":400,"center":Vector2.ZERO if first else Vector2.RIGHT,"near":["邻区" if first else "起点"],
			"wind":50,"terrain":"平原","owner":"","people":{"elf":3,"human":2},"buildings":{"house":{"layer":"settlement","name":"聚落"}}}
	var model = Trial.new(frozen,board,"起点",Rules.starting_units(rules,400),"双区试验")
	var lines = ["每区面积 400，居民 5 人。未叠加国家年度调节。"]
	for i in days:
		model.advance()
		if (days==40 and model.day in [1,10,20,40]) or model.day%365==0:
			var row = model.totals()
			var time = ("第 %d 天" % model.day) if days==40 else ("第 %d 年" % (model.day/365))
			lines.append("%s　遗留 %d　活动 %d　收纳 %d" % [time,row.units,row.active,row.inside])
	lines.append("转化 %d 人　孕育 %d 次　损毁 %d 处" % [model.deaths,model.births.size(),model.losses.size()])
	for t in board:
		var s = model.sites[t]
		lines.append("\n%s　覆盖 %.1f%%　能量 %.3f" % [t,model.density(s)/10.0,s.energy/1000.0])
		for key in s.get("attributes",{}): lines.append(key+"　"+str(s.attributes[key]))
		for key in model.cycle.audit.get(t,{}):
			var e = model.cycle.audit[t][key]
			lines.append("%s　申请 %d　实际 %d %s" % [key,e.requested,e.actual,e.get("reason","")])
	guide.text = "\n".join(lines)+"\n\n"+_help()
	guide.scroll_to_line(0)


func _combinations():
	get_viewport().gui_release_focus()
	var issue = _composition_problem(draft)
	if issue:
		_info(issue,true)
		return
	combinations.edit("entity",draft,_composition_problem,_accept_traits,selected if section=="特性" else "")


func _composition_problem(data):
	return Base.compile_pack(data).get("error","")


func _accept_traits(data):
	draft = data
	_switch("特性")
	_info("已更新草稿的特性组合。")
