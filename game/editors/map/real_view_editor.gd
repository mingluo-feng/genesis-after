extends PanelContainer
## 在独立画布编辑副本。应用时把基础层交还世界，把叠加层交还当前视图。
const C = preload("drawing_controls.gd")
const R = C.R
const F = R.F
const UI = C.UI
const PARAMS = {"value":"常量","frequency":"频率","octaves":"层数","dx":"水平","dy":"垂直",
	"factor":"倍率","passes":"轮数","low":"下限","high":"上限"}
var forms = C.new()
var panel
var base = {}
var draws = []
var order = ""
var current = -1
var page = 0
var body
var title_bar
var canvas
var chart
var status
var monitor
var flat_preview = CheckBox.new()
var refresh = Timer.new()
var groups = {}
var inspect_id = ""
var selected = 0
var data
var op = "scale"
var pack = {}

func build(host):
	panel = host
	host.add_child(self)
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",UI.surface(Color("061d27"),20,0))
	var outer = host.host._box(self,true,true,12)
	title_bar = forms.row(outer)
	var split = host.host._box(outer,false,true,18)
	var left = UI.sheet(split,14)
	left.custom_minimum_size.x = 514
	var scroll = ScrollContainer.new()
	left.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body = host.host._box(scroll,true,true,10)
	var right = host.host._box(split,true,true,10)
	status = forms.label(right,"",17)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 48
	canvas = Control.new()
	canvas.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(canvas)
	monitor = TextureRect.new()
	monitor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	monitor.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	canvas.add_child(monitor)
	monitor.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var footer = forms.row(right)
	forms.label(footer,"滚轮缩放 · 拖动平移",15)
	footer.add_spacer(false)
	flat_preview.text = "只看底图"
	flat_preview.tooltip_text = "暂时关闭地形光影，不会修改保存的设置。"
	UI.check(flat_preview)
	footer.add_child(flat_preview)
	flat_preview.toggled.connect(func(_v): _preview())
	UI.action(footer,"复位",_reset_camera,80,16)
	UI.action(footer,"查看成图",_inspect.bind(""),110,16)
	add_child(refresh)
	refresh.one_shot = true
	refresh.wait_time = .28
	refresh.timeout.connect(_preview)
	forms.update = _queue

func _reset_camera():
	if chart and chart.world: chart.reset()

func open():
	if chart: _close()
	flat_preview.set_pressed_no_signal(false)
	chart = preload("res://map/chart.gd").new()
	chart.setup_preview = true
	chart.show_landmarks = false
	canvas.add_child(chart)
	canvas.move_child(chart,0)
	chart.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	base = panel.real_view.duplicate(true) if panel.real_view else F.recipe()
	draws = panel.preview.chart.reality.options.get("layers",[]).duplicate(true)
	order = panel.preview.chart.display.stack
	pack = panel.genesis_pack
	if panel.map_ready:
		pack = panel.preview.sim.world_setup.get("genesis",pack)
		chart.install(panel.sample)
	forms.defs = pack.get("defs",{}).duplicate(true)
	forms.defs.merge(base.defs)
	for d in draws:
		forms.defs.merge(d.recipe.defs)
		forms.defs.merge(d.band.defs)
	for tile in panel.world_tiles.values():
		forms.defs.merge(tile.get("drawing",{}).get("band",{}).get("defs",{}))
	groups = {"":"选择终点组"}
	if panel.map_ready:
		for cell in panel.sample.cells.values():
			if cell.has("group_id"): groups[cell.group_id] = cell.group_name+" · "+cell.group_id.left(6)
	move_to_front()
	show()
	_choose(-1)
	_preview()

func _choose(i):
	current = i
	selected = 0
	page = 0
	inspect_id = ""
	_redraw()

func _clear(box):
	for node in box.get_children():
		box.remove_child(node)
		node.queue_free()

