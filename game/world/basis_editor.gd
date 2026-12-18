extends ConfirmationDialog
## 只在世界创作桌编辑副本，应用时一次替换资源、能力、初始物资和关联配方。
const Model = preload("res://simulation/economy/world_basis.gd")
const UI = preload("res://game/ui/observer_style.gd")
const GROUPS = ["stores","skills","effects","policy","templates"]
const Effects = Model.Effects
const Templates = Model.Templates
const ActionForm = preload("action_form.gd")
var metric_dialog = ConfirmationDialog.new()
var metric_name = LineEdit.new()
var metric_error
var metric_id = ""
var decision_editor = preload("decision_editor.gd").new()
var action_tab = 0
var panel
var draft
var stock
var recipes
var tabs = []
var group
var ids
var selected
var list = ItemList.new()
var form
var tools
var remove
var notice
var refs
var controls = {}


func build(settings):
	panel = settings
	decision_editor.build(self)
	title = "世界基底"
	ok_button_text = "应用到世界"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	UI.dialog(self,22)
	UI.button(get_cancel_button())
	var host = panel.host
	var col = host._box(self,true,true,12)
	var bar = host._box(col,false,false,8)
	for label in ["资源与成长点","能力与加点","能力效果","自动决策","行动模板"]:
		var button = UI.action(bar,label,_page.bind(tabs.size()),150,18)
		button.toggle_mode = true
		tabs.append(button)
	UI.rule(col)
	var body = host._box(col,false,true,22)
	var left = host._box(body,true,false,10)
	left.custom_minimum_size.x = 222
	left.add_child(list)
	UI.index_list(list)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_font_size_override("font_size",18)
	list.add_theme_constant_override("v_separation",12)
	list.item_selected.connect(_select)
	tools = host._box(left,false,false,6)
	UI.action(tools,"新增",_add.bind(false),68,16)
	UI.action(tools,"复制",_add.bind(true),68,16)
	remove = UI.action(tools,"移除",_remove,68,16)
	form = host._box(body,true,true,10)
	form.custom_minimum_size.x = 540
	UI.rule(col)
	refs = host._label(col,"",16,"text_dim",true)
	notice = host._label(col,"",16,"text",true)
	confirmed.connect(apply)
	add_child(metric_dialog)
	UI.dialog(metric_dialog,18)
	metric_dialog.dialog_hide_on_ok = false
	metric_dialog.ok_button_text = "确定"
	metric_dialog.cancel_button_text = "取消"
	var box = host._box(metric_dialog,true,true,10)
	host._label(box,"同名指标可供多条效果和行动共用，初值为 0。",16,"text_dim")
	box.add_child(metric_name)
	metric_name.placeholder_text = "例如 魔力强度"
	metric_name.max_length = 12
	metric_name.add_theme_font_size_override("font_size",19)
	metric_error = host._label(box,"",16,"text_dim")
	metric_dialog.confirmed.connect(_save_metric)
	metric_name.text_submitted.connect(func(_s):_save_metric())


func edit():
	if panel.entry not in ["create","edit"]: return
	controls.clear()
	draft = panel.basis_pack.duplicate(true)
	recipes = panel.production.duplicate(true)
	stock = panel.stock.duplicate()
	_page(0)
	popup_centered(Vector2i(885,580))


func _page(index,focus=""):
	if not _leave(): return
	group = GROUPS[index]
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i==index)
		tabs[i].add_theme_color_override("font_color",UI.MINT if i==index else UI.DIM)
	list.clear()
	tools.visible = group!="policy"
	if group=="policy":
		ids = draft.templates.keys()
		for action in draft.templates.values(): list.add_item("行动　"+action.name)
		for row in recipes.rows:
			ids.append(row.id)
			list.add_item("产业　"+row.name)
	else:
		var native = [Model.STORES,Model.SKILLS,Effects.DEFAULTS,{},Templates.defaults()][index]
		ids = native.keys().filter(func(key):return draft[group].has(key))
		for key in draft[group]:
			if key not in native: ids.append(key)
		for key in ids: list.add_item(draft[group][key].name)
		for button in tools.get_children(): button.disabled = ids.size()>=_limit()
		tools.get_child(1).disabled = not ids or ids.size()>=_limit()
	controls.clear()
	_select(maxi(0,ids.find(focus)))


func _limit():
	if group=="templates": return Templates.LIMIT
	return Effects.LIMIT if group=="effects" else Model.LIMIT


