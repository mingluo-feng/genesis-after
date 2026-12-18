extends Control
## 凡世诸界只负责选择与管理。预览和开局由世界设定处理，存档归属由 Records 读取。
const Library = preload("res://game/world/workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
const Templates = preload("res://game/world/world_templates.gd")
var templates_button
var template_dialog = AcceptDialog.new()
var starts = {}
var existing_worlds = ItemList.new()
var stock_mode = CheckBox.new()
var template_choices
var cover
var description
var existing_row
var existing_button
var template_notice
var from_workshop = false
var menu
var host
var panel
var selected = ""
var ids = {}
var worlds = {}
var rows = {}
var list
var scroll = ScrollContainer.new()
var caption
var introduction
var intro_scroll = ScrollContainer.new()
var intro_button
var intro_dialog = ConfirmationDialog.new()
var intro_field = TextEdit.new()
var intro_error
var status
var notice
var create_button
var import_button
var actions = PopupMenu.new()
var remove_dialog = ConfirmationDialog.new()
var name_dialog = ConfirmationDialog.new()
var name_field = LineEdit.new()
var name_error
var pending = {}
var recover
var orphans = []
var slots_by_id = {}
var visited = false


func build(parent):
	menu = parent
	host = menu.host
	panel = menu.settings
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	var shade = ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	shade.offset_right = 464
	shade.color = Color("061620e3")
	var col = host._box(self,true,false,10)
	col.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	col.offset_left = 52
	col.offset_right = 416
	col.offset_top = 58
	col.offset_bottom = -50
	var head = host._box(col,false,false,18)
	var back = menu.plain_button(head,"",menu.open)
	menu.set_icon(back,"back",32)
	back.tooltip_text = "返回主页  ·  Esc"
	menu._text(head,"凡世诸界",42,menu.WHITE).add_theme_font_override("font",menu.serif)
	panel._space(col,16)
	UI.rule(col)
	col.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	list = host._box(scroll,true,true,4)
	recover = menu.plain_button(col,"找回已移除世界的存档",_recover,17,UI.DIM)
	UI.rule(col)
	var tools = host._box(col,false,false,16)
	tools.custom_minimum_size.y = 55
	templates_button = menu.plain_button(tools,"从模板创建",choose_template,18,menu.MINT)
	tools.add_spacer(false)
	create_button = menu.plain_button(tools,"从空白创建",_create,18,menu.MINT)
	tools.add_spacer(false)
	import_button = menu.plain_button(tools,"导入世界",panel.transfer.choose.bind("library"),18,menu.MINT)
	var veil = TextureRect.new()
	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0,.33,.73,1])
	gradient.colors = PackedColorArray([Color("02151e00"),Color("02151e18"),Color("02151ee6"),Color("02151efa")])
	var texture = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2.DOWN
	veil.texture = texture
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	veil.offset_left = 464
	var detail = host._box(self,true,false,12)
	detail.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	detail.offset_left = 536
	detail.offset_right = -72
	detail.offset_bottom = -48
	detail.alignment = BoxContainer.ALIGNMENT_END
	var heading = host._box(detail,false,false,16)
	caption = menu._text(heading,"",46,menu.WHITE)
	caption.size_flags_horizontal = SIZE_EXPAND_FILL
	caption.add_theme_font_override("font",menu.serif)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intro_button = menu.plain_button(heading,"写简介",_edit_intro,17,menu.MINT)
	menu.set_icon(intro_button,"pencil",17)
	intro_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	intro_button.add_theme_constant_override("h_separation",8)
	detail.add_child(intro_scroll)
	intro_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	introduction = menu._text(intro_scroll,"",20,menu.PAPER)
	introduction.size_flags_horizontal = SIZE_EXPAND_FILL
	introduction.size_flags_vertical = SIZE_SHRINK_BEGIN
	introduction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	introduction.resized.connect(func(): intro_scroll.custom_minimum_size.y = minf(200,introduction.size.y))
	for label in [caption,introduction]:
		label.mouse_filter = MOUSE_FILTER_PASS
		label.add_theme_color_override("font_outline_color",Color("03141ea6"))
		label.add_theme_constant_override("outline_size",4)
	status = menu._text(detail,"",17,UI.DIM)
	status.custom_minimum_size.y = 42
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.rule(detail)
	var buttons = host._box(detail,false,false,60)
	buttons.custom_minimum_size.y = 78
	menu.resume = menu.plain_button(buttons,"继续演化",host._resume,25,menu.MINT)
	menu.new_game = menu.plain_button(buttons,"设置开局",_start,25,menu.MINT)
	menu.load_game = menu.plain_button(buttons,"读取存档",host._choose,25)
	notice = menu._text(detail,"",17,menu.PAPER)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.y = 28
	_build_dialogs()
	_build_templates()
	_world_titles()


