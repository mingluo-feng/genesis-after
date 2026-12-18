extends "res://game/editors/editor_base.gd"
## 编辑独立副本。应用时只交回国家草稿，保存国家后才更新本地名单。
signal applied(data,stats)
const Base = preload("res://simulation/countries/country_base.gd")
const Core = Base.Core
var bound = {}
var prior_stats = {}
var template_stats = []
var counted = false
var copy_button
var delete_button
const SECTIONS = Base.SECTIONS
var draft
var original
var inputs
var example_inputs = OptionButton.new()
var parent_editor
var heading
var tabs = []
var section = "属性"
var items = ItemList.new()
var selected = ""
var form
var guide = RichTextLabel.new()
var status
var sources = OptionButton.new()
var library = OptionButton.new()
var templates = []
var landless = false
var entity_note = ""


var combinations = preload("res://game/editors/evolution/template_traits.gd").new()


func _ready():
	combinations.mount(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg = PanelContainer.new()
	bg.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),24,0,Color.TRANSPARENT))
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = _box(bg,false,16)
	var bar = _box(page,true,12)
	heading = _label(bar,"国家基底",26,UI.WHITE)
	_field(bar,sources)
	sources.item_selected.connect(func(_i): _library())
	_field(bar,library)
	_action(bar,"复制到草稿",_copy_template)
	_action(bar,"清空",_replace.bind(Base.blank()))
	var body = _box(page,true,14)
	body.size_flags_vertical = FILL
	var left = _column(body,0.85)
	var row = _box(left,true)
	for i in SECTIONS.size():
		var b = _action(row,SECTIONS[i],_switch.bind(i))
		b.size_flags_horizontal = FILL
		b.toggle_mode = true
		tabs.append(b)
	_list(left,items)
	items.item_selected.connect(func(i): _select(items.get_item_metadata(i)))
	var tools = _box(left,true)
	_action(tools,"新增",_add.bind(false))
	copy_button = _action(tools,"复制",_add.bind(true))
	delete_button = _action(tools,"删除",_remove)
	form = _column(body,1.2)
	var right = _column(body,1.05)
	var title = _box(right,true)
	_label(title,"读数与试算",20,UI.WHITE)
	_action(title,"试算十年",_trial,"play")
	for option in ["按草稿初值","丰收 · 存粮为人口的两倍","缺粮 · 存粮为人口的一半"]:
		example_inputs.add_item(option)
	_field(right,example_inputs)
	example_inputs.item_selected.connect(func(_i): _trial())
	guide.size_flags_vertical = FILL
	guide.custom_minimum_size.y = 150
	guide.add_theme_font_size_override("normal_font_size",16)
	guide.add_theme_constant_override("line_separation",6)
	UI.scroll(guide.get_v_scroll_bar())
	right.add_child(guide)
	var footer = _box(page,true,12)
	status = _label(footer,"",16,UI.MINT)
	_action(footer,"特性组合",_combinations)
	_action(footer,"取消",cancel)
	_action(footer,"检查",_validate)
	_action(footer,"应用到国家草稿",_apply,"forward")


