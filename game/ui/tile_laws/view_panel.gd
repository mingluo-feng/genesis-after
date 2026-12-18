extends RefCounted
## 与模拟器解耦。观察、对照与编辑图层只调用视图投影。
const V = preload("res://simulation/tiles/laws/views.gd")
const Canvas = preload("view_canvas.gd")
const Calendar = preload("res://simulation/tiles/laws/calendar.gd")
const UI = preload("res://game/ui/observer_style.gd")


static func _edit(h,l,key,value,rebuild=true):
	l[key] = value
	h._view_changed(rebuild)


static func _mode(h,v,i,mode):
	var options = V.values_for(h.pack,mode)
	var value = options[0] if options else ""
	if mode=="公式": value = "A."+h.pack.fields[0].name if h.pack.fields else "0"
	v.layers[i] = V.layer(mode,value,v.layers[i].palette)
	h._view_changed(true)


static func _layout(h,v,layout):
	if layout=="趋势图":
		if not v.layers.any(func(l): return l.mode in ["属性","公式"]):
			h._status("先添加一个属性或公式图层，再切换到趋势图",false)
			h._form()
			return
	_edit(h,v,"layout",layout)


static func _move(h,v,i,offset):
	var item = v.layers.pop_at(i)
	if offset: v.layers.insert(i+offset,item)
	h._view_changed(true)


static func _add(h,v):
	v.layers.append(V.layer("属性",h.pack.fields[0].name) if h.pack.fields else V.layer("公式","0"))
	h._view_changed(true)


static func _range_changed(h,l,key,n):
	_edit(h,l,key,n,false)


static func form(h,v):
	var row = h._row(h.form)
	h._label(row,"布局",h.SOFT)
	h._pick(row,V.LAYOUTS,v.layout,func(s): _layout(h,v,s))
	if not h.view_only: h._button(row,"并排对照",compare.bind(h)).disabled = not h.frame
	h._section(h.form,"图层 · 后一层叠在上方","图层",_add.bind(h,v)).disabled = v.layers.size()>=V.MAX_LAYERS
	for i in v.layers.size(): _layer(h,v,i)
	h._label(h.form,"改动只影响显示。选择投影关系后，接收方显示各来源的平均值。",h.SOFT,14,true)


static func _layer(h,v,i):
	var l = v.layers[i]
	var box = h._card(h.form,h.INNER,9)
	var row = h._row(box,6)
	var show_layer = CheckBox.new()
	show_layer.button_pressed = l.enabled
	show_layer.text = str(i+1)
	if h.view_only: UI.check(show_layer)
	show_layer.toggled.connect(func(on): _edit(h,l,"enabled",on,false))
	row.add_child(show_layer)
	var modes = V.MODES
	h._pick(row,modes,l.mode,func(s): _mode(h,v,i,s))
	if l.mode not in ["公式","类别"]:
		h._pick(row,V.values_for(h.pack,l.mode),l.value,func(s): _edit(h,l,"value",s,false))
	h._button(row,"↑",_move.bind(h,v,i,-1)).disabled = i==0
	h._button(row,"↓",_move.bind(h,v,i,1)).disabled = i==v.layers.size()-1
	h._button(row,"－",_move.bind(h,v,i,0)).disabled = v.layers.size()==1
	if v.layout=="趋势图" and l.mode not in ["属性","公式"]:
		h._label(box,"趋势图只绘制属性和公式，切回其他布局后恢复此图层。",h.SOFT,14,true)
		return
	if l.mode=="公式":
		h._line(box,l.value,240,func(s): _edit(h,l,"value",s,false))
		h._label(box,"A 为当前对象，R 为首个参考种族，T 为观察日期。可用四则运算、min、max、round、floor、abs。",h.SOFT,14,true)
	if l.mode=="实际转移": h._label(box,"按规则群筛选本期实际转移，箭头指向接收方。",h.SOFT,14,true)
	var style = h._row(box)
	h._label(style,"对象",h.SOFT)
	h._pick(style,h._kinds(),l.kind,func(s): _edit(h,l,"kind",s,false))
	h._label(style,"配色",h.SOFT)
	h._pick(style,V.PALETTES.keys(),l.palette,func(s): _edit(h,l,"palette",s,false))
	h._label(style,"不透明度 %",h.SOFT,14)
	h._number(style,l.opacity,0,100,_range_changed.bind(h,l,"opacity"),1)
	if l.mode in ["属性","公式"]:
		var time = h._row(box)
		h._label(time,"取值",h.SOFT)
		h._pick(time,V.PERIODS,l.period,func(s): _edit(h,l,"period",s,false))
		h._label(time,"投影",h.SOFT)
		var links = ["原对象"]
		for title in h._names("links"): links.append("沿 "+title)
		h._pick(time,links,"沿 "+l.via if l.via else "原对象",func(s): _edit(h,l,"via",s.substr(2) if s!="原对象" else "",false))
		if v.layout!="趋势图":
			var bounds = h._row(box)
			h._pick(bounds,["自动范围","固定范围"],"自动范围" if l.auto else "固定范围",func(s): _edit(h,l,"auto",s=="自动范围"))
			if not l.auto:
				h._number(bounds,l.low,-1e12,1e12,_range_changed.bind(h,l,"low"))
				h._label(bounds,"至",h.SOFT)
				h._number(bounds,l.high,-1e12,1e12,_range_changed.bind(h,l,"high"))


