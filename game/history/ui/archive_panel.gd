extends AcceptDialog
const ObserverStyle = preload("res://game/ui/observer_style.gd")
const Archive = preload("res://game/history/history_archive.gd")
const C = preload("res://game/history/chronicle.gd")
const PAGE = 25
const TABS = ["世界通史","专题史","地方志","特性影响","事件检索"]
signal locate(entry,action)
var ui
var model
var tabs = []
var section = 0
var scope
var columns
var country
var resource
var region
var trait_key
var first
var last
var query
var filters
var clear_button
var list
var changed_only
var heading
var reader
var pagination
var prev
var next
var count
var offset = 0
var results = []
var summary
var subject
var diagram
var graph_view
var trail = []
var back
var detail
var reason
var inspect
var report
var site


func _option(parent):
	var button = OptionButton.new()
	button.fit_to_longest_item = false
	button.clip_text = true
	button.custom_minimum_size.y = 39
	parent.add_child(button)
	button.item_selected.connect(func(_i): _read())
	return button


func _year(parent):
	var number = SpinBox.new()
	number.custom_minimum_size.x = 107
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number.value_changed.connect(func(_n): _read())
	parent.add_child(number)
	return number


func build(host):
	ui = host
	title = "世界史书"
	ok_button_text = "返回史书"
	exclusive = true
	ObserverStyle.dialog(self,16)
	var root = host._box(self,true,true,12)
	var bar = host._box(root,false,false,10)
	for i in TABS.size():
		tabs.append(ObserverStyle.action(bar,TABS[i],_switch.bind(i),112))
	scope = host._label(bar,"",16,"text_dim",true)
	scope.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	columns = host._box(root,false,true,14)
	var side = ObserverStyle.sheet(columns,13)
	side.custom_minimum_size.x = 312
	var left = host._box(side,true,true,12)
	filters = host._box(left,true,false,11)
	host._label(filters,"世界年份范围",16,"text")
	var years = host._box(filters)
	first = _year(years)
	host._label(years,"至")
	last = _year(years)
	query = LineEdit.new()
	query.placeholder_text = "编号、关键词或规则名"
	query.clear_button_enabled = true
	query.custom_minimum_size.y = 42
	filters.add_child(query)
	query.text_changed.connect(func(_value): _read())
	country = _option(left)
	resource = _option(left)
	region = _option(left)
	trait_key = _option(left)
	clear_button = ObserverStyle.action(left,"重置检索",_clear)
	changed_only = CheckBox.new()
	changed_only.text = "只看目标改变的判定"
	changed_only.toggled.connect(func(_on): _read())
	left.add_child(changed_only)
	list = get_parent()._list(left)
	list.item_selected.connect(func(_i): _read())
	var main = ObserverStyle.sheet(columns,17)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body = host._box(main,true,true,10)
	heading = host._label(body,"",22,"text")
	heading.clip_text = true
	host._label(body,"点编号查看关系图、原始战报与当年地图",15,"text_dim")
	ObserverStyle.rule(body)
	reader = get_parent()._text(body,17)
	reader.meta_clicked.connect(_open_source)
	pagination = host._box(body)
	prev = ObserverStyle.action(pagination,"上一页",_page.bind(-PAGE),92)
	count = host._label(pagination,"",16,"text_dim",true)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	next = ObserverStyle.action(pagination,"下一页",_page.bind(PAGE),92)
	_build_graph(host,root)


func _build_graph(host,root):
	graph_view = host._box(root,true,true,10)
	var nav = host._box(graph_view)
	ObserverStyle.action(nav,"返回目录",_close_graph,106)
	back = ObserverStyle.action(nav,"上一步",_previous,90)
	host._label(nav,"事件关系图    ·    点两侧记录继续追查，虚线只表示关联",16,"text",true)
	diagram = preload("res://game/history/event_graph.gd").new()
	graph_view.add_child(diagram)
	diagram.build(host)
	diagram.follow.connect(_show_graph)
	diagram.explain.connect(_explain)
	reason = RichTextLabel.new()
	graph_view.add_child(reason)
	reason.add_theme_font_size_override("normal_font_size",16)
	reason.add_theme_color_override("default_color",Color(host.colors.text_dim))
	reason.custom_minimum_size.y = 48
	ObserverStyle.rule(graph_view)
	detail = get_parent()._text(graph_view,17)
	detail.size_flags_stretch_ratio = 0.32
	detail.custom_minimum_size.y = 72
	var actions = host._box(graph_view)
	report = ObserverStyle.action(actions,"原始战报",_locate.bind("report"),120)
	inspect = ObserverStyle.action(actions,"查判定",_locate.bind("check"),120)
	site = ObserverStyle.action(actions,"当年地图",_locate.bind("site"),154)