func edit(editor,p,index):
	parent_editor = editor
	heading.text = "国家基底　/　"+(p.name if p.name else "新建国家")
	original = p.get("country_base",Base.blank())
	draft = original.duplicate(true)
	prior_stats = p.stats.duplicate()
	bound = prior_stats.duplicate()
	counted = editor.Packs.entity_population(p)
	landless = not editor.Packs.needs_capital(p)
	example_inputs.visible = not landless
	example_inputs.select(0)
	var n = p.stats.pop*editor.preset.people_per_point
	if landless: n = p.stats.pop if editor.Packs.entity_population(p) else 0
	inputs = Base.facts({"pop":n,"stats":p.stats,"target":editor.production.grouped(editor.production.target(p.industries)),"moves":0 if landless else p.stats.ap,
		"land":[] if landless else ["定都地"]})
	inputs.merge(Base.entity_facts({}))
	entity_note = ""
	if p.has("entity_rules"):
		var entity = editor.Packs.Behavior.from_country(p)
		var body = editor.Packs.Behavior.entity_trait(entity)
		inputs["活动强度"] = body.get("entity",{}).get("initial",0)
		if editor.Packs.entity_population(p): inputs["遗留物数量"] = n
		var details = []
		if entity.has("deposit"): details.append("地区遗留物　"+entity.deposit.name+("（每份计一人口）" if entity.deposit.get("population") else ""))
		if body: details.append("活动实体　"+body.name+" · 持续 %d 天" % body.entity.days)
		if entity.has("birth"): details.append("孕育　覆盖 %d%% 起，每日最多积累 %d，消耗 %d" % [entity.birth.min_percent,entity.birth.daily_at_full,entity.birth.cost])
		if entity.has("contact"):
			var contact = entity.contact
			details.append("接触关系　"+contact.name+" · 潜伏 %d 天" % contact.delay)
			var exempt = []
			var names = {}
			for id in editor.species_profiles: names[id] = editor.species_profiles[id].name
			for id in editor.Packs.SPECIES:
				var label = editor.Packs.SPECIES[id].name
				names[id] = label
				names[editor.Packs.Species.key(editor.Packs.Species.builtin(id,label))] = label
			for id in contact.immune:
				var label = names.get(id,id)
				if label not in exempt: exempt.append(label)
			if not contact.get("affects_bodiless",false): exempt.append("无实体种族（如颜文字）")
			if exempt: details.append("免疫　"+"、".join(exempt))
		if entity.has("archive"): details.append("收纳记录　"+entity.archive)
		entity_note = "\n".join(details)
	sources.clear()
	sources.add_item("示例 · 兴修水利")
	templates = [Base.sample()]
	template_stats = [{}]
	if p.has("entity_rules"):
		sources.add_item("本国 · 按当前实体配置生成")
		templates.append(Base.standard(p,not landless,editor.Packs.per_region))
		template_stats.append({})
	for other in editor.roster.values():
		if other.has("country_base"):
			sources.add_item("国家 · "+other.name)
			templates.append(other.country_base)
			template_stats.append(other.stats)
	sources.add_item("国技库")
	var skills = Base.blank()
	for id in Base.Institutions.Species.skill_pack.catalog.countries:
		var skill = Base.Institutions.definition(id)
		if not skill: continue
		skills["特性"][skill.name] = true
		skills["规律"][skill.name] = {"国技":id,"特性":skill.name,"参数":Base.Institutions.values(skill)}
	templates.append(skills)
	template_stats.append({})
	_library()
	_switch(index)
	_info("本国独立生效。保存国家后随名单一起导出。")
	move_to_front()
	show()


func _library():
	library.clear()
	var source = templates[sources.selected]
	if sources.selected==templates.size()-1:
		for key in source["规律"]:
			library.add_item(key)
			var i = library.item_count-1
			library.set_item_metadata(i,["规律",key])
			library.get_popup().set_item_tooltip(i,Base.Institutions.describe(source["规律"][key]["国技"]))
		library.get_popup().max_size.y = 460
		return
	library.add_item("完整基底（替换）")
	for group in SECTIONS:
		for key in source[group]:
			if group=="属性" and key in Core.FIELDS and not template_stats[sources.selected]: continue
			library.add_item(group+" · "+key)
			library.set_item_metadata(library.item_count-1,[group,key])


func _copy_template():
	var source = templates[sources.selected]
	var stats = template_stats[sources.selected]
	if library.selected==0 and sources.selected!=templates.size()-1:
		_replace(source,stats)
		return
	var ref = library.get_selected_metadata()
	if ref[0]=="属性" and ref[1] in Core.FIELDS and draft.format==Base.FORMAT:
		var key = ref[1]
		if key in Core.BINDINGS: bound[Core.BINDINGS[key]] = stats[Core.BINDINGS[key]]
		else: draft["属性"][key] = source["属性"][key].duplicate()
		_switch(0)
		_select(key)
		_info("已复制「"+key+"」的初值，请检查本国适用范围。")
		return
	var copy = Base.reuse(draft,source,ref[0],ref[1])
	if not copy.ok:
		_info(copy.error,true)
		return
	draft = copy.data
	_switch(SECTIONS.find(ref[0]))
	_select(ref[1])
	_info("已复制「"+ref[1]+"」及相关定义。")