func _build_templates():
	menu.add_child(template_dialog)
	UI.dialog(template_dialog,22)
	template_dialog.ok_button_text = "返回"
	var col = host._box(template_dialog,true,true,12)
	existing_row = host._box(col,false,false,18)
	existing_row.add_child(existing_worlds)
	existing_worlds.size_flags_horizontal = SIZE_EXPAND_FILL
	existing_worlds.custom_minimum_size = Vector2(272,336)
	existing_worlds.add_theme_font_size_override("font_size",20)
	existing_worlds.add_theme_constant_override("v_separation",15)
	UI.index_list(existing_worlds)
	existing_worlds.item_selected.connect(_describe_choice)
	existing_worlds.item_activated.connect(func(_index): _open_existing())
	var summary = host._box(existing_row,true,true,14)
	cover = TextureRect.new()
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.custom_minimum_size = Vector2(320,180)
	summary.add_child(cover)
	description = menu._text(summary,"",17,menu.PAPER)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.x = 310
	description.max_lines_visible = 3
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_spacer(false)
	existing_button = menu.plain_button(summary,"进入创作　→",_open_existing,21,menu.MINT)
	template_choices = host._box(col,true,true,12)
	menu._text(template_choices,"从模板创建新世界",21,menu.PAPER)
	stock_choice(template_choices,stock_mode)
	for title in Templates.STARTS:
		var spec = Templates.STARTS[title]
		UI.rule(template_choices)
		var row = host._box(template_choices,false,false,22)
		var button = menu.plain_button(row,title,_from_template.bind(title),22,menu.MINT)
		starts[title] = button
		button.custom_minimum_size = Vector2(128,72)
		var about = host._box(row,true,true,4)
		about.alignment = BoxContainer.ALIGNMENT_CENTER
		var names = spec.tiles.map(func(t): return t[1])
		menu._text(about,spec.theme+"　/　"+"、".join(names),18,menu.WHITE)
		var detail = menu._text(about,spec.description,16,UI.DIM)
		detail.custom_minimum_size.x = 432
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.rule(col)
	template_notice = menu._text(col,"",17,menu.PAPER)
	template_notice.custom_minimum_size.x = 600
	template_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _world_titles():
	ids = {}
	worlds = Library.list_entries("world",ids)
	var titles = worlds.keys()
	titles.sort()
	if "无名之地" in titles:
		titles.erase("无名之地")
		titles.push_front("无名之地")
	if selected not in titles: selected = titles.front() if titles else ""
	return titles


func choose_template():
	template_dialog.title = "世界模板"
	existing_row.hide()
	template_choices.show()
	template_notice.text = "模板自带地块、属性和分布。保存世界后，改动只属于这个世界。"
	template_dialog.popup_centered(Vector2i(680,0))


func choose_world():
	template_dialog.title = "我的世界"
	existing_worlds.clear()
	var titles = _world_titles()
	existing_row.visible = not titles.is_empty()
	template_choices.visible = titles.is_empty()
	for title in titles: existing_worlds.add_item(title)
	if titles:
		existing_worlds.select(titles.find(selected))
		_describe_choice(titles.find(selected))
		existing_worlds.ensure_current_is_visible.call_deferred()
	else: template_notice.text = "暂无世界。可选择模板开始，也可以返回工坊点「从空白创建」。"
	template_dialog.popup_centered(Vector2i(680,0))