func reset():
	hide()
	model = null
	summary = null
	diagram.clear()
	trail.clear()
	results = []
	reader.clear()
	detail.clear()


func _fill(button,values,all):
	button.clear()
	if all:
		button.add_item(all)
		button.set_item_metadata(0,"")
	for key in values:
		button.add_item(values[key])
		button.set_item_metadata(button.item_count-1,key)
	if button.item_count: button.select(0)


func open(index,races,order,land,id=""):
	if not model or model.graph != index:
		reset()
		var names = {}
		for key in order: names[key] = races[key].name
		_fill(country,names,"所有国家")
		model = Archive.new().build(index,races,land)
		scope.text = "截至%s    ·    %d 条记录" % [model.graph.calendar.date(index.cutoff),index.entries.size()]
		_switch(0)
	if id and index.entries.has(id): _show_graph(id)
	popup_centered_clamped(Vector2i(1180,765),0.96)


func _switch(i):
	_close_graph()
	section = i
	for j in tabs.size(): ObserverStyle.button(tabs[j],i == j,true)
	filters.visible = i == 4
	clear_button.visible = i == 4
	country.visible = i in [1,3,4]
	resource.visible = i in [1,4]
	region.visible = i == 4
	trait_key.visible = i == 4
	list.visible = i != 4
	changed_only.visible = i == 3
	changed_only.set_pressed_no_signal(false)
	country.select(0)
	_fill(resource,model.topics,"全部资源" if i == 4 else "")
	list.clear()
	if i == 4:
		_fill(region,model.regions,"全部地区")
		_fill(trait_key,model.traits,"全部特性")
		_clear()
		return
	if i < 2:
		for part in model.periods:
			var label = model.graph.calendar.period(part.first,part.last)
			if i == 0: label += "    ·    %d 篇" % part.stories.size() if part.first else "    ·    定都"
			list.add_item(label)
	else:
		var values = model.regions if i == 2 else model.traits
		for key in values:
			var row = list.add_item(values[key])
			list.set_item_metadata(row,key)
	if list.item_count:
		list.select(0)
		list.ensure_current_is_visible()
	_read()


func _clear():
	var start = model.graph.calendar.start
	for field in [first,last]:
		field.min_value = start
		field.max_value = start+model.graph.cutoff
	first.set_value_no_signal(start)
	last.set_value_no_signal(start+model.graph.cutoff)
	query.text = ""
	for option in [country,resource,region,trait_key]: option.select(0)
	_read()


func _read():
	if not model: return
	results = []
	offset = 0
	reader.clear()
	pagination.hide()
	var cid = country.get_selected_metadata()
	if section == 4:
		heading.text = "事件检索"
		if first.value > last.value:
			reader.add_text("起始年应早于或等于结束年。")
			return
		subject = region.get_selected_metadata()
		results = model.search({"first":int(first.value)-model.graph.calendar.start,"last":int(last.value)-model.graph.calendar.start,"text":query.text,
			"country":cid,"region":subject,"resource":resource.get_selected_metadata(),"trait":trait_key.get_selected_metadata()})
		heading.text += "    /    共 %d 条" % results.size()
		_render()
		return
	if not list.item_count:
		heading.text = TABS[section]
		reader.add_text("截至所选年份没有相关记录。")
		return
	var i = list.get_selected_items()[0]
	if section == 0:
		_world(model.periods[i])
		return
	if section == 1:
		subject = resource.get_selected_metadata()
		summary = model.ledger(model.periods[i],subject,cid)
		results = summary.ids
	else:
		subject = list.get_item_metadata(i)
		if section == 2:
			summary = model.gazetteer(subject)
			results = summary.ids
		else:
			summary = model.influence(subject,cid)
			results = summary.changed if changed_only.button_pressed else summary.ids
	_render()


func _section(text):
	reader.push_color(Color(ui.colors.green))
	reader.add_text(text+"\n")
	reader.pop()


func _link(id):
	reader.push_color(ObserverStyle.MINT)
	reader.push_meta(id)
	reader.add_text("〔"+C.ref_no(model.graph.entries[id])+"〕")
	reader.pop()
	reader.pop()


