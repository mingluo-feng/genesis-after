extends ColorRect
## 世界和工坊各自持有地块。编辑时只列出当前库实际收录的作品。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Library = preload("res://game/world/workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
const WorldTiles = preload("res://game/world/world_tiles.gd")
var exchange = preload("res://game/editors/tiles/tile_exchange.gd").new()
var batch = preload("res://game/editors/tiles/tile_batch.gd").new()
var batch_button
var remove_dialog = ConfirmationDialog.new()
var dependency_dialog = ConfirmationDialog.new()
var world_mode = false
var import_button
var export_button
var remove_button
var tile_grid
var tile_hint = ""
var shelf_title
var shelf_hint
var shelf_tabs = {}
var world_sidebar
var shelves = {}
var wonder_button
var wonder_studio
var wonder_count
var edit_tabs = {}
var library_button
var trial_panel
var texture_bar
var cropper = preload("res://game/ui/image_crop_dialog.gd").new()
var headings = []
var menu
var host
var overview
var page
var new_button
var entity_bar
var law_bar
var feature_tab
var features = preload("res://game/editors/tiles/surface_feature_editor.gd").new()
var parameter_tab
var naming_tab
var naming = preload("res://game/editors/tiles/tile_name_editor.gd").new()
var parameter_editor = preload("res://game/editors/tiles/tile_parameter_editor.gd").new()
var texture_picker = MenuButton.new()
var scroll_tiles = ScrollContainer.new()
var return_to_overview = false
var source = OptionButton.new()
var shared = AcceptDialog.new()
var catalog = ItemList.new()
var library_tab = OptionButton.new()
var title = LineEdit.new()
var portrait
var tint = ColorPickerButton.new()
var picture = ""
var file = FileDialog.new()
var notice
var report
var sample = OptionButton.new()
const SAMPLES = {
	"河谷":[12,68,70,0,30,0,100,0,0,0],
	"山林":[75,65,38,80,20,0,0,0,0,0],
	"浅湾":[0,81,65,0,0,100,0,100,12,0],
	"远洋":[0,72,35,0,0,0,0,100,80,0],
	"湖泊":[0,80,55,0,0,100,0,100,8,100],
	"林地":[22,76,62,0,80,0,0,0,0,0],
	"平原":[10,44,64,0,5,0,0,0,0,0]
}
var fields = []
var rules = []
var field_box
var rule_box
var done
var loading = false
var discard = ConfirmationDialog.new()
var initial
var current = 0
var next = -1
var save_button
var test_button
var properties
var drawing = preload("res://game/editors/tiles/tile_drawing_editor.gd").new()
var impact_tab
var impacts = preload("res://game/editors/tiles/tile_impact_editor.gd").new()
var drawing_tab
var properties_tab


func _layout(contents):
	contents.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	contents.offset_left = 54
	contents.offset_right = -54
	contents.offset_top = 40
	contents.offset_bottom = -36
	var head = host._box(contents,false,false,10)
	menu.set_icon(menu.plain_button(head,"",leave),"back",34)
	var heading = menu._text(head,"地块编辑器",40,menu.WHITE)
	heading.add_theme_font_override("font",menu.serif)
	headings.append(heading)
	head.add_spacer(false)
	UI.rule(contents)
	return head


func _grid(parent):
	var grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",20)
	grid.add_theme_constant_override("v_separation",20)
	parent.add_child(grid)
	return grid


# 首页和编辑页使用同一列导航。只显示所选分组，离开草稿时保留原分组和滚动位置。
func _nav(parent,caption,icon,action):
	var button = UI.action(parent,caption,action,0,19,icon)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 47
	button.add_theme_constant_override("h_separation",13)
	button.focus_mode = FOCUS_ALL
	return button


func _highlight(button,active):
	UI.button(button,active)
	if active:
		button.add_theme_stylebox_override("normal",UI.surface(Color("134248"),8,8,Color.TRANSPARENT))


func _build_overview():
	overview = host._box(self,true,false,20)
	var head = _layout(overview)
	batch_button = UI.action(head,"批量添加",batch.browse,138,19,"participate")
	import_button = UI.action(head,"从工坊添加",exchange.browse,158,19,"book")
	new_button = UI.action(head,"新建地块",_load.bind(0),138,19,"plus")
	for button in [batch_button,import_button,new_button]:
		button.focus_mode = FOCUS_ALL
		button.add_theme_stylebox_override("normal",UI.surface(Color("10313d"),10,8,Color("417078")))
	var body = host._box(overview,false,true,32)
	world_sidebar = UI.sheet(body,18)
	var side = host._box(world_sidebar,true,false,8)
	side.custom_minimum_size.x = 200
	shelf_tabs["地块库"] = _nav(side,"地块库","book",_select_shelf.bind("地块库"))
	UI.rule(side)
	menu._text(side,"世界工具",16,UI.DIM)
	wonder_button = _nav(side,"实体编辑器","pin",open_wonders)
	wonder_button.tooltip_text = "绘制源石风暴、世界树等实体，放置实例并试验演化"
	wonder_count = menu._text(side,"",15,UI.DIM)
	for item in [["自然法则","research"],["用地与设施","industry"]]:
		shelf_tabs[item[0]] = _nav(side,item[0],item[1],_select_shelf.bind(item[0]))
	_nav(side,"地图制作","atlas",_open_part.bind("relief"))
	var content = host._box(body,true,true,12)
	shelf_title = menu._text(content,"",27,UI.WHITE)
	shelf_hint = menu._text(content,"",17,UI.DIM)
	shelf_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(scroll_tiles)
	scroll_tiles.size_flags_vertical = SIZE_EXPAND_FILL
	scroll_tiles.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_tiles.follow_focus = true
	UI.scroll(scroll_tiles.get_v_scroll_bar())
	var list = host._box(scroll_tiles,true,true,16)
	list.size_flags_vertical = SIZE_SHRINK_BEGIN
	tile_grid = _grid(list)
	law_bar = _tools_grid(list)
	entity_bar = _tools_grid(list)
	shelves = {"地块库":[tile_grid,""],
		"自然法则":[law_bar,"选择规则群，查看或修改世界的自然过程。"],
		"用地与设施":[entity_bar,"选择要修改的用地、聚落、设施或道路。"]}


