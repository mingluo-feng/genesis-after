extends MarginContainer
const Works = preload("res://game/world/works.gd")
const UI = preload("observer_style.gd")
const L = Works.L
const K = Works.K
var categories = Works.CATEGORIES.duplicate(true)
var verify_button
var illustration = TextureRect.new()
var menu
var panel
var category = OptionButton.new()
var subtype = OptionButton.new()
var hosts = OptionButton.new()
var list = ItemList.new()
var title = LineEdit.new()
var source = CodeEdit.new()
var note
var heading
var save
var load_button
var extract
var collection
var attributes
var builder
var field = LineEdit.new()
var type = OptionButton.new()
var base = LineEdit.new()
var delta = LineEdit.new()
var kind
var works = {}
var editing = false
var original = {}
var preview = RichTextLabel.new()
var map_preview = preload("work_map_preview.gd").new()
var map_toggle
var toggle
var selected_name = ""
var result_text = ""
var initial = LineEdit.new()
var composer = preload("res://game/editors/evolution/genesis_rule.gd").new()
var compose
var example
var manager = preload("res://game/editors/evolution/genesis_holders.gd").new()
var manage
var samples
var design
var data_before = {}
var back_kind = ""
var owner_key = ""
var edit_button
var narrative_form
var voice_form
var confirm_delete = ConfirmationDialog.new()
var pending_delete = {}
var options = preload("res://game/editors/evolution/work_options.gd").new()

var transfer = preload("work_transfer.gd").new()
var index_data = {}
var search = LineEdit.new()
var sort_by = OptionButton.new()
var origin = OptionButton.new()
var favorites = {}
var new_button
var derive
var manage_row
var use_draft
var choose_action = Callable()
var already = []
var native
var unsaved = ConfirmationDialog.new()
var pending_action = Callable()
var baseline = ""
var context = PopupMenu.new()
var details_dialog = ConfirmationDialog.new()
var fields = {}
var details_target = ""
var shortcut
var last_saved = ""
var reveal
var attachment
var return_focus
var standalone
var original_label = ""
var parent_baseline = ""
var verb_text = ""
var reference_space = {}
var trial_button
var choose_space
var save_as

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("071923"))