static func _scale(h,parent,key,view_title=""):
	var scale = key[2]
	var row = h._row(parent,10)
	var caption = view_title if view_title else scale.label
	if scale.unit: caption += "（"+scale.unit+"）"
	var title = h._label(row,caption,UI.TEXT,16)
	title.tooltip_text = scale.label if view_title else caption
	title.clip_text = true
	title.custom_minimum_size.x = mini(210,caption.length()*16+6)
	if scale.low==scale.high:
		h._label(row,"各地相同　"+String.num(scale.low,2),UI.MINT,16)
		return
	h._label(row,String.num(scale.low,2),UI.TEXT,16)
	var bar = TextureRect.new()
	var texture = GradientTexture1D.new()
	texture.gradient = Gradient.new()
	var colors = PackedColorArray([scale.start,key[0]])
	texture.gradient.colors = colors
	bar.texture = texture
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.custom_minimum_size = Vector2(128,12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	h._label(row,String.num(scale.high,2),UI.TEXT,16)


static func _canvas(h,parent,v,frames,large):
	var data = V.project(h.pack,v,frames)
	if data.has("error"):
		h._label(parent,data.error,h.RED,15,true)
		return null
	var canvas = Canvas.new()
	canvas.live = h.view_only or h.trial_mode
	canvas.setup(data,v.layout,h.pack.space,large)
	parent.add_child(canvas)
	canvas.pointed.connect(canvas.highlight)
	var legend = HFlowContainer.new()
	legend.add_theme_constant_override("h_separation",13)
	parent.add_child(legend)
	for key in data["keys"].slice(0,24):
		if canvas.live and key.size()>2:
			var single_formula = v.layers.size()==1 and v.layers[0].mode=="公式"
			_scale(h,legend,key,v.name if single_formula else "")
		else: h._label(legend,"● "+key[1],Color(key[0],1).lightened(0.12),14)
	if data["keys"].size()>24: h._label(legend,"仅列出前 24 项",h.SOFT,14)
	var hint = ""
	if v.layout=="分区图": hint = "地图分区 · 悬停查看地区和读数" if h.pack.space else "示意分区 · 无地理坐标"
	elif v.layout=="关系网": hint = "有向关系 · 悬停查看读数"
	else: hint = "共用数值轴 · 仅使用所选日期及以前的记录"
	if not data["keys"]: hint = "所有图层已隐藏或暂无数据"
	if data.nodes.size()>22 and data.arrows.size()>100: hint += " · 悬停显示相关连线"
	if not canvas.live or not data["keys"] or data.arrows.size()>100 or v.layout!="分区图" or not h.pack.space:
		h._label(parent,hint,h.SOFT,14,true)
	return canvas


static func preview(h,current):
	if not h.pack.views: return
	var bar = h._row(h.results)
	var names = h._names("views")
	h.view_index = clampi(h.view_index,0,names.size()-1)
	h._pick(bar,names,names[h.view_index],func(s):
		h.view_index = names.find(s)
		if h.category=="views": h._select("views",h.view_index)
		else: h._preview())
	h._button(bar,"编辑视图",func(): h._select("views",h.view_index))
	h._button(bar,"对照",compare.bind(h)).disabled = not h.frame
	var canvas = _canvas(h,h.results,h.pack.views[h.view_index],h.history+[current],false)
	if canvas and (h.pack.objects.size()>12 or h.pack.space):
		canvas.chosen.connect(func(name):
			var index = h._names("objects").find(name)
			if index<0: return
			h._select("objects",index))


static func compare(h):
	if not h.frame or not h.pack.views: return
	var overlay = PanelContainer.new()
	h.comparison = overlay
	if h.view_only:
		overlay.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),0,0,Color.TRANSPARENT))
	else:
		overlay.add_theme_stylebox_override("panel",h._box(h.BG,h.LINE,18))
	h.add_child(overlay)
	h.hidden.connect(overlay.queue_free,CONNECT_ONE_SHOT)
	var root = h._col(overlay,12)
	var top = h._row(root)
	h._label(top,"并排对照",UI.WHITE if h.view_only else h.GOLD,24)
	h._label(top,"左右可分别选择视图和日期。同一分区图跨期共用色阶，悬停可同步定位。",h.SOFT,16,true)
	if h.view_only: UI.action(top,"返回地块视图",overlay.queue_free,0,17,"back")
	else: h._button(top,"返回试算" if h.trial_mode else "返回编辑器",overlay.queue_free)
	var body = h._row(root,15)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frames = h.history+[h.frame]
	var dates = frames.map(func(f): return Calendar.label(f.time))
	var names = h._names("views")
	var panels = []
	for i in 2:
		var pane = h._col(UI.sheet(body,18)) if h.view_only else h._card(body)
		pane.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bar = h._row(pane)
		var side = {"index":(h.view_index+i)%names.size(),"end":dates.size(),"canvas":null}
		if (h.view_only or h.trial_mode) and dates.size()>1:
			side.index=h.view_index
			if not i: side.end-=1
		elif i and names.size()==1: side.end=1
		panels.append(side)
		h._pick(bar,names,names[side.index],func(s):
			side.index = names.find(s)
			_refresh_comparison(h,panels,frames))
		h._pick(bar,dates,dates[side.end-1],func(s):
			side.end = dates.find(s)+1
			_refresh_comparison(h,panels,frames))
		side.body = h._scroll(pane)
		side.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_refresh_comparison(h,panels,frames)


