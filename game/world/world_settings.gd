extends ColorRect
## 这里只配置下一局。预览与正式开局各自创建世界，已开局的世界不共享草稿。
const Simulation = preload("res://simulation/core/simulation.gd")
const Compatibility = preload("res://game/world/opening_compatibility.gd")
var resource_mode
var resource_links = {}
var resource_allocation = {}
var link_button
var link_editor = preload("res://game/editors/species/resource_link_editor.gd").new()
var fit_button
var fit_dialog = AcceptDialog.new()
var fit_text = RichTextLabel.new()
var compatibility = {}
const SPEEDS = preload("res://game/world/workshop_library.gd").SPEEDS
var menu
var host
var maps
var defaults
var applied
var preview = preload("res://game/ui/atlas.gd").new()
var preset
var key_field
var sample_key
var opening_variant = ""
var spacing
var stock = {}
var speed
var pause_year
var countries
const UI = preload("res://game/ui/observer_style.gd")
const Choice = preload("res://game/world/country_choice.gd")
var seats = {}
var site_buttons = {}
var capitals = {}
var capital_map = []
var placing = ""
var site_bar
var site_note
var auto_site
var auto_all
var player = ""
var manual = false
var portrait = preload("res://game/world/country_portrait.gd").new()
var show_map = false
var view_country
var observe
var seat_label
var reset
var tabs = []
var pages = []
var checks = {}
var candidates = {}
var bundled = {}
var world_species = {}
var world_tiles = {}
var wonder_pack = {}
var tiles_button
const Catalog = preload("res://game/editors/species/species_catalog.gd")
var attribute_button
var attribute_dialog = AcceptDialog.new()
var native_attributes = true
var native_button
var attribute_list = RichTextLabel.new()
const WorldTiles = preload("res://game/world/world_tiles.gd")
var species_button
var scoped_roster = false
var transfer = preload("res://game/world/world_transfer.gd").new()
var profile = preload("res://game/world/world_profile.gd").new()
var origins = {}
var origin_map = []
var entity_warning = preload("res://game/editors/countries/entity_warning.gd").new()
const Packs = Simulation.Packs
const WorldSpecies = preload("res://game/world/world_species.gd")
var count_label
var map_label
var summary
var map_tip
var preview_shade
var map_heading
var map_frame
var map_stats
var footer_rule
var roster_seals
var roster_count
var hint
var watch
signal map_readiness_changed
# 只随编辑草稿传递，区分尚未请求生成和正在计算的地图。
var map_pending = false
var map_ready = false:
	set(value):
		if map_ready == value: return
		map_ready = value
		if save_base: save_base.disabled = not value
		map_readiness_changed.emit()
var updating = false
var region_count
var sea
var hills
var layers = preload("res://map/layers.gd").new()
var view_before_edit = {}
var save_base
var appearance_controls
var map_actions
var geography_controls
var naming_button
var entity_pack = {}
var entity_editor = preload("res://game/editors/tiles/entities/editor.gd").new()
var habitat_pack = {}
var habitat_editor = preload("res://game/editors/tiles/habitat/editor.gd").new()
var fixed_map = {}
var real_editor = preload("res://game/editors/map/real_view_editor.gd").new()
var real_button
var real_view = {}
var genesis_pack = {}
var law_pack = {}
var law_editor
var production = Simulation.Production.defaults()
var basis_editor = preload("res://game/world/basis_editor.gd").new()
var basis_pack = Simulation.WorldBasis.defaults()
var production_editor = preload("res://game/world/production_editor.gd").new()
var auto_policy = {}
var auto_editor = preload("res://game/world/automatic_editor.gd").new()
var civil_pack = {}
var civil_editor
var evolution_pack = {} # 仅保留旧世界封存的挂载。
var presets = preload("res://game/world/world_presets.gd").new()
var tile_editor = preload("res://game/world/workshop_map.gd").new()
var pending_tile_group = null
var tile_law_cancel = Callable()
var entry = ""
var world_id = ""
var openings = preload("res://game/world/opening_setup.gd").new()
var restore_button
var collection = {}
var desk = preload("res://game/world/world_desk.gd").new()
var relief_button
var back_button
var section = 0
var before_edit = {}
var before_regeneration = {}
var undo_map
var rail
var heading
var save_blocked = true
var save_map_button
var trial_button
var surface_labels = []
var settle_button
var roster_button
var sample_edits = {}
var running_edits = {}
var base_sample
var relief = {}
var relief_editor = preload("res://game/world/relief_editor.gd").new()
var partition_editor = preload("res://game/world/partition_editor.gd").new()
var group_editor = preload("res://game/world/group_editor.gd").new()
var active_counts = {}
var active_recipe = null
var naming_fields = {}
var generation_error = ""
var sample = null
var sample_spec = []
var generating = Thread.new()
var running_spec = []
var debounce = Timer.new()


# 外部旧世界包可记录 8× 或 16×，导入后沿用当前的播放上限。
static func playback_speed(value):
	return clampi(int(value),SPEEDS.front(),SPEEDS.back())


func build(parent):
	menu = parent
	host = menu.host
	maps = host.sim.cfg.world_maps
	add_child(entity_warning)
	add_child(leave_library)
	host.ObserverStyle.dialog(leave_library,18)
	leave_library.title = "返回世界库"
	leave_library.dialog_text = "当前世界有未保存的修改。"
	leave_library.ok_button_text = "保存"
	leave_library.cancel_button_text = "继续编辑"
	leave_library.add_button("放弃修改",true,"discard")
	leave_library.custom_action.connect(func(_action):
		leave_library.hide()
		_close_settings())
	leave_library.confirmed.connect(func():
		if entry=="create": presets.ask.call_deferred("world")
		else: presets.update_world())
	add_child(debounce)
	debounce.one_shot = true
	debounce.wait_time = 0.18
	debounce.timeout.connect(_refresh)
	stock = host.sim.rules.STARTING_STOCK.duplicate()
	defaults = {"basis":Simulation.WorldBasis.defaults(),"production":Simulation.Production.defaults(),"resource_mode":"zero","variant":"ruling","key":maps.regional.presets.keys().front(),
		"regions":int(maps.regional.default_count),"sea":int(maps.regional.sea),"hills":int(maps.regional.hills),
		"entities":Simulation.EntityCatalog.defaults(),"habitat":Simulation.Habitat.defaults(),
		"mask":true,"strength":55.0,
		"spacing":host.sim.cfg.start_spacing,"stock":host.sim.rules.STARTING_STOCK.duplicate(),
		"roster":[],"speed":1,"pause":0,"player":"","manual":false}
	applied = defaults.duplicate(true)
	hide()
	color = Color("081821")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_preview()
	var column = host._box(self,true,false,0)
	column.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	column.offset_left = 48
	column.offset_right = preview.offset_left
	column.offset_top = 42
	column.offset_bottom = -122
	var header = host._box(column,false,false,17)
	var back = menu.plain_button(header,"",cancel)
	back_button = back
	menu.set_icon(back,"back",36)
	back.tooltip_text = "返回主页  ·  Esc"
	heading = menu._text(header,"创建世界",42,menu.WHITE)
	heading.add_theme_font_override("font",menu.serif)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_space(column,16)
	rail = host._box(column,false,false,0)
	for i in 3:
		var b = menu.plain_button(rail,["总览","国家","开局选项"][i],_tab.bind(i),22)
		b.custom_minimum_size = Vector2(68,60)
		tabs.append(b)
		if i < 2:
			rail.add_spacer(false)
	_line(column)
	_space(column,18)
	presets.build(self)
	openings.build(self)
	# 国家页只滚动名单，其他页的长内容在标题和底栏之间滚动。
	_build_overview(_page(column))
	_build_roster(_page(column,false))
	_build_more(_page(column))
	_build_land(_page(column))
	_build_module_editors()
	_build_identity()
	_build_footer()
	openings.build_report()
	resized.connect(_layout_preview)
	desk.build(self,column)
	trial_button = desk.buttons["试跑三年"]
	transfer.export_button = desk.buttons["导出世界包"]
	tiles_button = desk.buttons["基础地块"]
	attribute_button = desk.buttons["世界属性"]
	species_button = desk.buttons["种族"]
	_tab(0)


func _page(column,scrollable=true):
	var page = _scroll(column) if scrollable else host._box(column,true,true,0)
	pages.append(page)
	return host._box(page,true,true,0) if scrollable else page


func _scroll(parent):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	parent.add_child(scroll)
	UI.scroll(scroll.get_v_scroll_bar())
	return scroll


func _space(parent,height):
	var gap = Control.new()
	gap.custom_minimum_size.y = height
	parent.add_child(gap)


func _line(parent):
	var line = ColorRect.new()
	line.color = Color("b5d4db45")
	line.custom_minimum_size.y = 1
	parent.add_child(line)


func _section_label(parent,title):
	var row = host._box(parent,false,false,12)
	row.custom_minimum_size.y = 38
	menu._text(row,title,16,menu.MINT).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var divider = ColorRect.new()
	divider.size_flags_horizontal = SIZE_EXPAND_FILL
	divider.size_flags_vertical = SIZE_SHRINK_CENTER
	divider.color = Color("87cbc038")
	divider.custom_minimum_size.y = 1
	row.add_child(divider)


func _tab(index):
	if entry in ["create","edit"] and index==1 and not openings.original:
		openings.picker.open("opening",true)
		return
	if index<0 or index>=pages.size() or (entry=="play" and index>=3): return
	if index != 1: placing = ""
	section = index
	rail.visible = index<3 and entry!="export"
	menu.select_tab(tabs,pages,index)
	pages[3].visible = index==3
	var title = {"play":"开始演化","edit":"编辑世界","export":"导出世界"}.get(entry,"创造世界")
	heading.text = "地图编辑器" if index==3 else title
	heading.tooltip_text = ""
	watch.text = "进入世界"
	if entry in ["create","edit"]: watch.text = "保存世界"
	if entry=="export": watch.text = "导出世界包"
	if index>=3: watch.text = "应用并返回"
	watch.tooltip_text = "返回总览，保留修改" if index>=3 and before_edit else watch.text
	var base = entry=="base" and index==3
	if base: heading.text = "母图编辑器"
	appearance_controls.visible = not base
	tile_editor.set_active(index==3 and not base)
	geography_controls.visible = not tile_editor.recipe.has("groups")
	real_button.visible = entry in ["create","edit"]
	tile_editor.visible = not base
	map_actions.visible = not base
	relief_button.visible = base
	save_base.visible = base and not group_editor.base.context.is_empty()
	if base:
		watch.text = "保存母图"
		watch.tooltip_text = "仅保存母图空间"
	if save_base.visible:
		heading.text = "母图"
		back_button.tooltip_text = "返回地块配置，保留原分组"
		watch.text = "采用底图"
	var creating = entry in ["create","edit"]
	if creating:
		rail.hide()
		pages[0].hide()
		if index==1: heading.text = "开局方案"
		if index==2: heading.text = "资源关联与分配"
		if index in [1,2]: watch.text = "返回总览"
		if index: heading.tooltip_text = profile.data.get("name","未命名世界")+" · "+heading.text
		back_button.tooltip_text = "返回世界总览" if index else "退出世界创作"
	desk.display(creating and index==0)
	if openings.original:
		heading.text = "开局方案"
		watch.text = "保存方案"
		back_button.tooltip_text = "取消编辑，返回世界总览"
	_layout_preview()
	_style_start()
	watch.tooltip_text = watch.text
	_update_action()
	if checks: presets.sync()
	_update_identity()


