extends RefCounted
## 第四步借用世界草稿的实际地图和工具，离页时归还，不另建模拟或生成线程。
const UI = preload("res://game/ui/observer_style.gd")
var editor
var panel
var appearance
var tools
var note
var title
var bar
var canvas
var caption
var review
var borrowed = []
var old_borders
var old_offset
var old_dropdown
var overview
var areas
var inspection
var collect


func build(ed,left,right):
	editor = ed
	panel = ed.panel
	var map = panel.tile_editor
	var chart = panel.preview.chart
	old_borders = chart.show_districts
	old_offset = panel.preview.offset_left
	old_dropdown = map.dropdown.position
	note = ed._hint(left,"")
	overview = ed._scroll(left)
	tools = ed._scroll(left)
	appearance = ed._scroll(left)
	_borrow(panel.appearance_controls,appearance)
	ed._button(appearance,"山河命名",chart.edit_names,108,16)
	ed._hint(appearance,"点击「调整」设置图层与标注。")
	_borrow(map,tools)
	var actions = ed.host._box(tools)
	collect = ed._button(actions,"收录地图",panel.presets.ask.bind("map"),108,16)
	collect.visible = not ed.work_page
	areas = ed.host._box(tools,true)
	var top = ed.host._box(right)
	title = ed._label(top,"生成清单",22,UI.MINT)
	top.add_spacer(false)
	bar = ed.host._box(top)
	_borrow(map.search,bar)
	var lines = CheckBox.new()
	lines.text = "区界"
	lines.button_pressed = map.borders.button_pressed
	UI.check(lines)
	bar.add_child(lines)
	lines.toggled.connect(func(on):chart.show_districts=on; map.borders.set_pressed_no_signal(on))
	chart.show_districts = lines.button_pressed
	ed._button(bar,"复位视图",chart.reset,94,16)
	canvas = Control.new()
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	right.add_child(canvas)
	_borrow(panel.preview,canvas)
	panel.preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_borrow(map.dropdown,ed)
	caption = ed._label(right,"",16,UI.DIM)
	caption.clip_text = true
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ed.summary = ed._scroll(right)
	review = ed.summary.get_parent()
	inspection = preload("generation_inspection.gd").new()
	inspection.build(self,left,right,top)
	panel.preview.inspected.connect(_hover)
	map.search.item_rect_changed.connect(_position_search)
	_position_search()


func _position_search():
	var map = panel.tile_editor
	map.dropdown.global_position = map.search.global_position+Vector2(0,map.search.size.y+5)


func _borrow(control,parent):
	borrowed.append([control,control.get_parent(),control.get_index()])
	control.reparent(parent,false)


func release():
	if inspection.fullscreen: inspection.toggle_full()
	inspection.view = null
	inspection = null
	var map = panel.tile_editor
	map._close_search()
	map.search.item_rect_changed.disconnect(_position_search)
	panel.preview.inspected.disconnect(_hover)
	borrowed.reverse()
	for item in borrowed:
		item[0].reparent(item[1],false)
		item[1].move_child(item[0],item[2])
	borrowed.clear()
	map.dropdown.position = old_dropdown
	panel.preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.preview.offset_left = old_offset
	panel.preview.chart.show_districts = old_borders
	panel.preview.chart.hovered_district = 0
	map.choose("")
	panel._update_identity()


func _hover(t):
	if not canvas.visible or not panel.map_ready or not editor.has_preview(): return
	var world = panel.sample
	panel.preview.chart.hovered_district = world.index.get(t,0)
	if not t:
		caption.text = "点击上方步骤调整配置，保存时保留定稿和制作方案。" if editor.work_page else "点击上方步骤调整配置，确认地图后应用并返回总览。"
		return
	var cell = world.cells[t]
	caption.text = "%s    %s    %.3f %s    ·    %d 个邻区" % [world.place_name(t),cell.group_name,cell.world_area,cell.area_unit,cell.near.size()]
	if cell.has("zone_name"): caption.text = cell.zone_name+"    ·    "+caption.text


func refresh(current,busy):
	var ready = current and not busy and panel.map_ready
	var failed = current and not busy and not ready
	title.text = "地图预览" if ready else ("正在生成地图…" if busy else "生成清单")
	canvas.visible = ready
	caption.visible = ready
	bar.visible = ready
	tools.get_parent().visible = ready
	overview.get_parent().visible = not ready
	review.visible = not ready
	var action = "带回地图" if editor.work_page and editor.work_page.choose_action.is_valid() else "保存到地图库"
	editor.next.text = (action if editor.work_page else "应用并返回   →") if ready else ("生成中…" if busy else ("重新生成   →" if editor.has_preview() else "生成地图   →"))
	editor.next.disabled = busy or (not ready and editor.quick.disabled)
	editor.quick.visible = ready
	editor.quick.text = "换种子生成"
	editor._clear(areas)
	editor._clear(overview)
	if ready:
		note.text = "共 %d 块    ·    %d 对相邻    ·    可定都 %d 块" % [panel.sample.cells.size(),panel.sample.partition_space.edges,panel.preview.sim.capacity]
		if editor.allocation and editor.draft.layout.zones.size()>1:
			UI.rule(areas)
			editor._label(areas,"独立画布" if editor.draft.layout.separate else "共用画布",17,UI.MINT)
			for i in editor.draft.layout.zones.size():
				var row = editor.host._box(areas)
				var label = editor._label(row,editor.draft.layout.zones[i].name,16)
				label.clip_text = true
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var area = editor.allocation.areas[i]*float(editor.draft.area)/editor.Plan.Geo.SIZE
				editor._label(row,"%d 块    %s %s" % [editor.allocation.totals[i],String.num(area,3),editor.draft.unit],16,UI.DIM)
		_hover("")
		_position_search()
	else:
		panel.tile_editor._close_search()
		note.text = "种子影响随机数量、地块大小和边界。点击右下角「生成地图」查看结果。"
		UI.rule(overview)
		editor._label(overview,"初始排列",17,UI.MINT)
		editor._label(overview,editor.Plan.ORDER[editor.draft.order],17)
		editor._label(overview,"首次切分",17,UI.MINT)
		editor._label(overview,["自动","先沿横轴","先沿纵轴"][editor.draft.axis],17)
		var active = editor.draft.get("distribution",[]).filter(func(r):return r.enabled)
		editor._label(overview,"分布规律 · %d 条启用" % active.size(),17,UI.MINT)
		for r in active:
			var line = editor._label(overview,("强制 · " if r.hard else "偏好 · ")+r.name,16)
			line.clip_text = true
			line.tooltip_text = r.name+" · "+r.mode
		if busy: note.text = "正在按分组面积划分空间，请稍候。"
		elif failed:
			editor.message.text = panel.hint.text if panel.hint.text else panel.map_label.text
			editor.message.add_theme_color_override("font_color",Color("efbd7d"))
		elif editor.has_preview(): note.text = "配置已修改，请重新生成地图。"
	inspection.refresh(ready,failed)