func _select_shelf(key):
	for name in shelves:
		shelves[name][0].visible = name==key
		_highlight(shelf_tabs[name],name==key)
	shelf_title.text = "地块库　%d 种" % (source.item_count-1) if key=="地块库" else shelf_tabs[key].text
	_set_hint(tile_hint if key=="地块库" else shelves[key][1])
	scroll_tiles.scroll_vertical = 0


func _set_hint(message):
	shelf_hint.text = message
	shelf_hint.visible = not message.is_empty()


func _tools_grid(parent):
	var grid = _grid(parent)
	grid.columns = 3
	return grid


func _tool(grid,caption,detail,callback):
	var b = UI.action(grid,caption,callback,0,20)
	b.focus_mode = FOCUS_ALL
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size.y = 106
	for state in ["normal","hover","focus","pressed"]:
		var style = UI.surface(Color("092632"),18,12,UI.LINE if state=="normal" else UI.MINT)
		style.content_margin_bottom = 54
		b.add_theme_stylebox_override(state,style)
	var note = menu._text(b,detail,16,UI.DIM)
	note.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	note.offset_left = 18
	note.offset_right = -16
	note.offset_top = -46
	note.offset_bottom = -14
	note.clip_text = true
	note.mouse_filter = MOUSE_FILTER_IGNORE
	return b


func _wonder_summary():
	wonder_count.visible = world_mode and wonder_button.visible
	wonder_button.disabled = world_mode and not menu.settings.map_ready
	if wonder_button.disabled:
		wonder_count.text = "  地图就绪后可布置实体"
		return
	if world_mode:
		var pack = menu.settings.wonder_pack
		wonder_count.text = "  %d 种基底　%d 个实例" % [pack.get("definitions",{}).size(),pack.get("seeds",{}).size()]


func open_wonders():
	var settings = menu.settings
	if not world_mode or wonder_button.disabled: return
	if not wonder_studio:
		wonder_studio = preload("res://game/editors/entities/wonder_editor.gd").new()
		add_child(wonder_studio)
		wonder_studio.visibility_changed.connect(_wonder_summary)
	wonder_studio.collection = settings.collection
	wonder_studio.move_to_front()
	wonder_studio.open(settings.wonder_pack,settings.sample,settings._apply_wonders)


func _parts():
	var settings = menu.settings
	var plan = settings.frozen_draft() if settings.visible else settings.defaults
	for bar in [entity_bar,law_bar]:
		for b in bar.get_children():
			bar.remove_child(b)
			b.queue_free()
	var pack = plan.get("entities",{})
	var defs = pack.get("definitions",settings.entity_editor.Catalog.DEFAULTS)
	for d in defs:
		var label = settings.entity_editor.LABELS[d.kind]
		label += "　·　启用" if pack and d.get("enabled",true) else "　·　关闭"
		var b = _tool(entity_bar,d.name,label,_open_part.bind("entity",d.id))
		b.tooltip_text = d.name+" · "+d.id
	var groups = plan.get("tile_laws",{}).get("groups",settings.tile_editor.Native.groups())
	for g in groups:
		var b = _tool(law_bar,g.name,"已启用" if g.enabled else "已关闭",_open_part.bind("law",g.name))
		b.tooltip_text = "编辑规则群 · "+g.name
	_tool(law_bar,"全部法则 →","打开完整规则包",_open_part.bind("law"))
	if settings.visible and settings.map_pending:
		for button in law_bar.get_children():
			button.disabled = true
			button.tooltip_text = "生成地图后可编辑地块法则"


func _open_part(part,key=""):
	var settings = menu.settings
	if part=="law":
		hide()
		settings.open_tile_laws(key,show)
		return
	_finish({})
	if not settings.visible: return
	match part:
		"relief": settings.open_generation()
		"entity":
			settings.entity_editor.edit(settings.entity_pack)
			var e = settings.entity_editor
			var i = e.draft.definitions.find_custom(func(d):return d.id==key)
			if i>=0: e._show_item(i)


