extends "res://game/editors/editor_base.gd"
## 玩家编辑的是下一局的独立副本。预演始终从同一张候选地图新建世界。
signal applied(pack)
const F = preload("res://simulation/evolution/foundation.gd")
const SECTIONS = ["规律","规则群","种族属性","国家属性","特性","关系","组合动作","对象","待建国家"]
var step_index = 0
var buttons
var registry
var traits
var trial
var draft
var dirty = false
var category = OptionButton.new()
var items = ItemList.new()
var title = LineEdit.new()
var files = FileDialog.new()
var confirm = ConfirmationDialog.new()
var form
var status
var guide = RichTextLabel.new()
var index = -1
var section = "规律"
var keys = []
var previewing = false
var duplicate_rule


func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg = PanelContainer.new()
	bg.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),18,0,Color.TRANSPARENT))
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var main = _box(bg,false,12)
	var top = _box(main,true,10)
	_label(top,"种族与国家法则",25,UI.WHITE)
	_action(top,"空白",func(): _replace(_load.bind(F.blank())))
	_action(top,"定居与发展",func(): _replace(_load.bind(F.standard())))
	_action(top,"汲能与信仰",func(): _replace(_load.bind(F.example())))
	_action(top,"晶石互助",func(): _replace(_trade))
	_action(top,"工坊与新邦",func(): _replace(_cycle))
	_action(top,"导入",func(): _replace(_dialog.bind(false)),"book")
	_action(top,"导出",_dialog.bind(true),"upload")
	var body = _box(main,true,12)
	body.size_flags_vertical = FILL
	var left = _column(body,0.82)
	_label(left,"规则包名称",16)
	_field(left,title)
	title.text_changed.connect(func(s): draft.name=s; _changed())
	for key in SECTIONS: category.add_item("法则标记" if key=="特性" else key)
	_field(left,category)
	category.item_selected.connect(_section)
	_list(left,items)
	items.item_selected.connect(_select)
	buttons = _box(left,true)
	_action(buttons,"新增",_add)
	duplicate_rule = _action(buttons,"复制",_copy_rule)
	_action(buttons,"删除",_remove)
	form = _column(body,1.35)
	var right = _column(body,1.05)
	var header = _box(right,true)
	_label(header,"读数与预演",19,UI.WHITE)
	_action(header,"预演三年",_preview,"play")
	guide.size_flags_vertical = FILL
	guide.custom_minimum_size.y = 170
	guide.add_theme_font_size_override("normal_font_size",16)
	guide.add_theme_constant_override("line_separation",5)
	UI.scroll(guide.get_v_scroll_bar())
	right.add_child(guide)
	var footer = _box(main,true,10)
	status = _label(footer,"",16,UI.MINT)
	_action(footer,"取消",hide)
	_action(footer,"沿用原规则",func(): applied.emit({}); hide())
	_action(footer,"检查",_validate)
	_action(footer,"应用到新局",_apply,"play")
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 种族与国家法则"])
	files.file_selected.connect(_path)
	add_child(files)
	confirm.title = "替换草稿"
	confirm.dialog_text = "将替换已修改的草稿，是否继续？"
	add_child(confirm)


func edit(hosts,current,extra,simulate):
	registry = hosts
	traits = extra
	trial = simulate
	_load(current.duplicate(true) if current else F.standard())
	move_to_front()
	show()


func _load(pack):
	draft = pack
	for i in range(6,SECTIONS.size()): category.set_item_disabled(i,pack.format==F.LEGACY)
	if pack.format==F.FORMAT:
		for k in ["对象","组合动作"]: draft.get_or_add(k,{})
		draft.get_or_add("待建国家",[])
	dirty = false
	title.text = draft.name
	category.select(0)
	_section(0)
	_info("旧版规则包 · 保留原迁居与口粮算法" if pack.format==F.LEGACY else "应用后将替换新局的决策、选址、供养、生死、迁居与存续规律。")


func _trade():
	if registry.country.size()<2: return _info("晶石互助需要至少两个定居国家。",true)
	_load(F.trade(registry.country.keys()))
	_select(keys.find("援建"))