func _note(text,tint=UI.DIM):
	var label = panel.host._label(form,text,16,"text_dim")
	label.add_theme_color_override("font_color",tint)
	label.clip_text = true
	label.tooltip_text = text


func _row(title_text):
	var line = panel.host._box(form,false,false,10)
	var label = panel.host._label(line,title_text,17)
	label.custom_minimum_size = Vector2(138,36)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return line


func _number(caption,obj,key,lo,hi):
	var field = SpinBox.new()
	_row(caption).add_child(field)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if key in ["tools","study"]: field.step = 0.01
	field.min_value = lo
	field.max_value = hi
	field.update_on_text_changed = true
	field.value = obj[key]
	field.get_line_edit().add_theme_font_size_override("font_size",18)
	field.value_changed.connect(func(n): obj[key] = n)
	controls[key] = field


func _text(caption,obj,key,hint="",optional=false):
	var field = LineEdit.new()
	_row(caption).add_child(field)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size",18)
	field.max_length = 12 if key=="name" else 240
	field.text = obj.get(key,"")
	field.placeholder_text = hint
	field.caret_blink = true
	field.text_changed.connect(func(value):
		if optional and not value: obj.erase(key)
		else: obj[key] = value
		if key=="name":
			list.set_item_text(list.get_selected_items()[0],value)
			_reference())
	controls[key] = field


func _sync_names():
	if group in ["effects","templates"] or not controls.has("name"): return ""
	var old = controls.name.get_meta("original")
	var title_text = controls.name.text
	if title_text==old: return ""
	var names = Model.EXTRA.duplicate()+draft.metrics.values()
	for table in [draft.stores,draft.skills]:
		for key in table:
			if key!=selected: names.append(table[key].name)
	if title_text in names or not RegEx.create_from_string("^"+Model.Formula.IDENT+"$").search(title_text):
		return "请使用不重复的属性名，首字不能是数字"
	if group=="stores":
		for row in recipes.rows:
			if row.outputs.has(old) and row.outputs.has(title_text): return row.name+"已有同名产物"
		for row in recipes.rows:
			if not row.outputs.has(old): continue
			row.outputs[title_text] = row.outputs[old]
			row.outputs.erase(old)
	_rewrite(old,title_text)
	controls.name.set_meta("original",title_text)
	return ""


func _rewrite(old,title_text):
	for table in [draft.stores,draft.skills,draft.effects]:
		for row in table.values():
			for key in ["change","priority","formula","condition"]:
				if row.has(key): row[key] = Model.Formula.rename(row[key],old,title_text)
	for table in [draft.weights,draft.actions]:
		for key in table: table[key] = Model.Formula.rename(table[key],old,title_text)


func _leave():
	var issue = _sync_names()
	if not issue: return true
	_message(issue,true)
	for i in tabs.size(): tabs[i].set_pressed_no_signal(GROUPS[i]==group)
	list.select(ids.find(selected))
	return false


