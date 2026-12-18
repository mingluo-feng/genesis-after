extends AcceptDialog
const ObserverStyle = preload("res://game/ui/observer_style.gd")
## 关系浏览与战报选页分开，点「查看原始战报」才切换国家和年份。
const C = preload("res://game/history/chronicle.gd")
const Links = preload("res://game/history/history_links.gd")
const NAMES = {"founded":"定都","invest":"属性投入","plan":"调整产业","explore":"探索","expand":"扩张","retreat":"边地撤守","hold":"守土判定","fall":"灭国",
	"settlement":"年末结算","growth":"人口增长","famine":"饥荒减员","overflow":"满仓损耗",
	"discovery":"农业改良","effective":"改良生效","custom":"扩展事件"}
signal locate(entry)
var graph
var races
var colors
var current = ""
var trail = []
var cursor = -1
var heading
var summary
var scope
var previous
var next
var original
var filter
var left
var right
var left_title
var right_title
var hint


func build(host):
	title = "史事关联"
	exclusive = true
	ok_button_text = "关闭"
	colors = host.colors
	ObserverStyle.dialog(self,18)
	var body = host._box(self,true,true,10)
	var bar = host._box(body)
	previous = ObserverStyle.action(bar,"上一步",_move.bind(-1),82)
	next = ObserverStyle.action(bar,"下一步",_move.bind(1),82)
	scope = host._label(bar,"",15,"text_dim",true)
	original = ObserverStyle.action(bar,"查看原始战报",_open_report,150)
	ObserverStyle.button(original,true)
	heading = host._label(body,"",22,"text")
	heading.clip_text = true
	summary = _text(body,17)
	summary.size_flags_vertical = Control.SIZE_FILL
	summary.custom_minimum_size.y = 60
	var filter_row = host._box(body)
	filter = OptionButton.new()
	for name in ["前因与后续","相关史事","同年对照","间接联系"]:
		filter.add_item(name)
	filter.custom_minimum_size = Vector2(158,36)
	filter_row.add_child(filter)
	filter.item_selected.connect(func(_index): _render())
	hint = host._label(filter_row,"",15,"text_dim",true)
	var columns = host._box(body,false,true,14)
	var a = host._box(ObserverStyle.sheet(columns,14),true,true)
	var b = host._box(ObserverStyle.sheet(columns,14),true,true)
	for col in [a,b]:
		col.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_title = host._label(a,"",18,"text")
	right_title = host._label(b,"",18,"text")
	left = _text(a,16)
	right = _text(b,16)
	for label in [left,right]:
		label.meta_clicked.connect(_visit)


func _text(parent,px):
	var label = RichTextLabel.new()
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("normal_font_size",px)
	label.add_theme_constant_override("line_separation",5)
	label.selection_enabled = true
	parent.add_child(label)
	return label


func reset():
	hide()
	graph = null
	races = null
	current = ""
	trail.clear()
	cursor = -1


func open(index,countries,id):
	if not index.entries.has(id):
		return
	graph = index
	races = countries
	trail = [id]
	cursor = 0
	filter.select(0)
	_render()
	popup_centered_clamped(Vector2i(1060,716),0.94)


func _visit(id):
	if not graph or not graph.entries.has(id) or id == current:
		return
	trail.resize(cursor+1)
	trail.append(id)
	cursor += 1
	filter.select(0)
	_render()


func _move(delta):
	if cursor+delta < 0 or cursor+delta >= trail.size():
		return
	cursor += delta
	filter.select(0)
	_render()


func _open_report():
	if graph and graph.entries.has(current):
		var entry = graph.entries[current]
		hide()
		locate.emit(entry)


func _title(e):
	var name = NAMES.get(e.kind,e.kind)
	if e.kind in ["explore","expand"]:
		name += e.data.region+("成功" if e.data.success else "失败")
	return "〔%s〕%s    ·    %s" % [C.ref_no(e),races[e.country].name,name]


func _reference(label,id):
	label.push_color(ObserverStyle.MINT)
	label.push_meta(id)
	label.add_text(_title(graph.entries[id]))
	label.pop()
	label.pop()


func _item(label,id,reason="",type=""):
	var e = graph.entries[id]
	_reference(label,id)
	label.add_text("\n")
	if type:
		var color = {"cause":colors.green,"condition":colors.blue,"association":colors.text_dim}[type]
		label.push_color(Color(color))
		label.add_text(Links.TYPES[type]+"    ")
		label.pop()
	label.push_color(Color(colors.text))
	label.add_text((reason if reason else C.describe(e))+"\n\n")
	label.pop()


func _column(label,title_label,caption,backwards):
	label.clear()
	var count = 0
	if filter.selected == 2:
		for id in graph.contemporaries(current):
			if (graph.entries[id].seq < graph.entries[current].seq) == backwards:
				_item(label,id)
				count += 1
	elif filter.selected == 3:
		var seen = {}
		for route in graph.indirect(current,backwards):
			var via = route[0].to
			var id = route[0].from if backwards else route[1].to
			var key = [via,id,route[0].type,route[1].type]
			if seen.has(key):
				continue
			seen[key] = true
			_reference(label,id)
			label.add_text("\n经由")
			_reference(label,via)
			for edge in route:
				label.push_color(Color(colors.green if edge.type == "cause" else colors.blue))
				label.add_text("\n"+Links.TYPES[edge.type]+"    ")
				label.pop()
				label.add_text(edge.reason)
			label.add_text("\n\n")
			count += 1
	else:
		var types = ["association"] if filter.selected == 1 else ["cause","condition"]
		for type in types:
			var grouped = {}
			for edge in graph.links(current,backwards,[type]):
				var id = edge.from if backwards else edge.to
				if not grouped.has(id):
					grouped[id] = []
				grouped[id].append(edge.reason)
			for id in grouped:
				_item(label,id,"。".join(grouped[id]),type)
				count += 1
	title_label.text = "%s    ·    %d" % [caption,count]
	if count == 0:
		label.push_color(Color(colors.text_dim))
		label.add_text("截至所选年份，未找到此类记录。")
		label.pop()
	label.scroll_to_line(0)


func _render():
	current = trail[cursor]
	var e = graph.entries[current]
	previous.disabled = cursor == 0
	next.disabled = cursor == trail.size()-1
	scope.text = "浏览 %d / %d    ·    史料截至%s" % [cursor+1,trail.size(),graph.calendar.date(graph.cutoff)]
	heading.text = graph.calendar.date(e.round)+"    "+_title(e)
	summary.clear()
	summary.add_text(C.describe(e))
	summary.scroll_to_line(0)
	var captions = [["前因与条件","后续结果与用途"],["此前相关记录","此后相关记录"],["同年较早记录","同年较晚记录"],["上游记录","下游记录"]][filter.selected]
	hint.text = ["点编号继续追溯。前置条件参与计算，单凭它不能断定结果。",
		"同地事件或本国同类事件再次出现，只列关联，不推断因果。",
		"只按年内顺序对照，已列出的直接关系和关联不重复显示。",
		"经由一条中间记录，按发生顺序标出两段依据。间接联系不等同于直接因果。"][filter.selected]
	_column(left,left_title,captions[0],true)
	_column(right,right_title,captions[1],false)
