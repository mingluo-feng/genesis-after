extends "../../editors/tiles/laws/editor.gd"
## 对局只读取已封存的年份。图层编辑与导出沿用试验场，所有改动留在副本中。
var last_world = 0
var details_panel
var edit_panel
var edit_button
var source_label


func _init():
	view_only = true


func _build():
	add_theme_stylebox_override("panel",UI.surface(Color("041a24"),24,0,Color.TRANSPARENT))
	theme.set_stylebox("normal","LineEdit",UI.surface(Color("103541"),8,8))
	theme.set_stylebox("focus","LineEdit",UI.surface(Color("103541"),8,8,UI.MINT))
	var outer = _col(self,16)
	var top = _row(outer,16)
	UI.action(top,"返回地图",hide,0,17,"back").tooltip_text = "Esc"
	UI.rule(top)
	_label(top,"地块视图",UI.WHITE,26)
	tick_label = _label(top,"",UI.MINT,19)
	source_label = _label(top,"",UI.DIM)
	source_label.clip_text = true
	source_label.size_flags_horizontal = EXPAND
	UI.action(top,"并排对照",ViewPanel.compare.bind(self),0,17,"layers").tooltip_text = "左右分别选择年份和视图，对比同一地区的变化"
	edit_button = UI.action(top,"编辑图层",_toggle_edit,0,17,"pencil")
	var body = _row(outer,16)
	body.size_flags_vertical = EXPAND
	var left = _col(UI.sheet(body,20),14)
	left.get_parent().size_flags_horizontal = EXPAND
	nav = _row(left,12)
	chart_area = _scroll(left)
	chart_area.size_flags_vertical = EXPAND
	details_panel = UI.sheet(body,20)
	details_panel.custom_minimum_size.x = 430
	var right = _col(details_panel,14)
	_build_inspection(right)
	results = _scroll(right)
	var inset = StyleBoxEmpty.new()
	inset.content_margin_right = 10
	results.get_parent().add_theme_stylebox_override("panel",inset)
	edit_panel = UI.sheet(body,18)
	edit_panel.custom_minimum_size.x = 560
	var editing = _col(edit_panel)
	form = _scroll(editing)
	UI.rule(editing)
	UI.action(editing,"导出法则与视图副本",_file.bind(true),0,16,"upload").tooltip_text = "导出初始世界、法则与视图设置为 JSON 文件"
	var bottom = _row(outer)
	status = _label(bottom,"",UI.DIM,15)
	status.clip_text = true
	status.size_flags_horizontal = EXPAND
	_label(bottom,"只读观察  ·  不改变对局",UI.DIM,15)


func _style(b,highlight=false):
	b.custom_minimum_size.y = 38
	if b is OptionButton:
		UI.picker(b)
	else:
		UI.button(b,highlight)
		b.add_theme_stylebox_override("normal",UI.surface(Color("103541"),8,8))


func _label(parent,caption,color=FG,sz=16,wrap=false):
	var ink = UI.TEXT if color==FG else (UI.DIM if color==SOFT else color)
	if color==GOLD and sz>=17: ink=UI.WHITE
	return super(parent,caption,ink,sz,wrap)


func _card(parent,_color=PANEL,pad=14):
	return _col(UI.sheet(parent,pad,Color("061f2b")))


func _scroll(parent):
	var content = super(parent)
	UI.scroll(content.get_parent().get_v_scroll_bar())
	return content


func open_history(simulation,year,site):
	if last_world!=simulation.get_instance_id():
		last_world=simulation.get_instance_id()
		pack = simulation.world_setup.tile_laws.duplicate(true)
		if not pack.views: pack.views.append(Views.network())
		# 开局还没有降雨记录，优先展示已有初值的植被。
		view_index = maxi(0,_names("views").find("植被覆盖")) if year==0 else 0
		inspect=0
	subject.clear()
	for o in pack.objects:
		if o.name==site: inspect=subject.item_count
		subject.add_item(o.name+"  ·  "+o.kind)
	history.clear()
	# 地形演化可创建开局图纸中不存在的河段。候选边只加到视图副本，每帧按自身 links 过滤。
	var known = {}
	if simulation.terrain_cycle:
		for edge in pack.links: known[Graph.key(edge)] = true
	for i in range(maxi(0,year-20),year+1):
		var f = SurfaceWorld.read_page(simulation.history[i].tile_laws)
		if simulation.terrain_cycle:
			for key in f.links:
				if known.has(key): continue
				var parts = JSON.parse_string(key)
				pack.links.append(P.link(parts[0],parts[1],parts[2]))
				known[key] = true
		if f.error: f.time = Calendar.date(i,"年")
		history.append(f)
	frame = history.pop_back()
	tick_label.text = Calendar.label(frame.time)
	source_label.text = pack.name
	_set_edit(false,false)
	page = 0
	_select("views",view_index)
	var hint = "开局显示初始值，第一年结束后可对照变化。" if not year else "并排对照可比较不同年份或指标。"
	if history: hint += "  可查看 "+Calendar.label(history.front().time)+" 至 "+tick_label.text+"。"
	_status("法则已停止 · "+frame.error if frame.error else hint,not frame.error)
	show()


func go_back():
	if is_instance_valid(comparison): comparison.queue_free()
	elif edit_panel.visible: _set_edit(false)
	else: hide()


func _toggle_edit():
	_set_edit(not edit_panel.visible)


func _set_edit(on,refresh=true):
	edit_panel.visible = on
	details_panel.visible = not on
	edit_button.text = "完成编辑" if on else "编辑图层"
	UI.button(edit_button,on)
	if not on and refresh: _details()


func _navigation():
	_clear(nav)
	_label(nav,"观察指标",UI.WHITE,19)
	var names = _names("views")
	var pick = _pick(nav,names,names[selected],func(s): _select("views",names.find(s)))
	pick.get_popup().max_size.y = 440
	var layout = pack.views[selected].layout
	_label(nav,layout,UI.DIM)
	_label(nav,"点击曲线末端查看详情" if layout=="趋势图" else "悬停看数值，点击查看详情",UI.DIM,15)


func _preview():
	_draw_projection()
	if not edit_panel.visible: _details()


func _inspect(index):
	inspect = index
	_pin()
	if edit_panel.visible: _set_edit(false)
	else: _details()