func _select(i):
	if not _leave(): return
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	controls.clear()
	_reference()
	_message("公式可用四则运算、min、max、floor、round、abs。除数为零时本项取 0。")
	if not ids:
		remove.disabled = true
		_note("这里还没有"+({"effects":"效果","templates":"行动"}.get(group,"能力"))+"。点击左侧「新增」开始设置。",UI.MINT)
		return
	if selected!=ids[i]: action_tab = 0
	selected = ids[i]
	list.select(i)
	list.ensure_current_is_visible()
	remove.disabled = false
	if group=="templates":
		_message("修改执行模板会重设判定和地区设置。每次尝试至少消耗 1 点行动力。")
		ActionForm.build(self,draft.templates[selected])
		return
	if group=="effects":
		_effect()
		return
	if group=="policy":
		_policy(i)
		return
	var row = draft[group][selected]
	var skill = group=="skills"
	var builtin = not skill and selected in Model.STORES
	remove.disabled = builtin
	if not builtin:
		_text("名称",row,"name")
		controls.name.set_meta("original",row.name)
	else: _note(row.name+"　·　"+("国家能力" if skill else "世界资源"),UI.MINT)
	if selected in Model.STOCK:
		_number("每人初始粮食" if selected=="food" else "每国初始数量",stock,Model.STOCK[selected],0,99)
	elif row.has("start"):
		_number("默认初始值",row,"start",0,100 if skill or selected=="points" else 1000000)
	else:
		_note("初始等级取自国家设定。移除能力会将公式中的对应读数换成 0。")
	var capped = skill or selected=="points"
	_number("等级上限" if skill else ("积存上限" if capped else "上限 · 0 不限"),row,"cap",int(capped),100 if capped else 1000000)
	_text("每年补充" if selected=="points" else "年末变化",row,"change")
	if skill:
		_number("每级成长点",row,"cost",1,100)
		_text("自动优先级",row,"priority","留空沿用国策，0 停止自动投入")
		var on = CheckBox.new()
		_row("允许加点").add_child(on)
		on.text = "玩家和自动决策均可投入"
		on.button_pressed = row.enabled
		on.toggled.connect(func(value): row.enabled = value)
		controls.enabled = on
		_note("正分越高越优先。每次投入后重算，年末变化取整数。")
	else:
		if selected=="food":
			_number("口粮需求 %",row,"ration",0,200)
			_number("目标储备年数",row,"reserve",0,20)
			_number("陈粮年损耗 %",row,"old_loss",0,100)
			_number("新粮年损耗 %",row,"fresh_loss",0,100)
		elif selected=="ore":
			_number("百人农具耗矿",row,"tools",0,1000)
			_number("百人科研耗矿",row,"study",0,1000)
		if selected!="food": _note("年末在生产和消耗后统一计算。例如 A.领地 * 2 - A.人口 / 10。")
		if selected=="points": _note("从第二年起按公式补充，取非负整数。国家特性的奖励也受上限约束。")
		elif selected=="food": _note("先结口粮和仓储，再按整数增减。谷仓可将年损耗降至四分之一。")
		else: _note("负数扣除库存，最多扣至零。可在世界产业中选择同名产物。")


func _metric(id=""):
	metric_id = id
	metric_dialog.title = "指标改名" if id else "新建指标"
	metric_name.text = draft.metrics.get(id,"")
	metric_error.text = ""
	metric_dialog.popup_centered(Vector2i(430,160))
	metric_name.grab_focus()
	metric_name.select_all()


func _save_metric():
	var title_text = metric_name.text.strip_edges()
	var names = Templates.metrics(draft.metrics)
	names.erase(metric_id)
	var taken = Model.EXTRA.duplicate()+names.values()
	for item in draft.skills.values()+draft.stores.values(): taken.append(item.name)
	if title_text in taken or not RegEx.create_from_string("^"+Model.Formula.IDENT+"$").search(title_text):
		metric_error.text = "请使用不重复的名称，首字不能是数字。"
		return
	if metric_id: _rewrite(draft.metrics[metric_id],title_text)
	else: metric_id = "metric_"+Crypto.new().generate_random_bytes(8).hex_encode()
	draft.metrics[metric_id] = title_text
	draft.effects[selected].target = metric_id
	metric_dialog.hide()
	_select(ids.find(selected))


func _prune_metrics():
	var used = []
	for effect in draft.effects.values(): used.append(effect.target)
	for a in draft.templates.values():
		for test in a.conditions: used.append(test.key)
		if a.mode=="roll": used.append(a.metric)
		elif draft.metrics.has(a.metric): a.metric = "explore"
		if a.threshold and a.type!="exchange": used.append(a.sea_metric)
		elif draft.metrics.has(a.sea_metric): a.sea_metric = "voyage"
	if not draft.metrics: return
	var formulas = draft.actions.values()+draft.weights.values()
	for row in draft.stores.values()+draft.skills.values(): formulas.append_array([row.change,row.get("priority","")])
	var refs = Model.Formula.references()
	for f in formulas:
		for token in refs.search_all(f): used.append(token.get_string())
	for key in draft.metrics.keys():
		if key not in used and "A."+draft.metrics[key] not in used: draft.metrics.erase(key)