func _cycle():
	if registry.country.size()<2: return _info("工坊与新邦需要至少两个定居国家。",true)
	_load(F.cycle(registry.country.keys()))
	_section(6)


func _copy_rule():
	if section not in ["规律","组合动作"] or index<0: return
	var laws = _table()
	var key = keys[index]
	laws[_name(key.left(68)+"副本",laws)] = laws[key].duplicate(true)
	_changed()
	_refresh(laws.size()-1)


func _replace(callback):
	if not dirty:
		callback.call()
		return
	for connection in confirm.confirmed.get_connections():
		confirm.confirmed.disconnect(connection.callable)
	confirm.confirmed.connect(callback,CONNECT_ONE_SHOT)
	confirm.popup_centered()


func _info(s,error=false):
	status.text = s
	status.tooltip_text = s
	status.add_theme_color_override("font_color",UI.MARGIN_NOTE if error else UI.MINT)


func _changed():
	dirty = true
	_info("草稿有改动，应用前会检查所有引用。")
	if previewing: _help()


func _table():
	if section=="待建国家": return registry.country
	return draft["属性"][section.left(2)] if section.ends_with("属性") else draft[section]


func _section(i):
	if category.is_item_disabled(i): return
	category.select(i)
	section = SECTIONS[i]
	_refresh(0)


func _refresh(pick):
	var table = _table()
	keys = range(table.size()) if section=="关系" else table.keys()
	items.clear()
	for key in keys:
		var label = str(key)
		if section=="关系": label = table[key][0]+" · "+table[key][1]
		if section=="规律": label = table[key]["环节"]+"   "+key
		if section=="规则群": label = ("启用   " if table[key] else "停用   ")+key
		if section=="待建国家": label = ("待建   " if key in draft[section] else "开局   ")+table[key]
		if section=="对象": label = ("开局   " if table[key] else "备用   ")+key
		items.add_item(label)
	_select(mini(pick,keys.size()-1))


func _name(base,table):
	var n = 1
	while table.has(base+str(n)): n+=1
	return base+str(n)


func _add():
	var table = _table()
	var id = _name("新"+category.text,table)
	match section:
		"待建国家": return
		"对象": table[id] = false
		"组合动作": table[id] = {"环节":"存续","步骤":[{"目标":"解体","公式":"0"}]}
		"规律":
			if not draft["规则群"]: draft["规则群"]["自定义"] = true
			table[id] = F._rule("生死",draft["规则群"].keys().front(),"出生","1")
		"规则群": table[id] = true
		"特性": table[id] = {"类别":"种族","对象":["*"]}
		"关系":
			var kind = "国家" if registry.country.size()>=2 else "种族"
			var ids = registry[F.KINDS[kind]].keys()
			if ids.size()>=2: table.append(["新关系",kind,ids[0],ids[1]])
			elif draft.get("对象") and registry.country:
				table.append(["新关系","服务国家",draft["对象"].keys()[0],registry.country.keys()[0],false])
			else: return _info("需要两个同类对象，或先添加独立对象",true)
		_: table[id] = 0
	_changed()
	_refresh(table.size()-1)


func _remove():
	if index<0 or section=="待建国家": return
	if section.ends_with("属性"):
		for option in ["类型","初值"]: draft.get(option,{}).get(section.left(2),{}).erase(keys[index])
	if section=="关系": _table().remove_at(index)
	else: _table().erase(keys[index])
	_changed()
	_refresh(index)


func _line(parent,label,value,callback):
	_label(parent,label)
	var field = LineEdit.new()
	field.text = str(value)
	_field(parent,field)
	field.text_changed.connect(func(s): callback.call(s); _changed())
	return field


func _pick(parent,label,choices,value,callback,empty_label="不限"):
	var cell = _box(parent)
	cell.size_flags_horizontal = FILL
	_label(cell,label)
	var select = OptionButton.new()
	_field(cell,select)
	for s in choices:
		select.add_item((choices[s]+"  ·  "+s if choices is Dictionary else s) if s else empty_label)
	select.select((choices.keys() if choices is Dictionary else choices).find(value))
	select.item_selected.connect(func(i):
		_changed()
		callback.call((choices.keys() if choices is Dictionary else choices)[i])
		_refresh(index))
	return select


