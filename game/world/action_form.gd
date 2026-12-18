extends RefCounted
## 不单独保存表单状态。所有控件只改世界基底对话框内的草稿。
const T = preload("res://simulation/core/action_templates.gd")
const UI = preload("res://game/ui/observer_style.gd")


static func _picker(parent,options,current,update,width=0):
	var pick = OptionButton.new()
	parent.add_child(pick)
	pick.fit_to_longest_item = false
	pick.custom_minimum_size = Vector2(width,36)
	if not width: pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value in options.values(): pick.add_item(value)
	pick.select(options.keys().find(current))
	UI.picker(pick)
	pick.item_selected.connect(func(index):update.call(options.keys()[index]))
	return pick


static func _spin(parent,n,lo,hi,update):
	var input = SpinBox.new()
	parent.add_child(input)
	input.min_value = lo
	input.max_value = hi
	input.custom_minimum_size = Vector2(130,36)
	input.update_on_text_changed = true
	input.value = n
	input.get_line_edit().add_theme_font_size_override("font_size",17)
	input.value_changed.connect(update)
	return input


static func _refresh(d):
	d._select(d.ids.find(d.selected))


static func _check(d,a,key,text):
	var box = CheckBox.new()
	d.form.add_child(box)
	box.text = text
	box.button_pressed = a[key]
	box.toggled.connect(func(value):a[key] = value)
	d.controls[key] = box


static func build(d,a):
	var host = d.panel.host
	d._text("行动名称",a,"name")
	d.controls.type = _picker(d._row("执行模板"),T.TYPES,a.type,func(kind):
		if kind==a.type: return
		var fresh = T.row(kind)
		for key in ["name","conditions","priority","ap","gains"]: fresh[key] = a[key]
		if a.costs: fresh.costs = a.costs
		d.draft.templates[d.selected] = fresh
		d.draft.get("decision",{}).get("operations",{}).erase(d.selected)
		d.action_tab = 0
		_refresh(d))
	var bar = host._box(d.form,false,false,5)
	var names = ["条件","收支","判定","自动决策"]
	if a.type!="exchange": names.append("水域")
	for i in names.size():
		var go = func():
			d.action_tab = i
			_refresh(d)
		var b = UI.action(bar,names[i],go,0,16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.button(b,d.action_tab==i,true)
	var root = d.form
	var scroll = ScrollContainer.new()
	root.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 241
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.scroll(scroll.get_v_scroll_bar())
	d.form = host._box(scroll,true,true,8)
	match d.action_tab:
		0: _conditions(d,a)
		1: _balance(d,a)
		2: _verdict(d,a)
		3:
			d._number("自动优先级",a,"priority",0,100)
			d._text("额外条件",d.draft.actions,d.selected,"留空不限，填公式时大于 0 执行",true)
			d._note("分值越高越优先。设为 0 只允许手操，仍须满足所有执行条件。")
			d._note("可用指标　"+"、".join(d.draft.metrics.values()) if d.draft.metrics else "新指标可在「能力效果 → 作用目标」中创建。")
		4:
			d.controls.sea_metric = _picker(d._row("出海指标"),T.metrics(d.draft.metrics),a.sea_metric,func(k):a.sea_metric = k)
			d._number("基础门槛",a,"threshold",0,100000)
			if a.type!="explore":
				d._number("出发地人数",a,"source",0,100000)
				d._number("海区粮食费",a,"sea_food",0,100000)
			d._note("门槛为 0 时免检。海区粮食费为 0 时沿用普通消耗。")
			d._note("海况和居民会调整费用及门槛。迁居还需有适宜定居的居民。")
	d.form = root


static func _conditions(d,a):
	if a.type!="exchange":
		d.controls.area = _picker(d._row("适用地区"),T.AREAS,a.area,func(v):a.area = v)
	if a.type in ["expand","explore"]:
		_check(d,a,"explored","需已探索目标地区")
	if a.type=="exchange": d._note("面向本国库存，执行时无需选择地区。")
	if a.type=="move": d._note("选择本国辖区，从相邻且人口最多的本国地区迁入居民。")
	var add = UI.action(d.form,"＋ 添加条件　·　需全部满足",func():
		a.conditions.append({"key":"population","op":"≥","value":1.0})
		_refresh(d),0,16)
	add.disabled = a.conditions.size()>=16
	d.controls.add_condition = add
	var ops = {}
	for key in T.OPERATORS: ops[key] = key
	var fields = T.readings(d.draft)
	for i in a.conditions.size():
		var test = a.conditions[i]
		var line = d.panel.host._box(d.form,false,false,6)
		d.controls["field"+str(i)] = _picker(line,fields,test.key,func(v):test.key = v)
		_picker(line,ops,test.op,func(v):test.op = v,74)
		d.controls["value"+str(i)] = _spin(line,test.value,-1000000,1000000,func(n):test.value = n)
		UI.action(line,"移除",func():
			a.conditions.remove_at(i)
			_refresh(d),64,16)


static func _balance(d,a):
	d._number("行动力消耗",a,"ap",1,100)
	if a.type in ["expand","move"]:
		d._number("迁入人数上限",a,"party",1,100000)
		d._note("每次迁出至多四分之一适宜居民。")
	if a.type=="explore":
		d._number("地形收益倍数",a,"multiplier",0,100)
		_check(d,a,"loss","失败时损失 1 人")
	for key in ["costs","gains"]:
		var table = a[key]
		var free = d.draft.stores.keys().filter(func(k):return not table.has(k))
		var button = UI.action(d.form,"＋ 添加消耗" if key=="costs" else "＋ 添加成功收益",func():
			table[free.front()] = 1.0
			_refresh(d),0,16)
		button.disabled = not free
		d.controls["add_"+key] = button
		for id in table.keys():
			var options = {}
			for k in [id]+free: options[k] = d.draft.stores[k].name
			var line = d.panel.host._box(d.form,false,false,6)
			d.controls[key+"/"+id] = _picker(line,options,id,func(v):
				if v==id: return
				table[v] = table[id]
				table.erase(id)
				_refresh(d))
			d.controls[key+"/amount/"+id] = _spin(line,table[id],1,1000000,func(n):table[id] = n)
			UI.action(line,"移除",func():
				table.erase(id)
				_refresh(d),64,16)
	d._message("尝试即扣费，成功后再发放收益。库存上限以世界资源为准。")


static func _verdict(d,a):
	d.controls.mode = _picker(d._row("成功判定"),T.MODES,a.mode,func(k):
		a.mode = k
		_refresh(d))
	if a.mode=="chance": d._number("成功率 %",a,"chance",0,100)
	if a.mode=="roll":
		d.controls.metric = _picker(d._row("判定指标"),T.metrics(d.draft.metrics),a.metric,func(k):a.metric = k)
		if a.type=="explore":
			d._number("保底次数",a,"guarantee",0,100)
			d._note("目标加上此前探索次数。保底次数设为 0 可关闭保底。")
		if a.type=="expand": d._note("目标加上周边领土的支援与阻力。")
		d._note("掷十面骰，点数不超过目标则成功。目标达到 10 时必定成功。")
	if a.mode=="always": d._note("满足条件并支付费用后直接生效，不消耗随机数。")