func _describe_choice(index):
	var plan = worlds[existing_worlds.get_item_text(index)]
	var profile = plan.get("profile",{})
	if Library.Profile.problem(profile): profile = {}
	cover.texture = Library.Profile.picture(profile,menu.world_picture)
	description.text = profile.get("description","")
	description.tooltip_text = description.text
	var tiles = plan.get("world_tiles",{}).merged(plan.get("generator",{}).get("types",{}))
	var terrain = "基础地块 %d 种" % tiles.size() if tiles else "原生地表"
	template_notice.text = "%s　　种族 %d 个　　国家 %d 个　　已选 %d 个参演" % [
		terrain,plan.get("world_species",{}).size(),plan.bundled.size(),Library.Openings.default_roster(plan).size()]


func _open_existing():
	if not existing_worlds.is_anything_selected(): return
	var title = existing_worlds.get_item_text(existing_worlds.get_selected_items()[0])
	var plan = worlds[title].duplicate(true)
	var issue = panel.presets.world_problem(plan)
	if issue:
		template_notice.text = issue
		return
	selected = title
	template_dialog.hide()
	panel.open("edit",panel.presets.world_plan(plan))


static func stock_choice(parent,choice):
	parent.add_child(choice)
	UI.check(choice)
	choice.text = "将模板资源设为可消耗的地块库存"
	choice.tooltip_text = "勾选后在基础地块中编辑库存和每年补充量。取消则使用独立的世界属性和演化规律。"


# 只在新建时展开，避免改写玩家已编辑的世界属性和指标。
static func stock_template(defaults,title):
	var plan = Templates.create(defaults,title)
	for row in Templates.STARTS[title].tiles:
		var tile = plan.world_tiles[Templates.Types.identity(row[1])]
		tile.attributes[row[2]] = row[3]
		if row.size()>5: tile.attributes.merge(row[5])
		if row[4]>0:
			tile.rules.append({"enabled":true,"every":1,"when":row[2],"sign":"<","threshold":row[3],
				"target":row[2],"op":"增加","amount":row[4]})
		plan.generator.types[tile.id] = tile.duplicate(true)
	plan.erase("genesis")
	plan.erase("local_views")
	return plan


func _from_template(title,stock=null):
	if menu.shelf.visible and menu.shelf.kind=="world":
		menu.shelf.hide()
		panel.return_library = true
	template_dialog.hide()
	var consume = stock_mode.button_pressed if stock==null else stock
	panel.open("create",stock_template(panel.defaults,title) if title and consume else Templates.create(panel.defaults,title))


func _build_dialogs():
	add_child(actions)
	actions.add_theme_font_size_override("font_size",18)
	actions.add_theme_constant_override("v_separation",16)
	actions.add_theme_stylebox_override("panel",UI.surface(UI.GLASS,12,8))
	actions.add_theme_stylebox_override("hover",UI.surface(Color("19434a"),6,4))
	actions.add_theme_color_override("font_hover_color",menu.MINT)
	for title in ["编辑世界","复制世界","导出世界","删除世界"]: actions.add_item(title)
	actions.id_pressed.connect(_manage)
	add_child(remove_dialog)
	UI.dialog(remove_dialog,20)
	remove_dialog.title = "删除世界"
	remove_dialog.ok_button_text = "删除"
	remove_dialog.cancel_button_text = "取消"
	remove_dialog.confirmed.connect(_remove)
	add_child(name_dialog)
	UI.dialog(name_dialog,20)
	name_dialog.dialog_hide_on_ok = false
	name_dialog.cancel_button_text = "取消"
	var col = host._box(name_dialog,true,true)
	col.add_child(name_field)
	name_field.max_length = 24
	name_field.custom_minimum_size = Vector2(410,44)
	name_field.add_theme_font_size_override("font_size",19)
	name_error = menu._text(col,"",16,"ffb391")
	name_dialog.register_text_enter(name_field)
	name_dialog.confirmed.connect(_save_copy)
	name_dialog.canceled.connect(func(): pending = {})
	add_child(intro_dialog)
	UI.dialog(intro_dialog,22)
	UI.button(intro_dialog.get_cancel_button(),false)
	intro_dialog.dialog_hide_on_ok = false
	intro_dialog.ok_button_text = "保存"
	intro_dialog.cancel_button_text = "取消"
	var body = host._box(intro_dialog,true,true,10)
	Library.Profile.build_description(host,body,intro_field,intro_dialog)
	intro_field.custom_minimum_size = Vector2(520,200)
	intro_error = menu._text(body,"",16,"ffb391")
	intro_dialog.confirmed.connect(_save_intro)