func _world(part):
	heading.text = "列国通史    /    "+model.graph.calendar.period(part.first,part.last)
	if part.chapter.paragraphs:
		_section(part.chapter.title)
		for passage in part.chapter.paragraphs:
			reader.add_text(passage.text+"  ")
			for id in passage.refs: _link(id)
			reader.add_text("\n\n")
		_section("卷末核算")
	var end = part.finish
	if part.first:
		reader.add_text("世界人口 %d → %d，辖地合计 %d → %d 区。\n" % [
			part.start.pop,end.pop,part.start.land,end.land])
		reader.add_text("新生 %d 人，饥荒减员 %d 人，探索损失 %d 人，扩张成功 %d 次、外派 %d 人。\n" % [
			part.born,part.loss,part.scout_loss,part.claims,part.sent])
		if part.released: reader.add_text("因灭国失去归属的地区共 %d 区。\n" % part.released)
		if part.retreats: reader.add_text("各国共撤出边地 %d 次。\n" % part.retreats)
	else:
		reader.add_text("%d 国定都，共有人口 %d 人，占据 %d 个地区。\n" % [end.ids.size(),end.pop,end.land])
	for key in ["pop","land"]:
		if not model.topics.has(key): continue
		reader.push_color(ObserverStyle.MINT)
		reader.push_meta("topic/"+key)
		reader.add_text("核对本卷"+model.topics[key]+"变动")
		reader.pop()
		reader.pop()
		reader.add_text("    ")
	reader.add_text("\n\n")
	_section("列国起讫    ·    点击编号核对期初和期末" if part.first else "开国记")
	var starts = {}
	if part.first:
		for id in part.start.ids: starts[model.graph.entries[id].country] = id
	for id in end.ids:
		var e = model.graph.entries[id]
		reader.add_text(model.races[e.country].name+"    ")
		if starts.has(e.country):
			var earlier = starts[e.country]
			var d = model.graph.entries[earlier].data
			_link(earlier)
			reader.add_text(" %d 人、%d 区  →  " % [d.get("after",d).pop,d.land])
		_link(id)
		reader.add_text((" %d 人、%d 区" % [e.data.after.pop,e.data.land] if e.kind=="settlement" else C.describe(e))+"\n")
	if part.first:
		reader.add_text("\n")
		_section("本卷大事    ·    按最后取证年编排")
		if part.stories.is_empty(): reader.add_text(model.review_error if model.review_error else "本期尚无入选史事。")
	for item in part.stories:
		reader.add_text("%s    %s · %s\n" % [model.graph.calendar.date(item.last),model.races[item.country].name,item.title])
		var text = item.text
		if item.topic == "border_legacy": text = text.replace("另一国",model.races[item.metrics.other].name)
		reader.add_text(text+"  ")
		for id in item.sources: _link(id)
		reader.add_text("\n\n")
	_rewind.call_deferred()


func _open_source(id):
	if not model: return
	if not id.begins_with("topic/"):
		_show_graph(id)
		return
	var key = id.get_slice("/",1)
	if section != 0 or not model.topics.has(key): return
	var i = list.get_selected_items()[0]
	_switch(1)
	resource.select(model.topics.keys().find(key))
	list.select(i)
	list.ensure_current_is_visible()
	_read()


func _rewind():
	# 等分页后文本完成换行再置顶，防止上一页的滚动位置遮住首行。
	reader.get_content_height()
	reader.get_v_scroll_bar().value = 0


func _page(delta):
	if offset+delta < 0 or offset+delta >= results.size(): return
	offset += delta
	_render()


func _totals(rows,names=false):
	var parts = []
	for key in rows:
		if not names and not rows[key]: continue
		var label = model.races[key].name if names else key
		parts.append(label+" "+("+" if rows[key] > 0 else "")+C.num(rows[key]))
	return "    ".join(parts)