func _tile_button(index):
	var d = source.get_item_metadata(index)
	var b = UI.action(tile_grid,"",_load.bind(index))
	b.set_meta("tile_id",d.id)
	b.focus_mode = FOCUS_ALL
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 196
	b.tooltip_text = source.get_item_text(index)
	b.add_theme_stylebox_override("normal",UI.surface(Color("092632"),0,12))
	for state in ["hover","focus","pressed"]:
		b.add_theme_stylebox_override(state,UI.surface(Color("103541"),0,12,UI.MINT))
	var box = host._box(b,true,false,7)
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = 15
	box.offset_right = -15
	box.offset_top = 15
	box.offset_bottom = -15
	var image = UI.seal(box,0)
	image.stretch_mode = TextureRect.STRETCH_TILE
	image.size_flags_vertical = SIZE_EXPAND_FILL
	image.texture = ImageTexture.create_from_image(Types.Art.image(d.image,"tile"))
	var line = host._box(box,false,false,6)
	var label = menu._text(line,d.name,21,menu.WHITE)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var summary = Types.Features.summary(d)
	var info = "%d 项属性　%d 条规律　%d 项特性" % [summary.fields.size(),summary.rules,summary.traits.size()]
	if not d.attributes and not d.rules and not d.get("features",[]):
		info = "产粮 %d　产出率 %d%%" % [d.params.food_capacity,d.params.yield_percent]
	menu._text(box,info,16,UI.DIM)
	box.mouse_filter = MOUSE_FILTER_IGNORE


func build(parent):
	menu = parent
	host = parent.host
	color = Color("081821")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_overview()
	menu.settings.map_readiness_changed.connect(_wonder_summary)
	page = host._box(self,true,false,20)
	var head = _layout(page)
	library_button = UI.action(head,"属性与规律库",_browse,158,17,"book")
	menu._text(head,"切换地块",16,UI.DIM)
	_picker(head,source,208)
	source.item_selected.connect(_switch)
	var body = host._box(page,false,true,30)
	var left = host._box(UI.sheet(body,18),true,false,7)
	left.custom_minimum_size.x = 230
	menu._text(left,"地块名称",16,UI.DIM)
	left.add_child(title)
	title.max_length = 12
	title.placeholder_text = "例如　魔力森林"
	title.custom_minimum_size.y = 42
	title.add_theme_font_size_override("font_size",20)
	title.text_changed.connect(_changed)
	portrait = UI.seal(left,0)
	portrait.stretch_mode = TextureRect.STRETCH_TILE
	portrait.custom_minimum_size.y = 104
	UI.rule(left)
	var right = host._box(body,true,true,12)
	right.add_child(parameter_editor)
	parameter_editor.build(self)
	right.add_child(naming)
	naming.build(self)
	properties = host._box(right,true,true,12)
	field_box = _section(properties,"初始属性","＋ 添加属性",_add_field,165)
	rule_box = _section(properties,"演化规律","＋ 添加规律",_add_rule,138)
	var local_bar = host._box(properties,false,false,12)
	UI.action(local_bar,"＋ 本地公式",features._ask_save.bind(true,true),124,16)
	UI.action(local_bar,"打包已有属性",features.ask_package,134,16)
	menu._text(local_bar,"本地公式支持日、月、年和派生量。点来源可编辑。",15,UI.DIM)
	right.add_child(impacts)
	impacts.build(self)
	right.add_child(features)
	features.build(self)
	texture_bar = host._box(right,true,false,4)
	var tools = host._box(texture_bar,false,false,12)
	menu._text(tools,"地图纹理",20,UI.WHITE)
	tools.add_child(texture_picker)
	texture_picker.text = "借用纹理 ▾"
	UI.button(texture_picker)
	texture_picker.get_popup().id_pressed.connect(_use_texture)
	UI.action(tools,"导入图片",func(): file.popup_centered_ratio(.74),112,17,"upload")
	UI.action(tools,"调整",func(): cropper.adjust(picture),64,17)
	tools.add_spacer(false)
	tint.color = Color("8344c2")
	tint.edit_alpha = false
	tint.custom_minimum_size = Vector2(58,38)
	tools.add_child(tint)
	UI.action(tools,"生成林纹",_pattern.bind(true),0,17)
	UI.action(tools,"使用纯色",_pattern.bind(false),0,17)
	menu._text(texture_bar,Types.Art.REQUIREMENTS+"　建议 "+Types.Art.spec("tile")+"，选用能无缝平铺的纹理。可裁剪、缩放和移动。",15,UI.DIM)
	cropper.build(self,"tile","地块纹理")
	cropper.applied.connect(_apply_texture)
	page.hidden.connect(cropper.forget)
	right.add_child(drawing)
	drawing.build(self)
	parameter_tab = _nav(left,"地块参数","layers",_page.bind(parameter_editor))
	naming_tab = _nav(left,"命名","pencil",_page.bind(naming))
	properties_tab = _nav(left,"属性与规律","book",_page.bind(properties))
	feature_tab = _nav(left,"地块特性","grain",_page.bind(features))
	impact_tab = _nav(left,"世界作用","atlas",_page.bind(impacts))
	drawing_tab = _nav(left,"纹理与绘图","gear",_page.bind(drawing))
	edit_tabs = {parameter_editor:parameter_tab,naming:naming_tab,properties:properties_tab,
		features:feature_tab,impacts:impact_tab,drawing:drawing_tab}
	trial_panel = host._box(right,true,false,8)
	UI.rule(trial_panel)
	var line = host._box(trial_panel)
	menu._text(line,"独立试算",20,menu.WHITE)
	_picker(line,sample,166)
	for key in SAMPLES: sample.add_item("样地 · "+key)
	sample.item_selected.connect(_sample_changed)
	line.add_spacer(false)
	test_button = UI.action(line,"试算十年",_test,120,17)
	report = menu._text(trial_panel,"",17,UI.MINT)
	report.custom_minimum_size.y = 66
	report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report.max_lines_visible = 3
	_page(properties)
	_sample_changed(0)
	UI.rule(page)
	var foot = host._box(page,false,false,24)
	notice = host._label(foot,"",17,"text",true)
	notice.clip_text = false
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	remove_button = menu.plain_button(foot,"删除",_ask_remove,18,"ffb8aa")
	export_button = menu.plain_button(foot,"导出到素材库",_publish,19,menu.MINT)
	menu.plain_button(foot,"取消",leave,19)
	save_button = menu.plain_button(foot,"另存地块",_save,26,menu.MINT)
	add_child(exchange)
	exchange.build(self)
	add_child(batch)
	batch.build(self)
	add_child(remove_dialog)
	UI.dialog(remove_dialog,19)
	remove_dialog.title = "删除世界地块"
	remove_dialog.ok_button_text = "删除"
	remove_dialog.cancel_button_text = "取消"
	remove_dialog.confirmed.connect(_remove)
	add_child(dependency_dialog)
	UI.dialog(dependency_dialog,19)
	dependency_dialog.title = "检查种族引用"
	dependency_dialog.ok_button_text = "保留待修项并应用"
	dependency_dialog.cancel_button_text = "返回修改"
	dependency_dialog.confirmed.connect(_save.bind(true))
	add_child(file)
	file.title = "选择地块纹理"
	file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.filters = PackedStringArray([Types.Art.FILTER])
	file.file_selected.connect(_import)
	add_child(shared)
	shared.title = "属性与规律库"
	shared.ok_button_text = "加入当前地块"
	shared.add_cancel_button("取消")
	shared.confirmed.connect(_reuse)
	UI.dialog(shared,20)
	var shelf = host._box(shared,true,false,12)
	_picker(shelf,library_tab,200)
	library_tab.add_item("地块属性")
	library_tab.add_item("演化规律")
	library_tab.item_selected.connect(_catalog)
	shelf.add_child(catalog)
	catalog.custom_minimum_size = Vector2(656,306)
	catalog.add_theme_constant_override("v_separation",12)
	UI.index_list(catalog)
	menu._text(shelf,"复制规律时一起加入所需属性。已有同名属性保留当前初值。",16,UI.DIM)
	add_child(discard)
	discard.title = "未保存的地块"
	discard.dialog_text = "要放弃当前地块草稿吗？"
	discard.ok_button_text = "放弃"
	discard.cancel_button_text = "继续编辑"
	discard.confirmed.connect(func(): _navigate(next))
	hide()