func _replace(data,stats={}):
	if draft["规律"] or draft["特性"] or draft["属性"].keys().any(func(key): return key not in Core.FIELDS) or stats:
		var hint = "同时替换核心属性初值。" if stats else "保留核心属性初值。"
		parent_editor.ask_discard(_load.bind(data,stats),"用所选内容替换当前国家基底吗？"+hint)
	else: _load(data,stats)


func _load(data,stats={}):
	var next = data.duplicate(true)
	if stats:
		for key in Core.BINDINGS.values(): bound[key] = stats[key]
	elif draft.format==Base.FORMAT and next.format==Base.FORMAT:
		for key in Core.FIELDS: next["属性"][key] = draft["属性"][key].duplicate()
	draft = next
	_switch(0)
	_info("已更新副本，仅影响当前草稿。")


func cancel():
	if draft!=original or bound!=prior_stats: parent_editor.ask_discard(hide,"放弃本次基底调整，返回国家草稿吗？")
	else: hide()


func _info(message,error=false):
	status.text = message
	status.tooltip_text = message
	status.add_theme_color_override("font_color",Color("ffae92") if error else UI.MINT)


func _switch(i):
	for j in tabs.size(): tabs[j].set_pressed_no_signal(i==j)
	section = SECTIONS[i]
	_refresh()


func _ability_id(key):
	return "pop" if key=="住房" else Core.LEVELS.get(key,"")


func _item_label(key):
	var row = draft[section][key]
	if section=="属性" and key in Core.FIELDS:
		var value = bound[row["绑定"]] if row.has("绑定") else row["初值"]
		if not Core.supports(key,landless,counted): return key+"　· 不适用"
		var number = String.num(value,3) if value is float else str(value)
		return parent_editor.basis.skills.get(_ability_id(key),{}).get("name",key)+"　"+number+"　· 核心"
	if section=="属性": return key+"　"+str(row["初值"])+(" · "+draft["归属"][key] if draft.get("归属",{}).has(key) else "")
	if section=="特性" and not row: return key+"　· 已关闭"
	if section=="规律":
		if not row.get("启用",true): return key+"　· 已关闭"
		if not draft["特性"].get(row.get("特性",""),true): return key+"　· 特性关闭"
	return key


func _refresh(pick=""):
	items.clear()
	for key in draft[section]:
		if section=="属性" and key in Core.LEVELS and _ability_id(key) not in parent_editor.basis.skills: continue
		items.add_item(_item_label(key))
		items.set_item_metadata(items.item_count-1,key)
	if not draft[section].has(pick) or (section=="属性" and pick in Core.LEVELS and _ability_id(pick) not in parent_editor.basis.skills): pick = items.get_item_metadata(0) if items.item_count else ""
	_select(pick)


func _add(copy):
	if copy and not selected: return
	if copy and section=="属性" and selected in Core.FIELDS:
		_info("核心属性绑定本国实值，只能有一项。可为它添加多条规律。",true)
		return
	var names = draft[section]
	if copy and section=="规律" and names[selected].has("国技"):
		_info("同一国技只能生效一次，可直接修改参数或新增年度规律。",true)
		return
	var key = selected+"副本" if copy else "新"+section
	var prefix = key
	var i = 1
	while names.has(key):
		i += 1
		key = prefix+str(i)
	if copy:
		names[key] = names[selected] if section=="特性" else names[selected].duplicate(true)
	elif section=="属性": names[key] = {"类型":"存量","初值":0.0}
	elif section=="特性": names[key] = true
	else:
		var fields = _targets()
		names[key] = {"目标":fields.front(),"公式":"1","条件":"1"}
	_refresh(key)
	_info("已添加 "+key)


func _remove():
	if not selected: return
	if section=="属性" and selected in Core.FIELDS:
		_info("核心属性与国家数据绑定，不能删除。可停用关联规律。",true)
		return
	for key in draft["规律"]:
		var r = draft["规律"][key]
		var used = section=="特性" and r.get("特性","")==selected
		if section=="属性": used = Base.uses_field(r,selected)
		if used:
			_info("「"+key+"」仍引用此项，请先调整规律。",true)
			return
	Base.Traits.rename(draft,section,selected)
	draft[section].erase(selected)
	_refresh()
	_info("已从草稿删除。")


