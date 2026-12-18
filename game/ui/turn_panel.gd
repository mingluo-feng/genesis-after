extends PanelContainer
## 地图右侧的手操回合。侧栏直接反映本国未封存的行动。
const UI = preload("res://game/ui/observer_style.gd")
const C = preload("res://game/history/chronicle.gd")
const WIDTH = 460
var host
var seal
var title
var year
var stocks
var target
var region_button
var reason
var field = {}
var field_grid = GridContainer.new()
var field_model
var next_site
var points
var mobilization_row
var modes = []
var costs
var projection = {}
var stats = {}
var skill_grid = GridContainer.new()
var current_basis
var directives = []
var sliders = []
var allocations
var visible_model
var amounts = []
var dragging = false
var shares_before = []
var forecast
var action_gaps = {}
var projected_sites = []
var history
var undo
var finish
var release
var orders
var policy = ConfirmationDialog.new()
var mode = OptionButton.new()
var duration = SpinBox.new()
var threshold = SpinBox.new()


func _caption(parent,text,px=17,color=UI.TEXT,expand=false):
	var label = host._label(parent,text,px,"text",expand)
	label.add_theme_color_override("font_color",color)
	return label


func _button(row,text,callback,active=false):
	var b = UI.action(row,text,callback,0,17)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal",UI.surface(UI.MINT if active else Color("123644"),6,9))
	if active: b.add_theme_color_override("font_color",Color("04232a"))
	return b


func build(screen):
	host = screen
	hide()
	set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	offset_left = -WIDTH
	add_theme_stylebox_override("panel",UI.surface(Color("041e2a"),21,0))
	var col = host._box(self,true,true,7)
	var top = host._box(col,false,false,12)
	seal = UI.seal(top,48)
	title = _caption(top,"",25,UI.WHITE,true)
	title.add_theme_font_override("font",host.menu.serif)
	year = _caption(top,"",17,UI.MINT)
	stocks = _caption(col,"",16)
	UI.rule(col)
	var site = host._box(col)
	target = _caption(site,"",20,UI.WHITE,true)
	region_button = UI.action(site,"详情",host.game_view.region.open.bind(true),58,16)
	next_site = UI.action(site,"下一处边地",_cycle,112,16,"pin")
	reason = _caption(col,"",15,UI.DIM)
	var actions = ScrollContainer.new()
	actions.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(actions)
	UI.scroll(actions.get_v_scroll_bar())
	actions.add_child(field_grid)
	field_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	field_grid.add_theme_constant_override("h_separation",6)
	field_grid.add_theme_constant_override("v_separation",5)
	reason.clip_text = true
	UI.rule(col)
	points = _caption(col,"",17,UI.MINT)
	mobilization_row = host._box(col,false,false,6)
	for i in 3:
		modes.append(_button(mobilization_row,["正常运转","部分动员 +1","全面动员 +2"][i],_issue.bind(["mobilize",i])))
	costs = _caption(col,"",15,UI.DIM)
	costs.mouse_filter = MOUSE_FILTER_PASS
	var growth = ScrollContainer.new()
	growth.custom_minimum_size.y = 66
	growth.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(growth)
	UI.scroll(growth.get_v_scroll_bar())
	growth.add_child(skill_grid)
	skill_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	skill_grid.add_theme_constant_override("h_separation",5)
	UI.rule(col)
	var row = host._box(col)
	_caption(row,"本年产业",18,UI.WHITE,true)
	orders = UI.action(row,"交还后的国策",_policy,136,16)
	var scroller = ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroller)
	UI.scroll(scroller.get_v_scroll_bar())
	allocations = host._box(scroller,true,true,6)
	_build_footer(col)


