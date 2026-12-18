extends HBoxContainer
const Plan = preload("res://map/group_plan.gd")
const Zones = Plan.Zones
const UI = preload("res://game/ui/observer_style.gd")
const Preview = preload("zone_preview.gd")
var ed
var layout
var current = 0
var allocation
var regions
var details
var grid
var headers = []
var buttons = []
var numbers = {}
var balances = {}
var info
var tip
var arrange
var preview = Preview.new()


func build(owner_editor):
	ed = owner_editor
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",14)
	layout = ed.draft.layout
	var left = ed._sheet(self,334)
	var bar = ed.host._box(left)
	ed._label(bar,"空间区域",21,UI.MINT)
	bar.add_spacer(false)
	ed._button(bar,"＋ 新增区域",add_zone,108,16)
	ed._picker(left,["共用画布","独立画布"],int(layout.separate),0,_separate)
	regions = ed._scroll(left)
	UI.rule(left)
	details = ed.host._box(left,true)
	var right = ed._sheet(self)
	bar = ed.host._box(right)
	ed._label(bar,"轮廓预览",20,UI.MINT)
	tip = ed._label(bar,"",15,UI.DIM)
	tip.size_flags_horizontal = SIZE_EXPAND_FILL
	tip.clip_text = true
	arrange = ed._button(bar,"自动排列",_arrange,100,16)
	preview.editor = self
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	preview.size_flags_stretch_ratio = 1.2
	preview.custom_minimum_size.y = 140
	right.add_child(preview)
	bar = ed.host._box(right)
	ed._label(bar,"地块分配",20,UI.MINT)
	info = ed._label(bar,"",16,UI.DIM)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.clip_text = true
	ed._button(bar,"全部均分",_balance.bind(""),100,16)
	var scroll = ed.panel._scroll(right)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	grid = GridContainer.new()
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",6)
	scroll.add_child(grid)
	_rebuild()


func tint(i):
	return Color(ed.COLORS[i%ed.COLORS.size()])


func _separate(i):
	layout.separate = bool(i)
	ed._update()


func _arrange():
	layout.centers.clear()
	ed._update()


func _balance(id):
	if id: layout.counts.erase(id)
	else: layout.counts.clear()
	ed._update()


func add_zone():
	if layout.zones.size()>=ed.draft.total:
		ed.message.text = "每个区域至少需要一块地块，请先增加地块总数。"
		return
	current = layout.zones.size()
	var index = current+1
	while layout.zones.any(func(z):return z.name=="区域 %d" % index): index+=1
	layout.zones.append(Zones.zone("区域 %d" % index))
	for row in layout.counts.values(): row.append(0)
	layout.centers.clear()
	_rebuild()
	ed._update()


func _remove():
	if layout.zones.size()==1: return
	layout.zones.remove_at(current)
	for row in layout.counts.values():
		var count = row.pop_at(current)
		row[0]+=count
	layout.centers.clear()
	current = mini(current,layout.zones.size()-1)
	_rebuild()
	ed._update()