func _rename(entry,group):
	var key = entry.get_meta("key")
	var name = entry.text.strip_edges()
	if name==key or not draft[group].has(key): return
	if not Base.F._id(name) or draft[group].has(name) or (group=="属性" and name in Core.FIELDS):
		entry.text = key
		_info("名称为空、过长或已存在，保留原名。",true)
		return
	var table = draft[group]
	entry.set_meta("key",name)
	table[name] = table[key]
	table.erase(key)
	Base.Traits.rename(draft,group,key,name)
	for r in draft["规律"].values():
		if group=="特性" and r.get("特性","")==key: r["特性"] = name
		if group=="属性":
			for field in ["目标","来源"]:
				if r.get(field,"")==key: r[field] = name
			for field in ["条件","公式"]:
				if r.has(field): r[field] = Base.F.R.Formula.rename(r[field],key,name)
	if section==group and selected==key:
		selected = name
		for i in items.item_count:
			if items.get_item_metadata(i)==key:
				items.set_item_metadata(i,name)
	_changed()


func _line(label,value,callback):
	_label(form,label)
	var entry = LineEdit.new()
	entry.text = str(value)
	_field(form,entry)
	entry.text_changed.connect(callback)
	return entry


func _choice(label,options,current,callback):
	_label(form,label)
	var control = OptionButton.new()
	for option in options:
		var title = option if option else "不限特性"
		if label=="作用目标": title = parent_editor.basis.skills.get(_ability_id(option),{}).get("name",title)
		control.add_item(title)
	control.select(options.find(current))
	_field(form,control)
	control.item_selected.connect(func(i): callback.call(options[i]); _changed())
	return control


func _toggle(label,value,callback):
	var b = CheckBox.new()
	b.text = label
	b.button_pressed = value
	b.toggled.connect(func(on): callback.call(on); _changed())
	form.add_child(b)


func _number(row,key,fallback,label=""):
	_line(label if label else key,row.get(key,fallback),func(s):
		row[key] = s.to_float() if s.is_valid_float() else s
		_changed())


func _changed():
	for i in items.get_selected_items():
		var key = items.get_item_metadata(i)
		if draft[section].has(key): items.set_item_text(i,_item_label(key))
	_info("草稿已修改，可检查或重新试算。")
	_help()


func _targets():
	var keys = draft["属性"].keys()+Base.PORTS.keys()+(Base.POLICY if draft.format!="country-base-1" else [])
	for key in Core.FIELDS:
		if not Core.supports(key,landless,counted) or (key in Core.LEVELS and _ability_id(key) not in parent_editor.basis.skills): keys.erase(key)
	return keys


func _core(key):
	_label(form,parent_editor.basis.skills.get(_ability_id(key),{}).get("name",key)+"　· 核心属性",22,UI.WHITE)
	var active = key in _targets()
	var unit = "份" if counted else "每点 %d 人" % parent_editor.preset.people_per_point
	var label = "初值（"+unit+"）" if key=="人口" else "初值"
	if not active:
		_label(form,"本国没有对应的地区账户。")
		return
	if key in Core.BINDINGS:
		var stat = Core.BINDINGS[key]
		var field = parent_editor.stats[stat]
		_number(bound,stat,0,label+"　%d～%d" % [field.min_value,field.max_value])
	else: _number(draft["属性"][key],"初值",0,"初值　"+("1～10" if key=="行动力" else "0～%d"%parent_editor.basis.skills.pop.cap))
	var title = parent_editor.basis.skills.get(_ability_id(key),{}).get("name",key)
	_label(form,"读数　A."+key,17,UI.MINT)
	_action(form,"＋ 添加"+title+"规律",func():
		_switch(2)
		_add(false)
		draft["规律"][selected]["目标"] = key
		_select(selected))
	for name in draft["规律"]:
		if draft["规律"][name].get("目标")==key: _action(form,name,_open_rule.bind(name))