func _growth(w,c):
	var model = w.basis
	if current_basis!=model:
		current_basis = model
		stats.clear()
		for item in skill_grid.get_children():
			skill_grid.remove_child(item)
			item.queue_free()
		var enabled = model.enabled()
		skill_grid.columns = clampi(enabled.size(),1,4)
		skill_grid.get_parent().visible = not enabled.is_empty()
		skill_grid.get_parent().custom_minimum_size.y = 136 if enabled.size()>4 else 66
		mode.clear()
		directives = ["","rest"]
		mode.add_item("自主决策")
		mode.add_item("休养生息  ·  暂停自动行动" if model.custom_actions else "休养生息  ·  暂停探索与扩张")
		for key in enabled:
			var button = _button(skill_grid,"",_issue.bind(["invest",key]))
			button.add_theme_font_size_override("font_size",15)
			button.custom_minimum_size.y = 66
			button.clip_text = true
			stats[key] = button
		if "tech" in enabled: enabled.push_front(enabled.pop_at(enabled.find("tech")))
		for key in enabled:
			directives.append(key)
			mode.add_item(model.skills[key].name+"优先  ·  "+w.Hand.title(w,key))
	var pool = model.stores.points
	if w.local_state: points.tooltip_text += "\n成长点上限 %d，每年补充 %s。"%[pool.cap,pool.change]
	if not stats: points.tooltip_text += "\n本世界未开放加点。"
	for key in stats:
		var row = model.skills[key]
		var level = model.level(c,key)
		var label = row.name
		if key=="pop" and not w.local_state:
			level = w._cap(c)
			label = C.STATS.pop
		var full = w.local_state and level>=row.cap
		stats[key].text = label+"\n%d  "%level+("满" if full else ("＋" if row.cost==1 else "−%d点"%row.cost))
		stats[key].disabled = c.points<row.cost or full
		stats[key].tooltip_text = "%s +1，消耗 %d 成长点。"%[label,row.cost]
		if w.local_state: stats[key].tooltip_text += "最高 %d 级。"%row.cap
	if w.uses_culture() and (not w.local_state or model.terms.has("retreat")):
		var cut = model.effect(c,"retreat") if w.local_state else w.culture_reduction(c.culture)
		points.text += "　　撤守风险 −%d%%" % cut
		if model.programs.has("retreat"):
			points.tooltip_text += "\n普通撤守减免　"+model.effects.retreat+"（%）"
		elif stats.has("culture"):
			stats.culture.tooltip_text += "\n普通撤守风险降低 %d%%，强制撤守不受影响。"%cut
			if not w.local_state and c.culture>=w.rules.culture.limit: stats.culture.disabled = true


func _industries(model):
	if visible_model==model: return
	visible_model = model
	dragging = false
	sliders.clear()
	amounts.clear()
	for item in allocations.get_children():
		allocations.remove_child(item)
		item.queue_free()
	allocations.get_parent().custom_minimum_size.y = mini(5,model.rows.size())*30
	for i in model.rows.size():
		var row = host._box(allocations,false,false,10)
		var caption = _caption(row,model.names[i],16)
		caption.clip_text = true
		caption.custom_minimum_size.x = 112 if not model.standard else 38
		caption.tooltip_text = model.names[i]+" · "+model.recipe(model.rows[i])
		var bar = HSlider.new()
		bar.max_value = 100
		bar.step = 1
		bar.editable = model.rows.size()>1
		bar.focus_mode = FOCUS_NONE
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.custom_minimum_size.y = 24
		row.add_child(bar)
		host.menu.style_slider(bar)
		bar.drag_started.connect(_begin_drag)
		bar.drag_ended.connect(_end_drag)
		bar.value_changed.connect(_adjust.bind(i))
		sliders.append(bar)
		var percent = _caption(row,"",16)
		percent.custom_minimum_size.x = 52
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amounts.append(percent)


func _build_footer(col):
	var row
	forecast = _caption(col,"",16,UI.MINT)
	UI.rule(col)
	row = host._box(col)
	_caption(row,"本年行动",18,UI.WHITE,true)
	undo = UI.action(row,"撤回上一步",_undo,120,16)
	history = RichTextLabel.new()
	history.size_flags_vertical = SIZE_EXPAND_FILL
	history.scroll_following = true
	UI.reading(history,16)
	col.add_child(history)
	row = host._box(col)
	release = _button(row,"结算并交还 AI",host.finish_turn.bind(false))
	finish = _button(row,"结束本年  ›",host.finish_turn.bind(true),true)
	finish.tooltip_text = "结束本国行动，其余国家行动后结算，下一年继续亲自执政"
	release.tooltip_text = "按现有安排结束本年，下一年起恢复自主决策"
	_build_policy()