func _update_action():
	if map_pending and entry!="export" and section in [0,3]:
		watch.text = "配置地图" if section==0 else "生成地图"
		watch.tooltip_text = watch.text
		watch.disabled = false
	elif section>=3: watch.disabled = not map_ready and not map_pending
	elif entry in ["create","edit"] and section: watch.disabled = false
	elif entry in ["create","edit"]: watch.disabled = save_blocked
	elif entry=="export": watch.disabled = transfer.export_button.disabled
	else: watch.disabled = trial_button.disabled


func _build_preview():
	preview.chart.setup_preview = true
	add_child(preview)
	preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	preview.offset_left = 408
	preview.inspected.connect(_describe)
	# 海面延伸到视口边缘，左侧暗部与控件栏连成一片。
	var shade = ColorRect.new()
	preview_shade = shade
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shader = Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec2 viewport;
uniform float sidebar;
void fragment() {
	float left = 1.0-smoothstep(sidebar,sidebar+66.,UV.x*viewport.x);
	float bottom = 1.0-smoothstep(88.,145.,(1.-UV.y)*viewport.y);
	COLOR = vec4(.0314,.094,.129,max(left,.94*bottom));
}"""
	shade.material = ShaderMaterial.new()
	shade.material.shader = shader
	shade.material.set_shader_parameter("sidebar",preview.offset_left)
	shade.resized.connect(func(): shade.material.set_shader_parameter("viewport",shade.size))
	shade.material.set_shader_parameter("viewport",shade.size)
	map_frame = Control.new()
	map_frame.mouse_filter = MOUSE_FILTER_IGNORE
	preview.add_child(map_frame)
	map_frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	map_frame.draw.connect(_draw_map_frame)
	map_frame.resized.connect(map_frame.queue_redraw)
	map_heading = host._box(self,false,false,26)
	map_heading.mouse_filter = MOUSE_FILTER_IGNORE
	map_heading.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	map_heading.offset_top = 34
	map_heading.offset_bottom = 94
	profile.build(self,map_heading)
	profile.button.size_flags_horizontal = SIZE_EXPAND_FILL
	profile.button.add_theme_font_override("font",menu.serif)
	profile.button.add_theme_font_size_override("font_size",34)
	profile.button.add_theme_color_override("font_color",Color(menu.PAPER))
	menu.set_icon(profile.button,"atlas",30)
	profile.button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	profile.button.add_theme_constant_override("h_separation",14)
	profile.button.add_theme_color_override("icon_normal_color",UI.MARGIN_NOTE)
	map_stats = menu._text(map_heading,"",17,UI.DIM)
	map_stats.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_stats.custom_minimum_size.x = 270
	map_stats.mouse_filter = MOUSE_FILTER_PASS
	map_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	map_stats.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var divider = UI.rule(map_heading)
	divider.custom_minimum_size.y = 22
	divider.size_flags_vertical = SIZE_SHRINK_CENTER
	var edit = menu.plain_button(map_heading,"世界资料",profile.edit,17,menu.MINT)
	menu.set_icon(edit,"pencil",18)
	edit.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	edit.add_theme_constant_override("h_separation",7)
	edit.add_theme_color_override("icon_normal_color",menu.MINT)
	reset = menu.plain_button(self,"复位视图",preview.reset,16)
	reset.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	reset.offset_left = -163
	reset.offset_right = -52
	reset.offset_top = 38
	reset.offset_bottom = 80
	reset.hide()
	preview.magnification.connect(func(ratio):
		reset.visible = preview.visible and ratio > 1.001
		_align_map_heading()
		if view_country and view_country.visible and show_map:
			view_country.offset_right = -175 if reset.visible else -60
			view_country.offset_left = view_country.offset_right-170)


func _opening():
	return section < 3 and entry not in ["create","edit","base"]


func _align_map_heading():
	map_heading.offset_left = 456 if entry=="play" else preview.position.x
	map_heading.offset_right = -188 if reset.visible else -48


func _layout_preview():
	if not map_tip or preview.get_parent()!=self: return
	var opening = _opening()
	preview_shade.visible = not opening
	map_frame.visible = opening
	footer_rule.visible = opening
	map_tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if opening else VERTICAL_ALIGNMENT_TOP
	preview.chart.framed_preview = opening
	if opening:
		# 按底图比例留出独立的图题、图注和操作栏。缩放时只在图框内裁切。
		var area = Rect2(456,116,size.x-504,size.y-278)
		if entry=="play" and section in [1,2]: area.size.y -= 144
		var span = preview.Chart.SPAN
		var extent = span*minf(area.size.x/span.x,area.size.y/span.y)
		preview.set_anchors_preset(PRESET_TOP_LEFT)
		preview.position = (area.get_center()-extent/2).round()
		preview.size = extent.round()
		_align_map_heading()
		map_tip.set_anchors_preset(PRESET_TOP_LEFT)
		map_tip.position = preview.position+Vector2(0,preview.size.y+6)
		map_tip.size = Vector2(preview.size.x,40)
	else:
		preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		preview.offset_left = 408
		map_tip.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
		map_tip.offset_left = -70
		map_tip.offset_right = 370
		map_tip.offset_top = -143
		map_tip.offset_bottom = -103


func _draw_map_frame():
	var bounds = Rect2(Vector2.ZERO,map_frame.size).grow(3)
	map_frame.draw_rect(bounds,Color("bda77988"),false,1)
	for side in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		var corner = bounds.position+side*bounds.size
		var inward = Vector2.ONE-2*side
		map_frame.draw_line(corner,corner+inward*Vector2(22,0),UI.MARGIN_NOTE,2)
		map_frame.draw_line(corner,corner+inward*Vector2(0,22),UI.MARGIN_NOTE,2)


func _build_footer():
	footer_rule = UI.rule(self)
	footer_rule.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	footer_rule.offset_left = 48
	footer_rule.offset_right = -48
	footer_rule.offset_top = -111
	footer_rule.offset_bottom = -110
	var foot = host._box(self,false,false,18)
	foot.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	foot.offset_left = 48
	foot.offset_top = -97
	foot.offset_right = -48
	foot.offset_bottom = -32
	var details = host._box(foot,true,false,3)
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	map_label = menu._text(details,"",20,"bdd0d3")
	map_label.custom_minimum_size.x = 311
	seat_label = menu._text(details,"",17,menu.MINT)
	seat_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	seat_label.mouse_filter = MOUSE_FILTER_PASS
	openings.clock_label = menu._text(details,"",16,UI.DIM)
	hint = host._label(foot,"",17,"text",true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 54
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	watch = menu.plain_button(foot,"进入世界",_start,31,menu.MINT)
	watch.add_theme_font_override("font",menu.serif)
	menu.set_icon(watch,"forward",39)
	watch.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	watch.add_theme_constant_override("h_separation",22)
	watch.add_theme_color_override("icon_normal_color",menu.MINT)
	watch.add_theme_color_override("font_hover_color",Color.WHITE)
	watch.tooltip_text = "进入世界后停在起始年"
	map_tip = menu._text(self,"",17,menu.WHITE)
	map_tip.mouse_filter = MOUSE_FILTER_IGNORE
	map_tip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_tip.add_theme_color_override("font_outline_color",Color("081821"))
	map_tip.add_theme_constant_override("outline_size",5)


func _style_start():
	var primary = entry=="play" and section<3
	watch.get_parent().offset_bottom = -23 if primary else -32
	watch.get_parent().offset_top = -88 if primary else -97
	watch.custom_minimum_size.x = 235 if primary else 40
	watch.add_theme_font_size_override("font_size",28 if primary else 31)
	watch.add_theme_constant_override("icon_max_width",30 if primary else 39)
	for state in ["normal","hover","focus","pressed","disabled"]:
		var fill = menu.MINT
		if state in ["hover","focus"]: fill = Color("baf9e7")
		if state=="pressed": fill = Color("66c5af")
		if state=="disabled": fill = Color("263e45")
		var ink = UI.DIM if state=="disabled" else Color("08282c")
		if not primary:
			ink = menu.MINT if state=="normal" else menu.WHITE
			if state=="disabled": ink = Color(menu.WHITE,.45)
		var suffix = "_color" if state=="normal" else "_"+state+"_color"
		watch.add_theme_color_override("font"+suffix,ink)
		watch.add_theme_color_override("icon_"+state+"_color",ink)
		var style = UI.surface(fill,6,6,Color.TRANSPARENT) if primary else StyleBoxEmpty.new()
		if primary:
			style.content_margin_left = 24
			style.content_margin_right = 24
		watch.add_theme_stylebox_override(state,style)


func _row(parent,title,height=65):
	var row = host._box(parent,false,false,12)
	row.custom_minimum_size.y = height
	menu._text(row,title,19,menu.WHITE).custom_minimum_size.x = 107
	_line(parent)
	return row


func _select(parent,title,items,height=65):
	var row = _row(parent,title,height)
	var choice = OptionButton.new()
	for item in items:
		choice.add_item(item)
	var prev = menu.plain_button(row,"",_cycle.bind(choice,-1))
	menu.set_icon(prev,"back_chevron",19)
	row.add_child(choice)
	choice.size_flags_horizontal = SIZE_EXPAND_FILL
	choice.alignment = HORIZONTAL_ALIGNMENT_CENTER
	choice.add_theme_icon_override("arrow",ImageTexture.new())
	choice.add_theme_font_size_override("font_size",19)
	for state in ["normal","hover","pressed","focus"]:
		choice.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var next = menu.plain_button(row,"",_cycle.bind(choice,1))
	menu.set_icon(next,"chevron",19)
	return choice


func _cycle(choice,delta):
	var index = posmod(choice.selected+delta,choice.item_count)
	choice.select(index)
	choice.item_selected.emit(index)


func _number(parent,title,low,high,height=48):
	var row = _row(parent,title,height)
	var spin = SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.update_on_text_changed = true
	spin.size_flags_horizontal = SIZE_EXPAND_FILL
	spin.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin.get_line_edit().add_theme_font_size_override("font_size",19)
	spin.get_line_edit().add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	spin.add_theme_constant_override("buttons_width",0)
	# 加减由两侧按钮负责，包括到达上限、下限时的禁用图标。
	for icon in ThemeDB.get_default_theme().get_icon_list("SpinBox"):
		spin.add_theme_icon_override(icon,ImageTexture.new())
	menu.set_icon(menu.plain_button(row,"",func(): spin.value -= 1),"minus",18)
	row.add_child(spin)
	menu.set_icon(menu.plain_button(row,"",func(): spin.value += 1),"plus",18)
	return spin


func _build_overview(col):
	openings.build_overview(col)
	var roster = host._box(UI.sheet(col,16,Color("102d37")),true,false,10)
	var roster_row = host._box(roster,false,false,8)
	menu._text(roster_row,"参演国家",21,menu.WHITE)
	roster_count = menu._text(roster_row,"",18,UI.DIM)
	roster_count.size_flags_horizontal = SIZE_EXPAND_FILL
	roster_count.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	roster_count.mouse_filter = MOUSE_FILTER_PASS
	roster_button = menu.plain_button(roster_row,"查看",_tab.bind(1),17,menu.MINT)
	roster_button.tooltip_text = "挑选参演国家，指定本国和出发地"
	menu.set_icon(roster_button,"chevron",16)
	roster_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	roster_button.add_theme_color_override("icon_normal_color",menu.MINT)
	var lineup = host._box(roster,false,false,10)
	lineup.custom_minimum_size.y = 44
	roster_seals = host._box(lineup,false,true,7)
	settle_button = menu.plain_button(lineup,"",_select_settled,18,menu.MINT)
	settle_button.tooltip_text = "选入本世界所有需要定都的国家。可在国家页调整名单和位置。"
	settle_button.custom_minimum_size = Vector2(104,44)
	UI.button(settle_button,true)
	settle_button.add_theme_stylebox_override("normal",UI.surface(Color("17433f"),6,6,Color("70cbac99")))
	openings.build_summary(col)
	transfer.build(self)
	add_child(attribute_dialog)
	UI.dialog(attribute_dialog,21)
	attribute_dialog.title = "世界属性与种族引用"
	attribute_dialog.ok_button_text = "返回"
	attribute_dialog.add_button("编辑基础地块",true,"tiles")
	native_button = attribute_dialog.add_button("加入原生地表属性",true,"native")
	attribute_dialog.custom_action.connect(func(action):
		if action=="native":
			native_attributes = true
			_refresh()
			_show_attributes()
			return
		attribute_dialog.hide()
		menu.edit_tile())
	attribute_dialog.add_child(attribute_list)
	attribute_list.custom_minimum_size = Vector2(610,470)
	attribute_list.add_theme_font_size_override("normal_font_size",18)
	attribute_list.add_theme_constant_override("line_separation",5)
	attribute_list.selection_enabled = true


func _show_lineup(ids):
	if entry in ["create","edit","base"]: return
	roster_count.text = "%d / %d" % [ids.size(),candidates.size()]
	for node in roster_seals.get_children():
		roster_seals.remove_child(node)
		node.queue_free()
	var suggested = settle_button.visible
	if suggested: ids = candidates.keys().filter(func(id): return Packs.needs_capital(candidates[id]))
	if not ids:
		menu._text(roster_seals,"尚未选择国家",17,UI.DIM)
		return
	var limit = 5 if suggested else 7
	if ids.size()>limit: limit -= 1
	for cid in ids.slice(0,limit):
		var seal = UI.seal(roster_seals,33 if suggested else 38)
		seal.modulate.a = .75 if suggested else 1.0
		seal.size_flags_vertical = SIZE_SHRINK_CENTER
		seal.texture = seats[cid].crest
		seal.mouse_filter = MOUSE_FILTER_PASS
		seal.tooltip_text = ("可选入 · " if suggested else "已参演 · ")+candidates[cid].name
	if ids.size()>limit: menu._text(roster_seals,"+%d" % (ids.size()-limit),16,UI.DIM)


func surface_choices(parent):
	var row = host._box(parent,false,false,12)
	var label = menu._text(row,"试算地表",17,UI.DIM)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	surface_labels.append(label)
	for title in ["林草演替","内陆洼地"]:
		var button = menu.plain_button(row,title,_preview_surface.bind(title=="内陆洼地"),17,menu.MINT)
		button.tooltip_text = "在当前地图上试算。应用地块法则后才会修改草稿。"
	var update = func(): row.visible = map_ready
	map_readiness_changed.connect(update)
	update.call()


func _preview_surface(basin):
	if not map_ready or not sample or generating.is_started(): return
	_ensure_law_editor()
	law_editor.open_trial(sample,basin,tile_editor.bind_fields.bind(sample,tile_editor.all_fields()))


func _apply_wonders(data):
	wonder_pack = data.duplicate(true) if data.definitions else {}
	refresh_tile_count()
	_refresh()


func refresh_tile_count():
	tiles_button.text = "基础地块　%d" % world_tiles.size()
	tiles_button.tooltip_text = "世界地块 %d 种　实体基底 %d 种　开局实例 %d 个" % [
		world_tiles.size(),wonder_pack.get("definitions",{}).size(),wonder_pack.get("seeds",{}).size()]


func _attribute_summary(plan):
	var catalog = Catalog.new(plan)
	attribute_button.text = "世界属性　%d 项" % (catalog.entries.size()+genesis_pack.get("defs",{}).size())
	if catalog.issues:
		attribute_button.text += "　·　%d 处待修" % catalog.issues.size()
	attribute_button.tooltip_text = "\n".join(catalog.issues) if catalog.issues else catalog.source_summary()
	return catalog


func _show_attributes():
	var catalog = _attribute_summary(_draft())
	native_button.visible = not native_attributes and not law_pack
	var note = "地区业务读数可在适配检查中查看。"
	var definitions = []
	for id in genesis_pack.get("defs",{}):
		var d = genesis_pack.defs[id]
		var value = JSON.stringify(d.base) if d.base!=null else "无"
		definitions.append(d.name+" · "+id.left(8)+"　空基准 "+value)
	if definitions: note = "演化属性（按 UUID 区分）\n"+"\n".join(definitions)+"\n\n"+note
	if not catalog.entries and not definitions:
		note = "可以添加带属性的基础地块，或在地图和地块法则中定义属性。"
	if native_button.visible:
		note += "\n「加入原生地表属性」可收录降雨、地力等环境读数和统计指标。"
	attribute_list.text = catalog.source_summary()+"\n"+note+"\n\n"+catalog.report()
	attribute_list.scroll_to_line(0)
	attribute_dialog.popup_centered()


func _build_resources(col):
	resource_mode = _select(col,"缺失资源",Compatibility.MODES.values(),46)
	resource_mode.item_selected.connect(_refresh)
	resource_mode.tooltip_text = "只处理全图未声明的资源。补给只写入本局出生地，保留已有的零值。"
	var fit_row = host._box(col,false,false,10)
	link_button = menu.plain_button(fit_row,"属性关联",_edit_links,18,menu.MINT)
	fit_row.add_spacer(false)
	fit_button = menu.plain_button(fit_row,"查看适配结果",_show_fit,18,menu.MINT)
	add_child(link_editor)
	link_editor.applied.connect(func(links,allocation):
		resource_allocation = allocation
		resource_links = links
		_refresh())
	add_child(fit_dialog)
	host.ObserverStyle.dialog(fit_dialog,22)
	fit_dialog.title = "开局适配 · 种族与资源"
	fit_dialog.ok_button_text = "返回"
	fit_dialog.add_child(fit_text)
	fit_text.custom_minimum_size = Vector2(600,360)
	fit_text.add_theme_font_size_override("normal_font_size",18)
	fit_text.add_theme_color_override("default_color",host.ObserverStyle.TEXT)
	fit_text.add_theme_constant_override("line_separation",6)


func _edit_links():
	if not link_button.disabled: link_editor.edit(compatibility,resource_links,resource_allocation)


func _show_fit():
	var world = prepare_world(frozen_draft())
	if not world: return
	fit_text.text = Compatibility.describe(world,compatibility,tile_editor.all_fields())
	fit_text.scroll_to_line(0)
	fit_dialog.popup_centered()


func open_generation():
	group_editor.open()


func _open_section(index):
	if entry=="play" or index!=3: return
	before_edit = frozen_draft()
	view_before_edit = layers.snapshot()
	_tab(index)


func _edit_roster(species_only):
	if entry not in ["edit","create"] or openings.original: return
	var draft = frozen_draft()
	var page = section
	hide()
	var done = func():
		open(entry,draft,true)
		_tab(page)
	if not draft.has("bundled"): draft.bundled = candidates.duplicate(true)
	menu._edit(species_only,done,draft)


func _build_land(col):
	var land_controls = host._box(col,true,false,0)
	_section_label(land_controls,"地形生成")
	preset = presets.map_picker(land_controls,"地图预设")
	relief_button = menu.plain_button(land_controls,"编辑海陆与山川",func(): relief_editor.open(),18,menu.MINT)
	var row = _row(land_controls,"世界种子",53)
	key_field = LineEdit.new()
	key_field.placeholder_text = "留空随机"
	key_field.max_length = 64
	key_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_field.size_flags_horizontal = SIZE_EXPAND_FILL
	key_field.add_theme_font_size_override("font_size",19)
	key_field.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	row.add_child(key_field)
	key_field.text_changed.connect(_changed)
	var roll = menu.plain_button(row,"",_roll)
	menu.set_icon(roll,"dice",28)
	roll.tooltip_text = "随机生成种子"
	geography_controls = host._box(land_controls,true,false,0)
	region_count = _tune(geography_controls,"陆地区数",maps.regional.counts.front(),maps.regional.counts.back(),10)
	sea = _tune(geography_controls,"海平面",-14,14)
	hills = _tune(geography_controls,"山势",35,85)
	save_base = menu.plain_button(land_controls,"保存母图到地图库",presets.ask.bind("base"),18,menu.MINT)
	save_base.disabled = true
	_space(land_controls,6)
	appearance_controls = host._box(col,true,false,0)
	_section_label(appearance_controls,"地图视图")
	real_editor.build(self)
	real_button = menu.plain_button(appearance_controls,"真实视图与专题图层",real_editor.open,17,menu.MINT)
	appearance_controls.add_child(layers)
	layers.build(host,preview,true)
	layers.preview_data = _preview_metrics
	menu.style_slider(layers.strength)
	_space(col,10)
	summary = menu._text(col,"",15,"b5c6c8")
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.max_lines_visible = 2
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.mouse_filter = MOUSE_FILTER_STOP
	_space(col,12)
	col.add_child(tile_editor)
	add_child(relief_editor)
	relief_editor.build(self)
	add_child(partition_editor)
	partition_editor.build(self)
	add_child(group_editor)
	group_editor.build(self)
	tile_editor.build(self)
	_space(col,8)
	var actions = host._box(col,false,false,14)
	map_actions = actions
	naming_button = menu.plain_button(actions,"山河命名",preview.chart.edit_names,17,menu.MINT)
	preview.chart.naming_changed.connect(presets.sync)
	save_map_button = menu.plain_button(actions,"收录地图",presets.ask.bind("map"),19,menu.MINT)
	save_map_button.size_flags_horizontal = SIZE_EXPAND_FILL
	undo_map = menu.plain_button(actions,"恢复上张图",_undo_regeneration,17,menu.MINT)
	undo_map.hide()


func _tune(parent,title,lo,hi,step=1):
	var row = _row(parent,title,52)
	var slider = HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 34
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.scrollable = false
	row.add_child(slider)
	menu.style_slider(slider)
	var number = menu._text(row,"",19,menu.WHITE)
	number.custom_minimum_size.x = 40
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v):
		number.text = str(int(v))
		_changed(v))
	number.text = str(int(slider.value))
	return slider


func _build_roster(col):
	openings.edit_bar(col,1)
	var head = host._box(col,false,false,17)
	count_label = host._label(head,"",18,"text",true)
	openings.all_button = menu.plain_button(head,"全选",_check_all.bind(true),17,menu.MINT)
	openings.none_button = menu.plain_button(head,"清空",_check_all.bind(false),17,menu.MINT)
	_space(col,5)
	var instruction = host._label(col,"点「选址」指定首都或无国土国家的起点",16,"text_dim")
	instruction.add_theme_color_override("font_color",UI.DIM)
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	openings.instruction = instruction
	_space(col,13)
	countries = host._box(_scroll(col),true,true,5)
	_space(col,8)
	_line(col)
	observe = menu.plain_button(col,"",_choose_country.bind(""),17,UI.MINT)
	observe.custom_minimum_size.y = 51


func _build_identity():
	add_child(portrait)
	portrait.build(self)
	view_country = UI.action(self,"首都位置",_flip,155,17,"atlas")
	view_country.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	view_country.offset_left = -230
	view_country.offset_right = -60
	view_country.offset_top = 38
	view_country.offset_bottom = 83
	view_country.add_theme_stylebox_override("normal",UI.surface(Color("061f2bcc"),8,18,UI.LINE))
	view_country.add_theme_stylebox_override("hover",UI.surface(Color("102e3e"),8,18,UI.MINT))
	site_bar = UI.sheet(self,8,UI.GLASS)
	site_bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	site_bar.offset_left = 435
	site_bar.offset_right = -185
	site_bar.offset_top = 30
	site_bar.offset_bottom = 90
	var row = host._box(site_bar,false,false,8)
	site_note = host._label(row,"",17,"text",true)
	site_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	auto_site = UI.action(row,"恢复自动",_reset_sites.bind(false),0,16)
	auto_all = UI.action(row,"全部自动",_reset_sites.bind(true),0,16)
	UI.button(UI.action(row,"完成",_place.bind(""),65,17),true)
	preview.picked.connect(_capital_chosen)


func _place(cid):
	if cid and not openings.can_place(): return
	if cid and entry=="play": openings.inspected = cid
	placing = "" if cid == placing else cid
	_update_identity()


func _reset_sites(all_countries):
	if not openings.can_place(): return
	if all_countries:
		capitals.clear()
		origins.clear()
	else:
		capitals.erase(placing)
		origins.erase(placing)
	_refresh()


func _showing_result():
	return group_editor.visible and group_editor.stage==3 and group_editor.result_view and group_editor.result_view.canvas.visible


func _capital_chosen(region):
	if entry=="base": return
	if (section==3 or _showing_result()) and sample and not generating.is_started() and sample_spec==current_spec() and not preview.frame.is_empty():
		if sample.index.has(region):
			if _showing_result(): group_editor.result_view.inspection._tab(1)
			tile_editor.choose(region)
			_update_identity()
		return
	if not pages[1].visible or watch.disabled or not preview.political: return
	if placing and not openings.can_place(): return
	if _regional(placing):
		origins[placing] = region
		origin_map = sample_spec.duplicate()
		_refresh()
		_describe(region)
		return
	var id = preview.frame.owners.get(region,"")
	if placing:
		if preview.sim.land[region] == "水域":
			site_note.text = "海区可在建国后探索，请在陆地定都"
			return
		if id != placing and capitals.has(id):
			site_note.text = "%s 已由%s指定，请选其他地区" % [sample.place_name(region),candidates[id].name]
			return
		capitals[placing] = region
		capital_map = sample_spec
		_refresh()
		_describe(region)
		return
	if id:
		_inspect(id)
		countries.get_parent().ensure_control_visible(seats[id])


func _flip():
	show_map = not show_map
	_update_identity()


func _inspect(id):
	if openings.original:
		if checks[id].button_pressed: _place(id)
		else: hint.text = "先勾选「%s」参演，再指定出发地。"%candidates[id].name
		return
	if entry!="play": return
	placing = ""
	openings.inspected = id
	show_map = true
	_update_identity()


func _choose_country(id):
	if entry!="play": return
	if id and id not in seats: return
	if entry=="play" and id and (not checks[id].button_pressed or _regional(id)): return
	if _regional(id):
		if not checks[id].button_pressed: checks[id].button_pressed = true
		else: _place(id)
		return
	placing = ""
	player = id
	show_map = false
	if id and not checks[id].button_pressed:
		checks[id].button_pressed = true
	else:
		_update_identity()


func update_choice_label():
	if not watch: return
	var opening = _opening() and map_ready
	map_label.visible = not opening
	seat_label.visible = opening or (not player.is_empty() and not portrait.visible)
	seat_label.text = "本国  ·  "+candidates[player].name+"    /    "+("首年亲政" if manual else "自主演化") if player else ""
	if opening and not player: seat_label.text = "自由观察　·　%d 国参演" % checks.values().filter(func(box): return box.button_pressed).size()
	seat_label.custom_minimum_size.x = 360 if opening else 0
	seat_label.tooltip_text = seat_label.text
	if section<3 and entry not in ["edit","create","export"]:
		watch.tooltip_text = "首年轮到本国时开始手操" if manual else "进入世界后停在起始年"


func _place_label(t):
	return sample.place_name(t) if sample else t


func _update_identity():
	if not observe or not watch: return
	if not candidates.has(player) or _regional(player) or not checks.has(player) or not checks[player].button_pressed:
		player = ""
		manual = false
	if not player: show_map = false
	var country_tab = pages[1].visible
	var ready_map = map_ready and not watch.disabled and not preview.frame.is_empty()
	if not ready_map or (placing not in preview.frame.nations and not (_regional(placing) and checks[placing].button_pressed)): placing = ""
	var marker = _origin(placing) if ready_map and _regional(placing) else ""
	if section==3 or _showing_result(): marker = tile_editor.region
	if preview.selected != marker:
		preview.selected = marker
		preview.refresh_view()
	var selected = country_tab and not player.is_empty() and not placing
	if entry=="play" and openings.inspected!=player: selected = false
	map_heading.visible = _opening() and not selected and not placing
	observe.text = "取消本国，改为自由观察" if player else "自由观察   ·   未指定本国"
	observe.disabled = not player
	for id in seats:
		seats[id].highlight(id == (openings.inspected if entry=="play" else player),checks[id].button_pressed)
		if entry=="play":
			seats[id].tag.text = "本国" if id==player else ""
			seats[id].tooltip_text = seats[id].title.text+" · "+seats[id].subtitle.text+"　点击查看详情"
		elif openings.original:
			seats[id].tooltip_text = seats[id].title.text+" · 勾选参演后可点击选址"
		checks[id].disabled = not openings.permits(id,not checks[id].button_pressed)
		checks[id].tooltip_text = candidates[id].name+(" · 参演状态由方案固定" if checks[id].disabled else "是否参演")
		var button = site_buttons[id]
		button.disabled = not ready_map or not checks[id].button_pressed or not openings.can_place()
		if not openings.can_place():
			button.text = "固定" if id in capitals or id in origins else "自动"
			button.tooltip_text = "出发地由开局方案决定"
			continue
		if _regional(id):
			button.text = "已定" if origins.has(id) else "选址"
			button.tooltip_text = "指定%s的初始地区" % candidates[id].name
			if origins.has(id): button.tooltip_text += " · "+_place_label(origins[id])
			UI.button(button,id == placing or origins.has(id))
			continue
		button.text = "已定" if capitals.has(id) else "选址"
		button.tooltip_text = "指定%s的首都" % candidates[id].name
		if capitals.has(id): button.tooltip_text += " · "+_place_label(capitals[id])
		UI.button(button,id == placing or capitals.has(id))
	site_bar.visible = not placing.is_empty()
	if _regional(placing):
		var p = candidates[placing]
		var d = p.entity_rules.get("deposit",{})
		var label = d.get("name","无国土")
		if d.get("population"): label += " × %d" % p.stats.pop
		site_note.text = "%s  ·  %s  ·  %s　点选起始地区" % [p.name,_place_label(marker),label]
		auto_site.disabled = not origins.has(placing)
		auto_all.disabled = capitals.is_empty() and origins.is_empty()
	elif placing:
		var current = preview.frame.nations[placing].land[0]
		site_note.text = "%s  ·  %s %s　点击地区定都" % [candidates[placing].name,"指定" if capitals.has(placing) else "自动",_place_label(current)]
		auto_site.disabled = not capitals.has(placing)
		auto_all.disabled = capitals.is_empty() and origins.is_empty()
	portrait.hide()
	view_country.visible = selected
	var right = -175 if show_map and reset.visible else -60
	view_country.offset_right = right
	view_country.offset_left = right-170
	view_country.text = "国家图志" if show_map else "首都位置"
	view_country.icon = UI.Icons.icon("book" if show_map else "atlas",19)
	map_tip.visible = true
	# 选国时显示首都，不改动玩家保存的疆域显示偏好。
	var show_sites = country_tab or layers.mask_toggle.button_pressed
	var site = ""
	if ready_map and player in preview.frame.nations:
		site = preview.frame.nations[player].land[0]
	if selected and not show_map:
		var location = "首都  "+_place_label(site)+"  ·  "+preview.sim.land[site] if site else ""
		portrait.display(candidates[player],seats[player].crest,location)
		map_tip.hide()
	portrait.set_mode(manual)
	var focus = placing if placing else player
	if entry=="play" and country_tab and not placing: focus = openings.inspected if openings.inspected in preview.frame.get("nations",{}) else ""
	openings.identity()
	if ready_map and (preview.focus != focus or preview.political != show_sites):
		preview.political = show_sites
		preview.focus = focus
		preview.refresh_view()


func _build_more(col):
	openings.build_options(col)
	openings.numbers_box = host._box(col,true,false,0)
	var page = col
	col = openings.numbers_box
	_section_label(col,"选址")
	spacing = _number(col,"首都间距",1,12,52)
	spacing.value_changed.connect(_refresh)
	spacing.tooltip_text = "以地区步数计算，间距不足时允许首都相邻。"
	openings.time_box = host._box(col,true,false,0)
	_section_label(openings.time_box,"时间控制")
	speed = _select(openings.time_box,"初始倍速",SPEEDS.map(func(v): return "%d ×" % v),48)
	pause_year = _number(openings.time_box,"暂停年份",0,99999)
	speed.item_selected.connect(func(_i): openings.identity())
	pause_year.value_changed.connect(func(_v): openings.identity())
	pause_year.tooltip_text = "在指定年末暂停，填 0 可持续演化。"
	_section_label(col,"开局物资")
	openings.supplies = host._box(col,true,false,0)
	_space(col,12)
	restore_button = menu.plain_button(col,"恢复方案数值",openings.restore,17,menu.MINT)
	openings.resource_box = host._box(page,true,false,0)
	_section_label(openings.resource_box,"资源适配")
	_build_resources(openings.resource_box)


func _build_module_editors():
	add_child(entity_editor)
	entity_editor.applied.connect(_set_entities)
	entity_editor.applied.connect(_refresh)
	add_child(habitat_editor)
	habitat_editor.applied.connect(_set_habitat)
	habitat_editor.applied.connect(_refresh)
	add_child(basis_editor)
	basis_editor.build(self)
	add_child(production_editor)
	production_editor.build(self)
	add_child(auto_editor)
	auto_editor.applied.connect(func(data):
		_set_auto(data)
		_refresh())


func set_production(pack):
	production = pack.duplicate(true)
	desk.buttons["世界产业"].tooltip_text = "编辑本世界的 %d 项产业及其产出" % production.rows.size()


func _set_civil(data):
	civil_pack = data.duplicate(true)
	desk.buttons["种族与国家"].tooltip_text = data.name if data else "编辑种族供养、生死和国家决策、存续规律"
	desk.buttons["自动演化"].tooltip_text = "国家规律可接管部分环节。模板与供需试验仍可能参考选址偏好，实际来源见决策依据。" if data else "调整默认选址、迁居和产业偏好。"


func _edit_civil():
	if not visible or not sample or generating.is_started(): return
	if not civil_editor:
		civil_editor = preload("res://game/editors/evolution/foundation_editor.gd").new()
		add_child(civil_editor)
		civil_editor.applied.connect(func(data):
			_set_civil(data)
			_refresh())
	var hosts = Simulation.Evolution.registry(sample,participants(_draft(),true))
	civil_editor.edit(hosts,civil_pack,evolution_pack,_trial_civil)


func _trial_civil(pack):
	var plan = _draft()
	plan.civil_laws = pack.duplicate(true)
	var world = _make_map(plan,sample)
	if not world or not world.configure(participants(plan)): return null
	world.start(plan.key if plan.key else sample_key)
	return world


func _set_auto(data):
	auto_policy = data.duplicate(true)
	desk.buttons["自动演化"].text = "自动演化 · 自定" if data else "自动演化 · 默认"


func open_tile_laws(group,return_to_tiles):
	if not visible or not scoped_roster: return
	tile_law_cancel = return_to_tiles
	if desk.buttons["地块法则"].disabled or generating.is_started() or not sample:
		pending_tile_group = group
		return
	_edit_laws(group)


func _ensure_law_editor():
	if not law_editor:
		law_editor = preload("res://game/editors/tiles/laws/editor.gd").new()
		law_editor.setup_mode = true
		add_child(law_editor)
		law_editor.cancel_requested.connect(cancel)
		law_editor.laws_applied.connect(func(data):
			tile_law_cancel = Callable()
			_set_laws(tile_editor.unbind_fields(data,sample,tile_editor.all_fields(),law_pack))
			_refresh())


func _edit_laws(group=""):
	if not sample or generating.is_started(): return
	_ensure_law_editor()
	var initial = tile_editor.bind_fields.bind(sample,tile_editor.all_fields())
	law_editor.open_setup(sample,initial.call(law_pack),initial)
	if group:
		var index = law_editor.pack.groups.find_custom(func(g):return g.name==group)
		if index>=0: law_editor._select("groups",index)


func _set_laws(data):
	law_pack = data.duplicate(true)
	for label in surface_labels:
		label.text = "当前 · "+data.name if data else "试算地表"
	desk.buttons["地块法则"].tooltip_text = "地块法则 · %s　%d 群" % [data.name.left(8),data.groups.size()] if data else "地块法则 · 原生地表"


func _set_habitat(pack):
	habitat_pack = pack.duplicate(true)
	desk.buttons["环境适应"].text = "环境适应 · 开" if pack else "环境适应 · 关"


func _set_entities(pack):
	entity_pack = pack.duplicate(true)
	desk.buttons["用地与设施"].text = "用地与设施 · 关" if not pack else "用地与设施 · %d 项" % pack.definitions.size()
	desk.buttons["用地与设施"].tooltip_text = "配置土地、聚落和设施" if not pack else pack.name


func _random_key():
	return Crypto.new().generate_random_bytes(8).hex_encode()


func _clear_local_edits():
	fixed_map = {}
	if sample_spec and (tile_editor.edits or tile_editor.fields):
		before_regeneration = frozen_draft()
		before_regeneration.key = sample_spec[0]
		before_regeneration.sea = sample_spec[1]
		before_regeneration.hills = sample_spec[2]
		before_regeneration.regions = sample_spec[3]
		before_regeneration.erase("relief")
		if sample_spec.size()>4: before_regeneration.relief = sample_spec[4].duplicate()
		undo_map.show()
	tile_editor.load_plan({"generator":tile_editor.recipe})


func _undo_regeneration():
	_fill(before_regeneration)


func _roll():
	_clear_local_edits()
	key_field.text = _random_key()
	_refresh()


func _preset_plan(index):
	var key = maps.regional.presets.keys()[index]
	var plan = {"key":key,"sea":defaults.sea,"hills":defaults.hills,"regions":defaults.regions}
	plan.merge(maps.regional.presets[key],true)
	return plan


func frozen_draft():
	var plan = _draft()
	if plan.has("bundled"): plan.bundled = plan.bundled.duplicate(true)
	if collection: plan.collection = collection.duplicate(true)
	if not plan.key: plan.key = sample_key
	return plan


func current_spec():
	var plan = frozen_draft()
	return _spec(plan,plan.key)


func open(source="",draft={},returning=false):
	pending_tile_group = null
	tile_law_cancel = Callable()
	entry = source
	var from_worlds = entry in ["create","edit","play","export"]
	if not returning:
		world_id = menu.worlds.current_id() if from_worlds and entry!="create" else ""
	menu.worlds.hide()
	scoped_roster = entry in ["create","edit","play"]
	save_map_button.tooltip_text = "保存到本世界的内容库，包含分布和初值。"
	save_map_button.visible = scoped_roster
	back_button.tooltip_text = ("返回世界列表" if from_worlds and not (entry in ["create","edit"] and menu.worlds.from_workshop) else "返回创始工坊")+"  ·  Esc"
	before_edit = {}
	menu.workshop.hide()
	menu.home.hide()
	show_map = false
	layers.world_mode = entry in ["create","edit"]
	layers.reload_views()
	var plan = draft if draft else defaults.duplicate(true)
	if not returning: plan = openings.start(plan)
	if not returning:
		for page in pages:
			if page is ScrollContainer: page.scroll_vertical = 0
		countries.get_parent().scroll_vertical = 0
	_fill(plan)
	_tab(0 if draft else {"base":3}.get(entry,0))
	show()
	if return_library and not returning: library_start = frozen_draft().duplicate(true)
	if entry=="play" and map_ready: openings.update_stats(_draft())
	_preview_metrics()


func _bind_countries(roster):
	bundled = roster if roster!=null else {}
	candidates = bundled if roster!=null else menu.races
	for child in countries.get_children():
		countries.remove_child(child)
		child.queue_free()
	checks.clear()
	seats.clear()
	site_buttons.clear()
	var on = UI.Icons.icon("participate",19,"#79dac7")
	var off = UI.Icons.icon("exclude",19,"#6e8c93")
	for cid in candidates:
		var race = candidates[cid]
		var row = host._box(countries,false,false,4)
		var box = CheckBox.new()
		box.tooltip_text = race.name+"是否参演"
		box.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		box.custom_minimum_size.x = 32
		box.add_theme_constant_override("icon_max_width",19)
		box.add_theme_icon_override("checked",on)
		box.add_theme_icon_override("unchecked",off)
		box.add_theme_icon_override("checked_disabled",on)
		box.add_theme_icon_override("unchecked_disabled",off)
		for state in ["normal","hover","pressed","hover_pressed"]:
			box.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		box.toggled.connect(_participation.bind(cid))
		row.add_child(box)
		checks[cid] = box
		var choice = Choice.new()
		row.add_child(choice)
		choice.build(host,cid,race,_inspect)
		seats[cid] = choice
		site_buttons[cid] = UI.action(row,"选址",_place.bind(cid),50,16)


func _fill(plan):
	preview.chart.reality.reset(preview.chart.shader)
	updating = true
	map_pending = plan.get("map_pending",false)
	fixed_map = plan.get("fixed_map",{})
	if map_pending:
		base_sample = null
		sample = null
		sample_spec = []
		active_recipe = null
		active_counts = {}
		compatibility = {}
	collection = plan.get("collection",{}).duplicate(true)
	presets.refresh()
	wonder_pack = plan.get("wonders",{}).duplicate(true)
	world_tiles = plan.get("world_tiles",{}).duplicate(true)
	native_attributes = plan.get("native_attributes",true)
	WorldTiles.collect(world_tiles,plan.get("generator",{}))
	refresh_tile_count()
	if (scoped_roster or entry=="export") and not plan.has("bundled"):
		plan = plan.merged({"bundled":{} if entry=="play" else menu.defaults.duplicate(true)})
	if plan.has("bundled"):
		plan = plan.duplicate()
		plan.bundled = plan.bundled.duplicate()
		WorldSpecies.collect(plan,plan.bundled)
	world_species = plan.get("world_species",{}).duplicate(true)
	species_button.text = "种族　%d" % world_species.size()
	basis_pack = Simulation.WorldBasis.upgrade(plan.get("basis",Simulation.WorldBasis.defaults())).duplicate(true)
	set_production(plan.get("production",Simulation.Production.defaults()))
	profile.load_profile(plan.get("profile",{}))
	if not visible or not is_same(candidates,plan.get("bundled",menu.races)):
		_bind_countries(plan.get("bundled"))
	before_regeneration = {}
	undo_map.hide()
	relief = relief_editor.Rules.normalize(plan.get("relief",{}))
	if preview.chart.name_recipe!=plan.get("naming",{}):
		preview.chart.name_recipe = plan.get("naming",{}).duplicate(true)
		preview.chart.rebuild_names()
	tile_editor.load_plan(plan)
	_set_entities(plan.get("entities",{}))
	_set_habitat(plan.get("habitat",{}))
	_set_laws(plan.get("tile_laws",{}))
	resource_links = plan.get("resource_links",{}).duplicate(true)
	resource_allocation = plan.get("resource_allocation",{}).duplicate()
	resource_mode.select(Compatibility.MODES.keys().find(plan.get("resource_mode","skip")))
	_set_auto(plan.get("auto_policy",{}))
	_set_civil(plan.get("civil_laws",{}))
	real_view = plan.get("real_view",{}).duplicate(true)
	genesis_pack = plan.get("genesis",{}).duplicate(true)
	evolution_pack = plan.get("evolution_traits",{}).duplicate(true)
	var grouped = tile_editor.recipe.has("groups") or fixed_map.has("locations")
	region_count.min_value = 1 if grouped else maps.regional.counts.front()
	region_count.max_value = 255 if grouped else maps.regional.counts.back()
	region_count.step = 1 if grouped else 10
	region_count.value = plan.regions
	geography_controls.visible = not grouped
	hills.value = plan.hills
	sea.value = plan.sea
	layers.load_plan(plan)
	key_field.text = plan.key
	sample_key = _random_key()
	spacing.value = plan.spacing
	# 旧预设和世界包可能省略居民方案，原样保留以便重现开局。
	opening_variant = plan.get("variant","")
	stock = plan.stock.duplicate()
	for cid in checks:
		checks[cid].set_pressed_no_signal(cid in plan.roster)
	origins = plan.get("origins",{}).duplicate()
	origin_map = plan.get("origin_map",[])
	placing = ""
	capitals = {}
	if plan.has("capitals"):
		capital_map = plan.capital_map
		for cid in plan.capitals:
			if checks.has(cid) and not _regional(cid): capitals[cid] = plan.capitals[cid]
	player = plan.player if entry=="play" and candidates.has(plan.player) else ""
	manual = plan.manual if player else false
	speed.select(SPEEDS.find(playback_speed(plan.speed)) if entry=="play" else 0)
	pause_year.value = plan.pause if entry=="play" else 0
	openings.bind()
	updating = false
	_refresh()


func _participation(on,cid):
	if not openings.permits(cid,on):
		checks[cid].set_pressed_no_signal(not on)
		return
	if on and candidates[cid].has("entity_rules"):
		var skill = Packs.Behavior.entity_trait(Packs.Behavior.from_country(candidates[cid]))
		if skill:
			checks[cid].set_pressed_no_signal(false)
			entity_warning.ask(skill,_join.bind(cid))
			return
	_refresh()
	if on and _regional(cid): _place(cid)


func _join(cid):
	if not openings.permits(cid,true): return
	checks[cid].set_pressed_no_signal(true)
	_refresh()
	if _regional(cid): _place(cid)


func _regional(cid):
	if not candidates.has(cid): return false
	var p = candidates[cid]
	return not Packs.needs_capital(p)


func _origin(cid):
	if origins.has(cid): return origins[cid]
	return Simulation.BehaviorYear.origin(sample,cid)


func _select_settled():
	for cid in candidates:
		if Packs.needs_capital(candidates[cid]) and openings.permits(cid,true):
			checks[cid].set_pressed_no_signal(true)
	_refresh()


func _check_all(value):
	if value:
		var names = []
		for cid in candidates:
			if not openings.permits(cid,true): continue
			if checks[cid].button_pressed or not candidates[cid].has("entity_rules"): continue
			var skill = Packs.Behavior.entity_trait(Packs.Behavior.from_country(candidates[cid]))
			if skill: names.append(skill.name)
		if names:
			entity_warning.ask({},_set_all.bind(true))
			entity_warning.dialog_text = "全选将同时启用%s。\n实体可能破坏建筑或影响其他国家。隐藏图层后仍会继续演化。\n\n确定全选吗？" % "、".join(names)
			return
	_set_all(value)


func _set_all(value):
	for cid in checks:
		if openings.permits(cid,value): checks[cid].set_pressed_no_signal(value)
	_refresh()


func _draft():
	var plan = {"regions":int(region_count.value),"sea":int(sea.value),"hills":int(hills.value),
		"mask":layers.mask_toggle.button_pressed,"strength":layers.strength.value,
		"key":key_field.text.strip_edges(),"spacing":spacing.value,"stock":{},
		"roster":[],"speed":SPEEDS[speed.selected],"pause":int(pause_year.value)}
	layers.save_plan(plan)
	if real_view: plan.real_view = real_view.duplicate(true)
	plan.production = production.duplicate(true)
	plan.basis = basis_pack.duplicate(true)
	if map_pending: plan.map_pending = true
	if fixed_map: plan.fixed_map = fixed_map
	if profile.data: plan.profile = profile.data.duplicate()
	if resource_links: plan.resource_links = resource_links.duplicate(true)
	if resource_allocation: plan.resource_allocation = resource_allocation.duplicate()
	plan.resource_mode = Compatibility.MODES.keys()[resource_mode.selected]
	if relief: plan.relief = relief.duplicate(true)
	if preview.chart.name_recipe: plan.naming = preview.chart.name_recipe.duplicate(true)
	if tile_editor.recipe: plan.generator = tile_editor.recipe.duplicate(true)
	if tile_editor.edits: plan.terrain_edits = tile_editor.edits.duplicate()
	if tile_editor.fields: plan.attributes = tile_editor.fields.duplicate(true)
	if opening_variant: plan.variant = opening_variant
	if entity_pack: plan.entities = entity_pack.duplicate(true)
	if habitat_pack: plan.habitat = habitat_pack.duplicate(true)
	if law_pack: plan.tile_laws = law_pack.duplicate(true)
	if auto_policy: plan.auto_policy = auto_policy.duplicate(true)
	if civil_pack: plan.civil_laws = civil_pack.duplicate(true)
	if genesis_pack: plan.genesis = genesis_pack.duplicate(true)
	if evolution_pack: plan.evolution_traits = evolution_pack.duplicate(true)
	plan.player = player
	plan.manual = manual
	if is_same(candidates,bundled): plan.bundled = bundled
	if not native_attributes: plan.native_attributes = false
	if world_species: plan.world_species = world_species.duplicate(true)
	if wonder_pack: plan.wonders = wonder_pack.duplicate(true)
	if collection: plan.collection = collection
	if world_tiles: plan.world_tiles = world_tiles.duplicate(true)
	for cid in checks:
		if checks[cid].button_pressed: plan.roster.append(cid)
	if origins:
		plan.origins = origins.duplicate()
		plan.origin_map = origin_map.duplicate()
	plan.stock = stock.duplicate()
	if capitals:
		plan.capitals = capitals.duplicate()
		plan.capital_map = capital_map
	return plan


func participants(plan,settled_only=false):
	var roster = {}
	for cid in candidates:
		if cid in plan.roster and (not settled_only or not _regional(cid)):
			roster[cid] = candidates[cid]
	return roster


func _spec(plan,key):
	var spec = [key,int(plan.sea),int(plan.hills),int(plan.regions)]
	if plan.has("fixed_map"): return spec+[{},null,plan.fixed_map]
	if plan.get("relief",{}): spec.append(relief_editor.Rules.normalize(plan.relief))
	if plan.get("relief",{}).has("partition") and tile_editor.Generator.can_preselect(plan.get("generator")):
		spec.append(plan.generator)
	return spec


func _build_data(spec,edits={}):
	var data = Simulation.RegionWorld.new()
	if spec.size()==7:
		var ok = data.restore(spec[6]) if spec[6].has("biomes") else data.restore_space(spec[6])
		if not ok: data.shape_error = "空间数据无效"
		return data
	if spec.size()>5 and spec[4].has("partition"):
		Simulation.RegionWorld.PartitionMap.prepare(data,spec[0],spec[3],spec[4].partition,spec[5])
		return data
	data.build_tiles(spec[0],spec[1],spec[2],spec[3],maps.regional,spec[4] if spec.size()>4 else {},edits)
	return data


func _make_map(plan,data):
	var report = {}
	var roster = participants(plan) if data==sample else {}
	var world = _compose_world(plan,data,roster,report)
	generation_error = report.get("error","")
	if data==sample: compatibility = report.get("fit",{})
	return world


# 导入检查使用独立的地图、名单和适配结果，确认之前不改动当前预览。
func _compose_world(plan,data,roster,report):
	var world = Simulation.new(false)
	var options = {"regions":data,"production":plan.get("production",Simulation.Production.defaults()),"auto_policy":plan.get("auto_policy",Simulation.Automatic.defaults())}
	report.error = Simulation.Production.problem(options.production)
	if report.error: return null
	options.basis = plan.get("basis",Simulation.WorldBasis.defaults())
	report.error = Simulation.WorldBasis.problem(options.basis,options.production)
	if report.error: return null
	var industries = Simulation.Production.new(options.production)
	if plan.has("civil_laws"): options.civil_laws = plan.civil_laws
	var settled = {}
	for cid in roster:
		if Packs.needs_capital(roster[cid]):
			settled[cid] = roster[cid]
			continue
		var t = plan.get("origins",{}).get(cid,Simulation.BehaviorYear.origin(data,cid))
		if not data.index.has(t): return null
		var template = roster[cid].duplicate()
		template.industries = industries.preferences(industries.target(template.industries))
		var rules = Packs.Behavior.from_country(template)
		var units = Packs.Behavior.starting_units(rules,data.district_area(t))
		options.get_or_add("entity_countries",[]).append({"rules":rules,"place":t,"units":units,"template":template})
	if plan.has("wonders"):
		report.error = Simulation.Wonders.problem(plan.wonders,data.land)
		if report.error: return null
		options.wonders = plan.wonders
	if plan.has("entities"): options.entities = plan.entities
	if plan.has("habitat"):
		options.habitat = plan.habitat
		if plan.has("resource_links"): options.resource_links = plan.resource_links
		if plan.has("resource_allocation"): options.resource_allocation = plan.resource_allocation
		options.resource_mode = plan.get("resource_mode","skip")
	var biomes = data.frozen.get("biomes",{})
	if plan.has("tile_laws") or plan.has("attributes") or biomes:
		var attributes = tile_editor.Types.initial_fields(biomes,plan.get("attributes",{}))
		options.tile_laws = tile_editor.bind_fields(plan.get("tile_laws",{}),data,attributes)
		if biomes:
			report.error = tile_editor.Types.attach(options.tile_laws,biomes)
			if report.error: return null

	if plan.has("genesis"): options.genesis = plan.genesis
	for tile in plan.get("world_tiles",{}).values():
		if not tile.has("genesis"): continue
		var p = options.get("genesis",Simulation.Genesis.Pack.blank())
		if p.get("tile_types",{}).has(tile.id): continue
		var joined = Simulation.Genesis.Pack.merge_pack(p,tile.genesis)
		if joined.error:
			report.error = joined.error
			return null
		options.genesis = joined.pack
	if options.has("genesis"):
		report.error = Simulation.Genesis.Pack.problem(options.genesis)
		if not report.error:
			report.error = preload("works.gd").check_targets(plan.merged({"genesis":options.genesis},true),self,data)
		if report.error: return null
	if plan.has("evolution_traits"): options.evolution_traits = plan.evolution_traits
	if plan.has("capitals"): options.capitals = plan.capitals
	if plan.has("variant"): options.variant = plan.variant
	if plan.spacing != defaults.spacing:
		options.spacing = plan.spacing
	if plan.stock != defaults.stock:
		options.stock = plan.stock
	if world.set_world(options):
		var fit = Compatibility.resolve(world,settled,plan.key if plan.key else sample_key)
		report.fit = fit
		if not fit.initial: return world
		var laws = tile_editor.bind_fields(options.get("tile_laws",{}),data,fit.initial)
		for name in fit.initial:
			for t in fit.initial[name]:
				if not laws.objects.any(func(o):return o.get("scope","")=="@"+t and o.values.has(tile_editor.PREFIX+name)):
					report.error = "无法在 %s 补给%s，请检查地块对象或改选缺失资源方案。" % [data.place_name(t),name]
					return null
		# 一次性补给不能把原来失效的来源变成另一项需求的替代品。
		if options.has("resource_links") and fit.unavailable:
			options.resource_links = options.resource_links.duplicate()
			for target in fit.unavailable: options.resource_links.erase(target)
		options.tile_laws = laws
		if world.set_world(options): return world
		report.error = Simulation.SurfaceCycle.Laws.problem(laws,data)
		return null
	if biomes: report.error = Simulation.SurfaceCycle.Laws.problem(options.tile_laws,data)
	return null


# 演示局使用正式开局的地图和地块预设，保留固定的初始国家名单。
func demo_world(key):
	var world = _make_map(defaults,_build_data(_spec(defaults,key)))
	if not world or not world.configure_templates(world.catalog.initial): return null
	world.start(key)
	return world


func preview_matches(plan):
	return visible and map_ready and sample_spec==_spec(plan,plan.key) and sample_edits==tile_editor.edits and active_recipe==plan.get("generator",{}) and naming_fields==plan.get("attributes",{})


func prepare_world(plan):
	if trial_button.disabled or not preview_matches(plan): return null
	var world = _make_map(plan,sample)
	if not world or not world.configure(participants(plan)): return null
	world.start(plan.key)
	return world


func new_world():
	var plan = frozen_draft()
	var world = prepare_world(plan)
	if not world: return null
	world.creation = transfer.Package.snapshot(self,plan,world.journal.world)
	world.world_id = world_id
	# 参演国家已随模拟封存。保留其位置和未参演的完整定义，避免重复保存图片。
	for cid in plan.roster: world.creation.data.bundled[cid] = null
	if plan.player:
		world.change_player(plan.player)
		if plan.manual: world.take(plan.player)
	applied = plan
	hide()
	return world


func _describe(region):
	map_tip.text = ""
	if not preview.visible: return
	if tile_editor.toolbar.visible:
		preview.chart.hovered_district = preview.chart.world.index.get(region,0) if region else 0
	if region:
		var owner = preview.frame.owners.get(region,"")
		var terrain = tile_editor.Types.label(preview.sim.geography,region)
		map_tip.text = preview.sim.geography.place_name(region)+"  "+terrain
		var cell = preview.sim.geography.cells.get(region,{})
		if cell.has("zone_name"): map_tip.text = cell.zone_name+"  ·  "+map_tip.text
		if cell.has("world_area"):
			if cell.group_name!=terrain: map_tip.text+="  ·  "+cell.group_name
			map_tip.text+="  ·  %.3f %s" % [cell.world_area,cell.area_unit]
		var values = tile_editor.Types.definition(preview.sim.geography,region).get("attributes",{}).duplicate()
		for key in tile_editor.fields:
			if tile_editor.fields[key].has(region): values[key] = tile_editor.fields[key][region]
		for key in values: map_tip.text+="    %s %d" % [key,values[key]]
		for key in compatibility.get("initial",{}):
			if region in compatibility.initial[key]: map_tip.text+="    %s %d（开局补给）" % [key,compatibility.initial[key][region]]
		if owner and candidates.has(owner):
			map_tip.text += "    "+candidates[owner].name+("预定首都" if owner in civil_pack.get("待建国家",[]) else "首都")


# 叠加指标或手动指定年度图层时，按当前草稿建立独立的第零年快照。
func _preview_metrics():
	if not visible or trial_button.disabled or preview.frame.has("round"): return
	var display = preview.chart.display
	if preview.chart.ground.mode<2 and not display.subject and not display.relations and not display.level("features") and not display.ANNUAL.any(func(key):return display.overrides.has(key)): return
	var world = prepare_world(frozen_draft())
	if world:
		# 选址面板还需要待建国家的预定首都，不能用空领土覆盖草稿里的位置。
		var initial = world.history[0]
		for cid in preview.frame.nations:
			preview.frame.nations[cid].merge(initial.nations.get(cid,{}))
		for key in ["round","surface","tiles","tile_laws","entity_countries","wonders","genesis"]:
			if initial.has(key): preview.frame[key] = initial[key]
		preview.refresh_view()


# 默认预览只计算建都位置，复用名单中的国徽。
func _display(world,key,roster):
	preview.setup(world,real_view)
	preview.show()
	reset.visible = preview.chart.zoom > 1.001
	tile_editor.search.editable = true
	tile_editor.place.show()
	naming_button.disabled = false
	preview.frame = {"nations":{},"owners":{}}
	if world.has_wonders(): preview.frame.wonders = Simulation.Wonders.new(world.world_setup.wonders).snapshot()
	_describe("")
	if roster.is_empty() or roster.size() > world.capacity:
		preview.refresh_view()
		return
	var sites = world.starting_sites(key,roster)
	for i in sites.size():
		var cid = roster[i]
		preview.frame.nations[cid] = {"land":[sites[i]],"name":candidates[cid].name}
		if cid in civil_pack.get("待建国家",[]): preview.frame.nations[cid].awaiting = sites[i]
		preview.frame.owners[sites[i]] = cid
		preview.palette[cid] = Color(candidates[cid].color)
		preview.seals[cid] = seats[cid].crest
	preview.refresh_view()


func _waiting():
	preview.chart.hovered_district = 0
	tile_editor._close_search()
	map_ready = false
	settle_button.hide()
	map_stats.text = ""
	map_label.show()
	_show_lineup(checks.keys().filter(func(id): return checks[id].button_pressed))
	save_map_button.disabled = true
	desk.buttons["种族与国家"].disabled = true
	desk.buttons["地块法则"].disabled = true
	link_button.disabled = true
	fit_button.disabled = true
	trial_button.disabled = true
	transfer.export_button.disabled = true
	save_blocked = true
	preview.hide()
	reset.hide()
	tile_editor.search.editable = false
	tile_editor.place.hide()
	naming_button.disabled = true
	map_label.text = "正在绘制山河…"
	summary.text = ""
	summary.tooltip_text = ""
	hint.text = ""
	map_tip.text = ""
	watch.disabled = true


func _changed(_value):
	if updating:
		return
	_clear_local_edits()
	preset.select(preset.item_count-1)
	if map_pending:
		_refresh()
		return
	_waiting()
	debounce.start()


func _process(_delta):
	if generating.is_started() and not generating.is_alive():
		var result = generating.wait_to_finish()
		if map_pending: return
		base_sample = result
		sample = base_sample
		active_recipe = null
		sample_spec = running_spec
		sample_edits = running_edits
		if tile_editor.generator.visible: tile_editor.generator._count()
		if visible and debounce.is_stopped():
			_refresh()
			if group_editor.visible and group_editor.stage==3: group_editor._update()


func _exit_tree():
	if generating.is_started():
		generating.wait_to_finish()


func generate_map():
	if map_pending:
		map_pending = false
		_tab(section)
	_refresh()


func _refresh(_change = null):
	if updating:
		return
	var partitioned = relief.has("partition")
	region_count.get_parent().get_child(0).text = "地块总数" if partitioned else "陆地区数"
	for i in range(2,geography_controls.get_child_count()):
		geography_controls.get_child(i).visible = not partitioned
	tile_editor.reroll.tooltip_text = "更换分布种子；设置了形状偏好时重新划界" if partitioned else "只更换分布种子，保留陆地轮廓与地区边界。"
	debounce.stop()
	if entry=="play" and openings.active:
		for cid in checks:
			if not openings.permits(cid,checks[cid].button_pressed): checks[cid].set_pressed_no_signal(cid in openings.active.roster)
		if not openings.can_place() and openings.sites_match:
			capitals = openings.active.capitals.duplicate()
			origins = openings.active.origins.duplicate()
	for cid in origins.keys():
		if not checks.has(cid) or not checks[cid].button_pressed: origins.erase(cid)
	for cid in capitals.keys():
		if not checks[cid].button_pressed: capitals.erase(cid)
	var plan = _draft()
	var catalog = _attribute_summary(plan) if scoped_roster else null
	if map_pending:
		_waiting()
		save_blocked = false
		transfer.export_button.disabled = false
		map_label.text = "尚未生成地图"
		key_field.tooltip_text = ""
		count_label.text = "参演国家  %d / %d" % [plan.roster.size(),candidates.size()]
		presets.sync()
		_update_action()
		_update_identity()
		desk.refresh(catalog)
		return
	var key = plan.key if plan.key else sample_key
	var spec = _spec(plan,key)
	if entry in ["edit","create","export"] and not openings.original and collection.get("opening",{}):
		var item = collection.opening[openings.Plans.primary(collection.opening)]
		if openings.has_sites(item) and openings._matches(item,plan):
			if capital_map!=spec or origin_map!=spec:
				capitals = item.capitals.duplicate()
				origins = item.origins.duplicate()
				capital_map = spec
				origin_map = spec
				plan = _draft()
	if origin_map != spec:
		origins.clear()
		plan.erase("origins")
	for cid in origins.keys():
		if not _regional(cid) or not checks[cid].button_pressed: origins.erase(cid)
	if capitals and capital_map != spec:
		capitals.clear()
		plan.erase("capitals")
		plan.erase("capital_map")
	presets.sync()
	if sample_spec != spec or sample_edits!=tile_editor.edits or generating.is_started():
		_waiting()
		desk.refresh(catalog)
		_update_identity()
		if not generating.is_started():
			running_spec = spec
			running_edits = tile_editor.edits.duplicate()
			generating.start(_build_data.bind(running_spec,running_edits))
		return
	if base_sample.shape_error:
		_waiting()
		map_label.text = "请调整地块配置" if tile_editor.recipe.has("groups") else "请调整底图公式"
		hint.text = base_sample.shape_error
		return
	if relief and base_sample.frozen.locations.size()!=int(plan.regions):
		_waiting()
		map_label.text = "陆地不足，无法划分指定的地区数"
		hint.text = "请增大底图的陆地范围、降低海平面或更换世界种子。"
		return
	if active_recipe!=tile_editor.recipe or naming_fields!=tile_editor.fields:
		sample = base_sample
		if tile_editor.recipe and not (group_editor.work_page and fixed_map):
			var layout = tile_editor.Generator.generate(base_sample,tile_editor.recipe)
			if layout.has("error"):
				active_recipe = null
				_waiting()
				map_label.text = "请调整生成规则"
				hint.text = layout.error
				return
			active_counts = layout.counts
			sample = base_sample.with_distribution(layout,tile_editor.fields)
			if sample.shape_error:
				_waiting()
				map_label.text = "请调整地图生成方案"
				hint.text = sample.shape_error
				active_recipe = null
				return
		naming_fields = tile_editor.fields.duplicate(true)
		active_recipe = tile_editor.recipe.duplicate(true)
		tile_editor._describe(active_counts)
	if partitioned:
		for cid in capitals.keys():
			if sample.land.get(capitals[cid],"水域")=="水域": capitals.erase(cid)
		if capitals: plan.capitals = capitals.duplicate()
		else: plan.erase("capitals")
	save_map_button.disabled = false
	desk.buttons["种族与国家"].disabled = false
	desk.buttons["地块法则"].disabled = false
	if pending_tile_group!=null:
		var group = pending_tile_group
		pending_tile_group = null
		_edit_laws(group)

	preview.political = plan.mask
	var world = _make_map(plan,sample)
	map_ready = world != null
	if not world:
		compatibility = {}
		map_stats.text = ""
		settle_button.hide()
		_show_lineup(plan.roster)
		map_label.text = "请检查地图和世界设定"
		hint.text = "地图或物资设定无效，请恢复默认。"
		hint.add_theme_color_override("font_color",Color(host.colors.red))
		if generation_error: hint.text = "开局检查 · "+generation_error
		elif law_pack or tile_editor.fields:
			var issue = Simulation.SurfaceCycle.Laws.problem(tile_editor.bind_fields(law_pack,sample,tile_editor.all_fields()),sample)
			if issue: hint.text = "世界设定 → 地块法则 · "+issue
		watch.disabled = true
		save_blocked = true
		link_button.disabled = true
		fit_button.disabled = true
		trial_button.disabled = true
		transfer.export_button.disabled = true
		var fallback = Simulation.new(false)
		if fallback.set_world({"regions":sample}): _display(fallback,key,[])
		_update_identity()
		return
	_display(world,key,participants(plan,true).keys())
	var counts = {}
	for terrain in world.land.values():
		counts[terrain] = counts.get(terrain,0)+1
	var deep = world.geography.deep.size()
	var lakes = world.geography.lakes.size()
	var shores = counts.get("水域",0)-deep-lakes
	var totals = []
	for terrain in counts:
		if terrain!="水域": totals.append("%s%d" % [terrain,counts[terrain]])
	totals.append("近海%d　深海%d　湖泊%d" % [shores,deep,lakes])
	summary.text = "　".join(totals)
	var roster = participants(plan,true)
	var count = roster.size()
	var participating = participants(plan)
	var total = participating.size()
	count_label.text = "参演国家  %d / %d" % [total,candidates.size()]
	map_label.text = "%d 国   /   共 %d 块   陆地 %d   近海 %d   深海 %d   湖泊 %d" % [total,world.land.size(),world.capacity,shores,deep,lakes]
	if partitioned:
		map_label.text = "%d 国   /   %d 块   ·   %d 对相邻   ·   可定都 %d 块" % [total,world.land.size(),sample.partition_space.edges,world.capacity]
		summary.text = "　".join(totals.slice(0,-1)+["水域 %d" % counts.get("水域",0)])
	key_field.tooltip_text = key
	var conflict = WorldSpecies.conflict(world_species,participating)
	if entry=="play" and not openings.can_place() and not openings.sites_match:
		conflict = "方案已固定出发地，请在编辑世界中重新选址或选择其他方案。"
	elif entry in ["edit","create","export"] and not openings.original and collection.get("opening",{}):
		var item = collection.opening[openings.Plans.primary(collection.opening)]
		if not item.allow_sites and not openings._matches(item,plan):
			conflict = "默认方案已固定出发地，请在「开局方案」中更换默认方案或重新选址。"
	if not conflict and evolution_pack:
		conflict = Simulation.Evolution.problem(Simulation.Evolution.registry(sample,roster),evolution_pack)
	if civil_pack and not conflict:
		var check = Simulation.Foundation.F.prepare(civil_pack,Simulation.Evolution.registry(sample,roster),evolution_pack)
		if not check.ok: conflict = "世界设定 → 种族与国家法则 · "+check.error
		elif check.design.waiting.has(player): conflict = "本国尚未建立，请选择开局国家或自由观察。"
	var invalid = (count == 0 and not world.has_wonders()) or count > world.capacity or not conflict.is_empty()
	var settled_count = candidates.values().filter(Packs.needs_capital).size()
	settle_button.visible = entry=="play" and not total and settled_count>0 and settled_count<=world.capacity and candidates.keys().all(func(id):return _regional(id) or openings.permits(id,true))
	settle_button.text = "选入 %d 国" % settled_count
	_show_lineup(participating.keys())
	map_stats.text = "%d 个地块　·　%d 处可定都" % [world.land.size(),world.capacity]
	map_stats.tooltip_text = "%d 对相邻" % sample.partition_space.edges if partitioned else "近海 %d　深海 %d　湖泊 %d" % [shores,deep,lakes]
	var can_archive = not conflict and entry in ["create","edit","play","export"]
	var empty_world = not total and can_archive
	link_button.disabled = invalid or not habitat_pack
	link_button.text = "属性关联与分配"
	link_button.tooltip_text = "为种族需求选择来源、换算比例和库存分配法则" if habitat_pack else "请先在世界设定中开启环境适应"
	resource_mode.get_parent().visible = not habitat_pack.is_empty()
	fit_button.text = "查看适配结果"
	var broken = catalog.first_active_issue(participating) if catalog and habitat_pack else ""
	trial_button.disabled = invalid or not broken.is_empty()
	fit_button.disabled = trial_button.disabled
	transfer.export_button.disabled = invalid and not can_archive
	# 草稿可以暂时缺少领土国家或建都空间，只有实际开局才要求齐备。
	save_blocked = not conflict.is_empty() if scoped_roster else invalid
	_update_action()
	_update_identity()
	hint.add_theme_color_override("font_color",Color(host.colors.red if invalid and total else host.colors.text_dim))
	if entry=="play" and not invalid: hint.add_theme_color_override("font_color",UI.DIM)
	if world.has_wonders() and not count and not conflict:
		hint.text = "仅观察实体与地表，可直接开始演化。"
		if entry=="play" and not total: hint.text = "不选国家也可进入，观察实体与地表的变化。"
	elif empty_world and entry in ["create","edit"]:
		hint.text = "可先保存世界，开始演化时再选择国家。"
	elif empty_world and entry=="export":
		hint.text = "将导出尚未选择参演国家的世界。"
	elif candidates.is_empty():
		hint.text = "请在「编辑世界」中收录国家。"
	elif not total:
		hint.text = "请在「国家」页勾选至少一个有国土的国家。"
		if entry=="play" and openings.all_button.disabled: hint.text = "方案没有可参演国家，请更换方案或在「编辑世界」中调整。"
		if settle_button.visible: hint.text = "在总览选入 %d 国，或在「国家」页自选。" % settled_count
	elif conflict:
		hint.text = conflict
	elif not count:
		hint.text = "请至少勾选一个有国土的国家。"
	elif count > world.capacity:
		hint.text = "仅有 %d 个地区可供建都，请减少国家或增加地区数量。" % world.capacity
	elif not plan.key:
		hint.text = "本局随机种子  %s    ·    将按预览开局。" % key
	else:
		hint.text = "进入后停在起始年，按空格开始演化。" if entry=="play" else "兼容性检查通过"
		var attributes = tile_editor.all_fields()
		if attributes:
			var missing = tile_editor.inactive_count(world.world_setup.get("tile_laws",{}))
			if entry!="play": hint.text = "地图属性 %d 项 · 未定义响应的种族不受直接影响" % attributes.size()
			if missing: hint.text = "%d 处属性未匹配地块对象，仅保留在地图作品中" % missing
	if not invalid and compatibility.missing:
		fit_button.text = "查看适配结果 · 缺 %d 项" % compatibility.missing.size()
		var names = "、".join(compatibility.missing.keys())
		hint.text = "全图缺少%s · %s" % [names.left(14),resource_mode.text]+(" · 相关种族将承受环境负担" if plan.resource_mode=="zero" else "")
		if plan.resource_mode=="zero": hint.add_theme_color_override("font_color",Color("efbd7d"))
	if tile_editor.recipe:
		summary.text = tile_editor.distribution.tooltip_text.replace(" ","").replace("\n","　")
	if broken and not conflict:
		hint.text = broken+"，请在「世界属性」检查。"
		hint.add_theme_color_override("font_color",Color("efbd7d"))
	if entry=="base":
		summary.text = "　".join(totals.slice(0,-1))
		map_label.text = "陆地 %d　近海 %d　深海 %d　湖泊 %d" % [world.capacity,shores,deep,lakes]
		hint.text = "母图只保存空间。专题与标注随世界保存。"
		if group_editor.base.context:
			hint.text = "采用后保留分区与地块，重新生成地貌。返回保留原分组。"
	summary.tooltip_text = summary.text
	desk.refresh(catalog)
	openings.update_stats(plan)
	_preview_metrics()


func cancel():
	if real_editor.visible:
		real_editor._close()
		return
	if tile_editor.dropdown.visible:
		tile_editor._close_search()
		return
	if group_editor.visible:
		if group_editor.result_view and group_editor.result_view.inspection.fullscreen:
			group_editor.result_view.inspection.toggle_full()
			return
		group_editor.close()
		return
	if partition_editor.visible:
		partition_editor.hide()
		return
	if pending_tile_group!=null or (law_editor and law_editor.visible):
		if law_editor and is_instance_valid(law_editor.comparison):
			law_editor.comparison.queue_free()
			return
		pending_tile_group = null
		if law_editor: law_editor.hide()
		var on_cancel = tile_law_cancel
		tile_law_cancel = Callable()
		if on_cancel.is_valid(): on_cancel.call()
		return
	if link_editor.visible:
		link_editor.hide()
		return
	if relief_editor.visible:
		relief_editor.hide()
		return
	if group_editor.base.context:
		group_editor.base.leave()
		return
	if tile_editor.generator.visible:
		tile_editor.generator.hide()
		return
	if auto_editor.visible:
		auto_editor.hide()
		return
	if civil_editor and civil_editor.visible:
		civil_editor.hide()
		return
	if section in [1,2] and entry in ["edit","create"]:
		if openings.original:
			openings.finish()
			return
		_tab(0)
		return
	if section>=3 and before_edit:
		if collection: before_edit.collection = collection
		_fill(before_edit)
		layers.apply_view(view_before_edit)
		before_edit = {}
		_tab(0)
		return
	if return_library and entry in ["create","edit"] and frozen_draft()!=library_start:
		leave_library.popup_centered()
		return
	_close_settings()


var library_start = {}
var leave_library = ConfirmationDialog.new()
var return_library = false


func _close_settings():
	debounce.stop()
	hide()
	if return_library:
		return_library = false
		library_start = {}
		menu.shelf._resume_world(menu.worlds.selected)
	elif entry in ["create","edit"] and menu.worlds.from_workshop: menu.open_workshop()
	elif entry in ["create","edit","play","export"]: menu.worlds.open()
	elif entry: menu.open_workshop()
	else: menu.open()


func _start():
	if watch.disabled: return
	if openings.original:
		openings.configure()
		return
	if map_pending and section==0 and entry!="export":
		open_generation()
		return
	if map_pending and section==3:
		generate_map()
		return
	if section>=3:
		if entry=="base":
			if group_editor.base.context: group_editor.base.ask()
			else: presets.ask("base")
			return
		before_edit = {}
		_tab(0)
	elif section and entry in ["create","edit"]:
		_tab(0)
	elif entry=="create":
		presets.ask("world")
	elif entry=="edit":
		presets.update_world()
	elif entry=="export":
		transfer.choose("export")
	else:
		host._ask("new")
