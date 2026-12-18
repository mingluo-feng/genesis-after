extends AcceptDialog
const ObserverStyle = preload("res://game/ui/observer_style.gd")
const Highlights = preload("res://game/history/history_highlights.gd")
const C = preload("res://game/history/chronicle.gd")
signal locate(entry)
var review
var races
var colors
var country
var category
var ordering
var scope
var list
var selection = []
var heading
var dates
var summary
var chart
var evidence
var active = {}


func _options(row,width):
	var button = OptionButton.new()
	button.custom_minimum_size = Vector2(width,40)
	row.add_child(button)
	button.item_selected.connect(func(_i): _refresh())
	return button


func build(host):
	title = "史事选读"
	ok_button_text = "返回史书"
	exclusive = true
	colors = host.colors
	ObserverStyle.dialog(self,18)
	var root = host._box(self,true,true,12)
	var bar = host._box(root,false,false,12)
	country = _options(bar,196)
	category = _options(bar,135)
	category.add_item("全部类别")
	category.set_item_metadata(0,"")
	for key in Highlights.CATEGORIES:
		category.add_item(Highlights.CATEGORIES[key])
		category.set_item_metadata(category.item_count-1,key)
	ordering = _options(bar,168)
	for name in ["各类精选","按分量排序","按确认年排序"]:
		ordering.add_item(name)
	scope = host._label(bar,"",16,"text_dim",true)
	var columns = host._box(root,false,true,14)
	var side = ObserverStyle.sheet(columns,12)
	side.custom_minimum_size.x = 318
	var left = host._box(side,true,true)
	list = ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ObserverStyle.index_list(list)
	list.add_theme_constant_override("v_separation",17)
	list.add_theme_font_size_override("font_size",16)
	list.item_selected.connect(_read)
	left.add_child(list)
	var main = ObserverStyle.sheet(columns,16)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body = host._box(main,true,true,9)
	heading = host._label(body,"",22,"text")
	heading.clip_text = true
	dates = host._label(body,"",15,"text_dim")
	dates.clip_text = true
	summary = RichTextLabel.new()
	summary.custom_minimum_size.y = 81
	summary.add_theme_font_size_override("normal_font_size",17)
	summary.add_theme_constant_override("line_separation",5)
	body.add_child(summary)
	chart = preload("res://game/history/ui/highlight_chart.gd").new()
	body.add_child(chart)
	chart.locate.connect(_locate)
	ObserverStyle.rule(body)
	evidence = RichTextLabel.new()
	evidence.size_flags_vertical = Control.SIZE_EXPAND_FILL
	evidence.selection_enabled = true
	evidence.add_theme_font_size_override("normal_font_size",16)
	evidence.add_theme_constant_override("line_separation",5)
	evidence.meta_clicked.connect(_locate)
	body.add_child(evidence)


func reset():
	hide()
	review = null
	races = null
	selection.clear()
	active = {}
	chart.series = []


func open(index,countries,order,cid):
	if not review or review.graph != index:
		review = Highlights.new().build(index)
		chart.calendar = index.calendar
	races = countries
	country.clear()
	country.add_item("所有国家")
	country.set_item_metadata(0,"")
	for key in order:
		country.add_item(races[key].name)
		country.set_item_metadata(country.item_count-1,key)
	country.select(order.find(cid)+1)
	category.select(0)
	ordering.select(0)
	_refresh()
	popup_centered_clamped(Vector2i(1130,748),0.96)


func _refresh():
	var cid = country.get_selected_metadata()
	var kind = category.get_selected_metadata()
	var results = review.select(cid,kind)
	selection = []
	var picked = {}
	for item in results:
		var group = item.country+"/"+item.category
		if ordering.selected == 0 and picked.has(group): continue
		picked[group] = true
		selection.append(item)
	if ordering.selected == 2:
		selection.sort_custom(func(a,b): return a.confirmed < b.confirmed if a.confirmed != b.confirmed else a.key < b.key)
	list.clear()
	scope.text = "截至%s    ·    选录 %d / %d" % [review.graph.calendar.date(review.graph.cutoff),selection.size(),results.size()]
	for item in selection:
		var prefix = Highlights.CATEGORIES[item.category]
		var year = review.graph.calendar.date(item.confirmed,true)
		var name = races[item.country].name
		var line = "%s    %s    %s" % [prefix,name if not cid else year,item.title]
		var row = list.add_item(line)
		list.set_item_tooltip(row,"%s    %s确认    %s" % [name,review.graph.calendar.date(item.confirmed),item.title])
		list.set_item_custom_fg_color(row,Color(colors.text))
	if not selection.is_empty():
		list.select(0)
		list.ensure_current_is_visible()
		_read(0)
	else:
		active = {}
		heading.text = "目前没有符合条件的史事"
		dates.text = ""
		chart.hide()
		evidence.clear()
		summary.text = review.error if review.error else "只列截至所选年份已有充分记录的史事。可以切换国家或类别。"


func _read(i):
	active = selection[i]
	var item = active
	heading.text = "%s    ·    %s" % [races[item.country].name,item.title]
	dates.text = "%s    /    起点 %s    ·    确认 %s    ·    最后取证 %s" % [
		Highlights.CATEGORIES[item.category],review.graph.calendar.date(item.start),review.graph.calendar.date(item.confirmed),review.graph.calendar.date(item.last)]
	summary.text = item.text.replace("另一国",races[item.metrics.other].name) if item.topic == "border_legacy" else item.text
	summary.scroll_to_line(0)
	chart.present(review.series(item),item,colors)
	evidence.clear()
	_section("为何选录")
	evidence.add_text(item.reason+"\n")
	var parts = []
	for key in item.parts:
		if item.parts[key]: parts.append("%s %d" % [key,item.parts[key]])
	evidence.push_color(Color(colors.text_dim))
	evidence.add_text("选录分量 %d    ·    %s\n\n" % [item.score,"   +   ".join(parts)])
	evidence.pop()
	_section("史料依据    ·    点编号查看原始战报")
	for id in item.sources:
		var e = review.graph.entries[id]
		evidence.push_color(ObserverStyle.MINT)
		evidence.push_meta(id)
		evidence.add_text("〔"+C.ref_no(e)+"〕")
		evidence.pop()
		evidence.pop()
		var name = races[e.country].name+"    " if item.country != e.country else ""
		evidence.add_text(name+_fact(e)+"\n")
	evidence.scroll_to_line(0)


func _section(text):
	evidence.push_color(ObserverStyle.MINT)
	evidence.add_text(text+"\n")
	evidence.pop()


func _fact(e):
	if e.kind != "settlement": return C.describe(e)
	var d = e.data
	match active.topic:
		"settled_growth": return "年末共辖 %d 个地区，人口 %d 人。" % [d.land,d.after.pop]
		"harvest": return "产粮 %s，口粮需求 %s。" % [C.num(d.harvest),C.num(d.eat)]
		"land_run": return "年末共辖 %d 个地区。" % d.land
		"research_run": return "研究增加 %s，累计 %s。" % [C.num(d.study),C.num(d.after.research)]
		"first_use","farm_legacy":
			return "采用 %d 级农法，配备农具的投入 %s。" % [d.before.level,C.num(e.evidence.inputs.equipped)]
		"zero": return "存粮 %s，产粮 %s，口粮缺口 %s。" % [C.num(d.before.food),C.num(d.harvest),C.num(d.short)]
	return "年末人口 %d，余粮 %s。" % [d.after.pop,C.num(d.after.food)]


func _locate(id):
	if not review or not review.graph.entries.has(id): return
	hide()
	locate.emit(review.graph.entries[id])