func _page(active):
	for panel in edit_tabs:
		panel.visible = active==panel
		_highlight(edit_tabs[panel],active==panel)
	library_button.visible = active==properties
	texture_bar.visible = active==drawing
	trial_panel.visible = active!=naming
	if active==properties: _sources()
	if active==naming: naming.refresh()
	if active==impacts: _test()
	if active==drawing: drawing.refresh()


func _section(parent,caption,action,callback,height):
	var head = host._box(parent)
	menu._text(head,caption,22,menu.WHITE)
	head.add_spacer(false)
	UI.action(head,action,callback,140,17)
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	UI.scroll(scroll.get_v_scroll_bar())
	var box = host._box(scroll,true,true,7)
	box.size_flags_vertical = SIZE_SHRINK_BEGIN
	return box


func _picker(row,choice,width):
	row.add_child(choice)
	choice.custom_minimum_size = Vector2(width,39)
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.get_popup().max_size.y = 380
	UI.picker(choice)
	return choice


func _number(row,n,low=0,high=1000000):
	var spin = SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.value = n
	spin.update_on_text_changed = true
	spin.custom_minimum_size.x = 87 if high<1000 else 108
	row.add_child(spin)
	spin.value_changed.connect(_changed)
	return spin


func _choice(row,items,selected,width):
	var box = _picker(row,OptionButton.new(),width)
	for item in items: box.add_item(item)
	box.select(maxi(0,items.find(selected)))
	box.item_selected.connect(_changed)
	return box


var work_mode = false
var feature_mode = false