func _effect():
	var row = draft.effects[selected]
	var targets = Effects.targets(draft.skills,draft.stores,draft.metrics)
	_text("效果名称",row,"name")
	var pick = OptionButton.new()
	var line = _row("作用目标")
	line.add_child(pick)
	UI.action(line,"＋ 新建指标",_metric,112,16)
	var rename = UI.action(line,"改名",func():_metric(row.target),66,16)
	rename.visible = draft.metrics.has(row.target)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.fit_to_longest_item = false
	for label in targets.values(): pick.add_item(label)
	pick.select(targets.keys().find(row.target))
	UI.picker(pick)
	controls.target = pick
	var hint = panel.host._label(form,"",16,"text_dim",true)
	hint.clip_text = true
	_text("触发条件",row,"condition","留空始终生效，填公式时大于 0 生效")
	_text("效果公式",row,"formula")
	var field = controls.formula
	var bar = _row("插入能力")
	var insert = OptionButton.new()
	bar.add_child(insert)
	insert.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insert.add_item("选择能力插入公式" if draft.skills else "未定义能力，可使用常数")
	insert.disabled = not draft.skills
	for skill in draft.skills.values(): insert.add_item("A."+skill.name)
	UI.picker(insert)
	var focus = [field]
	controls.condition.focus_entered.connect(func(): focus[0] = controls.condition)
	field.focus_entered.connect(func(): focus[0] = field)
	insert.item_selected.connect(func(index):
		if not index: return
		var input = focus[0]
		input.grab_focus()
		input.insert_text_at_caret(insert.get_item_text(index))
		input.text_changed.emit(input.text)
		insert.select(0))
	UI.rule(form)
	_note("单项贡献　·　各能力取相同等级，最高取各自上限。",UI.TEXT)
	var preview = panel.host._label(form,"",18,"text",true)
	preview.clip_text = true
	var limits = panel.host._label(form,"",16,"text_dim",true)
	limits.clip_text = true
	var update = func(_value):
		var port = row.target
		var annual = port not in Effects.LABELS
		hint.text = "年末与目标自身变化相加，负数扣减，受目标上限约束。" if annual else Effects.LABELS[port][2]
		hint.tooltip_text = hint.text
		limits.text = "与目标的年末公式合并后统一结算。" if annual else "同一目标相加后限制在 0 至 %d，%s。"%[Effects.LABELS[port][1],"保留小数" if port=="stock" else "四舍五入"]
		if draft.metrics.has(port):
			hint.text = "即时指标，按当前能力计算。可作为行动条件、判定值和出海门槛。"
			hint.tooltip_text = hint.text
			limits.text = "同一指标的效果相加，可通过 A."+draft.metrics[port]+" 在自动决策里引用。"
		var result = Effects.build({selected:row},draft.skills,draft.stores,draft.metrics)
		preview.add_theme_color_override("font_color",Color("ffae8b") if result.error else UI.MINT)
		preview.text = result.error
		if result.error: return
		var parts = []
		for level in [0,1,5,10]:
			var sample = {"abilities":{}}
			for key in draft.skills:
				var value = mini(level,draft.skills[key].cap)
				if key in Model.SKILLS: sample["housing" if key=="pop" else key] = value
				else: sample.abilities[key] = value
			var amount = Effects.total(sample,result.terms[port])
			parts.append("%d 级 → %s"%[level,String.num(amount,2)])
		preview.text = "　　 ".join(parts)
	pick.item_selected.connect(func(index):
		row.target = targets.keys()[index]
		rename.visible = draft.metrics.has(row.target)
		update.call(index))
	field.text_changed.connect(update)
	controls.condition.text_changed.connect(update)
	update.call(0)



func _policy(i):
	var mode = draft.get("decision",{}).get("mode","legacy")
	UI.action(form,"供需试验　·　"+decision_editor.MODES[mode],decision_editor.edit,180,17)
	_note(list.get_item_text(i),UI.MINT)
	if i<draft.templates.size():
		_text("行动条件",draft.actions,selected,"留空沿用世界法则",true)
		_note("结果大于 0 才允许自动行动，仍需满足地形、人口和费用要求。")
		_note("例如 A.粮食 - A.需粮 * 2，留足两年口粮再行动。")
	else:
		_text("分配权重",draft.weights,selected,"留空取该国的产业偏好",true)
		_note("全部留空沿用原决策。填写后按各产业的非负权重分配人手。")
		_note("例如 max(0, A.需粮 * 2 - A.粮食)，缺粮时提高这项产业的权重。")
		_note("所有权重为 0 时沿用国家偏好。")
	UI.rule(form)
	_note("在「能力与加点」中设置每项能力的自动投入优先级。")