func build(parent):
	menu = parent
	categories["通用特性库"]["surface_feature"] = "地块特性"
	categories["世界库"] = {"world":"世界"}
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: add_theme_constant_override("margin_"+side,44)
	var col = menu.host._box(self,true,true,18)
	var bar = menu.host._box(col,false,false,18)
	menu.set_icon(menu.plain_button(bar,"",close),"back",30)
	heading = menu._text(bar,"作品库",32,menu.WHITE)
	bar.add_spacer(false)
	for widget in [category,subtype,hosts]:
		bar.add_child(widget)
		widget.add_theme_font_size_override("font_size",18)
		widget.custom_minimum_size = Vector2(185,44)
		widget.fit_to_longest_item = false
	for label in categories: category.add_item(label)
	category.item_selected.connect(_switch_category)
	subtype.item_selected.connect(_switch_kind)
	new_button = menu.plain_button(bar,"＋ 新建",_create,19,menu.MINT)
	shortcut = menu.host._box(col,false,false,18)
	for key in categories["地图库"]:
		menu.plain_button(shortcut,"＋ 新建"+categories["地图库"][key],_create_map.bind(key),17,menu.MINT)
	var row = menu.host._box(col,false,true,22)
	var sidebar = menu.host._box(row,true,true,12)
	sidebar.custom_minimum_size.x = 335
	sidebar.add_child(search)
	search.placeholder_text = "搜索作品、简介、作者或标签"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 38
	search.text_changed.connect(func(_v):_filter())
	var filters = menu.host._box(sidebar,false,false,8)
	for item in [origin,sort_by]:
		filters.add_child(item)
		item.size_flags_horizontal = SIZE_EXPAND_FILL
		item.item_selected.connect(func(_i):_filter())
	for item in ["全部来源","本机","导入","收藏","随附"]: origin.add_item(item)
	for item in ["按名称","最近创建","最近修改"]: sort_by.add_item(item)
	reveal = menu.plain_button(sidebar,"显示刚保存的作品",_reveal,16,menu.MINT)
	reveal.hide()
	sidebar.add_child(list)
	UI.index_list(list)
	list.add_theme_font_size_override("font_size",19)
	list.add_theme_constant_override("v_separation",14)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.item_selected.connect(_select)
	list.multi_selected.connect(func(i,on):
		if on: _select(i)
		if list.get_selected_items().size()>1: note.text = "已选 %d 件 · Ctrl 增减，Shift 连选"%list.get_selected_items().size())
	list.item_activated.connect(func(i):
		if selected_name==list.get_item_text(i): _edit_selected())
	list.allow_rmb_select = true
	list.item_clicked.connect(func(_i,_pos,button):
		if button==MOUSE_BUTTON_RIGHT and not choose_action.is_valid():
			context.position = Vector2i(get_global_mouse_position())
			context.popup())
	add_child(context)
	for label in ["编辑","在此基础上新建","重命名与资料","收藏 / 取消收藏","导出","删除"]: context.add_item(label)
	context.id_pressed.connect(func(i):[_edit_selected,_derive,_details,_favorite,_export,_ask_delete][i].call())
	var footer = menu.host._box(sidebar,false,false,14)
	derive = menu.plain_button(footer,"在此基础上新建",_derive,17,menu.MINT)
	menu.plain_button(footer,"导入",_import_file,17)
	menu.plain_button(footer,"导出",_export,17)
	manage_row = menu.host._box(sidebar,false,false,16)
	menu.plain_button(manage_row,"重命名与资料",_details,17)
	menu.plain_button(manage_row,"收藏",_favorite,17)
	menu.plain_button(manage_row,"删除",_ask_delete,17)
	add_child(transfer)
	transfer.build(menu.settings)
	transfer.finished.connect(func(msg,label):
		if label: _locate(label)
		note.text = msg)
	add_child(unsaved)
	UI.dialog(unsaved,18)
	unsaved.dialog_text = "当前草稿尚未保存。"
	unsaved.ok_button_text = "保存"
	unsaved.cancel_button_text = "继续编辑"
	unsaved.add_button("放弃修改",true,"discard")
	unsaved.confirmed.connect(func():
		if _save() and not choose_action.is_valid(): pending_action.call())
	unsaved.custom_action.connect(func(_action):
		unsaved.hide()
		baseline = ""
		pending_action.call())
	add_child(details_dialog)
	UI.dialog(details_dialog,18)
	details_dialog.title = "作品资料 · 不改变内部名称"
	var inputs = VBoxContainer.new()
	details_dialog.add_child(inputs)
	for key in ["title","description","author","tags"]:
		var input = LineEdit.new()
		input.custom_minimum_size = Vector2(430,42)
		input.placeholder_text = {"title":"作品标题","description":"简介","author":"作者","tags":"标签"}[key]
		input.max_length = 24 if key=="title" else 240
		inputs.add_child(input)
		fields[key] = input
	details_dialog.confirmed.connect(_change_details)
	add_child(confirm_delete)
	UI.dialog(confirm_delete,18)
	confirm_delete.confirmed.connect(_delete)
	var sheet = UI.sheet(row,22)
	sheet.size_flags_horizontal = SIZE_EXPAND_FILL
	sheet.size_flags_stretch_ratio = 2.5
	var body = menu.host._box(sheet,true,true,14)
	var line = menu.host._box(body,false,false,16)
	line.add_child(title)
	title.placeholder_text = "作品名称"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size",20)
	title.max_length = 24
	toggle = menu.plain_button(line,"编辑源码",_toggle,18,menu.MINT)
	extract = menu.plain_button(line,"从世界提取",_extract,18)
	compose = menu.plain_button(line,"组合动作",_compose,18,menu.MINT)
	example = menu.plain_button(line,"载入示例",_example,18)
	manage = menu.plain_button(line,"时间与装配",_manage,17,menu.MINT)
	design = menu.plain_button(line,"属性与规律",_design,17,menu.MINT)
	samples = menu.plain_button(line,"样例",_samples,17)
	edit_button = menu.plain_button(line,"编辑作品",_edit_selected,18,menu.MINT)
	add_child(options)
	options.build(self)
	add_child(manager)
	manager.build(self)
	add_child(composer)
	composer.build(self)
	builder = menu.host._box(body,false,false,9)
	for widget in [field,type,base,initial,delta]:
		builder.add_child(widget)
		widget.custom_minimum_size = Vector2(116,40)
		widget.add_theme_font_size_override("font_size",16)
	for name in ["整数","实数","布尔","文本","枚举"]: type.add_item(name)
	field.placeholder_text = "属性名"
	base.placeholder_text = "空基准或无"
	initial.placeholder_text = "持有者初值"
	delta.placeholder_text = "每年增加"
	type.item_selected.connect(func(i):
		delta.visible = i<2 or i==4
		delta.placeholder_text = "枚举项用、分隔" if i==4 else "每年增加")
	attributes = menu.plain_button(builder,"加入属性",_attribute,17,menu.MINT)
	body.add_child(illustration)
	illustration.custom_minimum_size.y = 128
	illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	body.add_child(map_preview)
	body.add_child(preview)
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(preview,19)
	body.add_child(source)
	source.size_flags_vertical = SIZE_EXPAND_FILL
	source.add_theme_font_size_override("font_size",16)
	source.gutters_draw_line_numbers = true
	source.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var actions = menu.host._box(body,false,false,19)
	save = menu.plain_button(actions,"保存作品",_save,19,menu.MINT)
	save_as = menu.plain_button(actions,"另存为",_save_as,17)
	map_toggle = menu.plain_button(actions,"查看参数",_toggle_map,18)
	choose_space = menu.plain_button(actions,"选母图试铺",func():menu.pick_work("space","试铺",_trial_fill),17,menu.MINT)
	trial_button = menu.plain_button(actions,"选地块试跑",func():menu.pick_work("tile","试跑",_trial_on),17,menu.MINT)
	verify_button = menu.plain_button(actions,"校验与试跑",_verify,18)
	use_draft = menu.plain_button(actions,"仅用于本次草稿",_use_draft,17,menu.MINT)
	attachment = menu.plain_button(actions,"装配特性",_attach,17,menu.MINT)
	actions.add_spacer(false)
	load_button = menu.plain_button(actions,"加入世界",_apply,19,menu.MINT)
	note = menu._text(col,"",18,menu.PAPER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hide()

func open(label,world=null):
	unsaved.hide()
	panel = world
	baseline = ""
	search.clear()
	origin.select(0)
	sort_by.select(0)
	favorites = {}
	if FileAccess.file_exists(L.ROOT+"favorites.json"):
		var prefs = JSON.parse_string(FileAccess.get_file_as_string(L.ROOT+"favorites.json"))
		if prefs is Dictionary: favorites = prefs
	back_kind = ""
	editing = false
	menu.workshop.hide()
	category.set_item_disabled(categories.size()-1,panel!=null)
	category.visible = panel!=null
	subtype.show()
	hosts.visible = panel!=null
	load_button.visible = panel!=null
	extract.visible = panel!=null
	save.show()
	list.get_parent().show()
	title.show()
	hosts.clear()
	if panel:
		_host("世界","world")
		for id in panel.world_tiles: _host("同类地块 · "+panel.world_tiles[id].name,"type/"+id)
		for cid in panel.candidates: _host(panel.candidates[cid].name,"country/"+cid)
		for row in panel.world_species.values(): _host(row.profile.name,"species/"+L.Species.key(row.profile))
		if panel.map_ready:
			for tid in panel.sample.land: _host(tid,"tile/"+tid)
		for id in panel.genesis_pack.get("objects",{}):
			if panel.genesis_pack.objects[id].kind in ["entity","relation"]: _host(id,id)
	category.select(categories.keys().find(label))
	_category(category.selected)
	move_to_front()
	show()

func _host(label,id):
	hosts.add_item(label)
	hosts.set_item_metadata(hosts.item_count-1,id)

func edit_world(world):
	open("通用特性库",world)
	editing = true
	design.hide()
	example.hide()
	edit_button.hide()
	samples.hide()
	initial.show()
	kind = "kernel"
	for control in [list.get_parent(),category,subtype,title,save,save_as,extract,new_button,attachment,use_draft]: control.hide()
	heading.text = "演化规律"
	load_button.text = "应用到草稿"
	baseline = ""
	var p = panel.genesis_pack.duplicate(true) if panel.genesis_pack else K.Pack.blank()
	p.objects.get_or_add("world",{"kind":"world"})
	_present("",p)
	note.text = "右上角选择持有者，可设置初值、装配特性、放置实体。更改只在保存世界后保留。"

func close():
	if _guard(_close): return
	_close()


func _close():
	if choose_action.is_valid() and not back_kind:
		menu.pick_stack.erase(self)
		if is_instance_valid(return_focus): return_focus.grab_focus()
		hide()
		queue_free()
		return
	if back_kind:
		_restore_owner(data_before)
		return
	hide()
	if not panel: menu.open_workshop()

func _switch_category(i):
	var old = category.selected
	for label in categories:
		if kind in categories[label]: old = categories.keys().find(label)
	category.select(old)
	if _guard(_switch_category.bind(i)): return
	category.select(i)
	_category(i)


func _switch_kind(i):
	var variants = categories[category.text]
	subtype.select(variants.keys().find(kind))
	if _guard(_switch_kind.bind(i)): return
	subtype.select(i)
	_kind(i)


func _category(index):
	baseline = ""
	shortcut.visible = category.get_item_text(index)=="地图库" and not choose_action.is_valid()
	heading.text = "从库中导入" if panel else category.get_item_text(index)
	subtype.clear()
	var kinds = categories[category.get_item_text(index)]
	var first = kinds.keys().find("complete") if kinds.has("complete") else 0
	var entries = {}
	for key in kinds: subtype.add_item(kinds[key])
	var order = kinds.keys()
	if "complete" in order:
		order.erase("complete")
		order.push_front("complete")
	for key in order:
		if choose_action.is_valid(): break
		entries = L.list_entries(key)
		if entries:
			first = kinds.keys().find(key)
			break
	subtype.select(first)
	_kind(first,entries)

func _kind(index,entries=null):
	kind = categories[category.get_item_text(category.selected)].keys()[index]
	baseline = ""
	selected_name = ""
	manage_row.visible = not choose_action.is_valid()
	use_draft.visible = choose_action.is_valid()
	save.text = "保存到库并选用" if choose_action.is_valid() else "保存作品"
	new_button.visible = not shortcut.visible
	trial_button.visible = kind in ["people","nation"]
	new_button.text = "＋ 新建"+subtype.get_item_text(index)
	save_as.visible = kind!="world" and not choose_action.is_valid()
	choose_space.visible = kind=="fill"
	reference_space = {}
	for widget in [verify_button,toggle,save,title]: widget.visible = kind!="world"
	subtype.visible = not choose_action.is_valid() and subtype.item_count>1
	illustration.hide()
	attachment.visible = kind in ["people","nation","tile","entity"]
	list.select_mode = ItemList.SELECT_MULTI
	load_button.text = "应用到本机阅读" if kind=="narrative" else "加入世界"
	builder.visible = kind in ["trait_pack","entity","kernel"]
	compose.visible = builder.visible
	manage.visible = builder.visible
	design.visible = kind in ["tile","people","nation"]
	samples.visible = kind in ["partition_plan","tile","surface_feature","world"] and not panel and not choose_action.is_valid()
	samples.text = "从模板新建" if kind=="world" else "样例"
	edit_button.visible = kind not in ["kernel","entity"]
	edit_button.text = {"trait_pack":"地块特性","people":"编辑种族","nation":"编辑国家","wonder_def":"编辑实体"}.get(kind,"编辑作品")
	if kind=="pen": edit_button.text = "五国同题"
	if kind=="complete": edit_button.text = "继续制图"
	if kind=="world": edit_button.text = "编辑世界"
	example.visible = kind in ["trait_pack","entity"]
	initial.visible = false
	extract.text = "提取素材" if kind=="world" else "从世界提取"
	extract.visible = kind=="world" or panel!=null and kind in ["facility","activity","tile","complete","space","partition_plan","fill","people","nation","trait_pack","entity"]
	_refresh()
	if kind=="world":
		if list.item_count:
			var i = maxi(0,_find(menu.worlds.selected))
			list.select(i)
			_select(i)
		else: _present("",{})
		return
	if list.item_count and (kind in categories["地图库"] or kind=="tile" or (not panel and not choose_action.is_valid() and kind not in ["trait_pack","entity"])):
		list.select(0)
		_select(0)
	else: _new()

func _refresh(_entries=null):
	index_data = {}
	works = L.list_entries(kind,null,index_data)
	_filter()


func _filter():
	var chosen = {}
	for i in list.get_selected_items(): chosen[list.get_item_text(i)] = true
	list.clear()
	var names = works.keys()
	names.sort()
	if sort_by.selected:
		var key = "created" if sort_by.selected==1 else "modified"
		names.sort_custom(func(a,b):return index_data[a][key]>index_data[b][key])
	for label in names:
		var m = index_data[label]
		var fav = favorites.has(m.id)
		if origin.selected==3 and not fav: continue
		if origin.selected in [1,2,4] and m.source!=origin.text: continue
		if search.text.strip_edges() and not " ".join([label,m.description,m.author,m.tags]).containsn(search.text.strip_edges()): continue
		var i = list.add_item(label)
		if chosen.has(label): list.select(i,false)
		var joined = kind=="people" and L.Species.key(works[label]) in already
		if fav or joined: list.set_item_custom_fg_color(i,Color("85e8ce"))
		list.set_item_tooltip(i,label+(" · 已加入" if joined else "")+(" · 已收藏" if fav else ""))
	reveal.visible = last_saved in works and _find(last_saved)<0


func _find(label):
	for i in list.item_count:
		if list.get_item_text(i)==label: return i
	return -1


func _locate(label):
	baseline = ""
	last_saved = label
	_refresh()
	var i = _find(label)
	list.deselect_all()
	if i>=0:
		list.select(i)
		list.ensure_current_is_visible.call_deferred()
		_select(i)
	else:
		selected_name = label
		_present(label,works[label])
		_mark()


func _reveal():
	search.clear()
	origin.select(0)
	_locate(last_saved)


func _mark():
	baseline = title.text+"\n"+source.text
	original_label = selected_name


func _guard(action):
	if baseline and baseline!=title.text+"\n"+source.text:
		pending_action = action
		unsaved.popup_centered()
		return true
	return false


func _favorite():
	var selected = _selected()
	if not selected: return
	var remove = selected.keys().all(func(label):return favorites.has(index_data[label].id))
	for label in selected:
		var id = index_data[label].id
		if remove: favorites.erase(id)
		else: favorites[id] = true
	note.text = L.write_text(L.ROOT+"favorites.json",JSON.stringify(favorites))
	if not note.text: note.text = "已取消收藏" if remove else "已收藏"
	_filter()


func _details():
	if _guard(_details): return
	if _selected().size()!=1:
		note.text = "请选择一件已保存的作品。"
		return
	details_target = _selected().keys()[0]
	for key in fields: fields[key].text = details_target if key=="title" else index_data[details_target][key]
	details_dialog.popup_centered()


func _change_details():
	var label = fields.title.text.strip_edges()
	if not label: return
	var info = {}
	for key in ["author","description","tags"]: info[key] = fields[key].text
	var issue = L.manage(kind,{details_target:works[details_target]},index_data,label,info)
	if issue: note.text = issue
	else: _locate(label)


func _present(label,data):
	title.text = label
	if selected_name!=label: selected_name = ""
	if editing:
		var ids = []
		for i in hosts.item_count: ids.append(hosts.get_item_metadata(i))
		for id in data.objects:
			var h = data.objects[id]
			if h.kind in ["entity","relation"] and id not in ids:
				_host(h.get("name",h.get("edge","实体"))+" · "+id.left(8),id)
	original = data.duplicate(true)
	source.text = JSON.stringify(data,"  ",false,true)
	source.scroll_vertical = 0
	field.clear()
	base.clear()
	delta.clear()
	initial.clear()
	result_text = ""
	_show_preview(data)

func _value(v):
	if v==null: return "无"
	if v is bool: return "真" if v else "假"
	if v is float and v==floor(v): return str(int(v))
	return JSON.stringify(v)


func _toggle():
	if source.visible:
		var data = _parse()
		if data!=null: _show_preview(data)
	else:
		_show_source()


func _show_source():
	illustration.hide()
	map_preview.clear()
	map_toggle.hide()
	preview.hide()
	source.show()
	toggle.text = "查看预览" if _has_map() else "查看摘要"


func _has_map():
	return kind in categories["地图库"]


func _toggle_map():
	if map_preview.visible:
		map_preview.clear()
		preview.show()
		map_toggle.text = "查看地图"
	else:
		var data = _parse()
		if data!=null: _show_preview(data)


func _show_preview(data):
	source.hide()
	illustration.hide()
	if kind=="tile" and data.get("image",""):
		illustration.texture = ImageTexture.create_from_image(Works.G.Types.Art.image(data.image,"tile"))
		illustration.stretch_mode = TextureRect.STRETCH_TILE
		illustration.show()
	elif kind=="world" and data:
		illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		illustration.texture = L.Profile.picture(data.get("profile",{}),menu.world_picture)
		illustration.show()
	map_toggle.visible = _has_map()
	preview.visible = not map_toggle.visible
	if map_toggle.visible:
		map_toggle.text = "查看参数"
		map_preview.present(menu.settings,kind,data,panel,reference_space)
	else: map_preview.clear()
	toggle.text = "高级 · 源码"
	preview.clear()
	var lines = []
	if builder.visible:
		var types = {"int":"整数","real":"实数","bool":"布尔","text":"文本"}
		var ops = composer.OPS
		for trait_info in data.traits.values():
			var kinds = []
			for target in trait_info.get("kinds",[]):
				kinds.append({"world":"世界","tile":"地块","country":"国家","species":"种族","entity":"实体","relation":"关系"}.get(target,target))
			lines.append(trait_info.get("name","未命名")+"　·　"+("、".join(kinds) if kinds else "通用"))
		lines.append("属性　·　%d 项" % data.defs.size())
		for key in data.defs:
			var d = data.defs[key]
			var label = "枚举" if d.type is Array else types.get(d.type,"")
			lines.append("%s · %s　　%s　　空基准 %s" % [d.name,key.left(8),label,_value(d.base)])
		for trait_def in data.traits.values():
			if not trait_def.has("auto_policy"): continue
			var auto = trait_def.auto_policy
			var labels = auto.site.map(func(id):return K.Pack.Automatic.FACTORS[id])
			lines.append("自动偏好　"+" → ".join(labels)+"　门槛 %d　迁居 %d%%　储矿 %d"%[auto.stress,auto.migration_pct,auto.ore_target])
		lines.append("\n规律　·　%d 条" % data.rules.size())
		for r in data.rules.values():
			var cycle = "每 %d %s" % [r.get("every",1),r.get("unit","year").replace("year","年")]
			if r.has("on"): cycle = composer.EVENTS[r.on]
			if r.get("name",""): cycle = r.name+"　"+cycle
			if not r.get("enabled",true): cycle = "已停用　"+cycle
			lines.append("%s　　第 %d 阶段" % [cycle,r.get("stage",1)])
			if r.get("select",{}).has("where"): lines.append("　筛选　"+composer.FormulaEditor.pretty(r.select.where,data))
			if r.has("when"): lines.append("　条件　"+composer.FormulaEditor.pretty(r.when,data))
			for key in ["actions","otherwise"]:
				for a in r.get(key,[]):
					var attr = data.defs.get(a.get("attr",""),{}).get("name","")
					if a.has("port"): attr = K.Pack.PORTS[a.port]
					var expr = composer.FormulaEditor.pretty(a.expr,data) if a.has("expr") else ""
					lines.append("　%s%s %s %s" % ["否则　" if key=="otherwise" else "",attr,ops[a.op],expr])
		if data.get("tile_types",{}):
			lines.append("\n同类地块初值")
			for id in data.tile_types:
				var h = data.tile_types[id]
				var name_text = panel.world_tiles[id].name if panel and panel.world_tiles.has(id) else id.left(12)
				for key in h.get("initial",{}): lines.append(name_text+"　"+data.defs[key].name+"　"+_value(h.initial[key]))
		if editing:
			lines.append("\n开局对象　·　%d 项　　模板　·　%d 项" % [data.objects.size(),data.templates.size()])
			for id in data.objects:
				var h = data.objects[id]
				var label = h.get("name",id.left(16))
				if h.kind=="relation": label = h.from.left(12)+" → "+h.edge+" → "+h.to.left(12)
				lines.append(label+"　装配 %d 项"%h.get("traits",[]).size())
				for key in h.get("initial",{}): lines.append("　"+data.defs[key].name+"　初值 "+_value(h.initial[key]))
		if result_text: lines.append("\n"+result_text)
	elif kind=="world":
		if data:
			lines.append(data.get("profile",{}).get("name",title.text))
			lines.append(data.get("profile",{}).get("description",""))
			lines.append("尚未制图" if data.get("map_pending",false) else "%s　·　%d 个地区"%[data.key,data.regions])
			lines.append("地块 %d 种　种族 %d 个　国家 %d 个　参演 %d 个"%[data.get("world_tiles",{}).size(),data.get("world_species",{}).size(),data.bundled.size(),L.Openings.default_roster(data).size()])
			lines.append("、".join(data.bundled.values().map(func(c):return c.name)))
			lines.append("\n素材随世界独立保存。点「提取素材」可把选中的副本保存到本地库。")
		else: lines.append("尚无世界。可新建、从模板创建或导入世界包。")
	elif kind=="tile":
		lines.append(menu.contents._tile(data))
	elif kind=="surface_feature":
		lines.append(menu.contents._feature(data))
	elif kind=="people":
		lines.append(data.name+"　"+data.description)
	elif kind=="nation":
		lines.append(data.name+"　"+data.get("story",""))
		lines.append("制度与投入　"+Works.S.Packs.policy_summary(data.policy))
	elif kind=="facility":
		lines.append(data.name+"　·　用地与设施")
		for part in data.definitions:
			lines.append(part.name+"　"+("启用" if part.get("enabled",true) else "停用"))
			for key in part.get("effects",{}):
				lines.append("　"+{"food_capacity":"储粮容量","yield_percent":"产量百分比","work_percent":"劳作百分比"}.get(key,key)+" "+_value(part.effects[key]))
	elif kind=="activity":
		var activity = Works.S.Packs.Behavior.entity_trait(Works.activity_trial(data))
		if activity: lines.append("活动 · "+activity.get("name","地区活动"))
		if data.has("deposit"): lines.append("遗留物 · %s　面积 %s"%[data.deposit.name,_value(data.deposit.area)])
		if data.has("birth"): lines.append("孕育门槛 %s%%　单次消耗 %s"%[_value(data.birth.get("min_percent")),_value(data.birth.get("cost"))])
		_behavior_summary(lines,data.entity_base)
	elif kind=="wonder_def":
		if not data.definitions: lines.append("尚无实体定义。点「编辑实体」开始绘制。")
		for item in data.definitions.values():
			lines.append(item.name+"　·　"+item.shape)
			_behavior_summary(lines,item)
	elif kind=="narrative":
		lines.append(data.view.name+"　·　叙事视角")
		lines.append(data.view.worldview)
		lines.append("\n常用词　"+"、".join(data.view.concepts.values()))
		lines.append("\n母题与旁注")
		for pair in data.view.motifs.values(): lines.append("　"+pair[0]+"　"+pair[1])
		lines.append("\n战报与史书按各自的实录生成，旁注不进入正文。")
	elif kind=="voice":
		lines.append("%s　自称 · %s　居民 · %s"%[data.name,data.get("we","我们"),data.get("people","国民")])
		if not data.lines: lines.append("尚未填写引语。可在编辑器中按事件添加句式。")
		for event in data.lines:
			lines.append(Works.Voice.events.get(event,{}).get("label",event)+"　"+data.lines[event][0])
	elif kind=="pen" and not data.has("profile"):
		lines.append("国家译笔 · "+Works.S.Packs.pen_skills()[data.skill])
		lines.append("点「五国同题」对照同一份实录，检查译笔和行文。")
	elif kind=="accent":
		lines.append("口吻 · "+Works.accents()[data.skill]+"\n目前仅可选择居民文风技能，实际口吻按封存居民确定。")
	elif kind=="pen" and data.has("profile"):
		var p = data.profile
		lines.append(Works.S.Packs.pen_skills()[data.skill]+"　·　自编正文")
		lines.append("自称　"+p.speaker+"　　"+p.rhythm+"　·　"+p.focus)
		lines.append("\n排版\n"+p.frame)
		lines.append("\n顺利时　"+p.up+"\n受挫时　"+p.down)
		lines.append("\n用词\n"+p.words)
	else:
		lines.append(subtype.get_item_text(subtype.selected)+"　"+str(data.get("name",title.text)))
		for key in data:
			var v = data[key]
			if v is Dictionary or v is Array: lines.append(str(key)+"　%d 项" % v.size())
			elif key!="name": lines.append(str(key)+"　"+_value(v).left(120))
	if kind=="people":
		var fit = L.Species.effective(data)
		lines.append("生存需求 · "+L.Species.Habitat.BREATH[fit.breath])
		for key in fit.get("consumption",{}): lines.append("%s · 每百人年耗 %s"%[key,fit.consumption[key]])
		for id in L.Species.Composition.skills(data): lines.append(L.Species.resolve(data,id).name)
	if kind=="nation":
		var weights = Works.S.Packs.Residents.weights(data)
		for sid in Works.S.Packs.Residents.profiles(data):
			lines.append(Works.S.Packs.Residents.profiles(data)[sid].name+"　"+Works.S.Packs.Residents.percent(weights[sid])+(" · 主体" if sid==data.get("required_primary") else ""))
		lines.append("人口 %d 百人　统治 %d　科技 %d　文化 %d"%[data.stats.pop,data.stats.rule,data.stats.tech,data.stats.culture])
	if data.has("genesis"):
		var p = data.genesis
		for id in p.defs: lines.append("%s · %s　空基准 %s"%[p.defs[id].name,id.left(8),_value(p.defs[id].base)])
		for t in p.traits.values(): lines.append("特性 · "+t.get("name","未命名"))
		for rule in p.rules.values(): lines.append("规律 · "+rule.get("name","未命名")+"　"+rule.get("select",{}).get("id",""))
		for h in p.objects.values()+p.get("tile_types",{}).values():
			for id in h.get("initial",{}): lines.append(p.defs[id].name+" · 初值 "+_value(h.initial[id]))
	if result_text and not builder.visible: lines.append("\n"+result_text)
	preview.add_text("\n".join(lines))


func _behavior_summary(lines,body):
	lines.append("属性 %d 项　特性 %d 项　规律 %d 条"%[body["属性"].size(),body["特性"].size(),body["规律"].size()])
	for name_text in body["规律"]:
		var rule = body["规律"][name_text]
		lines.append("第 %d 阶段　%s → %s"%[rule.get("阶段",1),name_text,rule.get("目标","")])
		lines.append("　"+str(rule.get("公式","")))


func _new():
	selected_name = ""
	_reset()
	_mark()


func _reset():
	list.deselect_all()
	if kind=="world":
		_present("",{})
		return
	if kind=="surface_feature":
		_present("",preload("res://game/world/material_samples.gd").features()[0])
		return
	if kind in ["trait_pack","entity"]:
		var data = K.Pack.blank()
		if kind=="entity":
			data.primary = K.A.uuid()
			data.templates[data.primary] = {"kind":"entity","name":"新实体"}
		_present("",data)
		note.text = "先添加属性，或载入每年增加 10 点魔力的示例。"
		return
	_example()


func _example():
	list.deselect_all()
	_present("",Works.example(kind,menu.settings))
	note.text = "已填入示例。填写作品名，编辑后保存。" if not panel else "选取作品后加入世界。导入副本不会改动原作。"
	if kind=="nation": note.text += "　按住 Ctrl 可多选国家。"

func _select(index):
	var label = list.get_item_text(index)
	if _guard(_locate.bind(label)):
		list.deselect_all()
		if _find(original_label)>=0: list.select(_find(original_label))
		return
	var reason = Works.issue(kind,works[label],menu.settings)
	if reason:
		selected_name = ""
		title.text = label
		original = {}
		source.text = JSON.stringify(works[label],"  ",false,true)
		_show_source()
		note.text = "无法读取「"+label+"」　"+reason
		return
	selected_name = label
	_present(label,works[label])
	_mark()
	var m = index_data[label]
	note.text = "%s · 修订 %d　%s　%s　%s"%[m.source,m.revision,m.author,m.tags,m.description]
	if kind=="people" and L.Species.key(works[label]) in already: note.text += "　已加入本国"
	if kind=="complete" and works[label].has("blueprint") and not Works.recipe_for(works[label]): note.text += "　方案与定稿不符，继续制图时可重建。"
	if kind=="nation":
		var c = works[label]
		illustration.texture = menu.pack_crest(c)
		illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		illustration.show()

func _copy():
	list.deselect_all()
	selected_name = ""
	title.text = title.text.left(21)+" 副本"
	if kind=="nation":
		var d = _parse()
		if d:
			var prior = d.id
			d.id = Works.S.Packs.new_id()
			if d.has("genesis"):
				K.Pack.rename_holder(d.genesis,"country/"+prior,"country/"+d.id)
			_present(title.text,d)
	note.text = "新副本保留未改动的属性 UUID。"

func _parse():
	var reader = JSON.new()
	if reader.parse(source.text)!=OK or not reader.data is Dictionary:
		note.text = "请检查第 %d 行　%s" % [reader.get_error_line()+1,reader.get_error_message()]
		return null
	var data = reader.data
	var current = data if builder.visible else data.get("genesis",{})
	var prior = original if builder.visible else original.get("genesis",{})
	if current is Dictionary and current.get("defs") is Dictionary and prior is Dictionary:
		var added = []
		for id in prior.get("defs",{}):
			if current.defs.has(id) and K.A.valid(current.defs[id]) and not K.A.same(prior.defs[id],current.defs[id]):
				added.append(K.A.define(current.defs,current.defs[id]))
				current.defs[id] = prior.defs[id].duplicate(true)
		if added:
			source.text = JSON.stringify(data,"  ",false,true)
			note.text = "已生成 %d 个新定义，原引用保留。请核对后再保存。"%added.size()
			return null
	var issue = Works.issue(kind,data,menu.settings)
	if issue:
		note.text = issue
		return null
	return data

func _trial_on(items):
	if items.size()!=1: return "请选择一个地块。"
	var d = _parse()
	if d==null: return note.text
	return _trial_owner(d,items.front())


func _trial_owner(d,tile={}):
	var p = d.get("genesis",K.Pack.blank()).duplicate(true)
	var spot = "tile/preview"
	if kind=="tile": tile = d
	elif tile.has("genesis"):
		var joined = K.Pack.merge_pack(p,tile.genesis)
		if joined.error: return joined.error
		p = joined.pack
	var links = {}
	for key in p.objects: links[key] = {"location":[spot]}
	p.objects[spot] = p.get("tile_types",{}).get(tile.get("id",""),{"kind":"tile"}).duplicate(true)
	p.erase("tile_types")
	var k = K.new()
	var reason = k.start(p,"preview")
	if reason: return reason
	k.links = links
	reason = k.advance(p.units.year)
	if reason: return reason
	var lines = ["独立试跑一年 · "+tile.get("name","空白地块")+" · 附加演化规律"]
	if not k.trace: lines.append("本年没有申请。")
	for row in k.trace.slice(0,80):
		var label = p.defs.get(row.get("attr",""),{}).get("name",row.op)
		lines.append("%s　申请 %s　实际 %s　%s"%[label,_value(row.get("amount")),_value(row.get("actual")),row.get("reason","")])
	result_text = "\n".join(lines)
	_show_preview(d)
	note.text = "仅使用临时副本 · "+str(k.trace.size())+" 项申请，未改变作品和世界。"
	return ""


func _verify():
	var d = _parse()
	if d==null: return
	if kind in ["tile","people","nation"]:
		var issue = _trial_owner(d)
		if issue: note.text = issue
		return
	if builder.visible:
		if editing and not back_kind and panel and panel.map_ready and not panel.trial_button.disabled:
			_verify_world(d)
			return
		var k = K.new()
		var copy = d.duplicate(true)
		if not editing and not copy.objects:
			if kind=="entity": copy.objects["preview"] = holder(copy).duplicate(true)
			else:
				var target = "world"
				for t in copy.traits.values():
					if t.get("kinds",[]): target = t.kinds[0]
				copy.objects["preview"] = {"kind":target,"traits":copy.traits.keys()}
		for id in copy.get("tile_types",{}): copy.objects["type/"+id] = copy.tile_types[id].duplicate(true)
		var err = k.start(copy,"preview")
		if not err: err = k.advance(d.units.year)
		if err:
			note.text = err
			return
		note.text = "校验通过　·　孤立对象试跑一年，产生 %d 项申请。" % k.trace.size()
		result_text = "一年后"
		for id in k.objects:
			for key in k.objects[id].values:
				result_text += "\n"+str(id).left(14)+"　"+d.defs[key].name+"　"+_value(k.peek(id,key))
		_show_preview(d)
	else: note.text = "校验通过"

func _verify_world(d):
	var plan = panel.frozen_draft().duplicate(true)
	plan.genesis = d
	var issue = Works.check_targets(plan,panel)
	if issue:
		note.text = issue
		return
	var sim = panel.prepare_world(plan)
	if not sim or not sim.genesis or sim.genesis.error:
		note.text = sim.genesis.error if sim and sim.genesis else "未能建立独立对局，请检查开局设置。"
		return
	sim.step()
	var report = sim.annual.get("genesis",{})
	if not report or report.error:
		note.text = report.get("error","本年没有完成结算。")
		return
	var summary = preload("res://game/ui/evolution/genesis_report.gd")
	var key = hosts.get_selected_metadata()
	var lines = ["正式地图试跑一年　·　%d 项申请"%report.requests.size()]
	var sites = [key]
	if key.begins_with("type/"):
		var table = sim.geography.frozen.biomes.sites
		sites = []
		for tid in table:
			if table[tid]==key.trim_prefix("type/"): sites.append("tile/"+tid)
	var state = sim.history.back().genesis
	for id in sites:
		if not state.objects.has(id): lines.append("该对象本年末未在场。")
		lines.append_array(summary.inspect(d,state,report,id))
	result_text = "\n".join(lines)
	_show_preview(d)
	preview.scroll_to_line(preview.get_line_count()-lines.size())
	note.text = "独立对局完成　·　使用当前地图、阵容和编辑中的规律，草稿未变。"


func _compose():
	var p = _parse()
	if p==null: return
	composer.open(p)


func _manage():
	var p = _parse()
	if p!=null: manager.open(p)


func holder(p,key=""):
	if kind=="entity": return p.templates[p.get("primary",p.templates.keys()[0])]
	if not key: key = owner_key if back_kind else hosts.get_selected_metadata()
	if key.begins_with("type/"):
		return p.get_or_add("tile_types",{}).get_or_add(key.trim_prefix("type/"),{"kind":"tile"})
	return p.objects.get_or_add(key,{"kind":key.get_slice("/",0)})


func add_feature(p,feature):
	var tid = K.A.uuid()
	p.traits[tid] = feature
	if p.has("mounts"): p.mounts.append(tid)
	if editing or kind=="entity": holder(p).get_or_add("traits",[]).append(tid)


func _attribute():
	var p = _parse()
	if p==null: return
	var t = ["int","real","bool","text",Array(delta.text.split("、",false))][type.selected]
	var v = null
	if base.text!="无":
		v = base.text if type.selected>=3 else JSON.parse_string(base.text)
		if v==null:
			note.text = "空基准请填「无」或合法值。布尔值用 true 或 false。"
			return
	var id = K.A.define(p.defs,{"name":field.text.strip_edges(),"type":t,"base":v})
	if not id:
		note.text = "请检查名称、数据类型与空基准。"
		return
	var feature = {"name":p.defs[id].name,"attrs":[id],"rules":[]}
	add_feature(p,feature)
	if type.selected<2 and delta.text:
		var value = JSON.parse_string(delta.text)
		if not K.A.accepts(t,value):
			note.text = "每年增加量应与属性类型一致。"
			return
		var rid = K.A.uuid()
		p.rules[rid] = {"actions":[{"op":"add","attr":id,"expr":value}]}
		feature.rules.append(rid)
	if editing:
		var world = holder(p)
		if initial.text:
			var start_value = initial.text if type.selected>=3 else JSON.parse_string(initial.text)
			if not K.A.accepts(t,start_value):
				note.text = "持有者初值类型不符"
				return
			world.get_or_add("initial",{})[id] = start_value
	_present(title.text,p)
	note.text = "已添加属性　"+id

func _save_as():
	if not selected_name:
		title.grab_focus()
		note.text = "输入新标题，点保存作品。"
		return
	_copy()
	title.grab_focus()
	title.select_all()
	note.text = "输入副本标题，再点保存作品。原稿保留。"


func _save():
	if kind=="kernel":
		_apply()
		return false
	var d = _parse()
	if d==null: return
	var name_text = title.text.strip_edges()
	var err = ""
	if kind=="entity" and name_text and not selected_name and holder(d).get("name","") in ["新实体",""]: holder(d).name = name_text
	if kind=="tile" and not d.name and name_text:
		d.name = name_text
		preload("res://game/world/world_tiles.gd").rekey(d,Works.G.Types.identity(name_text))
		err = Works.G.Types.problem(d)
		if err:
			note.text = err
			return
	if kind in ["space","complete"] and not d.has("fixed_map") and not d.has("outline"):
		var settings = menu.settings
		var map = settings._build_data(settings._spec(d,d.key),d.get("terrain_edits",{}))
		d.fixed_map = map.space_copy() if kind=="space" else map.frozen.duplicate(true)
		err = Works.issue(kind,d,settings)
		if err:
			note.text = err
			return
	if selected_name and selected_name!=name_text and kind=="nation" and d.id==works[selected_name].id: Works.fork_country(d)
	if selected_name and selected_name==name_text: err = L.update_work(kind,name_text,works[name_text],d,index_data[name_text])
	else: err = L.save(kind,name_text,d)
	if err:
		note.text = err
		return
	_locate(name_text)
	note.text = "已保存「"+name_text+"」"
	if choose_action.is_valid(): _deliver([d])
	return true


func _selected():
	var rows = {}
	for index in list.get_selected_items():
		var label = list.get_item_text(index)
		rows[label] = works[label]
	return rows

func _import_file():
	if _guard(_import_file): return
	transfer.choose(kind)


func _resume_world(label):
	var query = search.text
	var order = sort_by.selected
	var filter = origin.selected
	open("世界库")
	search.text = query
	sort_by.select(order)
	origin.select(filter)
	if works.has(label): _locate(label)
	else: _filter()


func _world(action):
	var browser = menu.worlds
	if action!="new":
		if not selected_name: return
		browser.selected = selected_name
		browser._world_titles()
		if browser.selected!=selected_name or browser.worlds[selected_name]!=works[selected_name]:
			note.text = "世界已变更，请重新打开。"
			return
		var issue = menu.settings.presets.world_problem(works[selected_name].duplicate(true))
		if issue:
			note.text = issue
			return
	hide()
	menu.settings.return_library = true
	if action=="new": browser._create()
	elif action=="copy":
		var plan = menu.settings.presets.world_plan(works[selected_name].duplicate(true))
		plan.get_or_add("profile",{"description":""}).name = selected_name.left(21)+"副本"
		menu.settings.open("create",plan)
	else: browser._open_plan(action)


func _export():
	var rows = _selected()
	var changed = baseline and baseline!=title.text+"\n"+source.text
	if changed and not rows:
		_guard(_export)
		return
	if kind=="world" and rows.size()==1:
		selected_name = rows.keys()[0]
		_world("export")
		return
	if not rows:
		note.text = "请先选择已保存的作品。"
		return
	var info = ConfirmationDialog.new()
	add_child(info)
	UI.dialog(info,18)
	info.title = "导出作品"
	info.ok_button_text = "导出已保存版"
	info.cancel_button_text = "取消"
	if changed and rows.size()==1 and not choose_action.is_valid():
		info.add_button("保存后导出",true,"save_export")
		info.custom_action.connect(func(_action):
			info.hide()
			if _save(): transfer.choose(kind,{selected_name:works[selected_name]}))
	var defs = {}
	for d in rows.values():
		var program = transfer.program(kind,d)
		if program is Dictionary and program.get("defs") is Dictionary: defs.merge(program.defs)
	info.dialog_text = "已选 %d 件 · 随附 %d 项属性定义及所需规律\n%s\n未保存的修改不包含在文件内。"%[rows.size(),defs.size(),"、".join(rows.keys()).left(90)]
	info.confirmed.connect(func():transfer.choose(kind,rows))
	info.visibility_changed.connect(func():
		if not info.visible: info.queue_free())
	info.popup_centered()


func _apply():
	if choose_action.is_valid() and not back_kind:
		if _guard(_apply): return
		var selected = _selected()
		if not selected:
			note.text = "请选择已保存的作品，或点击「仅用于本次草稿」使用当前内容。"
			return
		_deliver(selected.values())
		return
	var data = _parse()
	if data==null: return
	if back_kind:
		var edited = data_before.duplicate(true)
		edited.genesis = data
		_restore_owner(edited)
		return
	var items = _selected().values() if _selected().size()>1 else [data]
	if items.size()>1 and kind in ["space","complete","partition_plan","fill","pen","voice","accent","narrative","activity"]:
		note.text = "本次只能选用一件作品。"
		return
	if kind=="nation":
		for item in items:
			var reason = Works.issue(kind,item,panel)
			if reason:
				note.text = reason
				return
		preload("country_import_dialog.gd").request(self,panel.frozen_draft(),items,_commit)
		return
	_commit(items)


func _commit(items):
	var issue = Works.apply(panel,kind,items,hosts.get_selected_metadata())
	if issue:
		note.text = issue
		return
	panel.hint.text = "已应用到本机阅读。" if kind=="narrative" else "已加入世界草稿。请保存世界以保留修改。"
	_close()

func _extract():
	if _guard(_extract): return
	if kind=="world":
		if _selected().size()!=1 or selected_name not in _selected():
			note.text = "请先选择一个世界。"
			return
		if not collection:
			collection = preload("res://game/world/world_collection.gd").new()
			add_child(collection)
			collection.build(menu)
			collection.title = "提取素材到本地工坊"
		collection.open_source({"data":works[selected_name].duplicate(true)},"世界库")
		return
	if kind in ["space","complete"] and not panel.map_ready:
		note.text = "请先完成地图。"
		return
	var plan = panel.frozen_draft()
	var host = hosts.get_selected_metadata()
	var d = {}
	match kind:
		"complete":
			d = Works.complete_map(plan,panel.sample)
		"tile":
			var key = host.trim_prefix("type/")
			d = panel.world_tiles.get(key,{}).duplicate(true)
			if d and panel.genesis_pack.get("tile_types",{}).has(key): d.genesis = K.Pack.extract(panel.genesis_pack,host)
		"space","partition_plan":
			for k in ["key","sea","regions","hills"]: d[k] = plan[k]
			if kind=="space": d.fixed_map = panel.sample.space_copy()
		"fill":
			if panel.map_ready and panel.sample.frozen.has("biomes"):
				d = Works.fill_recipe(panel.sample.frozen.biomes,panel.genesis_pack)
		"facility": d = plan.get("entities",{}).duplicate(true)
		"activity":
			var c = plan.bundled.get(host.trim_prefix("country/"),{})
			if c.has("entity_rules"): d = Works.S.Packs.Behavior.definition(c.entity_rules)
		"nation": d = plan.bundled.get(host.trim_prefix("country/"),{})
		"people":
			for item in panel.world_species.values():
				if "species/"+L.Species.key(item.profile)==host: d = item.profile
		"trait_pack","entity":
			d = K.Pack.extract(plan.get("genesis",{}),host,false)
			if kind=="entity" and plan.get("genesis",{}).get("objects",{}).get(host,{}).get("kind")=="entity":
				d.primary = K.A.uuid()
				d.templates[d.primary] = plan.genesis.objects[host].duplicate(true)
				d.templates[d.primary].erase("template")
			if (kind=="entity" and not d.has("primary")) or (kind=="trait_pack" and not d.traits): d = {}
	if not d:
		note.text = "请在右上角选择对应的对象，或先在世界中配置这项内容。"
		return
	if kind in ["people","nation"]:
		d = Works.owned(d,host,panel.genesis_pack,plan)
	list.deselect_all()
	selected_name = ""
	_present(d.name if kind=="tile" else "",d)
	note.text = "已取得副本，命名后可保存到库。"


func _ask_delete():
	if _guard(_ask_delete): return
	pending_delete = _selected()
	if not pending_delete: return
	confirm_delete.title = "从库中删除"
	confirm_delete.dialog_text = "删除所选 %d 件作品？已导入世界的副本会保留。"%pending_delete.size()+"\n"+"、".join(pending_delete.keys()).left(120)
	if kind=="world": confirm_delete.dialog_text += "\n已有存档保留，可在凡世诸界找回。"
	confirm_delete.popup_centered()

func _delete():
	var issue = L.manage(kind,pending_delete,index_data)
	if issue:
		note.text = issue
		return
	_refresh()
	_new()
	note.text = "已从库中删除所选作品。"


func _design():
	var d = _parse()
	if d==null: return
	parent_baseline = baseline
	back_kind = kind
	data_before = d
	editing = true
	kind = "kernel"
	owner_key = "species/"+L.Species.key(d) if back_kind=="people" else (("country/" if back_kind=="nation" else "type/")+d.id)
	for control in [list.get_parent(),category,subtype,title,save,save_as,extract,design,edit_button,hosts,new_button,attachment,use_draft,samples,trial_button]: control.hide()
	for control in [builder,initial,compose,manage,load_button]: control.show()
	load_button.text = "带回作品"
	heading.text = "属性与规律 · "+d.name
	var p = d.get("genesis",K.Pack.blank()).duplicate(true)
	holder(p,owner_key)
	_present(title.text,p)
	baseline = title.text+"\n"+source.text
	note.text = "在时间与装配中引用已有属性。应用后返回当前作品。"


func _restore_owner(data):
	editing = false
	kind = back_kind
	back_kind = ""
	for control in [list.get_parent(),subtype,title,save,design]: control.show()
	for control in [category,hosts,load_button,extract]: control.visible = panel!=null
	for control in [builder,initial,compose,manage]: control.hide()
	edit_button.show()
	attachment.show()
	trial_button.visible = kind in ["people","nation"]
	new_button.show()
	use_draft.visible = choose_action.is_valid()
	subtype.hide()
	samples.visible = kind=="tile" and not panel and not choose_action.is_valid()
	save_as.visible = not choose_action.is_valid()
	if choose_action.is_valid(): load_button.show()
	load_button.text = verb_text if choose_action.is_valid() else "加入世界"
	baseline = parent_baseline
	heading.text = "从库中导入" if panel else category.get_item_text(category.selected)
	_present(title.text,data)
	note.text = "已返回作品草稿。"


func _trial_fill(items):
	if items.size()!=1: return "请选择一张母图。"
	var data = _parse()
	if data==null: return note.text
	reference_space = items[0]
	_show_preview(data)
	note.text = "仅试铺，不保存参考母图。"
	return ""


func _samples():
	if _guard(_samples): return
	if kind=="world":
		menu.worlds.choose_template()
		return
	hide()
	menu.contents.open("base" if kind=="partition_plan" else kind)
	menu.contents.return_shelf = self


func _studio():
	var d = _parse()
	if d==null: return
	match kind:
		"pen":
			var studio = preload("res://game/editors/countries/voice_studio.gd").new()
			add_child(studio)
			studio.open(d,func(work):
				var label = title.text if work.skill==d.skill else ""
				_present(label,work)
				note.text = "已带回正文设置，保存作品或加入世界后生效。")
		"trait_pack":
			hide()
			menu.contents.open("surface_feature")
		"people","nation": _native(d)
		"tile": _tile(d)
		"narrative":
			menu.prepare_editor()
			if not narrative_form:
				narrative_form = preload("res://game/narrative/narrative_editor.gd").new()
				add_child(narrative_form)
				narrative_form.work_callback = func(work): _present(title.text,work)
				narrative_form.build(menu.editor)
			narrative_form.open(menu.originals.values()[0],d)
		"voice":
			menu.prepare_editor()
			if not voice_form:
				voice_form = preload("res://game/narrative/voice_editor.gd").new()
				add_child(voice_form)
				voice_form.build(menu.editor)
				voice_form.applied.connect(func(work):
					if work: _present(title.text,work))
			voice_form.open(d,true)
		"facility":
			var studio = preload("res://game/editors/tiles/entities/editor.gd").new()
			studio.library_mode = true
			add_child(studio)
			studio.title = "用地与设施 · 作品草稿"
			studio.applied.connect(func(work):
				if work: _present(title.text,work))
			studio.visibility_changed.connect(func():
				if not studio.visible: studio.queue_free())
			studio.edit(d)
		"activity":
			var studio = preload("res://game/editors/entities/editor.gd").new()
			add_child(studio)
			studio.accept_work = func(base_rules):
				d.entity_base = base_rules
				_present(title.text,d)
				note.text = "已带回地区活动定义。导入时选择所属国家。"
			studio.edit(null,Works.activity_trial(d))
			studio.visibility_changed.connect(func():
				if not studio.visible: studio.queue_free())
		"wonder_def":
			var studio = preload("res://game/editors/entities/wonder_editor.gd").new()
			add_child(studio)
			var preset = menu.settings._preset_plan(0)
			var map = menu.settings._build_data(menu.settings._spec(preset,preset.key))
			studio.open(d,map,func(work):
				work.seeds = {}
				_present(title.text,work)
				note.text = "已取得实体定义。实例在世界地图中放置。")
			studio.visibility_changed.connect(func():
				if not studio.visible: studio.queue_free())
		_: options.open(d)


func pick(key,verb,accept,create,existing):
	verb_text = verb
	choose_action = accept
	already = existing
	return_focus = get_viewport().gui_get_focus_owner()
	for label in categories:
		if key not in categories[label]: continue
		open(label)
		var i = categories[label].keys().find(key)
		subtype.select(i)
		_kind(i)
		subtype.hide()
		heading.text = label+" · "+verb
		load_button.show()
		load_button.text = verb
		note.text = "选择已保存作品，可用 Ctrl / Shift 多选。也可新建并仅用于当前草稿。"
		if create: _create()
		return


func back():
	if is_instance_valid(native) and native.visible: native.leave()
	elif is_instance_valid(standalone): standalone.cancel()
	elif menu.tile_studio and menu.tile_studio.visible: menu.tile_studio.leave()
	else: close()


func _deliver(items):
	if not items: return
	for d in items:
		var err = Works.issue(kind,d,menu.settings)
		if err:
			note.text = err
			return
	var issue = choose_action.call(items.duplicate(true))
	if issue:
		note.text = issue
		return
	_close()


func _use_draft():
	var d = _parse()
	if d!=null: _deliver([d])


func _attach():
	menu.pick_work("trait_pack","装配",_mount)


func _mount(items):
	var d = _parse()
	if d==null: return note.text
	var host = ""
	match kind:
		"people": host = "species/"+L.Species.key(d)
		"nation": host = "country/"+d.id
		"tile": host = "type/"+d.id
		"entity": host = "template/"+d.get("primary",d.templates.keys()[0])
	var result = Works.mount(transfer.program(kind,d),host,items)
	if result.error: return result.error
	for item in items:
		for tid in item.get("mounts",item.traits.keys()):
			var style = item.traits[tid].get("style",{})
			if not style: continue
			if style.kind=="accent" and kind=="people":
				for key in Works.accents():
					d.traits.erase(key)
					d.get("组合",{}).get("技能",{}).erase(key)
				d.traits.append(style.data.skill)
				var issue = K.Pack.rename_holder(result.pack,host,"species/"+L.Species.key(d))
				if issue: return issue
				host = "species/"+L.Species.key(d)
			elif style.kind=="voice" and kind=="nation": d.voice = style.data.duplicate(true)
			elif style.kind=="pen" and kind=="nation": Works.S.Packs.Design.assign(d,style.data)
			else: return "当前对象不适用此文风。"
	if kind=="entity": d = result.pack
	else: d.genesis = result.pack
	var error = Works.issue(kind,d,menu.settings)
	if error: return error
	_present(title.text,d)
	note.text = "已装配到草稿。保存后生效。"
	return ""


func _create_map(key):
	if _guard(_create_map.bind(key)): return
	var i = categories["地图库"].keys().find(key)
	subtype.select(i)
	_kind(i)
	_create()


func _create():
	if _guard(_create): return
	if kind=="world":
		_world("new")
		return
	_new()
	if kind=="surface_feature":
		_surface({})
		return
	if kind=="fill":
		options.open({"version":1,"scope":"全图","types":{},"choices":{},"seed":0,"basis":"count"})
		return
	if kind=="nation":
		_native({})
	elif kind=="tile": _tile({})
	elif kind=="complete": _map({})
	elif kind=="people": _native(L.Species.blank())
	elif kind in ["trait_pack","entity"]:
		title.grab_focus()
	elif kind=="facility":
		var pack = Works.example(kind,menu.settings)
		pack.name = "新用地"
		pack.definitions[0].id = "land_"+L.Simulation.Genesis.A.uuid().replace("-","").left(12)
		pack.definitions[0].name = pack.name
		_present("",pack)
		_studio()
	elif kind=="activity":
		_present("",{"entity_base":Works.S.Packs.Behavior.Base.blank(),"deposit":{"name":"遗留物","area":1}})
		_studio()
	elif kind=="narrative":
		_present("",Works.Narrative.preset("neutral"))
		_studio()
	elif kind=="wonder_def":
		_present("",Works.S.Wonders.blank())
		_studio()
	else: _studio()


func _edit_selected():
	if kind=="world": _world("edit")
	elif kind=="surface_feature": _surface(_parse())
	elif kind=="complete": _map(_parse())
	elif kind in ["entity","trait_pack"]: field.grab_focus()
	else: _studio()


func _derive():
	if _selected().size()!=1 or not selected_name:
		note.text = "请先选择一件作品。"
		return
	if _guard(_derive): return
	if kind=="world":
		_world("copy")
		return
	_present(selected_name,works[selected_name])
	_copy()
	_edit_selected()


func _native(d):
	var species = kind=="people"
	var plan = {"bundled":{},"world_species":{},"roster":[],"player":"","manual":false,"profile":{"name":"作品草稿"}}
	if panel:
		plan.world_tiles = panel.world_tiles.duplicate(true)
		plan.basis = panel.basis_pack.duplicate(true)
		plan.production = panel.production.duplicate(true)
	if d.has("genesis"):
		plan.genesis = d.genesis
		d.erase("genesis")
	if species: L.WorldSpecies.add(plan.world_species,d)
	elif d:
		plan.bundled[d.id] = d
		var issue = L.WorldSpecies.collect(plan,plan.bundled)
		if issue:
			note.text = issue
			return
	menu.prepare_editor()
	native = menu.editor
	if native.visible:
		native = menu.editor.get_script().new()
		menu.add_child(native)
		native.build(menu)
	else: menu.return_to = cancel_native
	native.world_draft = plan
	native.work_page = self
	native.species_editor.adaptation.world_draft = plan
	native.open()
	native.move_to_front()
	hide()
	if species:
		native.open_library()
		native.world_shelf._act()
		native.species_editor.confirm_button.text = "带回作品" if choose_action.is_valid() else "保存种族"
		native.species_editor.explanation.text = "特性只装配到当前草稿。可在作品页继续调整初值。"
	else: native._switch(d.get("id",""))


func cancel_native():
	if is_instance_valid(native):
		native.hide()
		native.work_page = null
		native.world_draft = {}
		native.species_editor.adaptation.world_draft = {}
		if native!=menu.editor: native.queue_free()
		else: menu.return_to = Callable()
	native = null
	show()
	move_to_front()


func finish_species(profile,program):
	if program:
		var issue = K.Pack.rename_holder(program,"species/"+L.Species.key(native.species_editor.initial),"species/"+L.Species.key(profile))
		if issue:
			native.species_editor.notice.text = issue
			return
	_finish_work(Works.owned(profile,"species/"+L.Species.key(profile),program))


func finish_country(country,program):
	var prior = native.world_draft.bundled.get(country.id,{})
	if prior.has("import_labels"): country.import_labels = prior.import_labels
	_finish_work(Works.owned(country,"country/"+country.id,program,native.world_draft))


func _finish_work(d):
	cancel_native()
	_present(title.text if title.text else d.name,d)
	if not choose_action.is_valid(): _save()
	else: note.text = "选择保存到库并选用，或仅用于本次草稿。"


func _surface(d):
	if d==null: return
	hide()
	menu.edit_tile("feature",func(item):
		show()
		move_to_front()
		if item: _finish_work(item))
	var studio = menu.tile_studio
	studio._page(studio.features)
	if d: studio.features._insert(d)
	else: studio.features._ask_save(true)


func _tile(d):
	hide()
	menu.edit_tile("work",func(tile):
		show()
		move_to_front()
		if tile: _finish_work(tile),d)
	menu.tile_studio._page(menu.tile_studio.parameter_editor)


func _map(data):
	if data==null: return
	if data and data.has("fixed_map") and not Works.recipe_for(data):
		var prompt = ConfirmationDialog.new()
		add_child(prompt)
		UI.dialog(prompt,18)
		prompt.title = "按现有分区重建分组"
		prompt.dialog_text = "制作方案缺失或与定稿不匹配。可按现有分区重建分组，无法还原原始生成意图。\n重建结果作为新草稿打开，原图保留。"
		prompt.ok_button_text = "重建分组"
		prompt.add_button("另建方案",true,"new")
		prompt.custom_action.connect(func(_a):prompt.hide();_create())
		prompt.confirmed.connect(_rebuild.bind(data))
		prompt.visibility_changed.connect(func():
			if not prompt.visible: prompt.queue_free())
		prompt.popup_centered()
		return
	_open_map(data,Works.recipe_for(data) if data.has("fixed_map") else {})


func _rebuild(data):
	var shape = Works.S.RegionWorld.new()
	if not data.fixed_map.has("biomes") or not shape.restore(data.fixed_map):
		note.text = "无法还原定稿分区。原图保留，可另建完整地图。"
		return
	var result = preload("res://game/world/group_from_map.gd").from_map(shape)
	if result.has("error"):
		note.text = result.error+" · 原图保留，可另建完整地图。"
		return
	var test_plan = data.duplicate()
	test_plan.erase("fixed_map")
	test_plan.erase("blueprint")
	test_plan.generator = result.recipe
	test_plan.relief = {"partition":{"grouped":1}}
	var check = menu.settings._build_data(menu.settings._spec(test_plan,data.key))
	var issue = preload("res://game/world/group_from_map.gd").compare(shape,check)
	if issue:
		note.text = issue+" · 原图保留，可另建完整地图。"
		return
	if selected_name: _copy()
	_open_map(data,result.recipe)


func _open_map(data,recipe):
	standalone = menu.settings.get_script().new()
	menu.add_child(standalone)
	standalone.build(menu)
	var ed = standalone.group_editor
	ed.work_page = self
	ed.work_title.text = title.text
	var plan = preload("res://game/world/world_templates.gd").create(standalone.defaults,"")
	if recipe:
		plan.erase("map_pending")
		plan.merge(data.duplicate(true),true)
		plan.erase("blueprint")
		plan.generator = recipe
		plan.relief = {"partition":{"grouped":1}}
		plan.world_tiles = recipe.types.duplicate(true)
	hide()
	standalone.open("create",plan)
	ed.open(3 if recipe else 0)


func save_map():
	var ed = standalone.group_editor
	if not standalone.map_ready: return
	var plan = standalone.frozen_draft()
	var d = Works.complete_map(plan,standalone.sample,true)
	d = JSON.parse_string(JSON.stringify(d,"",false,true))
	var label = ed.work_title.text.strip_edges()
	var issue = Works.issue("complete",d,standalone)
	if not issue and not Works.recipe_for(d): issue = "请核对制作方案和定稿"
	if not issue and choose_action.is_valid():
		ed.close(true)
		_present(label,d)
		note.text = "已定稿，可保存到库并选用，也可仅用于当前草稿。"
		return
	if not issue:
		if selected_name and selected_name==label: issue = L.update_work(kind,label,works[label],d,index_data[label])
		else: issue = L.save(kind,label,d)
	if issue:
		ed.message.text = issue
		return
	ed.close(true)
	_locate(label)
	note.text = "已保存定稿与制作方案 · "+label


func end_map():
	standalone.hide()
	standalone.queue_free()
	standalone = null
	show()
	move_to_front()