func open(callback,entry="tiles",sample_data={}):
	feature_mode = entry=="feature"
	work_mode = entry in ["work","feature"]
	done = callback
	var from_species = menu.editor and menu.editor.visible and not menu.editor.world_draft.is_empty()
	world_mode = not work_mode and (menu.settings.visible or from_species) and WorldTiles.scoped(menu.settings)
	world_sidebar.visible = world_mode and not from_species
	wonder_button.visible = world_sidebar.visible
	for heading in headings: heading.text = "地块与实体" if world_mode else "基础地块"
	_wonder_summary()
	batch_button.visible = world_mode
	import_button.visible = world_mode
	export_button.visible = world_mode
	save_button.text = "应用到世界" if world_mode else "保存地块"
	if work_mode: save_button.text = "确认特性" if feature_mode else "确认地块"
	return_to_overview = entry=="tiles"
	source.clear()
	source.add_item("新建空白地块")
	var popup = texture_picker.get_popup()
	popup.clear()
	var saved = menu.settings.world_tiles if world_mode else Library.list_entries("tile")
	var names = saved.keys()
	names.sort()
	for key in names:
		var d = saved[key]
		if Types.problem(d): continue
		source.add_item(d.name)
		popup.add_item(d.name,source.item_count-1)
		source.set_item_metadata(source.item_count-1,Types.independent(d))
	texture_picker.disabled = not popup.item_count
	show()
	if not return_to_overview:
		page.hide()
		_load(0,sample_data.duplicate(true))
		if sample_data:
			_page(features)
			notice.text = "编辑作品草稿。确认后返回作品库。" if work_mode else "样例副本。林冠和草被按千分比填写。保存后可在世界中添加，试算「林草演替」。"
		return
	_parts()
	for card in tile_grid.get_children():
		tile_grid.remove_child(card)
		card.queue_free()
	for index in range(1,source.item_count): _tile_button(index)
	tile_hint = "点地块编辑，改名可另存副本。"
	if world_mode:
		tile_hint = "打开「地图制作」，在「地块配置」里添加生成分组。"
		if source.item_count==1: tile_hint = "本世界还没有地块。可以新建，或从工坊批量添加。"
	elif source.item_count==1: tile_hint = "工坊还没有地块。可以新建，或从世界导出地块。"
	_select_shelf("地块库")
	_show_overview()


func _show_overview():
	page.hide()
	overview.show()


func _switch(index):
	source.select(current)
	if initial!=draft():
		next = index
		discard.popup_centered()
	else: _navigate(index)


func _navigate(index):
	if index>=0: _load(index)
	elif return_to_overview: _show_overview()
	else: _finish({})


var attached_pack = {}

func _load(index,sample_data={}):
	var from_library = not page.visible
	if from_library:
		overview.hide()
		page.show()
		_page(properties)
	loading = true
	current = index
	source.select(index)
	for box in [field_box,rule_box]:
		for row in box.get_children():
			box.remove_child(row)
			row.queue_free()
	fields.clear()
	rules.clear()
	var d = source.get_item_metadata(index)
	if sample_data: d = sample_data
	elif not index: d = {"name":"","attributes":{},"rules":[],"params":Types.Profile.blank()}
	attached_pack = d.get("genesis",{}).duplicate(true)
	parameter_editor.load_params(d.params)
	var site = "浅湾" if d.params.surface=="水域" else "河谷"
	sample.select(SAMPLES.keys().find(site))
	_sample_changed(sample.selected)
	title.text = d.name
	if d.has("image"): _show_image(d.image)
	else:
		tint.color = Color("418963")
		_pattern(false)
	for key in d.attributes: _add_field(key,d.attributes[key])
	naming.load_rule(d)
	for r in d.rules: _add_rule(r)
	impacts.load_rows(d.get("impacts",[]))
	features.load_items(d.get("features",[]))
	_sources()
	drawing.load_settings(d.get("drawing",Types.Paint.defaults()))
	if from_library and not d.attributes and not d.rules: _page(parameter_editor)
	loading = false
	initial = draft()
	notice.text = "保存只更新工坊，改名可另存副本。已加入世界的地块保留原版本。"
	remove_button.visible = index>0
	if world_mode:
		notice.text = "修改会更新本世界的地块。换名可另存副本。" if index>0 else "只添加到本世界。要跨世界共用，请点「导出到素材库」。"
	if index or sample_data: _test()
	else:
		for card in drawing.previews: card.image.hide()
		if drawing.terrain.is_visible_in_tree(): drawing.refresh()
		report.text = "填写名称，设置地块参数。可按需添加属性、规律和地块特性。"


func _pattern(forest):
	_show_image(Types.texture(forest,tint.color))


func _use_texture(index):
	var data = source.get_item_metadata(index)
	_show_image(data.image)
	drawing.upright.button_pressed = data.get("drawing",{}).get("upright",false)
	notice.text = "已换用「"+data.name+"」纹理，参数与规律保留。"


func _show_image(data):
	cropper.forget()
	picture = data
	portrait.texture = ImageTexture.create_from_image(Types.Art.image(picture,"tile"))
	_changed()


func _import(path):
	notice.text = cropper.open_file(path)


func _apply_texture(data,texture):
	picture = data
	portrait.texture = texture
	_changed()
	notice.text = "已更新纹理，图片会随地块保存。"