func _redraw():
	_clear(title_bar)
	_clear(body)
	var bar = title_bar
	forms.label(bar,"地图与图层",22).modulate = UI.MINT
	var choices = {-1:"真实视图 · 地块材质"}
	for i in draws.size(): choices[i] = "%d　%s"%[i+1,draws[i].name]
	forms.pick(bar,choices,current,_choose,200)
	UI.action(bar,"新专题",_add.bind(false),80,16).disabled = draws.size()>=4
	UI.action(bar,"复制",_add.bind(true),66,16).disabled = draws.size()>=4
	if current>=0:
		UI.action(bar,"下移",_move.bind(-1),64,16).disabled = current==0
		UI.action(bar,"上移",_move.bind(1),64,16).disabled = current==draws.size()-1
		UI.action(bar,"移除",_remove,64,16)
	bar.add_spacer(false)
	UI.action(bar,"取消",_close,78,16)
	UI.button(UI.action(bar,"保存到本世界",_apply,146,16),true)
	data = base if current<0 else draws[current].recipe
	var tabs = forms.row(body)
	var gradient_mode = current>=0 and draws[current].mode=="gradient"
	for tab in (["来源","渐变范围","材质"] if gradient_mode else ["来源","处理步骤","材质","雪顶与路径"]):
		var i = tabs.get_child_count()
		var button = UI.action(tabs,tab,_tab.bind(i),0,16)
		UI.button(button,i==page,true)
		if current<0 and not data.main and i in [1,3]:
			button.disabled = true
			button.tooltip_text = "选取世界主势能属性后可编辑"
	UI.rule(body)
	match page:
		0: _source()
		1:
			if gradient_mode: _gradient_range(draws[current].gradient)
			else: _steps()
		2:
			if current<0: _materials()
			else:
				forms.band(body,draws[current].band,not gradient_mode)
				if gradient_mode: _note("覆盖率从外围的 0 增至内部的 1。材质随覆盖率变色，范围以外保留底图。")
		3: _effects()
	_queue()

func _materials():
	_note("在「基础地块 → 纹理与绘图 → 地貌」中套用画法、改色或调整扩散。按属性着色可用「区间材质」。")
	for tile in panel.world_tiles.values():
		var row = forms.row(body)
		forms.label(row,tile.name,17)
		row.add_spacer(false)
		var v = tile.get("drawing",{}).get("visual",{})
		if not v:
			forms.label(row,"地块纹理")
			continue
		forms.label(row,v.material.pattern)
		for ink in v.material.colors:
			var swatch = ColorRect.new()
			swatch.color = Color(ink)
			swatch.custom_minimum_size = Vector2(32,24)
			swatch.tooltip_text = "#"+ink
			row.add_child(swatch)