func _number(parent,label,table,key,value):
	var cell = _box(parent)
	cell.size_flags_horizontal = FILL
	_line(cell,label,value,func(s): table[key]=s.to_float() if s.is_valid_float() else s)


func _effects():
	var rows = draft["规律"].values()
	for action in draft.get("组合动作",{}).values(): rows.append_array(action["步骤"])
	return rows


func _retarget(old,edge):
	for effect in _effects():
		if effect.get("目标") is Array and effect["目标"]==old: effect["目标"]=edge.slice(0,4)


func _rename(key,s):
	var table = _table()
	if section=="关系":
		var previous = table[key].slice(0,4)
		var old = table[key][0]
		var kind = table[key][1]
		table[key][0] = s
		_retarget(previous,table[key])
		if not table.any(func(e): return e[0]==old and e[1]==kind):
			for r in draft["规律"].values():
				if r.get("关系")==old and F.PHASES[r["环节"]]==kind: r["关系"]=s
		items.set_item_text(index,s+" · "+table[key][1])
		return
	if s==key: return
	if table.has(s): return _info("名称重复，请换一个名称",true)
	table[s] = table[key]
	table.erase(key)
	if section in ["规则群","特性","组合动作"]:
		var ref = {"规则群":"群","特性":"特性","组合动作":"动作"}[section]
		for r in draft["规律"].values():
			if r.get(ref)==key: r[ref]=s
	if section in ["对象","特性"]:
		for edge in draft["关系"]:
			var previous = edge.slice(0,4)
			if section=="特性" and edge[1].begins_with("服务") and edge[0]==key: edge[0]=s
			if section=="对象":
				for j in 2:
					if F.Design.TYPES[edge[1]][j]=="site" and edge[2+j]==key: edge[2+j]=s
			if previous!=edge.slice(0,4): _retarget(previous,edge)
		if section=="对象": _retarget(["对象",key],["对象",s])
	if section.ends_with("属性"):
		for option in ["类型","初值"]:
			var metadata = draft.get(option,{}).get(section.left(2),{})
			if metadata.has(key):
				metadata[s] = metadata[key]
				metadata.erase(key)
		for r in draft["规律"].values(): _rename_field(r,r["环节"],key,s)
		for action in draft.get("组合动作",{}).values():
			for step in action["步骤"]: _rename_field(step,action["环节"],key,s)
	_refresh(table.size()-1)
	_changed()


func _rename_field(r,phase,key,s):
	var prefix = ""
	if F.PHASES[phase]==section.left(2):
		for part in ["目标","来源","记录"]:
			if r.get(part) is String and r[part]==key and not (part=="目标" and r.get("操作") in F.Design.OPS): r[part]=s
	elif draft.format==F.FORMAT:
		prefix = "所属国_" if section=="国家属性" else "居民均值_"
	else: return
	for part in ["公式","条件"]:
		if r.has(part): r[part]=F.R.Formula.rename(r[part],prefix+key,prefix+s)