func _select(key):
	selected = key
	copy_button.disabled = not key or (section=="属性" and key in Core.FIELDS)
	delete_button.disabled = copy_button.disabled
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	_help()
	if not key:
		_label(form,"尚未添加"+section,22,UI.WHITE)
		_label(form,"点左下角「新增」，或从上方复制。")
		return
	for i in items.item_count:
		if items.get_item_metadata(i)==key: items.select(i)
	items.ensure_current_is_visible.call_deferred()
	if section=="属性" and key in Core.FIELDS:
		_core(key)
		return
	var entry = _line(section+"名称",key,func(_s): pass)
	entry.set_meta("key",key)
	entry.focus_exited.connect(_rename.bind(entry,section))
	entry.text_submitted.connect(func(_s): entry.release_focus())
	var row = draft[section][key]
	match section:
		"属性":
			_choice("类型",["存量","指数"],row["类型"],func(v): row["类型"]=v)
			_number(row,"初值",0)
		"特性":
			_toggle("本国具备这项特性",row,func(v): draft["特性"][selected]=v)
			_label(form,"受此特性控制的规律",18,UI.WHITE)
			for name in draft["规律"]:
				if draft["规律"][name].get("特性","")==key:
					_action(form,name,_open_rule.bind(name))
			_action(form,"＋ 添加关联规律",_linked_rule)
		"规律": _rule(row)


func _open_rule(key):
	_switch(2)
	_select(key)


func _linked_rule():
	var tag = selected
	_switch(2)
	_add(false)
	draft["规律"][selected]["特性"] = tag
	_select(selected)


func _trigger_editor(r,skill):
	var spec = Base.Institutions.trigger(skill)
	for k in ["min_population","max_population"]:
		if spec.has(k): spec[k] = r["参数"][k]
	var trigger = r.get("触发",spec).duplicate(true)
	var labels = Base.Institutions.TRIGGERS
	_choice("触发条件",labels.values(),labels[trigger.when],func(label):
		var key = labels.find_key(label)
		var value = {"when":key}
		match key:
			"dense": value.min_population = 1
			"sparse": value.max_population = 1
			"terrain": value.terrain = ["plain"]
		r["触发"] = value
		_select(selected))
	for k in ["min_population","max_population"]:
		if trigger.has(k):
			_line(Base.Institutions.LIMITS[k],trigger[k],func(v):
				trigger[k] = v.to_float() if v.is_valid_float() else v
				r["触发"] = trigger
				_changed())
	if trigger.when=="terrain":
		for k in Base.Institutions.LAND:
			_toggle(Base.Institutions.LAND[k],k in trigger.terrain,func(on):
				if on: trigger.terrain.append(k)
				else: trigger.terrain.erase(k)
				r["触发"] = trigger
				_changed())
	if skill.has("per_rank"):
		var levels = Base.Institutions.STATS
		_choice("分级依据",levels.values(),levels[r.get("分级",skill.stat)],func(label):r["分级"]=levels.find_key(label))


func _notes_editor(r,skill):
	var notes = r.get("旁注",skill.notes).duplicate()
	var catalog = Base.Institutions.National.Narrative
	_label(form,"按当年的实录填写旁注。清空一项即可停用该题材。",16,UI.MINT)
	for t in catalog.EVENTS:
		var tokens = "  ".join(catalog.TOKENS[t].map(func(k):return "{"+k+"}"))
		var entry = _line(catalog.EVENTS[t]+"　"+tokens,notes.get(t,""),func(s):
			if s.strip_edges(): notes[t] = s
			else: notes.erase(t)
			r["旁注"] = notes
			_changed())
		entry.max_length = 160


