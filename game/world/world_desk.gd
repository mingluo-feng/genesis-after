extends RefCounted
## 总览只读当前草稿，操作仍交给世界设定和各编辑器。
const UI = preload("res://game/ui/observer_style.gd")
const Templates = preload("res://game/world/world_templates.gd")
var panel
var menu
var directory
var guide
var advice
var next_step
var save_copy
var buttons = {}
var switch_dialog = ConfirmationDialog.new()
var sections = {}
var toggles = {}
var template_details = []
var template_grid
var template_toggle
var template_heading
var template_box
var template_buttons = {}
var template_dialog = ConfirmationDialog.new()
var stock_mode = CheckBox.new()
var pending_template = ""


func build(settings,column):
	panel = settings
	menu = panel.menu
	directory = panel._scroll(column)
	var body = panel.host._box(directory,true,true,0)
	var head = panel.host._box(body,false,false,10)
	buttons["世界资料"] = _action(head,"世界资料",panel.profile.edit,"pencil")
	buttons["切换世界"] = _action(head,"切换世界",switch_dialog.popup_centered,"swap")
	panel.add_child(switch_dialog)
	UI.dialog(switch_dialog,20)
	switch_dialog.title = "切换世界"
	switch_dialog.dialog_text = "切换将放弃当前未保存的修改。要保留修改，请先返回总览保存世界。"
	switch_dialog.ok_button_text = "放弃并切换"
	switch_dialog.cancel_button_text = "继续编辑"
	switch_dialog.confirmed.connect(func():
		panel.hide()
		menu.open_workshop()
		menu.worlds.choose_world())
	var group = _group(body,"世界设定",false)
	_pair(group,"世界属性",panel._show_attributes,"地块法则",panel._edit_laws)
	_pair(group,"种族与国家",panel._edit_civil,"自动演化",func(): panel.auto_editor.edit(panel.auto_policy))
	_pair(group,"环境适应",func(): panel.habitat_editor.edit(panel.habitat_pack,panel.frozen_draft()),"用地与设施",func(): panel.entity_editor.edit(panel.entity_pack))
	_pair(group,"世界产业",panel.production_editor.edit,"世界基底",panel.basis_editor.edit)
	buttons["世界基底"].tooltip_text = "资源、成长点、能力、效果、行动与自动决策"
	buttons["资源关联与分配"] = _action(group,"资源关联与分配",panel._tab.bind(2),"book")
	group = _group(body,"世界内容")
	_pair(group,"从库中导入",menu.shelf.open.bind("通用特性库",panel),"演化规律",menu.shelf.edit_world.bind(panel))
	_pair(group,"基础地块",menu.edit_tile,"实体",open_wonders)
	_pair(group,"种族",panel._edit_roster.bind(true),"国家",panel._edit_roster.bind(false))
	buttons["世界内容库"] = _action(group,"世界内容库",_library,"book")
	group = _group(body,"地图")
	buttons["地图生成"] = _action(group,"地图制作",panel.open_generation,"atlas")
	buttons["真实视图"] = _action(group,"地图与图层",panel.real_editor.open,"atlas")
	group = _group(body,"开局")
	buttons["开局方案"] = _action(group,"开局方案",panel.openings.picker.open.bind("opening",true),"book")
	_pair(group,"适配检查",panel._show_fit,"试跑三年",panel.presets.trial)
	guide = UI.sheet(panel,20,Color("071c26ef"))
	guide.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	guide.anchor_left = 1
	guide.offset_top = 40
	var card = panel.host._box(guide,true,true,10)
	var bar = panel.host._box(card,false,false,14)
	menu._text(bar,"世界总览",20,menu.MINT)
	bar.add_spacer(false)
	save_copy = menu.plain_button(bar,"另存副本",_save_copy,16,menu.PAPER)
	buttons["导出世界包"] = menu.plain_button(bar,"导出世界包",panel.transfer.choose.bind("export"),16,menu.PAPER)
	advice = menu._text(card,"",17,menu.WHITE)
	advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	advice.custom_minimum_size.x = 320
	next_step = menu.plain_button(card,"",_next,18,menu.MINT)
	next_step.alignment = HORIZONTAL_ALIGNMENT_LEFT
	panel.surface_choices(card)
	_templates(card)
	panel.map_readiness_changed.connect(refresh)
	display(false)


func _save_copy():
	if panel.map_pending and panel.entry=="edit": panel.presets.update_world()
	else: panel.presets.ask("world")


func _action(parent,title,callback,icon):
	var button = UI.action(parent,title,callback,0,18,icon)
	button.focus_mode = Control.FOCUS_ALL
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 44
	button.add_theme_stylebox_override("normal",UI.surface(Color("10313d"),9,8,Color("417078")))
	button.add_theme_stylebox_override("hover",UI.surface(Color("15464f"),9,8,UI.MINT))
	button.add_theme_stylebox_override("pressed",UI.surface(Color("0a222e"),9,8,UI.MINT))
	button.add_theme_stylebox_override("focus",UI.surface(Color.TRANSPARENT,9,8,UI.MINT))
	button.add_theme_color_override("icon_normal_color",UI.MINT)
	return button