func _select(i):
	if index!=i: step_index=0
	index = i
	buttons.visible = section!="待建国家"
	duplicate_rule.visible = section in ["规律","组合动作"] and i>=0
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	_help()
	if i<0:
		_label(form,"还没有"+category.text,21,UI.WHITE)
		if section!="待建国家": _action(form,"新增"+category.text,_add)
		return
	items.select(i)
	items.ensure_current_is_visible()
	var key = keys[i]
	var table = _table()
	var row = table[key]
	_label(form,category.text+"   /   %d" % (i+1),20,UI.WHITE)
	if section=="待建国家":
		_label(form,row+" · "+key,18,UI.WHITE)
		_toggle("等待规律建国",key in draft[section],func(v):
			if v: draft[section].append(key)
			else: draft[section].erase(key))
		return
	var names = _box(form,true)
	var cell = _box(names)
	cell.size_flags_horizontal = FILL
	var field = _line(cell,"名称",row[0] if section=="关系" else key,func(_s): pass)
	# 输入过程中暂存名字，离开字段或按回车时改键，避免逐字重建表单。
	field.focus_exited.connect(func():
		if field.is_inside_tree() and i==index and table==_table(): _rename(key,field.text.strip_edges()))
	field.text_submitted.connect(func(_s): field.release_focus())
	match section:
		"规律": _rule_form(row)
		"对象": _toggle("开局在场",row,func(v): table[key]=v)
		"组合动作": _action_form(row)
		"规则群":
			var toggle = CheckBox.new()
			toggle.text = "启用这一组规律"
			toggle.button_pressed = row
			toggle.toggled.connect(func(v): table[key]=v; _changed(); _refresh(i))
			form.add_child(toggle)
		"特性":
			_pick(form,"标记对象类别",F.KINDS.keys(),row["类别"],func(v): row["类别"]=v; row["对象"]=[])
			var all = CheckBox.new()
			all.text = "开局标记全部"
			all.button_pressed = row["对象"]==["*"]
			all.toggled.connect(func(v): row["对象"]=["*"] if v else []; _changed(); _refresh(i))
			form.add_child(all)
			if not all.button_pressed:
				var hosts = registry[F.KINDS[row["类别"]]]
				for id in hosts:
					var check = CheckBox.new()
					check.text = hosts[id]+" · "+id
					check.button_pressed = id in row["对象"]
					check.toggled.connect(_bind_host.bind(row,id))
					form.add_child(check)
		"关系": _relation_form(row)
		_: _attribute(table,key,row)


func _attribute(table,key,row):
	if draft.format==F.LEGACY:
		_number(form,"初始值",table,key,row)
		return
	var kind = section.left(2)
	var modes = draft.get("类型",{}).get(kind,{})
	var line = _box(form,true)
	_pick(line,"属性类型",F.MODES,modes.get(key,"存量"),func(v):
		draft.get_or_add("类型",{}).get_or_add(kind,{})[key]=v)
	_number(line,"通用初值",table,key,row)
	UI.rule(form)
	_label(form,"指定对象初值",18,UI.WHITE)
	_label(form,"未勾选的对象使用通用初值。",15)
	var hosts = registry[F.KINDS[kind]]
	var exceptions = draft.get("初值",{}).get(kind,{}).get(key,{})
	var ids = hosts.keys()
	for id in exceptions:
		if id not in ids: ids.append(id)
	for id in ids:
		var item = _box(form,true)
		var check = CheckBox.new()
		check.button_pressed = exceptions.has(id)
		check.toggled.connect(_custom_initial.bind(kind,key,id))
		item.add_child(check)
		var caption = _label(item,hosts.get(id,"未参演")+" · "+id,16,UI.WHITE)
		caption.tooltip_text = caption.text
		if exceptions.has(id):
			var field = LineEdit.new()
			field.text = str(exceptions[id])
			_field(item,field)
			field.size_flags_stretch_ratio = 0.5
			field.text_changed.connect(_initial_changed.bind(exceptions,id))


func _initial_changed(s,exceptions,id):
	exceptions[id] = s.to_float() if s.is_valid_float() else s
	_changed()


func _custom_initial(enabled,kind,key,id):
	var exceptions = draft.get_or_add("初值",{}).get_or_add(kind,{}).get_or_add(key,{})
	if enabled: exceptions[id] = _table()[key]
	else: exceptions.erase(id)
	_changed()
	_refresh(index)


func _bind_host(v,row,id):
	if v: row["对象"].append(id)
	else: row["对象"].erase(id)
	_changed()


func _toggle(label,value,callback):
	var box = CheckBox.new()
	box.text = label
	box.button_pressed = value
	box.toggled.connect(func(v):
		callback.call(v)
		_changed()
		_refresh(index))
	form.add_child(box)