func _build_policy():
	add_child(policy)
	policy.title = "交还后的国策"
	policy.ok_button_text = "确认"
	policy.cancel_button_text = "取消"
	UI.dialog(policy,20)
	var box = host._box(policy,true,true,14)
	box.add_child(mode)
	for pair in [["持续年数",duration,1000],["人口低于此数时执行（0 为不限）",threshold,99999]]:
		var row = host._box(box)
		_caption(row,pair[0],16,UI.TEXT,true)
		pair[1].max_value = pair[2]
		pair[1].custom_minimum_size.x = 115
		row.add_child(pair[1])
	duration.min_value = 1
	_caption(box,"从次年起计时，仅在本国自主行动时生效。",15,UI.DIM)
	mode.item_selected.connect(_enable_limits)
	policy.confirmed.connect(func():
		duration.apply()
		threshold.apply()
		_issue(["directive",[directives[mode.selected],int(duration.value),int(threshold.value)]]))


func _enable_limits(i):
	duration.editable = i != 0
	threshold.editable = i != 0


func _policy():
	var w = host.sim
	var d = w.directive if w.directive.get("until",0)>w.turn else {}
	mode.select(maxi(0,directives.find(d.get("mode",""))))
	duration.value = d.get("until",w.turn+5)-w.turn
	threshold.value = d.get("population",0)
	_enable_limits(mode.selected)
	policy.popup_centered(Vector2i(445,260))


func _cycle():
	var w = host.sim
	var targets = []
	for t in w.nations[w.player].land:
		for n in w.near[t]:
			if w._open_frontier(w.nations[w.player],n,w.hand.vacated) and n not in targets: targets.append(n)
	if not targets:
		host.game_view.notify("本国已没有可进入的共边地区。")
		return
	var t = targets[(targets.find(host.selected)+1)%targets.size()]
	host._pick(t)
	host.map.center(t)


func _issue(a):
	if host.sim.hand.act(host.sim,a):
		host.dirty = true
		host._refresh()


func _traditional(w,c,t):
	var deep = w.geography and w.geography.deep.has(t)
	var why = w.hand.problem(w,"explore",t)
	var sea = w.voyage(c,t) if w.geography.is_water(t) and not w.owners.has(t) else {}
	reason.text = why+"　·　点选共边的无主地区" if why else "探索目标 %d　　扩张目标 %d　　已探索 %d 次" % [w.basis.effect(c,"explore")+c.explored.get(t,0),w.basis.effect(c,"expand")+w._support(c.id,t),c.explored.get(t,0)]
	for key in field:
		var cost = w.rules.cost[key]
		if sea and key == "expand": cost = cost.merged({"food":sea.food},true)
		var msg = w.hand.problem(w,key,t)
		field[key].text = ("探索" if key == "explore" else "扩张")+"  ·  %d 行动力" % cost.ap
		field[key].disabled = not msg.is_empty()
		field[key].tooltip_text = msg if msg else ("失败损失 %d 人" % cost.pop if key == "explore" else "消耗 %d 粮，成功外派 %d 人" % [cost.food,cost.pop])
		if w.local_state and not msg and key == "expand":
			field[key].tooltip_text = "消耗 %d 粮，从相邻地区迁入至多 100 人" % cost.food
		if sea and sea.origin and key == "expand":
			field[key].text += " · %d 粮" % sea.food
			field[key].tooltip_text += "\n从%s出海，出海门槛 %d、当地 %d 人。国家减免 %d%%，居民减免 %+d%%。" % [
				sea.origin,sea.tech,sea.sourcePopulation,sea.policy,sea.residents]
			if deep: field[key].tooltip_text += "\n水压 %d。只派适应者下潜，其他种族进入海底会死亡。可派来源共 %d 人。" % [sea.pressure,sea.available]