func _edit_intro():
	intro_dialog.title = selected
	intro_field.text = introduction.text
	intro_error.text = ""
	intro_dialog.popup_centered()
	intro_field.grab_focus()


func _save_intro():
	var plan = worlds[selected]
	var value = intro_field.text.strip_edges()
	var issue = Library.update_description(selected,current_id(),plan.get("profile",{}),value)
	if issue:
		intro_error.text = issue
		return
	plan.get_or_add("profile",{"name":selected}).description = value
	intro_dialog.hide()
	_show_intro(value)


func _show_intro(value):
	introduction.text = value
	introduction.visible = not value.is_empty()
	intro_scroll.visible = introduction.visible
	intro_scroll.scroll_vertical = 0
	intro_button.text = "写简介" if value.is_empty() else "编辑简介"


func open():
	from_workshop = false
	menu.home.hide()
	menu.workshop.hide()
	menu.art_shade.modulate.a = .25
	show()
	var titles = _world_titles()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	for title in titles:
		var row = HBoxContainer.new()
		list.add_child(row)
		var pick = menu.plain_button(row,title,_select.bind(title),22)
		pick.custom_minimum_size.y = 66
		pick.size_flags_horizontal = SIZE_EXPAND_FILL
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text = true
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pick.tooltip_text = pick.text
		var more = menu.plain_button(row,"⋯",_options.bind(title),26)
		more.tooltip_text = "管理"+pick.text
		rows[title] = pick
	orphans.clear()
	var slots = host.Records.slots()
	slots_by_id.clear()
	for id in ids.values(): slots_by_id[id] = []
	for slot in slots:
		var id = host.Records.slot_world(slot)
		slots_by_id.get(id,orphans).append(slot)
	recover.visible = not orphans.is_empty()
	if not visited:
		var recent = host.sim.world_id if host.frame else (host.Records.slot_world(slots.front()) if slots else "")
		if recent in slots_by_id: selected = ids.find_key(recent)
	visited = true
	if not rows:
		caption.text = "暂无世界"
		intro_button.hide()
		_show_intro("从左下角创建世界或导入世界包，开始新的演化。")
		status.text = ""
		notice.text = menu.conversion_notice
		menu.art.texture = menu.world_picture
		for button in [menu.resume,menu.new_game,menu.load_game]:
			button.disabled = true
			button.hide()
		return
	_select(selected)
	_reveal.call_deferred()


func _reveal():
	if visible and rows.has(selected): scroll.ensure_control_visible(rows[selected])


func current_id():
	return ids.get(selected,"")