func _relation_form(row):
	var sources = registry.merged({"site":draft.get("对象",{}).keys()})
	var choices = []
	for name in F.Design.TYPES:
		var types = F.Design.TYPES[name]
		if draft.format==F.LEGACY and types[0]=="site": continue
		if sources[types[0]] and sources[types[1]].size()>(1 if types[0]==types[1] else 0): choices.append(name)
	var previous = row.slice(0,4)
	_pick(form,"关系类别",choices,row[1],func(v):
		var pair = F.Design.TYPES[v]
		row[1]=v
		row[2]=Array(sources[pair[0]] if pair[0]=="site" else sources[pair[0]].keys())[0]
		var ids = sources[pair[1]] if pair[1]=="site" else sources[pair[1]].keys()
		row[3]=ids[int(pair[0]==pair[1])]
		_retarget(previous,row))
	var kinds = F.Design.TYPES[row[1]]
	_pick(form,"起点 A",sources[kinds[0]],row[2],func(v): row[2]=v; _retarget(previous,row))
	_pick(form,"终点 B",sources[kinds[1]],row[3],func(v): row[3]=v; _retarget(previous,row))
	if row[1].begins_with("服务"):
		var tags = _tags(row[1].trim_prefix("服务"))
		tags.erase("")
		if tags: _pick(form,"提供标记或特性（与关系同名）",tags,row[0],func(v): _rename(index,v))
		else: _label(form,"请先添加对应类别的法则标记。")
	if draft.format==F.FORMAT:
		_toggle("开局建立",row.size()==4 or row[4],func(v):
			row.resize(5)
			row[4]=v)


func _targets(op,phase):
	var options = {}
	if op in ["产生","消亡"]:
		for name in draft["对象"]: options["对象 · "+name]=["对象",name]
		if phase in ["存续","生死"]:
			var kind = F.PHASES[phase]
			var hosts = registry[F.KINDS[kind]]
			if op=="消亡": options[kind+" · 自身"]=[kind,"自身"]
			for id in hosts:
				if phase=="存续" and op=="产生" and id not in draft["待建国家"]: continue
				options[kind+" · "+hosts[id]+" · "+id]=[kind,id]
	else:
		for i in draft["关系"].size():
			var edge = draft["关系"][i]
			options["%d · %s　%s → %s" % [i+1,edge[0],edge[2],edge[3]]]=edge.slice(0,4)
			if edge[1]==F.PHASES[phase]: options["本关系"]="本关系"
	return options


func _operation(r,op,phase):
	var kind = F.PHASES[phase]
	var attrs = draft["属性"][kind].keys()
	var structural = op in F.Design.OPS
	var options = _targets(op,phase) if structural else {}
	if structural and not options:
		return _info("请先添加关系。" if op in ["建立","断开"] else "请先定义对象，或在存续环节选择待建国家。",true)
	if op in ["转移","转化"] and attrs.size()<(2 if op=="转化" else 1):
		_info("请先添加"+kind+"属性。转化需要两项不同的属性。",true)
		return
	if op=="转移" and not draft["关系"].any(func(edge):return edge[1]==kind):
		_info("请先在「关系」中添加一条"+kind+"关系。",true)
		return
	for k in ["操作","来源","记录","倍率","动作"]: r.erase(k)
	if op=="增减":
		if r.get("目标") not in F.outputs(draft,phase)+attrs: r["目标"]=F.outputs(draft,phase)[0]
		if not r.has("公式"): r["公式"]="0"
		return
	r["操作"] = op
	if structural:
		r["目标"] = options.values()[0]
		r["公式"] = "1"
		return
	if r["目标"] not in attrs: r["目标"] = attrs[0]
	if op=="转化":
		r["来源"] = attrs[1] if r["目标"]==attrs[0] else attrs[0]
		r["倍率"] = 1
	elif r.has("环节") and not r.get("关系",""):
		for edge in draft["关系"]:
			if edge[1]==kind:
				r["关系"] = edge[0]
				break


func _step_name(step,phase):
	var op = step.get("操作","增减")
	var target = step["目标"]
	if op in F.Design.OPS:
		var name = _targets(op,phase).find_key(target)
		return op+"　"+(name if name else "请重新指定目标")
	return op+"　"+str(target)


func _action_form(row):
	var steps = row["步骤"]
	var phase = row["环节"]
	_pick(form,"适用环节",F.PHASES.keys(),phase,func(v): row["环节"]=v)
	step_index = clampi(step_index,0,steps.size()-1)
	var labels = []
	for i in steps.size():
		var s = steps[i]
		labels.append("%d　%s" % [i+1,_step_name(s,phase)])
	_pick(form,"步骤",labels,labels[step_index],func(v): step_index=labels.find(v))
	var bar = _box(form,true)
	_action(bar,"添加步骤",func():
		steps.append({"目标":F.outputs(draft,phase)[0],"公式":"0"})
		step_index=steps.size()-1
		_changed()
		_refresh(index)).disabled=steps.size()>=8
	_action(bar,"删除步骤",func():
		steps.remove_at(step_index)
		_changed()
		_refresh(index)).disabled=steps.size()==1
	_effect(steps[step_index],phase)