func _actions(w,c,t):
	var model = w.basis
	if field_model!=model:
		field_model = model
		field.clear()
		for item in field_grid.get_children():
			field_grid.remove_child(item)
			item.queue_free()
		field_grid.columns = 2 if model.templates.size()>1 else 1
		var scroll = field_grid.get_parent()
		scroll.visible = not model.templates.is_empty()
		scroll.custom_minimum_size.y = 87 if model.templates.size()>2 else 41
		for key in model.templates:
			var button = _button(field_grid,"",_issue_field.bind(key))
			button.clip_text = true
			button.custom_minimum_size.y = 40
			field[key] = button
		next_site.visible = model.templates.values().any(func(a):return a.type in ["expand","explore"])
	if not model.custom_actions:
		_traditional(w,c,t)
		return
	var available = []
	var issues = []
	for key in field:
		var a = model.templates[key]
		var why = w.hand.problem(w,key,t)
		var sea = w.voyage(c,t,null,null,null,a) if a.type!="exchange" and w.geography.is_water(t) else {}
		var bill = model.Templates.cost(a,sea)
		var details = [a.name+"　·　"+model.Templates.TYPES[a.type]]
		var costs_text = ["行动力 %d"%a.ap]
		for id in bill: costs_text.append("%s %d"%[model.stores[id].name,bill[id]])
		details.append("消耗　"+"、".join(costs_text))
		for id in a.gains: details.append("成功获得　%s %d"%[model.stores[id].name,a.gains[id]])
		for test in a.conditions:
			details.append("%s %s %d　当前 %s"%[model.fields[test.key],test.op,test.value,C.num(model.Templates.read(model,c,test.key))])
		if a.mode=="roll": details.append(model.fields[a.metric]+"　"+C.num(model.effect(c,a.metric)))
		else: details.append("必定成功" if a.mode=="always" else "成功率 %d%%"%a.chance)
		if why:
			issues.append(why)
			details.append(why)
		else: available.append(a.name)
		field[key].text = "%s · %d 行动力"%[a.name,a.ap]
		field[key].disabled = not why.is_empty()
		field[key].tooltip_text = "\n".join(details)
	reason.text = "可执行　"+"、".join(available) if available else ("本世界未设置行动" if not issues else issues.front())
	reason.tooltip_text = reason.text


func _issue_field(key):
	_issue([key,host.selected])


func _undo():
	if host.sim.hand.undo(host.sim):
		host.dirty = true
		host._refresh()


func _begin_drag():
	dragging = true
	shares_before = host.sim.nations[host.sim.player].shares.duplicate()


func _end_drag(_changed):
	if not dragging: return
	dragging = false
	_issue(["shares",sliders.map(func(s): return int(s.value))])
	refresh()


func _adjust(value,i):
	var w = host.sim
	if not w.hand: return
	var a = (shares_before if dragging else w.nations[w.player].shares).duplicate()
	a = w.production.adjust(a,i,value)
	if dragging:
		_projection(w,w.nations[w.player],a)
	else:
		_issue(["shares",a])


func refresh():
	var w = host.sim
	var c = w.nations[w.player]
	var t = host.selected
	seal.texture = host.map.seals[w.player]
	title.text = c.name
	year.text = host.calendar.date(w.turn)
	stocks.text = "人口 %d/%d   粮 %s   矿 %s   驼兽 %s" % [c.pop,w._cap(c),C.num(c.food),C.num(c.ore),C.num(c.beast)]
	stocks.tooltip_text = ""
	stocks.mouse_filter = MOUSE_FILTER_PASS
	for k in c.get("goods",{}): stocks.tooltip_text += w.basis.product_labels.get(k,k)+" "+C.num(c.goods[k])+"\n"
	var deep = w.geography and w.geography.deep.has(t)
	target.text = "%s   ·   %s" % [w.geography.place_name(t),"深海" if deep else w.site_label(t)]
	_actions(w,c,t)
	points.text = "行动力 %d/%d　　成长点 %d" % [c.moves,c.ap,c.points]
	points.mouse_filter = MOUSE_FILTER_PASS
	points.tooltip_text = "行动力每年恢复至 %d 点。" % c.ap
	mobilization_row.visible = w.Actions.enabled(w)
	costs.visible = mobilization_row.visible
	if w.world_setup.has("action_rules"):
		var current = c.balance.get("actions",{"sites":[],"base":w.races[c.id].stats.ap})
		points.tooltip_text = "本年额度　"+w.Actions.explain(current,w.world_setup.action_rules,w.geography)
		if mobilization_row.visible:
			var p = w.world_setup.action_rules
			var level = c.get("mobilization",0)
			points.tooltip_text += "\n本年临时动员 +%d，年末清零。" % level
			for i in modes.size():
				var button = modes[i]
				var bill = w.Actions.cost(c,i,p)
				var issue = w.Actions.problem(c,i,p)
				button.disabled = not issue.is_empty()
				button.add_theme_color_override("font_disabled_color",UI.MINT if i == level else UI.DIM)
				button.add_theme_stylebox_override("disabled",UI.surface(Color("15504f") if i == level else Color("0c2831"),6,9))
				button.tooltip_text = "本年行动力 +%d　抽调 %d%%（约 %d 人）　耗用 %d 物料，库存 %d" % [
					i,[0,p.partialPercent,p.fullPercent][i],bill.workers,bill.materials,c.materials]
				button.tooltip_text += "\n按生产前人口计算，抽调者照常消耗口粮。"
				if issue: button.tooltip_text += "\n"+issue
	_growth(w,c)
	_projection(w,c,c.shares)
	orders.text = "交还后的国策"
	if w.directive.get("until",0)>w.turn:
		orders.text = ("休养生息" if w.directive.mode == "rest" else w.basis.skills[w.directive.mode].name+"优先")+"  ·  至"+host.calendar.date(w.directive.until)
	undo.disabled = w.hand.actions.size() <= w.hand.locked
	var lines = []
	for e in w.journal.pending[w.player]:
		var line = C.describe(e)
		if e.data.has("check"): line += "  掷 %d / 目标 %d" % [e.data.roll,e.data.target]
		lines.append(("手操  " if e.actor == "player" else "此前  ")+line)
	history.text = "\n".join(lines) if lines else "点地图选择地区"+("，或点击能力加点" if stats else "")+"。产业按当前比例结算，未用成长点可留至下一年。"