func _add_field(key="",value=0):
	if fields.size()>=Types.MAX_FIELDS:
		notice.text = "每种地块最多 8 项属性。"
		return
	var row = host._box(field_box,false,false,14)
	var field = LineEdit.new()
	field.placeholder_text = "填写属性名"
	field.max_length = 10
	field.text = key
	row.add_child(field)
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	menu._text(row,"初始值",16,UI.DIM)
	var item = {"row":row,"key":field,"amount":_number(row,value)}
	fields.append(item)
	UI.action(row,"移除",_drop_field.bind(item),72,16)
	field.text_changed.connect(_names)
	_names()
	if not loading: field.grab_focus()


func _open_origin(index):
	features._show(index)
	_page(features)


func _sources():
	for box in [field_box,rule_box]:
		for row in box.get_children():
			if row.has_meta("origin"):
				box.remove_child(row)
				row.queue_free()
	for i in features.items.size():
		var f = features.items[i]
		var source_name = ("自身 · " if f.format==Types.Features.LOCAL else "特性 · ")+f.name
		if not f.get("enabled",true): source_name+="（停用）"
		var names = []
		for key in f.attributes: names.append(key+" "+str(int(f.attributes[key])))
		for key in f.derived: names.append(key+"（派生）")
		var actions = f.rules.map(func(r):return r.name+" · 每"+str(int(r.every))+r.unit)
		for r in f.get("annual",[]): actions.append(r.op+r.target)
		if f.has("spawn"): actions.append("孕育 "+f.spawn.entity)
		for pair in [[field_box,names],[rule_box,actions]]:
			if not pair[1]: continue
			var row = UI.action(pair[0],source_name+"　　"+"　".join(pair[1]),_open_origin.bind(i),0,16)
			row.set_meta("origin",true)
			row.tooltip_text = row.text
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.clip_text = true


func replace_basic(attributes,annual):
	# 删除选中的控件前记下外部选择器的旧索引，按逆序平移。
	for rule in rules:
		rule.target.get_parent().queue_free()
	rules.clear()
	for i in range(fields.size()-1,-1,-1):
		if fields[i].key.text.strip_edges() in attributes: continue
		var item = fields.pop_at(i)
		field_box.remove_child(item.row)
		item.row.queue_free()
		_names("",i)
	loading = true
	for r in annual: _add_rule(r)
	loading = false


func _drop_field(item):
	for f in features.items:
		if item.key.text.strip_edges() in f.get("requires",[]):
			notice.text = "该属性仍被「"+f.name+"」引用。"
			return
	if naming.uses(item.key.text.strip_edges()):
		notice.text = "请先在命名页调整引用这项属性的条件。"
		return
	if impacts.uses(fields.find(item)):
		notice.text = "请先调整引用这项属性的世界作用。"
		return
	if drawing.uses(fields.find(item)):
		notice.text = "请先在绘图页调整引用这项属性的设置。"
		return
	for rule in rules:
		if rule.target.selected==fields.find(item) or rule.when.selected==fields.find(item)+1:
			notice.text = "请先移除或调整引用这项属性的规律。"
			return
	var i = fields.find(item)
	for r in rules:
		if r.target.selected>i: r.target.select(r.target.selected-1)
		if r.when.selected>i+1 and r.when.text not in Types.conditions(): r.when.select(r.when.selected-1)
	fields.erase(item)
	item.row.queue_free()
	_names("",i)


func _keys():
	return fields.map(func(f):return f.key.text.strip_edges())


func _names(_text="",removed=-1):
	if not loading:
		drawing.rename_fields(removed)
		impacts.rename_fields(removed)
		naming.rename_fields(removed)
	for r in rules:
		for box in [r.target,r.when]:
			var idx = box.selected
			var previous = box.text
			box.clear()
			if box==r.when: box.add_item("无条件")
			for key in _keys(): box.add_item(key if key else "待命名")
			if box==r.when:
				for key in Types.conditions(): box.add_item(key)
				if previous in Types.conditions(): idx = _keys().size()+1+Types.conditions().find(previous)
			box.select(idx)
	_changed()


func _add_rule(data={}):
	if not fields or "" in _keys():
		notice.text = "先添加属性并填写属性名。"
		return
	if rules.size()>=Types.MAX_RULES:
		notice.text = "每种地块最多 8 条规律。"
		return
	var row = host._box(rule_box,false,false,5)
	var enabled = CheckBox.new()
	enabled.button_pressed = data.get("enabled",true)
	row.add_child(enabled)
	enabled.toggled.connect(_changed)
	menu._text(row,"每",16,UI.DIM)
	var r = {"enabled":enabled,"every":_number(row,data.get("every",1),1,999)}
	menu._text(row,"年",16,UI.DIM)
	r.when = _choice(row,["无条件"]+_keys()+Types.conditions(),data.get("when",""),145)
	r.sign = _choice(row,Types.SIGN,data.get("sign","<"),62)
	r.threshold = _number(row,data.get("threshold",100))
	menu._text(row,"时",16,UI.DIM)
	r.target = _choice(row,_keys(),data.get("target",""),110)
	r.op = _choice(row,["增加","减少"],data.get("op","增加"),80)
	r.amount = _number(row,data.get("amount",1),1)
	rules.append(r)
	UI.action(row,"移除",func(): rules.erase(r); row.queue_free(); _changed(),62,16)
	r.when.item_selected.connect(func(_i): _toggle_condition(r))
	_toggle_condition(r)
	_changed()
	if not loading: _reveal_rule.call_deferred(row)