func _tags(kind):
	var tags = [""]
	for id in draft["特性"]:
		if draft["特性"][id]["类别"]==kind: tags.append(id)
	for id in traits.get("traits",{}):
		if traits.traits[id].kind==F.KINDS[kind]: tags.append(id)
	return tags


func _rule_form(r):
	var phase = r["环节"]
	var kind = F.PHASES[phase]
	var top = _box(form,true)
	_pick(top,"环节",F.OUTPUTS.keys() if draft.format==F.LEGACY else F.PHASES.keys(),phase,func(v):
		r["环节"]=v
		_operation(r,"增减",v)
		r["目标"]=F.outputs(draft,v)[0]
		r.erase("发起者")
		r.erase("未连接")
		r.erase("关系")
		r.erase("特性"))
	_pick(top,"规则群",draft["规则群"].keys(),r["群"],func(v): r["群"]=v)
	var timing = _box(form,true)
	_number(timing,"阶段  1–32",r,"阶段",r.get("阶段",1))
	_number(timing,"周期  /  年",r,"周期",r.get("周期",1))
	var filters = _box(form,true)
	var tags = _tags(kind)
	var links = [""]
	for e in draft["关系"]:
		if e[1]==kind and e[0] not in links: links.append(e[0])
	_pick(filters,"需要标记或特性",tags,r.get("特性",""),func(v): r["特性"]=v)
	if phase!="选址": _pick(filters,"沿关系读取",links,r.get("关系",""),func(v):
		r["关系"]=v
		if not v: r.erase("未连接"))
	if draft.format==F.FORMAT:
		var row = _box(form,true)
		var actors = {"":"不限"}.merged(registry[F.KINDS[kind]])
		_pick(row,"发起者",actors,r.get("发起者",""),func(v): r["发起者"]=v)
		var names = draft["组合动作"].keys().filter(func(k):return draft["组合动作"][k]["环节"]==phase)
		if names or r.has("动作"):
			_pick(row,"组合动作",[""]+names,r.get("动作",""),func(v):
				if v:
					for k in ["操作","目标","公式","来源","倍率","记录"]: r.erase(k)
					r["动作"]=v
				else: _operation(r,"增减",phase),"单步操作")
		if r.get("关系",""): _toggle("仅匹配尚未连接的声明",r.get("未连接",false),func(v): r["未连接"]=v)
	_line(form,"条件   ·   大于 0 时生效",r.get("条件","1"),func(v): r["条件"]=v)
	if not r.has("动作"): _effect(r,phase)
	else:
		var action = draft["组合动作"].get(r["动作"],{})
		for step in action.get("步骤",[]): _label(form,_step_name(step,phase)+"　× "+step["公式"])
	_help()


func _effect(r,phase):
	var kind = F.PHASES[phase]
	var change = _box(form,true)
	var attrs = draft["属性"][kind].keys() if phase!="选址" else []
	var op = r.get("操作","增减")
	if draft.format==F.FORMAT:
		var ops = ["增减","转移","转化"]+F.Design.OPS if phase!="选址" else ["增减"]
		_pick(change,"操作",ops,op,func(v): _operation(r,v,phase))
	if op in F.Design.OPS:
		var options = _targets(op,phase)
		_pick(form,"目标",options.keys(),options.find_key(r["目标"]),func(v): r["目标"]=options[v])
		_line(form,"正数触发   ·   新族群按人数申请",r["公式"],func(v): r["公式"]=v)
		return
	var targets = F.outputs(draft,phase)+attrs if op=="增减" else attrs
	_pick(change,"转给 B" if op=="转移" else "写入目标",targets,r["目标"],func(v): r["目标"]=v)
	if op!="增减":
		var source = _box(form,true)
		if op=="转化":
			_pick(source,"来源属性",attrs,r["来源"],func(v): r["来源"]=v)
			_number(source,"倍率",r,"倍率",r.get("倍率",1))
		var records = attrs.filter(func(k):
			return k!=r["目标"] and k!=r.get("来源") and draft.get("类型",{}).get(kind,{}).get(k,"存量")=="存量")
		_pick(source,"记录实耗",[""]+records,r.get("记录",""),func(v): r["记录"]=v)
	_line(form,"公式   ·   增加量，可为负数" if op=="增减" else "公式   ·   申请投入量，须非负",r["公式"],func(v): r["公式"]=v)