func _projection(w,c,shares):
	_industries(w.production)
	for i in shares.size():
		sliders[i].set_value_no_signal(shares[i])
		amounts[i].text = "%d%%" % shares[i]
	var r = w.preview(c,shares)
	forecast.text = "年末预计　人口 %d　余粮 %s　存矿 %s" % [r.pop,C.num(r.food),C.num(r.ore)]
	if r.short: forecast.text += "　缺粮 "+C.num(r.short)
	forecast.tooltip_text = ""
	if r.has("actions"):
		var p = w.world_setup.action_rules
		projection = r
		if p.version == 2:
			var level = c.get("mobilization",0)
			var base = c.balance.get("actions",{}).get("base",w.races[c.id].stats.ap)
			costs.text = "基础 %d　行政 +%d　动员 +%d　抽调 %d 人　用料 %d" % [
				base,c.ap-base-level,level,c.pop-r.power,r.get("mobilization",{}).get("materials",0)]
			costs.tooltip_text = "本年生产劳动力 %d 人，需粮 %d。动员只在本年有效。" % [r.power,r.eat]
			if level:
				var normal = w.Regional.run(w,c.id,shares,false,true).budgets[c.id]
				var changes = []
				var names = {"harvest":"收粮","materials_made":"物料","mined":"采矿","study":"研究","herd":"驼兽"}
				for key in names:
					var diff = w.economy.quant(r[key]-normal[key])
					if diff: changes.append(names[key]+(" +" if diff > 0 else " ")+C.num(diff))
				for k in r.get("goods",{}):
					var diff = w.economy.quant(r.goods[k]-normal.get("goods",{}).get(k,0))
					if diff: changes.append(w.basis.product_labels.get(k,k)+(" +" if diff>0 else " ")+C.num(diff))
				costs.text += "\n预计产出变化　"+("各项持平" if not changes else "　".join(changes.slice(0,3)))
				costs.tooltip_text += "\n与相同产业比例下正常运转相比，"+("各项产出持平。" if not changes else "，".join(changes))
		action_gaps = r.action_gaps
		projected_sites = r.actions.sites
		forecast.text += "\n预计次年行动力 %d　%s" % [r.actions.limit,w.Actions.progress(r.actions,p)]
		forecast.mouse_filter = MOUSE_FILTER_PASS
		forecast.tooltip_text = "按当前安排预估，其他国家尚未完成的行动可能影响结果。\n"+w.Actions.explain(r.actions,p,w.geography)
	for k in r.get("goods",{}):
		var label = w.basis.product_labels.get(k,k)
		var made = r.products.get(label,0)
		for amount in r.get("supply",{}).get("flows",{}).get(k,{}).values(): made += maxf(0,amount)
		forecast.tooltip_text += "\n%s　预计生产 %s　年末库存 %s" % [label,C.num(made),C.num(r.goods[k])]
	forecast.add_theme_color_override("font_color",Color("ffb68f") if r.short else UI.MINT)