func _templates(card):
	template_box = panel.host._box(card,true,false,10)
	UI.rule(template_box)
	var head = panel.host._box(template_box,false,false,8)
	template_heading = menu._text(head,"世界模板",19,UI.MINT)
	template_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	template_toggle = menu.plain_button(head,"切换模板　＋",_toggle_templates,17,UI.MINT)
	template_toggle.toggle_mode = true
	head.add_spacer(false)
	template_buttons[""] = UI.action(head,"从空白开始",_choose_template.bind(""),0,16,"plus")
	var icons = {"自然":"grain","奇幻":"moon","修仙":"mountain","机械":"industry"}
	menu.worlds.stock_choice(template_box,stock_mode)
	var grid = GridContainer.new()
	template_grid = grid
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	template_box.add_child(grid)
	for title in Templates.STARTS:
		var spec = Templates.STARTS[title]
		var button = _action(grid,"",_choose_template.bind(title),"")
		template_buttons[title] = button
		button.custom_minimum_size.y = 84
		button.tooltip_text = spec.description
		var col = panel.host._box(button,true,false,6)
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 12
		col.offset_right = -12
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row = panel.host._box(col,false,false,8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.seal(row,21).texture = UI.Icons.icon(icons.get(spec.theme,"atlas"),21,"#79dac7")
		menu._text(row,title,18,UI.WHITE)
		var resources = {}
		for tile in spec.tiles:
			resources[tile[2]] = true
			if tile.size()>5: resources.merge(tile[5])
		menu._text(col," · ".join(resources.keys()),15,UI.DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var detail = menu._text(col,spec.description,16,UI.WHITE)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		template_details.append(detail)
	panel.add_child(template_dialog)
	UI.dialog(template_dialog,20)
	template_dialog.cancel_button_text = "继续编辑"
	template_dialog.confirmed.connect(func():
		template_toggle.set_pressed_no_signal(false)
		menu.worlds._from_template(pending_template,stock_mode.button_pressed))


func _toggle_templates():
	_layout_guide()


func _choose_template(title):
	pending_template = title
	var description = "从空白开始，地块、属性、种族和国家都留空。"
	if title:
		var spec = Templates.STARTS[title]
		description = spec.description+"\n地块　"+"、".join(spec.tiles.map(func(tile): return tile[1]))
		if stock_mode.button_pressed: description += "\n资源将写入基础地块库存。"
		description += "\n包含原生地表属性和初始候选阵容，尚未选择参演国家。"
	template_dialog.title = "使用「%s」" % title if title else "从空白开始"
	template_dialog.dialog_text = description+"\n\n将替换当前草稿，未保存的修改会丢失。"
	template_dialog.ok_button_text = "使用模板" if title else "新建空白世界"
	template_dialog.popup_centered()


func _group(parent,title,expanded=true):
	panel._space(parent,8)
	UI.rule(parent)
	var button = menu.plain_button(parent,title,_toggle.bind(title),18,menu.MINT)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 41
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_theme_constant_override("icon_max_width",16)
	toggles[title] = button
	sections[title] = panel.host._box(parent,true,false,0)
	_expand(title,expanded)
	return sections[title]


func _toggle(title):
	_expand(title,not sections[title].visible)


func _expand(title,on):
	sections[title].visible = on
	toggles[title].icon = UI.Icons.icon("minus" if on else "plus",16,"#93e8cf")
	toggles[title].tooltip_text = ("收起" if on else "展开")+title


func _layout_guide():
	var blank = panel.map_pending and panel.entry=="create"
	guide.anchor_left = .5 if blank else 1.0
	guide.anchor_right = guide.anchor_left
	guide.offset_left = -164 if blank else -415
	guide.offset_right = 564 if blank else -44
	guide.offset_top = 105 if blank else 40
	guide.offset_bottom = guide.offset_top
	template_heading.visible = blank
	template_toggle.visible = not blank
	template_buttons[""].visible = not blank or panel.world_tiles or panel.world_species or panel.candidates
	template_grid.visible = blank or template_toggle.button_pressed
	stock_mode.visible = template_grid.visible
	template_toggle.text = "切换模板　－" if template_toggle.button_pressed else "切换模板　＋"
	for detail in template_details: detail.visible = blank
	for title in Templates.STARTS:
		template_buttons[title].custom_minimum_size.y = 135 if blank else 84


func _pair(parent,a,first,b,second):
	var row = panel.host._box(parent,false,false,12)
	for item in [[a,first],[b,second]]:
		var button = menu.plain_button(row,item[0],item[1],19)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 41
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		buttons[item[0]] = button


func open_wonders():
	if not panel.map_ready: return
	menu.edit_tile()
	menu.tile_studio.open_wonders()


func _library():
	menu.contents.open("tile",panel)


func display(on):
	directory.visible = on
	guide.visible = on
	if on: refresh()


func refresh(catalog=null):
	if not directory or not directory.visible or panel.updating: return
	var draft = panel._draft()
	if not catalog: catalog = panel.Catalog.new(draft)
	template_box.visible = panel.entry=="create"
	_layout_guide()
	save_copy.disabled = not panel.map_ready and not panel.map_pending
	save_copy.text = "保存空白世界" if panel.map_pending else "另存副本"
	buttons["切换世界"].visible = panel.entry=="edit"
	panel.heading.text = panel.profile.data.get("name","未命名世界")
	panel.heading.tooltip_text = panel.heading.text
	buttons["基础地块"].text = "基础地块　%d 种" % panel.world_tiles.size()
	buttons["基础地块"].tooltip_text = "本世界地块库收录的类型数量。地图下方显示实际区域数。"
	buttons["世界属性"].text = "世界属性　%d" % (catalog.entries.size()+panel.genesis_pack.get("defs",{}).size())
	buttons["世界属性"].tooltip_text = catalog.source_summary()
	buttons["种族"].text = "种族　%d" % panel.world_species.size()
	buttons["种族"].tooltip_text = "本世界的全部种族。编辑后，引用它的国家会同步更新。"
	buttons["国家"].text = "国家　参演 %d/%d" % [draft.roster.size(),panel.candidates.size()]
	var landed = panel.candidates.values().filter(panel.Packs.needs_capital).size()
	buttons["国家"].tooltip_text = "候选名单中有 %d 个有国土国家和 %d 个无国土国家。\n在「开局方案」勾选参演国家。" % [landed,panel.candidates.size()-landed]
	if not panel.candidates:
		buttons["国家"].text = "国家　0"
		buttons["国家"].tooltip_text = "名单为空。可以新建国家或导入名单。"
	buttons["实体"].text = "实体　%d" % panel.wonder_pack.get("definitions",{}).size()
	for title in ["实体","地块法则","种族与国家"]:
		buttons[title].disabled = not panel.map_ready
	buttons["开局方案"].disabled = not panel.map_ready
	buttons["资源关联与分配"].disabled = not panel.map_ready
	for key in ["试跑三年","适配检查"]:
		buttons[key].tooltip_text = panel.hint.text if panel.trial_button.disabled else ""
	buttons["适配检查"].disabled = panel.fit_button.disabled or not panel.map_ready
	var opening = panel.collection.get("opening",{})
	var title = panel.openings.Plans.primary(opening)
	buttons["开局方案"].text = "开局方案" + ("　·　"+title.left(9) if title else "")
	buttons["开局方案"].tooltip_text = "试跑与适配检查使用默认方案「%s」。"%title if title else ""
	var detail = "已选 %d 国参演　·　已放置 %d 个实体" % [draft.roster.size(),panel.wonder_pack.get("seeds",{}).size()]
	detail += "\n"+catalog.source_summary()
	if panel.map_pending and not panel.world_tiles:
		var tip = "从地形底图自动分组，或手动添加地块。"
		if panel.entry=="create": tip += "也可以直接选用下面的模板。"
		_suggest("从空白开始",tip,"地图生成")
	elif panel.map_pending:
		_suggest("已收录 %d 种基础地块" % panel.world_tiles.size(),"选择地块分组，设置数量和分布，再生成地图。","地图生成")
	elif catalog.issues:
		_suggest(detail,catalog.issues[0].left(58),"世界属性")
	elif not panel.world_tiles:
		_suggest(detail,"可以新建地块，或从工坊批量添加。","基础地块")
	elif not draft.get("generator",{}).get("types",{}):
		_suggest(detail,"已收录 %d 种地块。到「地图制作」配置分组和数量。" % panel.world_tiles.size(),"地图生成")
	elif not catalog.entries:
		_suggest(detail,"在地块上定义属性，或在「世界属性」加入原生地表读数。","世界属性")
	elif not panel.world_species:
		_suggest(detail,"地块已提供环境属性。可以据此设计种族的耐受、需求与响应。","种族")
	elif not panel.candidates:
		_suggest(detail,"先新建国家，选择居民。","国家")
	elif not draft.roster:
		_suggest(detail,"选择参演国家，安排各国的出发地。","开局方案")
	else:
		_suggest(detail,"检查出生地与资源供应，或试跑三年。试跑不会推进正式对局。","开局方案" if panel.trial_button.disabled else "试跑三年")


func _suggest(detail,text,target):
	advice.text = detail+"\n\n"+text
	next_step.text = ("地图制作" if target=="地图生成" else target)+"　→"
	next_step.set_meta("target",target)
	next_step.disabled = buttons[target].disabled


func _next():
	var target = next_step.get_meta("target")
	for title in sections:
		if sections[title].is_ancestor_of(buttons[target]): _expand(title,true)
	buttons[target].pressed.emit()