func _render():
	reader.clear()
	match section:
		1:
			var part = model.periods[list.get_selected_items()[0]]
			heading.text = model.topics[subject]+"史    /    "+model.graph.calendar.period(part.first,part.last)
			if results:
				_section("增加 %s    ·    减少 %s    ·    净变动 %s" % [
					C.num(summary.plus),C.num(summary.minus),C.num(summary.plus-summary.minus)])
				reader.add_text(_totals(summary.flows)+"\n各国净变动    "+_totals(summary.by_country,true)+"\n\n")
		2:
			heading.text = subject+"地方志"
			_section("当地记录 %d 条    ·    作为邻地 %d 次" % [summary.local,summary.nearby])
			if summary.visitors:
				reader.add_text("当地活动国家    "+"、".join(summary.visitors.map(func(key): return model.races[key].name))+"\n")
			if summary.claim:
				var claim = model.graph.entries[summary.claim]
				reader.add_text("最近一次确立归属    "+model.races[claim.country].name)
				_link(claim.id)
				reader.add_text("\n")
			elif summary.vacated:
				var last = model.graph.entries[summary.vacated]
				reader.add_text(model.races[last.country].name+("灭亡" if last.kind == "fall" else "撤出")+"后，此地尚无归属。")
				_link(last.id)
				reader.add_text("\n")
			else: reader.add_text("截至此时，未见定都或扩张成功的记录。\n")
			reader.add_text("\n")
		3:
			heading.text = model.traits[subject]+"    /    选址影响"
			_section("目标改变 %d 次    ·    不变 %d 次    ·    未作对照 %d 次" % [
				summary.changed.size(),summary.same,summary.unknown])
			reader.add_text("每次只移除这一项偏好，保留其余条件。对照只说明选址差异，无法预知换一个目标后的成败。\n\n")
		4:
			_section("国家含相关方，地区含邻地。资源按实际收支筛选。")
			reader.add_text("多个关键词用空格分开，须同时匹配。\n\n")
	var stop = mini(offset+PAGE,results.size())
	pagination.visible = results.size() > PAGE
	prev.disabled = offset == 0
	next.disabled = stop == results.size()
	count.text = "第 %d–%d 条    /    共 %d 条" % [offset+1,stop,results.size()]
	if not results:
		reader.add_text("没有符合条件的记录。")
	for i in range(offset,stop):
		var id = results[i]
		var e = model.graph.entries[id]
		_link(id)
		reader.add_text(" "+model.races[e.country].name+"    ")
		if section == 1:
			var row = e.evidence.accounts[subject]
			reader.add_text("%s    %s → %s    %s" % [Archive.KINDS.get(e.kind,e.kind),C.num(row.before),C.num(row.after),_totals(row.flows)])
		else:
			if section == 3:
				var row = e.evidence.traits[subject]
				if row is Dictionary:
					reader.add_text(("移除偏好会选%s" % row.without if row.changed else "目标不变")+"    ")
				else: reader.add_text("记录值 %s，未作对照    " % str(row))
			if section in [2,4] and subject and Archive.place(e) != subject:
				var near = Archive.neighbor(e,subject)
				reader.add_text("邻地%s%s    " % [subject,"修正 %+d" % near.delta if e.kind == "expand" else "参与选址评估"])
			reader.add_text(C.describe(e))
			if section == 3 and summary.claims.has(id):
				reader.add_text("    同地拓入版图")
				_link(summary.claims[id])
		reader.add_text("\n\n")
	_rewind.call_deferred()


func _close_graph():
	diagram.clear()
	trail.clear()
	graph_view.hide()
	columns.show()


func _show_graph(id):
	if not model or not model.graph.entries.has(id): return
	if diagram.current:
		trail.append([diagram.current,diagram.offsets.duplicate()])
	_present(id,[0,0])


func _previous():
	if trail:
		var step = trail.pop_back()
		_present(step[0],step[1])


func _present(id,pages):
	columns.hide()
	graph_view.show()
	back.disabled = trail.is_empty()
	diagram.present(model,id,pages)
	var e = model.graph.entries[id]
	reason.text = "悬停两侧记录可查看连线依据。箭头从早到晚，前置条件本身不能决定结果。"
	reason.tooltip_text = ""
	detail.text = "%s    〔%s〕    %s    ·    %s\n%s" % [
		model.graph.calendar.date(e.round),C.ref_no(e),model.races[e.country].name,e.evidence.rule,C.describe(e)]
	detail.scroll_to_line(0)
	var labels = get_parent().DETAIL_LINKS
	inspect.visible = e.data.has("check") or labels.has(e.kind)
	inspect.text = labels.get(e.kind,"查判定")
	site.visible = e.data.has("region") and get_parent().named_land.has(e.data.region)
	site.text = "定位"+Archive.place(e)+" · 当年地图" if site.visible else ""


func _explain(text):
	reason.text = text
	reason.tooltip_text = text


func _locate(action):
	if not model or not model.graph.entries.has(diagram.current): return
	var e = model.graph.entries[diagram.current]
	hide()
	locate.emit(e,action)
