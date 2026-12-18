extends RefCounted
## 开局界面与作者的方案草稿共用同一套名单、地图选址和物资控件。
const Plans = preload("res://game/world/opening_plans.gd")
const Library = preload("res://game/world/workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
var picker = preload("res://game/world/opening_picker.gd").new()
var panel
var catalog = {}
var chosen = {}
var active = {}
var sites_match = true
var original = {}
var editing = ""
var inspected = ""
var selections = {}
var overview
var intro
var export_summary
var adjustment
var values
var supplies
var fields = {}
var option_plan
var description
var resource_box
var time_box
var numbers_box
var instruction
var all_button
var none_button
var inspect_button
var report
var results
var measures
var population
var clock_label
var edit_bars = []
var dialog = ConfirmationDialog.new()
var title = LineEdit.new()
var notes = TextEdit.new()
var flags = {}
var error_label
var baseline = {}
var world_amounts = {}
var totals = {}
var population_count = 0
var abilities = {}


func build(settings):
	panel = settings
	picker.build(self)
	panel.add_child(dialog)
	UI.dialog(dialog,22)
	UI.button(dialog.get_cancel_button())
	dialog.ok_button_text = "保存方案"
	dialog.cancel_button_text = "继续调整"
	dialog.dialog_hide_on_ok = false
	dialog.confirmed.connect(save)
	var col = panel.host._box(dialog,true,true,12)
	col.add_child(title)
	title.custom_minimum_size = Vector2(460,42)
	title.max_length = 24
	title.placeholder_text = "方案名称（最多 24 字）"
	col.add_child(notes)
	notes.custom_minimum_size.y = 92
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.placeholder_text = "说明玩法与推荐开局（最多 240 字）"
	panel.menu._text(col,"允许玩家在开局时",18,UI.MINT)
	for key in Plans.RIGHTS:
		_flag(col,key,Plans.RIGHTS[key])
	UI.rule(col)
	_flag(col,"default","设为本世界的默认开局方案")
	error_label = _wrap(col,"间距和物资为建议值，玩家可以调整。")
	error_label.custom_minimum_size = Vector2(460,50)
	error_label.max_lines_visible = 2


func _flag(col,key,text):
	var box = CheckBox.new()
	col.add_child(box)
	UI.check(box)
	box.text = text
	box.add_theme_font_size_override("font_size",18)
	flags[key] = box


func _wrap(col,text):
	var label = panel.menu._text(col,text,16,UI.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _selector(col,kind):
	var btn = UI.action(col,"",picker.open.bind(kind),0,19,"chevron")
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn.custom_minimum_size.y = 54
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.add_theme_color_override("icon_normal_color",UI.MINT)
	for state in ["normal","hover","pressed","focus"]:
		var style = UI.surface(Color("102d37"),12,7,UI.LINE if state=="normal" else UI.MINT)
		style.content_margin_left = 104
		btn.add_theme_stylebox_override(state,style)
	var label = panel.menu._text(btn,picker.TITLES[kind],17,UI.DIM)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	label.offset_left = 15
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	selections.get_or_add(kind,[]).append(btn)
	return btn


func build_overview(col):
	export_summary = _wrap(col,"")
	export_summary.hide()
	overview = panel.host._box(col,true,false,10)
	intro = _wrap(overview,"")
	intro.max_lines_visible = 5
	intro.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intro.mouse_filter = Control.MOUSE_FILTER_PASS
	for kind in picker.TITLES: _selector(overview,kind)
	panel._space(overview,6)


func build_summary(col):
	adjustment = panel.host._box(col,true,false,4)
	panel._space(adjustment,10)
	var row = panel.host._box(adjustment,false,false,6)
	values = panel.menu._text(row,"",17,UI.TEXT)
	values.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	values.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.menu.plain_button(row,"调整",panel._tab.bind(2),17,UI.MINT)


func edit_bar(col,index):
	var row = panel.host._box(col,false,false,10)
	edit_bars.append(row)
	panel.menu.plain_button(row,"名单与选址" if index==2 else "间距与物资",panel._tab.bind(3-index),18,UI.MINT)
	row.add_spacer(false)
	panel.menu.plain_button(row,"方案设置",configure,18,UI.MINT)
	row.custom_minimum_size.y = 52


func build_options(col):
	edit_bar(col,2)
	option_plan = panel.host._box(col,true,false,8)
	_selector(option_plan,"opening")
	description = _wrap(option_plan,"")
	panel._space(option_plan,8)


func build_report():
	report = panel.host._box(panel,true,false,6)
	report.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	report.offset_left = 456
	report.offset_right = -48
	report.offset_top = -250
	report.offset_bottom = -120
	UI.rule(report)
	var header = panel.host._box(report,false,false,8)
	population = panel.menu._text(header,"",19,UI.MINT)
	population.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	population.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inspect_button = UI.action(header,"设为本国",_take,120,17)
	var body = panel.host._box(panel._scroll(report),true,true,5)
	measures = flow(body)
	results = _wrap(body,"")
	results.add_theme_constant_override("line_spacing",5)
	report.hide()


func _take():
	panel._choose_country(inspected)


func flow(parent):
	var box = HFlowContainer.new()
	parent.add_child(box)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("h_separation",22)
	box.add_theme_constant_override("v_separation",5)
	return box


func show_measures(box,parts):
	box.visible = not parts.is_empty()
	if box.get_meta("values",[])==parts: return
	box.set_meta("values",parts)
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for part in parts: panel.menu._text(box,part,17,UI.TEXT)
	var scroll = box.get_parent().get_parent() if box==measures else box.get_parent()
	scroll.set_deferred("scroll_vertical",0)


func start(plan):
	original = {}
	inspected = ""
	active = {}
	catalog = {}
	chosen = {}
	abilities = {}
	totals = {}
	if panel.entry not in ["play","edit","create","export"]: return plan
	plan = plan.duplicate(true)
	plan.basis = Plans.WorldBasis.upgrade(plan.get("basis",Plans.WorldBasis.defaults()))
	if not plan.key: plan.key = panel._random_key()
	plan.player = ""
	plan.manual = false
	plan.speed = 1
	plan.pause = 0
	var temporary = panel.entry=="play" and not plan.get("collection",{}).get("opening",{})
	var entries = Plans.ensure(plan)
	for item in entries.values():
		if has_sites(item) and not item.has("map_id"): item.map_id = Plans.map_id(panel._spec(plan,plan.key))
	if panel.entry=="play":
		catalog.map = _maps(plan)
		catalog.opening = entries
		chosen.map = catalog.map.find_key(_map_data(plan))
		world_amounts = Plans.amounts(plan)
	apply_default(plan)
	if temporary: plan.collection.erase("opening")
	return plan


func _map_data(plan):
	return JSON.parse_string(JSON.stringify(Library.extract("map",plan,{}),"",false,true))


func _maps(plan):
	var maps = plan.get("collection",{}).get("map",{})
	var data = _map_data(plan)
	var title = maps.find_key(data)
	if title==null: title = Plans.unique_name(maps,"原始地图")
	var result = {title:data}
	result.merge(maps)
	return result


func linked_map(item,maps):
	for title in maps:
		if maps[title].has_all(["key","sea","hills","regions"]) and not Library.problem("map",maps[title],panel) and _matches(item,maps[title]): return title
	return ""


func _switch_map(plan,data):
	var issue = Library.problem("map",data,panel)
	if issue: return issue
	issue = panel.WorldTiles.conflict(plan.get("world_tiles",{}),data.get("generator",{}))
	if issue: return issue
	if data.get("relief",{}).has("partition"):
		issue = panel.presets._partition_problem(data)
		if issue: return issue
	for field in Library.MAP: plan.erase(field)
	plan.merge(data.duplicate(true))
	return ""


func _follow(plan,item):
	if _matches(item,plan): return ""
	var play = panel.entry=="play"
	var maps = catalog.map if play else _maps(plan)
	var target = linked_map(item,maps)
	if not target: return "找不到对应地图，请在编辑世界中重新指定出发地。"
	var issue = _switch_map(plan,maps[target])
	if issue: return issue
	if play: chosen.map = target
	else: plan.collection.map = maps
	return ""


func _apply(plan,item):
	Plans.apply(plan,item,panel._spec(plan,plan.key))
	sites_match = _matches(item,plan)
	if not sites_match:
		plan.capitals.clear()
		plan.origins.clear()


func apply_default(plan):
	var entries = Plans.ensure(plan)
	var key = Plans.primary(entries)
	var item = entries[key]
	if not item.allow_sites and not plan.get("map_pending",false): _follow(plan,item)
	_apply(plan,item)
	if panel.entry=="play":
		active = item
		chosen.opening = key
		_baseline(plan)


func update_default():
	var plan = panel.frozen_draft()
	apply_default(plan)
	panel._fill(plan)


func _baseline(plan):
	baseline = world_amounts.duplicate()
	for id in baseline:
		if active.stores.has(id): baseline[id] = mini(active.stores[id],Plans.limit(id,plan.basis.stores[id]))


func choose(kind,key):
	if panel.entry!="play" or not catalog.get(kind,{}).has(key): return "请从本世界选择。"
	var data = catalog[kind][key]
	var plan = panel.frozen_draft()
	if kind=="opening":
		if not data.allow_sites:
			var issue = _follow(plan,data)
			if issue: return issue
		active = data
		for id in world_amounts: Plans.set_amount(plan,id,world_amounts[id])
		_apply(plan,data)
		_baseline(plan)
		inspected = ""
	else:
		if chosen.map==key: return ""
		if not can_place() and not _matches(active,data): return "方案已固定出发地。"
		var issue = _switch_map(plan,data)
		if issue: return issue
		sites_match = _matches(active,plan)
		if sites_match and panel.current_spec()!=panel._spec(plan,plan.key):
			plan.capital_map = panel._spec(plan,plan.key)
			plan.origin_map = plan.capital_map
			for field in ["capitals","origins"]:
				plan[field] = active[field].duplicate()
				for cid in plan[field].keys():
					if cid not in plan.roster: plan[field].erase(cid)
	chosen[kind] = key
	panel._fill(plan)
	return ""


func _matches(item,plan):
	if not has_sites(item) or not item.has("map_id"): return true
	return item.map_id==Plans.map_id(panel._spec(plan,plan.key))


func has_sites(item=active):
	return item and (item.capitals or item.origins)


func permits(cid,on):
	return panel.entry!="play" or not active or Plans.permits(active,cid,on)


func can_place():
	return panel.entry!="play" or not active or active.allow_sites


func restore():
	if panel.entry!="play": return
	panel.updating = true
	panel.spacing.value = active.spacing
	for id in fields:
		Plans.set_amount({"basis":panel.basis_pack,"stock":panel.stock},id,baseline[id])
		fields[id].value = baseline[id]
	panel.updating = false
	panel._refresh()


# 基底编辑器更新资源列表后，已有方案的建议值仍优先，新资源沿用基底初值。
func basis_changed():
	var entries = panel.collection.get("opening",{})
	if entries:
		var plan = {"basis":panel.basis_pack,"stock":panel.stock}
		for item in entries.values():
			for id in item.stores.keys():
				if not panel.basis_pack.stores.has(id): item.stores.erase(id)
		Plans.apply_numbers(plan,entries[Plans.primary(entries)])
	bind()


func bind():
	var play = panel.entry=="play"
	var exporting = panel.entry=="export"
	export_summary.visible = exporting
	panel.roster_button.visible = play
	if exporting:
		var plans = panel.collection.get("opening",{})
		export_summary.text = "默认开局　"+Plans.primary(plans)+"\n共 %d 套方案　·　首都间距 %d 步\n"%[plans.size(),panel.spacing.value]
	overview.visible = play
	adjustment.visible = play
	numbers_box.visible = play or not original.is_empty()
	option_plan.visible = play
	resource_box.visible = not play and not original
	time_box.visible = play
	panel.observe.visible = play
	panel.restore_button.visible = play
	panel.restore_button.disabled = false
	all_button.disabled = false
	none_button.disabled = false
	instruction.text = "点「选址」指定首都或无国土国家的起点"
	var basis = Plans.WorldBasis.new(panel.basis_pack)
	for cid in panel.seats:
		var pack = panel.candidates[cid]
		if not pack.has("entity_rules"): panel.seats[cid].subtitle.text = basis.policy_summary(pack.policy)
	panel.profile.button.disabled = play or exporting
	panel.profile.button.add_theme_color_override("font_disabled_color",Color(panel.menu.PAPER))
	for child in panel.map_heading.get_children().slice(2): child.visible = not play
	for row in edit_bars: row.visible = not original.is_empty()
	if play and active:
		for kind in selections:
			for btn in selections[kind]:
				btn.text = chosen[kind]
				btn.tooltip_text = btn.text
		intro.text = panel.profile.data.get("description","").strip_edges()
		intro.tooltip_text = intro.text
		intro.visible = not intro.text.is_empty()
		description.text = active.description
		description.visible = not active.description.is_empty()
	rebuild_fields()


func rebuild_fields():
	for child in supplies.get_children():
		supplies.remove_child(child)
		child.queue_free()
	fields.clear()
	var plan = {"basis":panel.basis_pack,"stock":panel.stock}
	for id in panel.basis_pack.stores:
		var row = panel.basis_pack.stores[id]
		var spin = panel._number(supplies,row.name,0,Plans.limit(id,row),52)
		var label = spin.get_parent().get_child(0)
		var unit = Plans.unit(id)
		label.text = row.name+"  ·  "+unit
		label.add_theme_font_size_override("font_size",16)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 152
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		spin.value = Plans.amount(plan,id)
		spin.tooltip_text = "%s · %s，范围 0 至 %d"%[row.name,unit,spin.max_value]
		spin.value_changed.connect(_amount.bind(id))
		fields[id] = spin


func _amount(n,id):
	Plans.set_amount({"basis":panel.basis_pack,"stock":panel.stock},id,n)
	if not panel.updating: panel._refresh()


func update_stats(plan):
	if panel.entry!="play" or not active: return
	totals = {}
	population_count = 0
	abilities = {}
	if not panel.trial_button.disabled and plan.roster:
		if not plan.key: plan.key = panel.sample_key
		var world = panel.prepare_world(plan)
		if world:
			for cid in world.nations:
				var c = world.nations[cid]
				if c.has("awaiting"): continue
				population_count += int(c.pop)
				var scope = world.basis.scope(c).A
				abilities[cid] = scope
				for row in world.basis.stores.values():
					totals[row.name] = totals.get(row.name,0)+int(scope[row.name])
	var changed = int(panel.spacing.value)!=int(active.spacing) or Plans.amounts(plan)!=baseline
	selections.opening[1].text = chosen.opening+("　·　已调整" if changed else "")
	panel.restore_button.disabled = not changed
	values.text = "间距 %d 步　·　物资 %d 项"%[panel.spacing.value,fields.size()]+("　已调整" if changed else "")
	panel.roster_count.text = "%d 国  ·  %d 人"%[plan.roster.size(),population_count]
	panel.roster_count.tooltip_text = "已选 %d / %d 国，开局人口 %d"%[plan.roster.size(),panel.checks.size(),population_count]
	identity()


func identity():
	var play = panel.entry=="play"
	clock_label.visible = play
	report.visible = play and panel.section in [1,2] and not panel.portrait.visible
	if not play or not active: return
	clock_label.text = "%d 倍速　·　"%panel.SPEEDS[panel.speed.selected]+("第 %d 年末暂停"%panel.pause_year.value if panel.pause_year.value else "持续演化")
	all_button.disabled = panel.checks.keys().all(func(id):return panel.checks[id].button_pressed or not permits(id,true))
	none_button.disabled = panel.checks.keys().all(func(id):return not panel.checks[id].button_pressed or not permits(id,false))
	var limits = []
	for flag in Plans.RIGHTS:
		if not active[flag]: limits.append(Plans.RIGHTS[flag])
	instruction.text = "不可"+"、".join(limits) if limits else "勾选参演，点国名查看详情，点选址指定出发地"
	if limits.size()==3: instruction.text = "名单和出发地已固定，点国名查看详情"
	if not report.visible: return
	var country = panel.section==1 and panel.candidates.has(inspected)
	inspect_button.visible = country and not panel._regional(inspected) and not panel.placing
	if country:
		var p = panel.candidates[inspected]
		var joined = panel.checks[inspected].button_pressed
		inspect_button.disabled = not joined
		inspect_button.text = "查看本国" if inspected==panel.player else ("设为本国" if joined else "尚未参演")
		var site = ""
		if panel.map_ready and joined:
			if panel._regional(inspected): site = panel._origin(inspected)
			elif inspected in panel.preview.frame.nations: site = panel.preview.frame.nations[inspected].land[0]
		population.text = p.name+("　·　"+panel._place_label(site) if site else "")
		results.text = (p.flavor if p.flavor else p.story).strip_edges()
		show_measures(measures,skill_values(inspected) if not panel._regional(inspected) else [])
	elif panel.section==1:
		show_measures(measures,[])
		population.text = "本世界收录 %d 国"%panel.checks.size()
		results.text = "点选左侧国名查看国家资料。选择已参演的领土国家作为本国，可设置首年亲政。" if panel.checks else "请在「编辑世界」中收录国家。"
	else:
		population.text = "开局合计　·　%d 人"%population_count
		var lines = []
		for row in panel.basis_pack.stores.values():
			if row.name in totals: lines.append(row.name+"  "+str(totals[row.name]))
		show_measures(measures,lines)
		results.text = "" if lines else "选择参演国家后显示开局库存。"
	results.visible = not results.text.is_empty()


func skill_values(cid,include_people=true):
	var data = abilities.get(cid,{})
	var parts = []
	if data and include_people: parts.append("人口 %d"%data["人口"])
	var basis = Plans.WorldBasis.new(panel.basis_pack)
	for id in basis.enabled():
		var row = basis.skills[id]
		var value = data[row.name] if row.name in data else basis.initial(panel.candidates[cid],id)
		parts.append("%s %d / %d（%d 点）"%[row.name,value,row.cap,row.cost])
	return parts


func begin_edit(key,rebind=false):
	if panel.entry not in ["create","edit"]: return
	original = panel.frozen_draft()
	panel.pages[2].scroll_vertical = 0
	panel.countries.get_parent().scroll_vertical = 0
	editing = key
	var draft = original.duplicate(true)
	var item = draft.collection.opening[key] if key else Plans.capture(draft)
	if key:
		if not rebind:
			var issue = _follow(draft,item)
			if issue:
				original = {}
				picker.ask_rebind(key,issue)
				return
		_apply(draft,item)
	draft.player = ""
	draft.manual = false
	title.text = key
	notes.text = item.description
	for flag in flags: flags[flag].button_pressed = item[flag]
	flags.default.disabled = item.default or not panel.collection.get("opening",{})
	if flags.default.disabled: flags.default.button_pressed = true
	panel._fill(draft)
	panel._tab(1)
	if rebind: panel.hint.text = "地图已变化，请重新指定出发地。"


func configure():
	error_label.text = "已选 %d 国，指定 %d 处出发地。间距和物资允许玩家调整。"%[panel._draft().roster.size(),panel.capitals.size()+panel.origins.size()]
	dialog.title = "编辑开局方案" if editing else "新建开局方案"
	dialog.popup_centered_clamped(Vector2i(544,570),.92)
	title.grab_focus()


func save():
	if not original: return
	if not panel.map_ready:
		error_label.text = "请等待地图就绪后再保存。"
		return
	var key = title.text.strip_edges()
	var entries = original.get("collection",{}).get("opening",{}).duplicate(true)
	if key!=editing and entries.has(key):
		error_label.text = "已有同名开局方案。"
		return
	var item = Plans.capture(panel._draft())
	if has_sites(item): item.map_id = Plans.map_id(panel.current_spec())
	item.description = notes.text.strip_edges()
	for flag in flags: item[flag] = flags[flag].button_pressed
	entries.erase(editing)
	if item.default:
		for record in entries.values(): record.default = false
	entries[key] = item
	var issue = Plans.problem(entries,panel.candidates)
	if issue:
		error_label.text = issue
		return
	if has_sites(item):
		var draft = panel.frozen_draft()
		var maps = original.get_or_add("collection",{}).get_or_add("map",{})
		if not linked_map(item,maps):
			var label = Plans.unique_name(maps,("开局 · "+key).left(24))
			maps[label] = _map_data(draft)
	original.get_or_add("collection",{}).opening = entries
	dialog.hide()
	apply_default(original)
	finish()
	panel.hint.text = "已收录「%s」，请保存世界以保留修改。"%key


func finish():
	var draft = original
	original = {}
	panel._fill(draft)
	panel._tab(0)
	panel.pages[2].scroll_vertical = 0