func _note(text):
	var l = forms.label(body,text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = UI.DIM

func _tab(i):
	page = i
	_redraw()

func _add(copy):
	var item = R.layer()
	if copy:
		if current>=0: item = draws[current].duplicate(true)
		else:
			item.recipe = base.duplicate(true)
			item.mode = "own" if base.main else "coords"
			item.name = "真实视图"
		item.name = item.name.left(20)+" 副本"
	if order: order = order.insert(order.rfind("D")+1,"D")
	draws.append(item)
	_choose(draws.size()-1)

func _remove():
	if order:
		for i in order.length():
			if order[i]=="D" and order.left(i).count("D")==current:
				order = order.erase(i,1)
				break
	draws.remove_at(current)
	_choose(-1)

func _move(offset):
	var item = draws.pop_at(current)
	draws.insert(current+offset,item)
	_choose(current+offset)

func _source():
	if current<0:
		var line = forms.row(body)
		forms.toggle(line,data,"lighting","地形光影")
		forms.toggle(line,data,"enabled","地形起伏" if not data.main else "启用世界主势能")
		_note("在「基础地块 → 纹理与绘图 → 地貌」中选画法。切到「材质」可查看本世界配色。")
	else:
		var layer = draws[current]
		var row = forms.row(body)
		forms.toggle(row,layer,"enabled","显示")
		var name_box = LineEdit.new()
		row.add_child(name_box)
		name_box.size_flags_horizontal = SIZE_EXPAND_FILL
		name_box.max_length = 24
		name_box.text = layer.name
		name_box.text_changed.connect(func(v):layer.name=v; _queue())
		row = forms.row(body)
		forms.number(row,layer,"opacity","不透明度",0,1,.01)
		forms.pick(row,R.BLENDS,layer.blend,func(v):layer.blend=v; _queue())
		forms.pick(body,{"follow":"跟随世界主势能","own":"本层属性与公式","coords":"坐标与噪声 · 不用势能","gradient":"地表渐变 · 按地块或颜色"},layer.mode,_mode)
		if layer.mode=="gradient":
			_gradient_source(layer.gradient)
			return
	if current<0 or draws[current].mode=="own":
		forms.label(body,"世界主势能" if current<0 else "本层输入属性",18)
		forms.pick(body,forms.attributes("自动 · 使用地图种子" if current<0 else "不选择"),data.main,func(v):data.main=v; _redraw())
		if current<0 and not data.main:
			_note("地块按各自的起伏强度生成山脊，雪线和雪色可在地貌中细调。相同种子下，山脊不会随时间移动。")
			UI.rule(body)
			UI.action(body,"新建地表渐变 · 按地块或颜色",_new_gradient,0,16).disabled = draws.size()>=4
			_note("需要用数值控制地形时，可在世界属性中定义数值、给地块设置初值，再在这里选取主势能。")
			return
		if forms.attributes("").size()==1: _note("请先在世界属性中定义数值属性，并给地块设置初值。")
	_note("同名属性按编号区分。没有持有主势能的地区保持平坦，显式零仍可起伏。")
	UI.rule(body)
	forms.label(body,"载入示例配方",19).modulate = UI.MINT
	var line = forms.row(body)
	UI.action(line,"平面",_preset.bind(0),100,16)
	UI.action(line,"山脊与雪顶",_preset.bind(1),140,16)
	UI.action(line,"连续噪声",_preset.bind(2),124,16)
	UI.action(body,"新建地表渐变 · 按地块或颜色",_new_gradient,0,16).disabled = draws.size()>=4
	var power = _power()
	if power:
		forms.label(body,"山脊强度")
		forms.pick(body,forms.attributes("固定强度"),power.args.get("source",""),_strength)
		if power.op=="constant": forms.number(forms.row(body),power.args,"value","振幅",-1000000,1000000,.01)
	_note("在「处理步骤」中调整公式。叠加层按编号从小到大绘制，仅随本世界保存。")

func _power():
	for s in data.steps:
		if s.id=="power" and s.op in ["constant","attribute"]: return s
	return null

func _strength(v):
	var s = _power()
	s.op = "attribute" if v else "constant"
	s.args = {"source":v} if v else {"value":60.}
	_redraw()

func _mode(v):
	if v=="gradient":
		var layer = draws[current]
		var preset = R.gradient_layer()
		for key in ["mode","recipe","band","gradient"]: layer[key] = preset[key]
		if layer.name==R.LAYER.name: layer.name = preset.name
		_choose(current)
		return
	draws[current].erase("gradient")
	draws[current].mode = v
	data.main = ""
	if v=="coords": _preset(2)
	else: _preset(0)

func _new_gradient():
	_add(false)
	_mode("gradient")

func _gradient_range(g):
	forms.label(body,"边缘过渡",19).modulate = UI.MINT
	forms.pick(body,R.GradientField.CURVES,g.curve,func(v):g.curve=v; _redraw())
	forms.number(forms.row(body),g,"radius","内外各延伸的格数",1,64)
	if g.curve=="patch":
		var line = forms.row(body)
		forms.number(line,g,"amount","扰动",0,1,.01)
		forms.number(line,g,"scale","斑块大小",1,100,.5)
	_note("线性匀速过渡，平滑让两端更柔和，自然斑块让边缘随地图种子起伏。格数按底图采样格计算。")
	UI.rule(body)
	forms.toggle(body,g,"fade","随主势能升高而淡出").toggled.connect(func(_on):_redraw())
	if g.fade:
		var row = forms.row(body)
		forms.number(row,g,"low","开始",-1000000,1000000,.1)
		forms.number(row,g,"high","消失",-1000000,1000000,.1)
		_note("只读取世界已有的主势能。没有有效值时保留原渐变。")

func _source_check(list,key,title):
	var check = CheckBox.new()
	check.text = title
	check.tooltip_text = key
	check.button_pressed = key in list
	UI.check(check)
	body.add_child(check)
	check.toggled.connect(func(on):
		if on: list.append(key)
		else: list.erase(key)
		_queue())
	return check

func _gradient_source(g):
	_note("可多选。匹配任一地块类型或材质色即为来源，只在陆地扩散。选好后到「渐变范围」调整边缘。")
	var tiles = panel.world_tiles.duplicate()
	if panel.map_ready: tiles.merge(panel.sample.frozen.get("biomes",{}).get("types",{}),true)
	var colors = {}
	var available = {}
	forms.label(body,"陆地类型",18).modulate = UI.MINT
	for k in tiles:
		var tile = tiles[k]
		if tile.get("params",{}).get("surface")=="水域": continue
		available[k] = true
		_source_check(g.types,k,tile.name+"  ·  "+str(k).right(6))
		var band = tile.get("drawing",{}).get("band",{})
		for key in ["base","tint"]:
			if band.has(key): colors[band[key].to_lower()] = true
	for k in g.types:
		if not available.has(k): _source_check(g.types,k,"未找到地块  ·  "+k.right(8))
	UI.rule(body)
	forms.label(body,"区间材质色",18).modulate = UI.MINT
	_note("按地块设置的基础色和材质色精确匹配。可在基础地块的「纹理与绘图」中设置。")
	for c in g.colors: colors.get_or_add(c,false)
	for c in colors:
		var check = _source_check(g.colors,c,"#"+c+("" if colors[c] else "  ·  暂无匹配"))
		var swatch = ColorRect.new()
		swatch.color = Color(c)
		swatch.mouse_filter = MOUSE_FILTER_IGNORE
		check.add_child(swatch)
		swatch.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
		swatch.offset_left = -78
		swatch.offset_right = -12
		swatch.offset_top = -10
		swatch.offset_bottom = 10

func _preset(i):
	var cfg = F.recipe(data.main)
	cfg.lighting = data.lighting
	if i!=1:
		cfg.steps = [F.step("base","noise" if i==2 else "main")]
		cfg.output = "base"
		cfg.coat.enabled = false
		if current>=0 and i==2:
			draws[current].band.merge({"low":-.45,"high":.45,"texture":"纯色"},true)
	data.merge(cfg,true)
	selected = 0
	inspect_id = ""
	_redraw()

func _steps():
	var items = {}
	for s in data.steps: items[s.id] = s.id+" · "+F.OPS[s.op][0]
	var line = forms.row(body)
	forms.label(line,"最终输出")
	forms.pick(line,items,data.output,func(v):data.output=v; _queue())
	var list = ItemList.new()
	list.custom_minimum_size.y = 182
	UI.index_list(list)
	body.add_child(list)
	for s in data.steps:
		list.add_item(("●  " if s.enabled else "○  ")+items[s.id]+"   "+", ".join(s.inputs))
	list.select(selected)
	list.ensure_current_is_visible()
	list.item_selected.connect(func(i):selected=i; _redraw())
	var s = data.steps[selected]
	line = forms.row(body)
	forms.toggle(line,s,"enabled","启用")
	UI.action(line,"中间图",_inspect.bind(s.id),88,15)
	UI.action(line,"↑",_shift.bind(-1),44,16).disabled = selected==0
	UI.action(line,"↓",_shift.bind(1),44,16).disabled = selected==data.steps.size()-1
	UI.action(line,"删除",_delete_step,70,15).disabled = s.id==data.output or data.steps.any(func(t):return s.id in t.inputs)
	var previous = {}
	for i in selected: previous[data.steps[i].id] = items[data.steps[i].id]
	for i in s.inputs.size():
		line = forms.row(body)
		forms.label(line,"输入 "+str(i+1))
		forms.pick(line,previous,s.inputs[i],func(v):s.inputs[i]=v; _queue())
	for k in s.args:
		if k=="source":
			forms.pick(body,forms.attributes("选择数值属性"),s.args.source,func(v):s.args.source=v; _queue())
		else:
			var bounds = F.LIMITS.get(k,[-1000000,1000000])
			forms.number(forms.row(body),s.args,k,PARAMS[k],bounds[0],bounds[1],1 if k in ["passes","octaves"] else .0001)
	UI.rule(body)
	line = forms.row(body)
	var ops = {}
	for key in F.OPS: ops[key] = F.OPS[key][0]
	forms.pick(line,ops,op,func(v):op=v)
	UI.action(line,"添加到末尾",_append,126,16).disabled = data.steps.size()>=32
	_note("新增步骤以选中行为输入，自动设为输出。停用时沿用第一项输入，无输入时输出零。")

func _append():
	var inputs = []
	for i in F.OPS[op][1]: inputs.append(data.steps[selected].id)
	var id = "s_"+F.A.uuid().left(8)
	data.steps.append(F.step(id,op,inputs))
	selected = data.steps.size()-1
	data.output = id
	_redraw()

func _delete_step():
	data.steps.remove_at(selected)
	selected = maxi(0,selected-1)
	inspect_id = ""
	_redraw()

func _shift(delta):
	var s = data.steps.pop_at(selected)
	data.steps.insert(selected+delta,s)
	var seen = {}
	for step in data.steps:
		if not seen.has_all(step.inputs):
			data.steps.remove_at(selected+delta)
			data.steps.insert(selected,s)
			status.text = "输入步骤必须位于使用它的步骤之前。"
			return
		seen[step.id] = true
	selected+=delta
	_redraw()

func _effects():
	forms.number(forms.row(body),data,"light","坡面光照",0,1,.001)
	var c = data.coat
	var line = forms.row(body)
	forms.toggle(line,c,"enabled","高处覆盖")
	forms.color(line,c,"color","雪色")
	line = forms.row(body)
	forms.number(line,c,"low","起点",-1000000,1000000,.01)
	forms.number(line,c,"high","终点",-1000000,1000000,.01)
	line = forms.row(body)
	forms.number(line,c,"steep","陡坡",.0001,1000000,.0001)
	forms.number(line,c,"reduce","减雪",0,1,.01)
	forms.number(forms.row(body),c,"strength","覆盖强度",0,1,.01)
	UI.rule(body)
	var l = data.line
	line = forms.row(body)
	forms.label(line,"沿势能绘制")
	forms.pick(line,{"off":"不画线","up":"严格上升","down":"严格下降","target":"接到指定分组"},l.mode,func(v):l.mode=v; _redraw())
	if l.mode=="target": forms.pick(body,groups,l.group,func(v):l.group=v; _queue())
	line = forms.row(body)
	forms.number(line,l,"count","经过次数",1,144000)
	forms.number(line,l,"width","宽度",.1,3,.1)
	line = forms.row(body)
	forms.number(line,l,"smooth","平滑轮数",0,4)
	forms.color(line,l,"color","线色")
	_note("严格顺势遇平地或极值停止。指定终点允许越过低洼处，无可达终点的画布不画线。")

func _queue():
	refresh.start()

func _inspect(id):
	inspect_id = id
	_preview()

func _problem():
	for cfg in [base]+draws.map(func(d):return d.recipe):
		cfg.defs = {}
		for id in F.refs(cfg):
			if not forms.defs.has(id): return "请选择有效的数值属性。"
			cfg.defs[id] = forms.defs[id].duplicate(true)
		var issue = F.problem(cfg)
		if issue: return issue
	if not R.valid_layers(draws): return "请检查图层名称、本层属性和材质范围。"
	return R.check({"real_view":base,"genesis":pack,"view_layers":{"draws":draws},"world_tiles":panel.world_tiles})

func _preview():
	refresh.stop()
	status.text = _problem()
	if status.text: return
	if not panel.map_ready or not chart.world:
		status.text = "保存后可在生成地图时查看效果。"
		chart.hide()
		monitor.hide()
		return
	var start = Time.get_ticks_msec()
	var r = chart.reality
	r.bind(base.merged({"lighting":false},true) if flat_preview.button_pressed else base,pack)
	r.set_layers(draws)
	r.watch = inspect_id if current<0 else ""
	for i in r.overlays.size(): r.overlays[i].watch = inspect_id if current==i else ""
	chart.present({"nations":{},"owners":{}},{},{},"","",false)
	var part = r if current<0 else r.overlays[current]
	monitor.visible = inspect_id!=""
	chart.visible = not monitor.visible
	if not inspect_id:
		status.text = "合成预览　·　%d 个地区　·　%d 个叠加层　·　%d ms"%[chart.world.index.size(),draws.size(),Time.get_ticks_msec()-start]
		return
	monitor.texture = null
	if not part.field or not part.field.inspect or (current>=0 and not draws[current].enabled):
		status.text = "当前步骤没有有效采样。请检查来源和启用状态。"
		return
	var values:PackedFloat64Array = part.field.inspect
	var domains:PackedInt32Array = part.field.domains
	var lo = INF
	var hi = -INF
	for i in values.size():
		if domains[i] and is_finite(values[i]):
			lo = minf(lo,values[i])
			hi = maxf(hi,values[i])
	var img = Image.create_empty(chart.world.W,chart.world.H,false,Image.FORMAT_RGBA8)
	for i in values.size():
		if domains[i] and is_finite(values[i]):
			var f = .5 if lo==hi else (values[i]-lo)/(hi-lo)
			img.set_pixel(i%chart.world.W,i/chart.world.W,Color("0c334c").lerp(Color("ffe1a2"),f))
	monitor.texture = ImageTexture.create_from_image(img)
	status.text = "%s　·　%.4f 至 %.4f"%[inspect_id,lo,hi] if is_finite(lo) else "无有效数值"

func _apply():
	status.text = _problem()
	if status.text: return
	panel.real_view = base.duplicate(true)
	panel.preview.chart.display.stack = order
	panel.preview.chart.reality.set_layers(draws)
	panel.preview.chart.reality.bind(base,pack)
	_close()
	panel._refresh()
	if panel.map_ready: panel.preview.refresh_view()

func _close():
	refresh.stop()
	hide()
	monitor.texture = null
	if chart:
		canvas.remove_child(chart)
		chart.queue_free()
		chart = null
	pack = {}
	base = {}
	draws = []
	data = {}
	groups = {}
	forms.defs = {}
	_clear(body)
	_clear(title_bar)