func _help():
	previewing = false
	guide.clear()
	guide.push_color(UI.MINT)
	guide.add_text("从空白开始\n\n")
	guide.pop()
	guide.add_text("先添加属性，再新建规律。可把规律分组，或限定给持有某项特性的对象。\n\n")
	if section=="组合动作":
		guide.add_text("在「规律」中选相同环节，指定发起者、条件和组合动作。最多 8 步，读同一阶段快照，各步分别结算。沿关系的步骤由调用者指定关系。\n\n产生国家请先勾选「待建国家」。产生种族只在生死环节向当地余位申请人数。消亡优先于产生，断开优先于建立。新关系次年生效。\n\n")
		if index>=0: guide.add_text("可读字段\n"+"、".join(F.fields(draft,_table()[keys[index]]["环节"])))
	elif section=="对象":
		guide.add_text("先定义工坊等独立对象。未勾选开局在场时，由规律产生。对象消亡会断开相连的关系，并停止提供服务。")
	elif section=="待建国家":
		guide.add_text("勾选后预定首都保留居民，土地无主。存续环节的产生操作可在此建国，前提是仍有居民、尚无归属。至少保留一个开局国家。已灭亡的国号不能再用。")
	elif section=="规律" and index>=0 and index<keys.size():
		var rule = _table()[keys[index]]
		var phase = rule["环节"]
		guide.push_color(UI.MINT)
		guide.add_text(phase+"可读字段\n")
		guide.pop()
		guide.add_text("、".join(F.fields(draft,phase))+"\n\n")
		if rule.get("操作")=="转移":
			guide.add_text("沿关系从 A 向 B 转移同一种属性。多笔申请共用来源库存，按申请比例分摊。实耗可累加到另一存量。\n\n")
		elif rule.get("操作")=="转化":
			guide.add_text("从 A 的来源属性扣除实际投入量，乘以倍率后计入 A 的目标属性。\n\n")
		elif phase=="选址":
			guide.add_text("逐个候选地区计算加分、减分和排除。排除为正时跳过，剩下的选得分最高者。\n\n")
		elif phase=="迁居":
			guide.add_text("生死结算后按迁出人数申请。跨境需双方许可。偏好数值作为选址权重，优先迁出较高的族群先分配名额。\n\n")
		elif phase=="供养" and draft.format==F.FORMAT:
			guide.add_text("口粮率为每百人需粮。填 A.原口粮率 沿用技能计算值，填常数可直接替换。\n\n")
		guide.add_text("A.人口 是自身人数。选择关系后可读 B.人口。T.年份 从 1 开始。可用 + - * / 和 min、max。\n\n同一阶段读同一份快照，合计后写入。下一阶段可读新属性。")
	elif section.ends_with("属性") and draft.format==F.FORMAT:
		guide.add_text("存量可增减、转移或转化，最低为零。守恒量只能沿关系等量转移。指数允许负数，只能增减。\n\n国家属性按国家保存，可在种族规律里读 A.所属国_信仰。种族属性按地区及族号保存，国家可读按人口加权的 A.居民均值_技艺。请将示例名称换成实际属性名。")
	elif section=="特性":
		guide.add_text("法则标记只限定哪些对象执行本方案的规律，本身不改变数值。\n\n开局留空时，可通过服务关系提供标记。")
	elif section=="关系":
		guide.add_text("取消开局建立，可由规律建立或断开。服务关系由独立对象向目标提供同名特性。选择「本关系」会操作当前匹配的连线。\n\n")
		guide.add_text("国家关系跨地区，种族关系只在同一地区生效。每个终点计算一次。转移从 A 扣除，交给 B，其他操作写给 A。可用同一个关系名连接多个终点。")
	else:
		guide.add_text("国家属性由每个定居国家各自保存。种族属性由每个地区的各族分别保存。\n\n新版空白包不会自动供粮、生育、死亡、迁居、投资、开疆或解体。选择沿用原规则可恢复原有行为。")
	guide.scroll_to_line(0)


