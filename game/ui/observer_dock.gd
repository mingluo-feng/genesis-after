extends Panel
## 两个工具共用右侧宽度，地图与时间轴占据余下的可操作区域。
const UI = preload("res://game/ui/observer_style.gd")
const History = preload("res://game/history/ui/history_sidebar.gd")
const RAIL = 88
var hud
var host
var mode = ""
var requested_width = 0.0
var heading
var badge
var nation
var date
var expand
var collapse
var handle
var reader = History.new()
var drag_offset = 0.0


func build(view):
	hud = view
	host = hud.host
	hide()
	set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	add_theme_stylebox_override("panel",UI.surface(Color("041e2a"),0,0,Color.TRANSPARENT))
	var edge = UI.rule(self)
	edge.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	var divider = UI.rule(self)
	divider.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	divider.offset_left = -RAIL
	divider.offset_right = -RAIL+1
	var col = host._box(self,true,false,14)
	col.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	col.offset_left = 24
	col.offset_right = -RAIL-22
	col.offset_top = 18
	col.offset_bottom = -18
	var top = host._box(col,false,false,7)
	collapse = UI.action(top,"",close,36,21,"collapse")
	collapse.tooltip_text = "收起侧栏　Esc"
	heading = host._label(top,"",28,"text",true)
	heading.add_theme_font_override("font",host.menu.serif)
	expand = UI.action(top,"详情",_details,86,18,"expand")
	expand.tooltip_text = "展开目录、正文和本篇史料"
	var row = host._box(col,false,false,12)
	badge = UI.seal(row,42)
	nation = host._label(row,"",21,"text",true)
	date = host._label(row,"",17)
	UI.rule(col)
	col.add_child(reader)
	reader.build(host)
	host.sectors = preload("res://game/ui/industry_panel.gd").new()
	col.add_child(host.sectors)
	host.sectors.build(host)
	handle = Control.new()
	add_child(handle)
	handle.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	handle.offset_left = -6
	handle.offset_right = 7
	handle.mouse_default_cursor_shape = CURSOR_HSIZE
	handle.tooltip_text = "拖动调整侧栏宽度"
	handle.draw.connect(_draw_handle)
	handle.resized.connect(handle.queue_redraw)
	handle.gui_input.connect(_drag)
	hud.resized.connect(_layout)


func _draw_handle():
	var point = handle.size/2
	handle.draw_style_box(UI.surface(Color("153744"),0,5),Rect2(point-Vector2(6,23),Vector2(12,46)))
	for dy in [-7,0,7]:
		handle.draw_circle(point+Vector2(0,dy),1.6,UI.DIM)


func _drag(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		drag_offset = get_global_mouse_position().x-global_position.x
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		requested_width = hud.size.x-get_global_mouse_position().x+drag_offset
		_layout()


func _layout():
	var width = clampf(requested_width if requested_width else hud.size.x*.325,480,minf(810,hud.size.x-930))
	offset_left = -roundf(width)
	hud.canvas.offset_right = offset_left if mode else (-host.console_panel.WIDTH if host.console_panel.visible else 0)


func _highlight(button,active):
	var tint = UI.MINT if active else UI.WHITE
	button.add_theme_color_override("icon_normal_color",tint)
	button.add_theme_color_override("font_color",tint)
	var mark = UI.surface(Color.TRANSPARENT,3,0,Color.TRANSPARENT)
	mark.border_color = UI.MINT
	mark.border_width_left = 3 if active else 0
	button.add_theme_stylebox_override("normal",mark)


func toggle(key):
	if mode == key:
		close()
	else:
		open(key)


func open(key):
	hud.close()
	host.timer.stop()
	mode = key
	heading.text = "史书" if mode == "book" else "产业"
	reader.visible = mode == "book"
	expand.visible = reader.visible
	host.sectors.visible = not reader.visible
	_highlight(host.book_button,reader.visible)
	_highlight(hud.industry_button,host.sectors.visible)
	_layout()
	show()
	host._refresh()


func close():
	if not mode:
		return
	mode = ""
	hide()
	_highlight(host.book_button,false)
	_highlight(hud.industry_button,false)
	_layout()
	get_viewport().gui_release_focus()


func refresh():
	if not mode:
		return
	nation.text = host.frame.nations[host.focus].name
	badge.texture = host.map.seals[host.focus]
	date.text = host.calendar.date(host.frame.round)
	if mode == "industry":
		host.sectors.refresh()
	else:
		host._ensure_book()
		reader.refresh()


func _details():
	hud.close()
	host.timer.stop()
	host._refresh()
	reader.details()