func _rebuild():
	ed._clear(regions)
	buttons.clear()
	for i in layout.zones.size():
		var b = ed._button(regions,layout.zones[i].name,select.bind(i),0,16)
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		buttons.append(b)
	ed._clear(grid)
	numbers.clear()
	headers.clear()
	balances.clear()
	ed._update()
	grid.columns = layout.zones.size()+3
	ed._label(grid,"生成分组",16,UI.DIM).custom_minimum_size.x = 132
	ed._label(grid,"总数",16,UI.DIM).custom_minimum_size.x = 48
	for i in layout.zones.size():
		var title = ed._button(grid,layout.zones[i].name,select.bind(i),106,16)
		title.clip_text = true
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		headers.append(title)
	ed._label(grid,"分配方式",15,UI.DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not ed.result.has("error"):
		for g in ed.result.rows:
			var label = ed._label(grid,g.name,16,ed._color(g.tile))
			label.clip_text = true
			label.tooltip_text = g.name+" · "+ed.panel.world_tiles[g.tile].name
			var count = ed.result.counts[g.id]
			ed._label(grid,str(count),17)
			numbers[g.id] = []
			for i in layout.zones.size():
				var spin = ed._number(grid,0,90,0,255,1,_change.bind(g.id,i))
				spin.editable = layout.zones.size()>1
				spin.get_line_edit().tooltip_text = "调整数量时，优先与右侧区域互相调剂，末列接回首列。" if spin.editable else "新增区域后可分配地块"
				numbers[g.id].append(spin)
			balances[g.id] = ed._button(grid,"均分",_balance.bind(g.id),98,15)
	select(current)


func select(i):
	current = i
	ed._clear(details)
	var z = layout.zones[i]
	var bar = ed.host._box(details)
	ed._label(bar,"区域名称",16,UI.DIM)
	bar.add_spacer(false)
	var remove = ed._button(bar,"移除区域",_remove,92,15)
	remove.disabled = layout.zones.size()==1
	remove.tooltip_text = "自动分配的行重新均分，手动分配的地块归入剩余的第一个区域"
	ed._line(details,z.name,0).text_changed.connect(func(s):z.name=s; ed._update())
	bar = ed.host._box(details)
	ed._label(bar,"区域轮廓",16)
	bar.add_spacer(false)
	ed._picker(bar,Zones.SHAPES,z.shape,158,func(kind):z.shape=kind; select(current))
	bar = ed.host._box(details)
	ed._label(bar,"宽高比",16)
	bar.add_spacer(false)
	var ratio = ed._number(bar,1 if z.shape==1 else z.ratio,158,0.25,4,0.05,func(v):z.ratio=v; ed._update())
	ratio.editable = z.shape!=1
	bar = ed.host._box(details)
	ed._label(bar,"全图切分方向",16)
	bar.add_spacer(false)
	ed._picker(bar,["自动","先沿横轴","先沿纵轴"],ed.draft.axis,158,func(v):ed.draft.axis=v)
	ed._update()
	ed._reveal.call_deferred(regions.get_parent(),buttons[i])


# 一次编辑只在同行内转移地块，优先由右侧相邻区域补足。
func _change(value,id,i):
	var row = allocation.rows[id].duplicate()
	var count = ed.result.counts[id]
	var balanced = row.reduce(func(a,b):return a+b,0)==count
	var diff = mini(int(value),count)-row[i]
	row[i]+=diff
	if balanced:
		for step in range(1,row.size()):
			var j = (i+step)%row.size()
			var take = mini(row[j],diff)
			row[j]-=take
			diff-=take
			if not diff: break
	layout.counts[id] = row
	ed._update()


func refresh(data):
	allocation = data
	preview.queue_redraw()
	if not data: return
	arrange.visible = not layout.separate and layout.zones.size()>1
	tip.text = "拖动轮廓上的圆点调整形状" if layout.zones[current].shape==4 else (
		"选择左侧区域切换画布" if layout.separate else ("拖动区域调整位置，外框之间保留空隙" if arrange.visible else "新增区域后可拖动排列"))
	var area = data.areas[current]*float(ed.draft.area)/Plan.Geo.SIZE
	info.text = "选中区域    %d 块  ·  %.3f %s" % [data.totals[current],area,ed.draft.unit]
	for i in buttons.size():
		var title = layout.zones[i].name
		var measure = "%s %s" % [String.num(data.areas[i]*float(ed.draft.area)/Plan.Geo.SIZE,3),ed.draft.unit]
		var button = buttons[i]
		UI.button(button,current==i,true)
		button.text = "%s   %d 块 · %s" % [title,data.totals[i],measure]
		button.tooltip_text = button.text
		button.add_theme_color_override("font_color",tint(i))
		if i<headers.size():
			headers[i].text = title
			headers[i].tooltip_text = button.text
			headers[i].add_theme_color_override("font_color",tint(i))
	for id in numbers:
		for i in numbers[id].size():
			numbers[id][i].set_value_no_signal(data.rows[id][i])
		balances[id].text = "恢复均分" if layout.counts.has(id) else "自动均分"
		balances[id].disabled = not layout.counts.has(id)