func _reference():
	var names = Model.EXTRA.duplicate()+draft.metrics.values()
	for table in [draft.stores,draft.skills]:
		for row in table.values(): names.append(row.name)
	refs.text = "属性用 A.名称 引用　"+"、".join(names)
	if group=="effects":
		refs.text = "可用能力　"+"　".join(draft.skills.values().map(func(row):return "A."+row.name))
	if group=="templates":
		refs.text = "行动按优先级从高到低执行。每次行动后重新检查条件和库存。"
		if draft.get("decision",{}).get("mode","")=="apply": refs.text = "按供需比较，优先级为零仅手操。边地成功操作在「自动决策 → 供需试验」设置。"
	refs.tooltip_text = refs.text
	refs.clip_text = true
	refs.mouse_filter = Control.MOUSE_FILTER_PASS


func _message(text,error=false):
	notice.text = text
	notice.tooltip_text = text
	notice.add_theme_color_override("font_color",Color("ffae8b") if error else UI.MINT)


func _add(copy):
	if ids.size()>=_limit() or not _leave(): return
	var id = ("act_" if group=="templates" else "custom_")+Crypto.new().generate_random_bytes(8).hex_encode()
	var row = Model.store_row("资源") if group=="stores" else Model.skill_row("能力")
	if group=="effects": row = Effects.row("效果","store/points")
	if group=="templates": row = Templates.row("exchange")
	if copy and group=="templates": row = draft.templates[selected].duplicate(true)
	elif copy:
		for key in row:
			if draft[group][selected].has(key): row[key] = draft[group][selected][key]
	var names = []
	for table in ([draft[group]] if group in ["effects","templates"] else [draft.stores,draft.skills]):
		for item in table.values(): names.append(item.name)
	var suffix = ids.size()+1
	var prefix = row.name.left(9)
	while prefix+str(suffix) in names: suffix += 1
	row.name = prefix+str(suffix)
	draft[group][id] = row
	if copy and group=="templates" and draft.get("decision",{}).get("operations",{}).has(selected):
		draft.decision.operations[id] = draft.decision.operations[selected].duplicate()
	if copy and group=="templates" and draft.actions.has(selected): draft.actions[id] = draft.actions[selected]
	_page(GROUPS.find(group),id)
	controls.name.grab_focus()
	controls.name.select_all()


func _remove():
	if not ids or remove.disabled: return
	if group=="templates":
		draft.actions.erase(selected)
		draft.get("decision",{}).get("operations",{}).erase(selected)
	if group in ["stores","skills"]:
		for a in draft.templates.values():
			if a.costs.has(selected) or a.gains.has(selected) or a.conditions.any(func(test):return test.key==("skill/" if group=="skills" else "store/")+selected):
				_message("请先调整行动「"+a.name+"」中使用此项的条件或收支。",true)
				return
		var old = controls.name.get_meta("original")
		_rewrite(old,null)
		for id in draft.effects.keys():
			if draft.effects[id].target==("skill/" if group=="skills" else "store/")+selected:
				draft.effects.erase(id)
	controls.clear()
	draft[group].erase(selected)
	_page(GROUPS.find(group))
	if group in ["stores","skills"]: _message("已将公式中的相关读数替换成 0，并移除以该项为目标的效果。取消可放弃本次编辑。")


# 国家只记录等级和偏好。世界修改不触碰其他世界和独立国家模板。
func _sync_countries():
	var model = Model.new(draft)
	for cid in panel.bundled:
		var country = panel.bundled[cid].duplicate()
		var favorite = model.favorite(country.policy)
		if favorite!=country.policy[2] or (favorite and draft.skills[favorite].name!=Model.SKILLS.get(favorite,"")):
			country.policy = panel.Simulation.Packs.make_policy(country.policy[1],favorite,draft.skills)
		if country.has("initial_skills"):
			country.initial_skills = country.initial_skills.duplicate()
			for id in country.initial_skills.keys():
				if not draft.skills.has(id): country.initial_skills.erase(id)
				else: country.initial_skills[id] = model.initial(country,id)
			if not country.initial_skills: country.erase("initial_skills")
		panel.bundled[cid] = country
		if panel.seats.has(cid) and not country.has("entity_rules"):
			panel.seats[cid].subtitle.text = model.policy_summary(country.policy)


func apply():
	if panel.entry not in ["create","edit"]: return
	if not _leave(): return
	_prune_metrics()
	var issue = Model.problem(draft,recipes)
	if issue:
		_message(issue,true)
		return
	panel.set_production(recipes)
	panel.basis_pack = draft.duplicate(true)
	_sync_countries()
	panel.stock = stock.duplicate()
	panel.openings.basis_changed()
	panel._refresh()
	hide()
