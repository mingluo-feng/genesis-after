extends Control
## 左右两侧分别翻页。箭头表示时间方向，虚线仅为关联。
signal follow(id)
signal explain(text)
const Links = preload("res://game/history/history_links.gd")
const C = preload("res://game/history/chronicle.gd")
const TYPES = {"cause":"edbd74","condition":"70cbbe","association":"98aed9"}
const RULES = {"receipt":"结算","activation":"生效","allocation":"分配","attempt":"次数","scouted":"探索",
	"border":"邻地","capacity":"疆域","yield":"改良","balances":"数值","place":"同地","recurrence":"再现","extension":"扩展"}
const ROWS = 3
var archive
var current = ""
var sides = []
var offsets = [0,0]
var nodes = []
var center
var ui


func build(host):
	ui = host
	custom_minimum_size = Vector2(830,292)
	size_flags_vertical = SIZE_EXPAND_FILL
	resized.connect(_layout)
	for side in 2:
		var bar = host._box(self,false,false,6)
		var prev = host._btn(bar,"‹",_flip.bind(side,-1),38)
		var label = host._label(bar,"",16,"text",true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var next = host._btn(bar,"›",_flip.bind(side,1),38)
		sides.append({"bar":bar,"prev":prev,"next":next,"label":label,"edges":[]})
		for i in ROWS:
			var b = host._btn(self,"",_pick.bind(side,i))
			b.clip_text = true
			b.mouse_entered.connect(_explain.bind(side,i))
			nodes.append(b)
	center = host._label(self,"",18,"gold")
	center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center.clip_text = true
	center.add_theme_stylebox_override("normal",host._style("29343a",host.colors.gold,9,9))


func clear():
	archive = null
	current = ""
	for side in sides: side.edges = []
	queue_redraw()


func present(model,id,pages=[0,0]):
	archive = model
	current = id
	offsets = pages.duplicate()
	sides[0].edges = model.graph.incoming.get(id,[])
	sides[1].edges = model.graph.outgoing.get(id,[])
	var e = model.graph.entries[id]
	center.text = "〔"+C.ref_no(e)+"〕\n"+model.races[e.country].name+"\n"+model.KINDS.get(e.kind,e.kind)+model.place(e)
	center.tooltip_text = model.caption(e)
	_refresh()


func _flip(side,amount):
	offsets[side] += amount*ROWS
	_refresh()


func _edge(side,i):
	return sides[side].edges[offsets[side]+i]


func _pick(side,i):
	if not archive: return
	var edge = _edge(side,i)
	follow.emit(edge.from if side == 0 else edge.to)


func _explain(side,i):
	if not archive: return
	var edge = _edge(side,i)
	explain.emit(Links.TYPES[edge.type]+"    ·    "+edge.reason)


func _refresh():
	for side in 2:
		var info = sides[side]
		var count = info.edges.size()
		var start = offsets[side]
		info.prev.disabled = start == 0
		info.next.disabled = start+ROWS >= count
		var span = "%d–%d / %d" % [start+1,mini(start+ROWS,count),count] if count else "无记录"
		info.label.text = ("前序    " if side == 0 else "后续    ")+span
		for i in ROWS:
			var b = nodes[side*ROWS+i]
			b.visible = start+i < count
			if not b.visible: continue
			var edge = _edge(side,i)
			var e = archive.graph.entries[edge.from if side == 0 else edge.to]
			b.text = "%s · %s   〔%s〕\n%s" % [Links.TYPES[edge.type],RULES.get(edge.rule,edge.rule),C.ref_no(e),archive.caption(e)]
			b.tooltip_text = archive.caption(e)+"\n"+edge.reason
			b.add_theme_color_override("font_color",Color(TYPES[edge.type]))
			b.add_theme_stylebox_override("normal",ui._style("172732",TYPES[edge.type],6,8))
	_layout()


func _layout():
	if not center: return
	var width = floorf(size.x*0.29)
	var height = size.y-46
	center.size = Vector2(width,108)
	center.position = Vector2((size.x-width)/2,46+(height-108)/2)
	for side in 2:
		var x = side*(size.x-width)
		sides[side].bar.position = Vector2(x,0)
		sides[side].bar.size = Vector2(width,37)
		var count = clampi(sides[side].edges.size()-offsets[side],1,ROWS)
		for i in ROWS:
			var b = nodes[side*ROWS+i]
			b.size = Vector2(width,minf(80,height/ROWS-9))
			b.position = Vector2(x,46+height*(i+0.5)/count-b.size.y/2)
	queue_redraw()


func _draw():
	if not archive: return
	for side in 2:
		for i in ROWS:
			var b = nodes[side*ROWS+i]
			if not b.visible: continue
			var edge = _edge(side,i)
			var color = Color(TYPES[edge.type])
			var left = b if side == 0 else center
			var right = center if side == 0 else b
			var a = left.position+left.size*Vector2(1,0.5)
			var z = right.position+right.size*Vector2(0,0.5)
			if side == 0: z.y += clampf((a.y-z.y)*0.2,-38,38)
			else: a.y += clampf((z.y-a.y)*0.2,-38,38)
			if edge.type == "association":
				draw_dashed_line(a,z,color,2,6)
			else:
				draw_line(a,z,color,2,true)
			var tip = (z-a).normalized()*10
			draw_colored_polygon(PackedVector2Array([z,z-tip+tip.orthogonal()*0.5,z-tip-tip.orthogonal()*0.5]),color)