func _rule(r):
	_toggle("启用此规律",r.get("启用",true),func(v): r["启用"]=v)
	_choice("需要特性",[""]+draft["特性"].keys(),r.get("特性",""),func(v): r["特性"]=v)
	if r.has("国技"):
		var caption = _label(form,Base.Institutions.describe(r["国技"]),17,UI.MINT)
		caption.clip_text = false
		caption.custom_minimum_size.y = 32
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var skill = Base.Institutions.definition(r["国技"])
		if skill.has("notes"):
			_notes_editor(r,skill)
			return
		if skill.has("when"): _trigger_editor(r,skill)
		var fields = Base.Institutions.fields(skill)
		for key in fields:
			if key not in ["min_population","max_population"]: _number(r["参数"],key,0,fields[key])
		return
	_choice("作用目标",_targets(),r["目标"],func(v):
		r["目标"]=v
		_select(selected))
	_line("条件　大于零时执行",r.get("条件","1"),func(s): r["条件"]=s; _changed())
	_line("公式　增减量或转化消耗量",r["公式"],func(s): r["公式"]=s; _changed())
	_number(r,"阶段",1,"阶段　1～32")
	_number(r,"周期",1,"周期　每隔多少年执行（1～999）")
	var stocks = draft["属性"].keys().filter(func(k): return draft["属性"][k]["类型"]=="存量")
	var target_stock = r["目标"] in stocks
	stocks.erase(r["目标"])
	if (target_stock and stocks) or r.has("来源"):
		_toggle("消耗另一存量转化为目标",r.has("来源"),func(on):
			if on:
				r["来源"] = stocks.front()
			else:
				r.erase("来源")
				r.erase("倍率")
			_select(selected))
		if r.has("来源"):
			_choice("来源",stocks,r["来源"],func(v): r["来源"]=v)
			_number(r,"倍率",1)


func _help():
	var text = "本国独有，属性和特性名称可与他国、世界法则相同。\n\n"
	if section=="属性" and selected in Core.FIELDS:
		text = "核心属性与本国实际数据绑定。可修改初值，也可以添加规律，用特性控制它何时生效。"
	elif section=="属性":
		text += "存量最低为零。同阶段多项消耗超出库存时按申请比例分摊。指数可以为负。\n\n名称用中文、字母、下划线和数字，数字不能开头。改名会同步更新本国规律。"
	elif section=="特性":
		text += "一项特性可以控制多条规律。关闭特性后，所有关联规律暂停执行，已经积累的属性保留。"
	elif draft["规律"].get(selected,{}).has("国技"):
		text += "原有国技在建局时装配。由地区条件或实际事件触发，数值在这里调整。十年试算仅计算年度公式。"
	else:
		text += "每隔 1～999 年执行。阶段 1～32，同阶段读同一份快照，下一阶段可读取刚更新的属性。\n\n产出率、劳动效率、需粮率按百分点调整，产粮上限按数量调整。按目标合计后取整，仅本年有效。\n\n示例　A.人口 / 100\n支持 + － × ÷（输入 + - * /）、min、max、abs、floor、round。"
	if entity_note:
		text = entity_note+"\n\n孕育、沉积效率按百分比调整每日数值。100 保持原值，0 暂停。移动、损毁、新接触和收纳以正数开启，需要国家特性中已配置相应能力。\n\n"+text
	elif section=="规律" and draft["规律"].get(selected,{}).get("目标")=="每区留居人数":
		text = "普通自动开拓时，按现有地区数乘以此值，向上取整，与派出所需的最低人口取较大值。世界法则接管决策时不使用此项。\n\n"+text
	if landless: text += "\n\n无国土国家可以积累属性，没有辖区可应用生产修正。"
	var field = selected if section=="属性" else draft["规律"].get(selected,{}).get("目标","")
	if field in Core.FIELDS:
		var cap = parent_editor.basis.skills.get(_ability_id(field),{}).get("cap",0)
		var note = "等级与当年投入合并，限制在 0～%d，下年生产生效。"%cap if cap else "当前世界已移除此能力，相关变化不生效。"
		if field=="人口":
			note = "按实际遗留物份数增减。新增份数放在起点，减少时从各地区扣除。" if counted else "年度公式按人数增减。出生受当地容量限制，死亡不超过实际居民。"
			if not landless and str(bound.pop).is_valid_float():
				note = "开局 %d 人。%s" % [int(float(bound.pop)*parent_editor.preset.people_per_point),note]
		if field=="行动力": note = "调整下一年的基础行动力，范围 1～10。地区加成另计，每年重新计算。"
		if not Core.supports(field,landless,counted): note = "此属性对本国不生效。"
		text = note+"\n各阶段读取年初实值，变化量按全年合计取整。\n\n"+text
	var reads = inputs.merged(draft["属性"]).keys().filter(func(k):return k not in Core.LEVELS or parent_editor.basis.skills.has(_ability_id(k)))
	text += "\n\n可用读数\nT.年份　A."+"　A.".join(reads)
	guide.text = text
	guide.scroll_to_line(0)