func _reveal_rule(row):
	if is_instance_valid(row) and row.get_parent() in [rule_box,impacts.list]:
		row.get_parent().get_parent().ensure_control_visible(row)


func _toggle_condition(r):
	r.sign.disabled = r.when.selected==0
	r.threshold.editable = not r.sign.disabled


func draft():
	var label = title.text.strip_edges()
	var d = {"id":Types.identity(label),"name":label,"attributes":{},"rules":[],"image":picture}
	if attached_pack:
		d.genesis = attached_pack.duplicate(true)
		d.id = d.genesis.tile_types.keys().front()
		WorldTiles.rekey(d,Types.identity(label))
	d.params = parameter_editor.draft()
	if naming.mode.selected: d.naming = naming.draft()
	for f in fields: d.attributes[f.key.text.strip_edges()] = int(f.amount.value)
	for r in rules:
		d.rules.append({"enabled":r.enabled.button_pressed,"every":int(r.every.value),
			"when":r.when.text if r.when.selected else "","sign":r.sign.text,"threshold":int(r.threshold.value),
			"target":r.target.text,"op":r.op.text,"amount":int(r.amount.value)})
	if impacts.rows: d.impacts = impacts.draft()
	if features.items: d.features = features.items.duplicate(true)
	var style = drawing.draft()
	if style!=Types.Paint.defaults(): d.drawing = style
	return d


func _changed(_value=null):
	if loading: return
	if naming.visible: naming.preview()
	report.text = "已修改，点「试算十年」查看变化。"
	if drawing.visible: drawing.debounce.start()
	if impacts.visible: impacts.summary.text = "已修改，点「试算十年」查看触发年份。"


func _sample_changed(index):
	var environmental = {}
	var lines = []
	var values = SAMPLES.values()[index]
	for i in Types.P.ENVIRONMENT.size():
		var key = Types.P.ENVIRONMENT[i]
		environmental[key] = values[i]
		lines.append("%s %d" % [key,values[i]])
	sample.set_item_metadata(index,environmental)
	sample.tooltip_text = "仅用于试算，正式局读取当地环境。\n"+"　".join(lines)
	_changed()


func _test():
	var d = draft()
	var issue = Types.problem(d)
	if fields.size()!=d.attributes.size(): issue = "属性名不能重复。"
	if issue:
		for card in drawing.previews: card.image.hide()
		report.text = issue
		if drawing.terrain.is_visible_in_tree(): notice.text = issue
		return false
	var result = Types.trial(d,10,sample.get_selected_metadata())
	if result.has("error"):
		for card in drawing.previews: card.image.hide()
		report.text = result.error
		if drawing.terrain.is_visible_in_tree(): notice.text = result.error
		return false
	var items = []
	for key in d.attributes:
		var path = Types.PREFIX+key
		items.append("%s　%d → %d → %d" % [key,result.rows[0][path],result.rows[1][path],result.rows[10][path]])
	report.text = "初始 → 第 1 年 → 第 10 年\n"+"　　 ".join(items) if items else "地块参数已通过检查。自然演化可在「自然法则」中试算。"
	if d.get("features",[]):
		var values = result.features
		var effects = []
		for key in values[0].fields:
			var numbers = []
			for year in [0,1,10]:
				var n = values[year].fields[key]
				numbers.append(str(int(n)) if n==floorf(n) else String.num(n,2))
			effects.append(key+" "+(numbers[0] if numbers.count(numbers[0])==3 else " → ".join(numbers)))
		for r in result.requests: effects.append("第十年申请 %s × %d（试算保留能量）" % [r.entity,r.amount])
		report.text = "初始 → 第 1 年 → 第 10 年　"+"　".join(effects+items)
	report.tooltip_text = report.text
	impacts.trial(result.rows,sample.get_selected_metadata())
	drawing.preview(d,sample.get_selected_metadata(),result.rows)
	return true


func _lost_sources(id,replacement={}):
	var panel = menu.settings
	var plan = panel.frozen_draft()
	if menu.editor and menu.editor.visible:
		plan.world_species = menu.editor.world_draft.get("world_species",{}).duplicate()
		var sub = menu.editor.species_editor
		plan.world_species["draft"] = {"profile":{"name":"当前种族草稿","habitat":sub.adaptation.draft()}}
	var before = panel.Catalog.new(plan)
	plan.world_tiles.erase(id)
	if replacement:
		plan.world_tiles[id] = replacement
		if plan.get("generator",{}).get("types",{}).has(id): plan.generator.types[id] = replacement
	elif plan.has("generator"):
		plan.generator.types.erase(id)
	var lost = panel.Catalog.new(plan).issues.filter(func(issue):return issue not in before.issues)
	if not lost: return ""
	var more = "\n另有 %d 处，详见世界属性。" % (lost.size()-6) if lost.size()>6 else ""
	return "\n\n以下种族引用需要修复，原设定会保留。\n"+"\n".join(lost.slice(0,6))+more