func _validate(pack=draft):
	var check = F.prepare(pack,registry,traits)
	_info("检查通过 · 共 %d 条规律" % pack["规律"].size() if check.ok else check.error,not check.ok)
	return check.ok


func _preview():
	if not _validate(): return
	var w = trial.call(draft)
	if not w: return _info("预演无法开局，请核对地图和国家名单。",true)
	previewing = true
	guide.clear()
	for i in 3:
		if not w.owners: break
		w.step()
		var a = w.annual
		if not a.has("foundation"): return _info("年度结算失败",true)
		guide.push_color(UI.MINT)
		guide.add_text("第 %d 年   ·   人口 %d\n" % [i+1,a.pop_after])
		guide.pop()
		guide.add_text("需粮 %d   出生 %d   死亡 %d   迁居 %d\n" % [a.need,a.births,a.deaths,a.migrants])
		for receipt in a.foundation.get("structure",[]): guide.add_text(F.Design.describe(receipt,registry)+"\n")
		for e in a.foundation.events:
			if section=="规律" and index>=0 and e.get("op") in ["转化","转移"] and e.rule==keys[index]:
				guide.add_text("%s　%s　申请 %s　实耗 %s　到账 %s\n" % [e.tile if e.tile else w.nations[e.actor].name,e.rule,e.requested,e.actual,e.gain])
		for msg in a.foundation.errors: guide.add_text(msg+"\n")
		for cid in w.order:
			var c = w.nations[cid]
			if c.has("awaiting"):
				guide.add_text(c.name+"   待建国 · "+c.awaiting+"\n")
				continue
			if c.get("fell",i+1)<i+1: continue
			var line = c.name+"   "+str(c.pop)+" 人"
			var attrs = w.local_state.foundation["国家"][cid]
			for key in attrs: line+="   "+key+" "+str(attrs[key])
			if a.falls.has(cid): line+="   解体 · "+a.falls[cid].law+"（解体前 %d 人）" % a.falls[cid].population
			guide.add_text(line+"\n")
		var local = w.local_state.foundation["种族"]
		for t in local:
			var sid = local[t].keys().front()
			if not local[t][sid]: break
			guide.add_text(t+" · "+w.local_state.species[sid].name)
			for key in local[t][sid]: guide.add_text("   "+key+" "+str(local[t][sid][key]))
			guide.add_text("\n")
			break
		guide.add_text("\n")
	guide.scroll_to_line(0)
	_info("按当前地图与名单自动预演，未改动新局。")


func _apply():
	if not _validate(): return
	applied.emit(draft.duplicate(true))
	hide()


func _dialog(save):
	if save and not _validate(): return
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	files.current_file = "种族与国家法则.json" if save else ""
	files.title = "导出规则包" if save else "导入规则包"
	files.popup_centered_ratio(.78)


func _path(path):
	if path.get_extension().to_lower()!="json": return _info("请选择 JSON 文件",true)
	if files.file_mode==FileDialog.FILE_MODE_OPEN_FILE:
		var file = FileAccess.open(path,FileAccess.READ)
		if not file or file.get_length()>F.Live.PackIO.MAX_BYTES: return _info("无法读取或超过 512 KiB",true)
		var json = JSON.new()
		if json.parse(file.get_as_text().trim_prefix("\uFEFF"))!=OK: return _info("第 %d 行 · "%json.get_error_line()+json.get_error_message(),true)
		if _validate(json.data): _load(json.data)
		return
	if not _validate(): return
	var output = FileAccess.open(path,FileAccess.WRITE)
	if not output: return _info("无法写入所选文件",true)
	output.store_string(JSON.stringify(draft,"\t",false))
	output.flush()
	var ok = output.get_error()==OK
	output.close()
	_info("已导出规则包" if ok else "写入失败",not ok)