func _select(title):
	selected = title
	for key in rows:
		var button = rows[key]
		var style = StyleBoxFlat.new()
		style.bg_color = Color("82efd01a") if key==title else Color.TRANSPARENT
		style.border_width_left = 3 if key==title else 0
		style.border_color = menu.MINT
		style.content_margin_left = 17
		for state in ["normal","hover","pressed","focus"]: button.add_theme_stylebox_override(state,style)
		button.add_theme_color_override("font_color",menu.MINT if key==title else menu.WHITE)
	var data = worlds.get(title,{})
	var profile = data.get("profile",{})
	intro_button.visible = not data.has("profile") or not Library.Profile.problem(profile)
	if not intro_button.visible: profile = {}
	menu.art.texture = Library.Profile.picture(profile,menu.world_picture)
	caption.text = profile.get("name",title)
	caption.tooltip_text = caption.text
	_show_intro(profile.get("description",""))
	var current = host.frame and host.sim.world_id==ids[title]
	var slots = slots_by_id[ids[title]]
	menu.resume.disabled = not current and not slots
	menu.resume.tooltip_text = "返回当前对局" if current else ("读取最近的存档" if slots else "尚无对局")
	menu.load_game.disabled = slots.is_empty()
	menu.new_game.disabled = data.get("map_pending",false)
	menu.new_game.tooltip_text = "请先编辑世界并制作地图" if menu.new_game.disabled else ""
	menu.new_game.show()
	menu.new_game.add_theme_color_override("font_color",menu.MINT if menu.resume.disabled else menu.WHITE)
	menu.resume.visible = not menu.resume.disabled
	menu.load_game.visible = not menu.load_game.disabled
	status.text = "%d 份存档" % slots.size() if slots else "尚无存档"
	if current:
		status.text = "当前对局  ·  "+host.calendar.date(host.sim.turn if host.sim.hand else host.sim.turn-1)+"     /     " + status.text
	elif slots:
		status.text += "     /     最近保存  "+host.Records.slot_key(slots.front()).left(10)
	notice.text = "当前对局尚未保存。" if host.dirty else menu.conversion_notice


func _options(title):
	_select(title)
	var more = rows[title].get_parent().get_child(-1)
	actions.position = Vector2i(more.get_global_rect().end)
	actions.popup()


func _manage(action):
	match action:
		0: _open_plan("edit")
		1:
			var data = worlds[selected].duplicate(true)
			var issue = panel.presets.world_problem(data)
			if issue:
				notice.text = issue
				return
			ask_name(data,selected,false)
		2: _open_plan("export")
		3:
			remove_dialog.dialog_text = "删除「%s」的世界设定？已有存档会保留，可在列表下方找回。" % selected
			remove_dialog.popup_centered()


var importing_package = false


func ask_name(data,title,importing):
	importing_package = importing
	pending = data
	name_dialog.title = "导入世界" if importing else "复制世界"
	name_dialog.ok_button_text = "导入" if importing else "复制"
	name_error.text = ""
	var suffix = "" if importing and title not in ids else "副本"
	name_field.text = title.left(24-suffix.length())+suffix
	name_dialog.popup_centered()
	name_field.select_all()
	name_field.grab_focus()


func _save_copy():
	var title = name_field.text.strip_edges()
	var profile = pending.get("profile",{"description":""})
	if not profile is Dictionary:
		name_error.text = "世界资料格式无效"
		return
	profile = profile.duplicate()
	profile.name = title
	var issue = Library.Profile.problem(profile)
	if not issue:
		pending.profile = profile
		issue = Library.save("world",title,pending,"","",{"source":"导入" if importing_package else "本机"})
	if issue:
		name_error.text = issue
		return
	name_dialog.hide()
	pending = {}
	selected = title
	if menu.shelf.visible and menu.shelf.kind=="world": menu.shelf._locate(title)
	else: open()


func _remove():
	var issue = Library.remove_world(selected,ids[selected])
	if issue:
		notice.text = issue
		return
	selected = ""
	open()


func _recover():
	host._choose(orphans)


func make_map():
	var plan = Templates.create(panel.defaults,"")
	for tile in Templates.Types.natural():
		plan.get_or_add("world_tiles",{})[tile.id] = tile.duplicate(true)
	panel.open("create",plan)
	panel.open_generation()


func _create():
	panel.open("create",Templates.create(panel.defaults,""))


func _start():
	_open_plan("play")


func _open_plan(source):
	if not worlds.has(selected): return
	var saved = worlds[selected]
	var issue = panel.presets.world_problem(saved)
	if issue:
		notice.text = issue
		return
	panel.open(source,panel.presets.world_plan(saved.duplicate(true)))