# 只在显示副本上固定两个所选日期的范围。均值和增量仍按各自日期以前的记录计算。
static func _shared_scale(pack,view,frames,a,b):
	if view.layout!="分区图" or a==b or V.view_problem(pack,view): return view
	var copy = view.duplicate(true)
	for layer in copy.layers:
		if not layer.auto or not layer.enabled or layer.opacity==0 or layer.mode not in ["属性","公式"]: continue
		var series = V.series(pack,layer,frames.slice(0,maxi(a,b)))
		if series.has("error"): continue
		var low = INF
		var high = -INF
		for end in [a,b]:
			var row = series.rows[end-1]
			for name in row:
				if pack.space and not pack.space.has(name): continue
				low = minf(low,row[name])
				high = maxf(high,row[name])
		if low<high:
			layer.auto = false
			layer.low = low
			layer.high = high
	return copy


static func _refresh_comparison(h,panels,frames):
	var left = panels[0]
	var right = panels[1]
	var shared = null
	if left.index==right.index:
		shared = _shared_scale(h.pack,h.pack.views[left.index],frames,left.end,right.end)
	for side in panels:
		_refresh_side(h,panels,side,frames,shared if shared else h.pack.views[side.index])


static func _refresh_side(h,panels,side,frames,v):
	h._clear(side.body)
	side.canvas = _canvas(h,side.body,v,frames.slice(0,side.end),true)
	if side.canvas:
		if (h.view_only or h.trial_mode) and h.pack.objects:
			side.canvas.comparing = true
			side.canvas.pinned = h.pack.objects[h.inspect].name
		side.canvas.pointed.connect(func(title):
			for pane in panels:
				if pane.canvas and pane.canvas!=side.canvas: pane.canvas.highlight(title))