func _validate():
	get_viewport().gui_release_focus()
	var plan = Base.compile_pack(draft)
	if plan.ok and plan.core:
		for key in Core.BINDINGS:
			var stat = Core.BINDINGS[key]
			var field = parent_editor.stats[stat]
			var n = bound[stat]
			if not typeof(n) in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n!=floorf(n) or n<field.min_value or n>field.max_value:
				plan = Base.F._fail("%s初值须为 %d～%d 的整数" % [key,field.min_value,field.max_value])
				break
		if parent_editor.basis.skills.has("pop") and draft["属性"]["住房"]["初值"]>parent_editor.basis.skills.pop.cap:
			plan = Base.F._fail(parent_editor.basis.skills.pop.name+"初值超出世界上限")
		for r in draft["规律"].values():
			if r.get("目标") in Core.FIELDS and not Core.supports(r["目标"],landless,counted):
				plan = Base.F._fail("本国没有对应的地区账户 · "+r["目标"])
				break
	_info("检查通过。" if plan.ok else plan.error,not plan.ok)
	return plan


func _trial():
	var plan = _validate()
	if not plan.ok: return
	var values = plan.defaults["国家"]
	var facts = inputs.duplicate()
	for key in Core.BINDINGS: facts[key] = int(bound[Core.BINDINGS[key]])
	if counted: facts["遗留物数量"] = facts["人口"]
	elif landless: facts["人口"] = 0
	else: facts["人口"] *= int(parent_editor.preset.people_per_point)
	if plan.core and not landless:
		for key in ["住房","行动力"]: facts[key] = int(draft["属性"][key]["初值"])
	for key in Core.LEVELS:
		if not parent_editor.basis.skills.has(_ability_id(key)): facts[key] = 0
	if example_inputs.selected==1: facts["粮食"] = facts["人口"]*2
	if example_inputs.selected==2:
		facts["粮食"] = floori(facts["人口"]*0.5)
		facts["上年缺粮"] = facts["人口"]-facts["粮食"]
	var lines = ["人口 %d，存粮 %d。只模拟基底增减，忽略地区容量、投入、迁居和实体日结。" % [facts["人口"],facts["粮食"]],
		"开局　"+Base.describe({"values":values,"effects":{}})]
	for year in range(1,11):
		var row = Base.evaluate(plan,year,facts,values)
		if landless: row.effects.clear()
		elif plan.core: facts["行动力"] = int(draft["属性"]["行动力"]["初值"])
		for key in row.get("requests",{}):
			var before = int(draft["属性"][key]["初值"]) if key=="行动力" else facts[key]
			var cap = 1000000000 if key=="人口" else 10
			if key in Core.LEVELS: cap = parent_editor.basis.skills.get(_ability_id(key),{}).get("cap",0)
			facts[key] = clampi(before+row.requests[key],1 if key=="行动力" else 0,cap)
			Core.record(row,key,before,facts[key]-before)
		if counted: facts["遗留物数量"] = facts["人口"]
		lines.append("第 %d 年　%s" % [year,Base.describe(row)])
		if row.has("error"):
			_info("第 %d 年　%s" % [year,row.error],true)
			break
		values = row.values
	guide.text = "\n".join(lines)
	guide.scroll_to_line(0)


func _apply():
	if not _validate().ok: return
	applied.emit(draft.duplicate(true),bound.duplicate())
	hide()


func _combinations():
	get_viewport().gui_release_focus()
	var issue = _composition_problem(draft)
	if issue:
		_info(issue,true)
		return
	combinations.edit("country",draft,_composition_problem,_accept_traits,selected if section=="特性" else "")


func _composition_problem(data):
	return Base.compile_pack(data).get("error","")


func _accept_traits(data):
	draft = data
	_switch(1)
	_info("已更新草稿的特性组合。")