func _save(confirmed=false):
	if feature_mode:
		if not features.items:
			notice.text = "请先新建或选择特性。"
			return
		var data = features.Features.upgraded(features.items[features.selected])
		var reason = features.Features.portable(data).error
		if reason: notice.text = reason
		else: _finish(data)
		return
	if not _test(): return
	var d = draft()
	if work_mode:
		_finish(d)
		return
	if world_mode:
		var editing = source.get_item_metadata(current).id if current>0 else ""
		if editing==d.id and not confirmed:
			var lost = _lost_sources(editing,d)
			if lost:
				dependency_dialog.dialog_text = "修改「%s」会影响本世界的种族。" % d.name+lost
				dependency_dialog.popup_centered()
				return
		var error = WorldTiles.put(menu.settings,d,editing)
		if error:
			notice.text = error
		elif return_to_overview:
			open(done)
			_set_hint("已应用「%s」。" % d.name + tile_hint)
		else:
			_finish(d)
		return
	var issue = ""
	if current and source.get_item_metadata(current).id==d.id:
		issue = Library.edit_tile(source.get_item_metadata(current),d)
	else:
		issue = Library.save("tile",d.name,d)
	if issue:
		notice.text = issue
		return
	_finish(d)


func _publish():
	if not world_mode or not _test(): return
	var copy = draft()
	if current>0:
		var id = source.get_item_metadata(current).id
		var program = menu.settings.genesis_pack
		if program.get("tile_types",{}).has(id):
			copy.genesis = WorldTiles.Pack.extract(program,"type/"+id)
			copy.id = id
			WorldTiles.rekey(copy,Types.identity(copy.name))
	exchange.publish(copy)


func _ask_remove():
	var d = source.get_item_metadata(current)
	if not world_mode:
		remove_dialog.dialog_text = "删除工坊中的「%s」？各世界已收录的地块保持不变。" % d.name
		remove_dialog.popup_centered()
		return
	remove_dialog.dialog_text = "删除本世界的「%s」及未应用的修改？工坊和已有存档会保留。" % d.name
	var recipe = menu.settings.tile_editor.recipe
	if recipe.get("types",{}).has(d.id):
		remove_dialog.dialog_text += "\n将同时从地图分布中移除，并用其余地块重新生成分布。" if recipe.choices.size()>1 else "\n这是最后一种分布地块，删除后地图将恢复原生地表。"
	remove_dialog.dialog_text += WorldTiles.References.note(menu.settings.frozen_draft(),["type/"+d.id])
	remove_dialog.dialog_text += _lost_sources(d.id)
	remove_dialog.popup_centered()


func _remove():
	var tile = source.get_item_metadata(current)
	var issue = WorldTiles.remove(menu.settings,tile.id) if world_mode else Library.edit_tile(tile)
	if issue:
		notice.text = issue
		return
	if return_to_overview: open(done)
	else: _finish({})


func leave():
	if wonder_studio and wonder_studio.visible: wonder_studio.leave()
	elif overview.visible: _finish({})
	else: _switch(-1)


func _finish(d):
	hide()
	done.call(d)


func _browse():
	_catalog(library_tab.selected)
	shared.popup_centered()


func _catalog(tab):
	catalog.clear()
	for i in range(1,source.item_count):
		var d = source.get_item_metadata(i)
		var origin = d.name
		if not tab:
			for key in d.attributes:
				var index = catalog.add_item("%s　·　%s　初值 %d" % [origin,key,d.attributes[key]])
				catalog.set_item_metadata(index,{"fields":{key:d.attributes[key]}})
		else:
			for rule in d.rules:
				var when = ""
				var needed = {rule.target:d.attributes[rule.target]}
				if rule.when:
					when = "%s %s %d 时，" % [rule.when,rule.sign,rule.threshold]
					if d.attributes.has(rule.when): needed[rule.when] = d.attributes[rule.when]
				var label = "%s　·　每 %d 年　%s%s%s %d" % [origin,rule.every,when,rule.target,rule.op,rule.amount]
				var index = catalog.add_item(label)
				catalog.set_item_metadata(index,{"fields":needed,"rule":rule})
	shared.get_ok_button().disabled = not catalog.item_count
	if catalog.item_count: catalog.select(0)


func _reuse():
	if not catalog.get_selected_items(): return
	var item = catalog.get_item_metadata(catalog.get_selected_items()[0])
	var keys = _keys()
	var missing = item.fields.keys().filter(func(key):return key not in keys)
	if "" in keys or fields.size()+missing.size()>Types.MAX_FIELDS or (item.has("rule") and rules.size()>=Types.MAX_RULES):
		notice.text = "请检查空白属性名，或腾出足够的属性和规律位置。"
		return
	for key in missing: _add_field(key,item.fields[key])
	if item.has("rule"): _add_rule(item.rule)
	notice.text = "已加入规律及所需属性。" if item.has("rule") else ("已加入属性。" if missing else "已有同名属性，保留当前初值。")
