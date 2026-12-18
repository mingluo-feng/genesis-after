extends ColorRect
## 编辑器持有未应用的分组草稿。数量、面积、实例全部交给 GroupPlan 结算。
const UI = preload("res://game/ui/observer_style.gd")
const Plan = preload("res://map/group_plan.gd")
const Gen = preload("res://map/tile_generator.gd")
const Types = Gen.Types
const Sample = preload("group_sample.gd")
const Library = preload("workshop_library.gd")
const COLORS = ["65d9bd","ebbd78","80afe4","da9291","9fc67e","bd9cdd","71c5d6","cfb090"]
const STEPS = ["地块配置","空间配置","分布规律","生成地图"]
var panel
var host
var menu
var draft
var seed_text
var selected
var collapsed = {}
var icons = {}
var stage = 0
var tabs = []
var body
var catalog
var table
var detail
var summary
var message
var next
var quick
var presets
var search = ""
var result = {}
var save_dialog = ConfirmationDialog.new()
var save_name = LineEdit.new()
var context = PopupMenu.new()
var tile_info = AcceptDialog.new()
var field_controls = {}
var base_button
var base = preload("generation_base.gd").new()
var inspect_map
var batch
var zone_editor
var distribution_editor
var allocation = {}
var result_view
var records = []
var sequence = 0
var original = {}
var original_view = {}
var seed_field


func _label(parent,value,px=17,tint=UI.TEXT):
	return menu._text(parent,value,px,tint)


func _hint(parent,value):
	var label = _label(parent,value,16,UI.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(parent,title,callable,width=0,px=17):
	var button = UI.action(parent,title,callable,width,px)
	button.focus_mode = FOCUS_ALL
	return button


func _line(parent,value,width,limit=24):
	var field = LineEdit.new()
	field.custom_minimum_size = Vector2(width,36)
	field.max_length = limit
	field.text = value
	field.add_theme_font_size_override("font_size",17)
	field.add_theme_stylebox_override("normal",UI.surface(Color("071e29"),7,7))
	field.add_theme_stylebox_override("focus",UI.surface(Color("0b2c37"),7,7,UI.MINT))
	parent.add_child(field)
	return field


func _picker(parent,options,index,width,callback):
	var box = OptionButton.new()
	box.fit_to_longest_item = false
	box.clip_text = true
	box.custom_minimum_size = Vector2(width,36)
	box.add_theme_font_size_override("font_size",16)
	UI.picker(box)
	parent.add_child(box)
	for option in options: box.add_item(str(option))
	box.select(index)
	box.item_selected.connect(callback)
	return box


func _number(parent,value,width,lo,hi,step,callback):
	var spin = SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.value = value
	spin.custom_minimum_size = Vector2(width,36)
	spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var line = spin.get_line_edit()
	line.add_theme_font_size_override("font_size",16)
	line.add_theme_stylebox_override("normal",UI.surface(Color("071e29"),6,6))
	line.add_theme_stylebox_override("focus",UI.surface(Color("0b2c37"),6,6,UI.MINT))
	parent.add_child(spin)
	spin.value_changed.connect(callback)
	return spin


func _clear(parent):
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _scroll(parent):
	var scroll = panel._scroll(parent)
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	var col = host._box(scroll,true,false,6)
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	return col


func _sheet(parent,width=0):
	var sheet = UI.sheet(parent,16)
	sheet.custom_minimum_size.x = width
	if not width: sheet.size_flags_horizontal = SIZE_EXPAND_FILL
	return host._box(sheet,true,false,9)


var work_page
var save_plan
var work_title = LineEdit.new()
var reroll_dialog = ConfirmationDialog.new()
var leave_map = ConfirmationDialog.new()
var first_map = []


func build(settings):
	panel = settings
	base.setup(self)
	menu = panel.menu
	host = panel.host
	color = Color("081821")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = host._box(self,true,false,14)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.offset_left = 36
	page.offset_top = 25
	page.offset_right = -36
	page.offset_bottom = -22
	var row = host._box(page,false,false,12)
	menu.set_icon(_button(row,"",close),"back",32)
	_label(row,"地图制作",36,UI.WHITE).add_theme_font_override("font",menu.serif)
	row.add_spacer(false)
	inspect_map = _button(row,"查看当前地图",_view_current,130)
	inspect_map.tooltip_text = "进入第四步查看地图或重新生成"
	presets = _picker(row,["载入方案"],0,200,_load_saved)
	presets.allow_reselect = true
	save_plan = _button(row,"保存方案",_ask_save,110)
	row.add_child(work_title)
	work_title.custom_minimum_size = Vector2(280,42)
	work_title.max_length = 24
	work_title.placeholder_text = "完整地图名称"
	work_title.hide()
	add_child(leave_map)
	UI.dialog(leave_map,18)
	leave_map.title = "离开制图"
	leave_map.ok_button_text = "保存到地图库"
	leave_map.cancel_button_text = "继续制图"
	leave_map.add_button("放弃修改",true,"discard")
	leave_map.confirmed.connect(func(): work_page.save_map())
	leave_map.custom_action.connect(func(_action):
		leave_map.hide()
		close(true))
	add_child(reroll_dialog)
	UI.dialog(reroll_dialog,18)
	reroll_dialog.dialog_text = "重新生成会清除局部地形和初值。取消可保留当前定稿。"
	reroll_dialog.confirmed.connect(_generate.bind(true))
	row = host._box(page,false,false,0)
	for i in STEPS.size():
		var title = {0:"地块配置与底图",3:"生成地图与视图"}.get(i,STEPS[i])
		var b = _button(row,"%02d    %s" % [i+1,title],_page.bind(i),0,19)
		b.custom_minimum_size.y = 48
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.append(b)
	body = host._box(page,false,true,14)
	UI.rule(page)
	row = host._box(page,false,false,14)
	message = _label(row,"",17)
	message.size_flags_horizontal = SIZE_EXPAND_FILL
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quick = _button(row,"直接生成",_quick_generate,118,19)
	next = _button(row,"",_next,222,22)
	next.custom_minimum_size.y = 54
	next.add_theme_stylebox_override("normal",UI.surface(Color("144440"),10,12,Color("45857a")))
	next.add_theme_color_override("font_color",UI.MINT)
	add_child(save_dialog)
	UI.dialog(save_dialog,20)
	save_dialog.title = "保存到本世界"
	save_dialog.add_child(save_name)
	save_name.custom_minimum_size = Vector2(360,44)
	save_name.max_length = 24
	save_name.placeholder_text = "方案名称"
	save_dialog.register_text_enter(save_name)
	save_dialog.confirmed.connect(_save)
	add_child(tile_info)
	UI.dialog(tile_info,20)
	add_child(context)
	for title in ["复制分组","停用分组","删除分组"]: context.add_item(title)
	context.id_pressed.connect(_context_action)
	hide()


func open(initial_step=0):
	presets.visible = not work_page
	save_plan.visible = not work_page
	work_title.visible = work_page!=null
	records.clear()
	sequence = 0
	var recipe = panel.tile_editor.recipe
	draft = recipe.get("groups",Plan.blank()).duplicate(true)
	seed_text = panel.current_spec()[0]
	selected = draft.rows.front() if draft.rows else null
	icons.clear()
	collapsed.clear()
	search = ""
	original = {}
	original_view = {}
	_refresh_saved()
	move_to_front()
	show()
	_page(initial_step)
	if work_page: first_map = _work_state().duplicate(true)


func open_result(title=""):
	var previous = panel.frozen_draft()
	var view = panel.layers.snapshot()
	if title and not panel.presets.load_group_map(title): return
	open(3)
	original = previous
	original_view = view


func _work_state():
	return [draft,seed_text,work_title.text,panel.world_tiles,panel.genesis_pack,panel.tile_editor.recipe]


func close(apply=false):
	if work_page:
		if not apply and first_map!=_work_state():
			var ready = _groups_match() and panel.map_ready and not panel.generating.is_started() and panel.current_spec()[0]==seed_text
			leave_map.get_ok_button().disabled = not ready
			leave_map.dialog_text = "当前地图尚未保存。" if ready else "制作方案尚未定稿。请继续制图，生成并核对地图后再保存。"
			leave_map.popup_centered()
			return
		_release_result()
		work_page.end_map()
		return
	_release_result()
	records.clear()
	hide()
	_clear(body)
	if original and not apply:
		original.world_tiles = panel.world_tiles.duplicate(true)
		base.rollback(original.world_tiles,panel.collection)
		original.collection = panel.collection.duplicate(true)
		panel._fill(original)
		panel.layers.apply_view(original_view)
	original = {}
	original_view = {}
	base.added.clear()
	draft = null
	selected = null
	icons.clear()


func _view_current():
	_page(3)


func _release_result():
	if result_view:
		result_view.release()
		result_view = null


func _remember():
	if original: return
	original = panel.frozen_draft()
	original_view = panel.layers.snapshot()


func has_preview():
	return not panel.map_pending and panel.tile_editor.recipe.has("groups")


func _groups_match():
	if not has_preview() or seed_text!=panel.key_field.text.strip_edges(): return false
	return _plan_for_map()==panel.tile_editor.recipe.groups


func _plan_for_map():
	if draft.has("drawing") and not Plan.Drawing.active(draft,seed_text):
		var fresh = draft.duplicate()
		fresh.erase("drawing")
		return fresh
	# 底图轮廓签名包含初始空间，生成时也要保留。
	if draft.has("drawing"): return draft
	if not work_page and draft.has("layout") and not draft.get("distribution",[]) and Plan.Zones.plain(draft.layout) and draft.layout.zones[0].name=="区域 1" and not draft.layout.separate and not panel.tile_editor.recipe.get("groups",{}).has("layout"):
		var plain = draft.duplicate()
		plain.erase("layout")
		return plain
	return draft


func _refresh_saved():
	presets.clear()
	presets.add_item("载入方案")
	for title in panel.collection.get("groups",{}): presets.add_item(title)
	presets.select(0)


func _ask_save():
	save_name.clear()
	save_dialog.popup_centered()
	save_name.grab_focus()


func _save():
	_update()
	if quick.disabled: return
	var issue = Library.store_local(panel.collection,"groups",save_name.text.strip_edges(),{"plan":_plan_for_map(),"key":seed_text})
	if issue:
		message.text = issue
		return
	_refresh_saved()
	message.text = "已收录方案。保存世界后可以再次载入。"


func _load_saved(i):
	if not i: return
	var saved = panel.collection.groups[presets.get_item_text(i)]
	presets.select(0)
	if not saved.get("key") is String or saved.key.length()>64 or not saved.key.strip_edges():
		message.text = "方案种子无效"
		return
	var check = Plan.instances(saved.get("plan"),panel.world_tiles,saved.key)
	if check.has("error"):
		message.text = check.error
		return
	draft = saved.plan.duplicate(true)
	seed_text = saved.key
	selected = draft.rows.front()
	collapsed.clear()
	_page(0)


func _page(i):
	_release_result()
	stage = i
	for n in tabs.size(): UI.button(tabs[n],n==stage,true)
	_clear(body)
	field_controls.clear()
	next.text = "生成地图   →" if i==3 else "下一步 · "+STEPS[i+1]+"   →"
	quick.visible = stage<3
	quick.text = "直接生成"
	if stage==0: _groups()
	elif stage==1:
		if not draft.has("layout"): draft.layout = Plan.Zones.initial()
		zone_editor = preload("zone_editor.gd").new()
		body.add_child(zone_editor)
		zone_editor.build(self)
	elif stage==2:
		distribution_editor = preload("distribution_editor.gd").new()
		body.add_child(distribution_editor)
		distribution_editor.build(self)
	else: _settings()
	_update()


func _next():
	if next.disabled: return
	if stage==3 and _groups_match() and panel.map_ready and not panel.generating.is_started():
		if work_page:
			work_page.save_map()
			return
		close(true)
		panel.before_edit = {}
		panel._tab(0)
	elif stage==3: _generate()
	else: _page(stage+1)


func _quick_generate():
	if stage==3:
		seed_text = panel._random_key()
		seed_field.text = seed_text
	_generate()


func _groups():
	var left = _sheet(body,270)
	base_button = _button(left,"从地形底图生成",base.open)
	base_button.tooltip_text = "预览海陆与山川，按底图划分地块与分组"
	UI.rule(left)
	_label(left,"基础地块库",21,UI.MINT)
	var filter = _line(left,search,0)
	filter.placeholder_text = "搜索本世界地块"
	filter.clear_button_enabled = true
	filter.text_changed.connect(func(v):search = v; _catalog())
	catalog = _scroll(left)
	UI.rule(left)
	_button(left,"＋  新建地块",_new_tile)
	_button(left,"从基础地块库选择",_import_tiles)
	var center = _sheet(body)
	var head = host._box(center,false,false,6)
	_label(head,"生成分组",21,UI.MINT)
	head.add_spacer(false)
	_button(head,"均分数量",_balance.bind("mode"),88,16)
	_button(head,"均分面积",_balance.bind("area_mode"),88,16)
	var global = host._box(center,false,false,8)
	_label(global,"总数",16,UI.DIM)
	field_controls.total = _number(global,draft.total,87,1,255,1,func(n): draft.total = int(n); _update())
	global.add_spacer(false)
	_label(global,"世界面积",16,UI.DIM)
	field_controls.area = _number(global,draft.area,137,0.001,1e9,0.001,func(n):draft.area = n; _update())
	var unit = _line(global,draft.unit,110,12)
	unit.tooltip_text = "自定义面积单位"
	unit.text_changed.connect(func(s):draft.unit = s.strip_edges(); _update())
	unit.focus_exited.connect(_unit_changed)
	UI.rule(center)
	var cols = host._box(center,false,false,6)
	_label(cols,"    分组名称",16,UI.DIM).size_flags_horizontal = SIZE_EXPAND_FILL
	for pair in [["数量",85],["面积 %",106],["形状偏好",123],["",46]]:
		var l = _label(cols,pair[0],16,UI.DIM)
		l.custom_minimum_size.x = pair[1]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	table = _scroll(center)
	table.set_drag_forwarding(Callable(),_can_drop,_drop)
	table.get_parent().set_drag_forwarding(Callable(),_can_drop,_drop)
	UI.rule(center)
	summary = host._box(center,true,false,8)
	detail = _scroll(_sheet(body,372))
	_catalog()
	_detail()


func _unit_changed():
	if visible and stage==0 and draft and selected and selected.area_mode>=2:
		field_controls.amount.get_parent().get_child(0).text = draft.unit


func _icon(tile):
	if not icons.has(tile.id):
		var img = Gen.Types.Art.image(tile.image,"tile")
		img.resize(42,42)
		icons[tile.id] = ImageTexture.create_from_image(img)
	return icons[tile.id]


func _catalog():
	_clear(catalog)
	var tiles = panel.world_tiles
	for id in tiles:
		var tile = tiles[id]
		if search.strip_edges() and not tile.name.containsn(search.strip_edges()): continue
		var row = host._box(catalog,false,false,2)
		var used = draft.rows.filter(func(g):return g.tile==id).size()
		var card = _button(row,tile.name+("  ·  %d" % used if used else ""),_inspect.bind(tile))
		card.icon = _icon(tile)
		card.clip_text = true
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.tooltip_text = "%s  ·  已用 %d 组\n点击查看，拖动到中间添加分组" % [tile.name,used]
		card.set_drag_forwarding(_drag.bind(tile),Callable(),Callable())
		var plus = _button(row,"＋",_add.bind(tile),38,22)
		plus.tooltip_text = "添加「%s」分组" % tile.name
		plus.add_theme_color_override("font_color",UI.MINT)
	if not catalog.get_child_count(): _hint(catalog,"还没有基础地块。请新建地块或从工坊添加。" if not tiles else "未找到匹配的地块。")


func _drag(_pos,tile):
	var label = Label.new()
	label.text = tile.name
	set_drag_preview(label)
	return {"group_tile":tile.id}


func _can_drop(_pos,data):
	return data is Dictionary and panel.world_tiles.has(data.get("group_tile"))


func _drop(_pos,data):
	_add(panel.world_tiles[data.group_tile])


func _inspect(tile):
	tile_info.title = tile.name
	var lines = [Gen.Types.Profile.describe(Gen.Types.independent(tile).params)]
	for k in tile.attributes: lines.append("%s    %s" % [k,tile.attributes[k]])
	lines.append("地块规律    %d 条" % tile.rules.size())
	for rule in tile.rules:
		lines.append("每 %s 年    %s %s %s" % [rule.get("every",1),rule.get("target",""),rule.get("op",""),rule.get("amount","")])
	tile_info.dialog_text = "\n".join(lines)
	tile_info.popup_centered_clamped(Vector2i(460,320),0.85)


func _new_tile():
	if work_page:
		menu.pick_work("tile","加入制图",_picked_tiles,true)
		return
	menu.edit_tile("new",func(tile):
		if tile: _add(tile)
		else: _catalog())


func _import_tiles():
	menu.pick_work("tile","加入制图",_picked_tiles)


func _picked_tiles(tiles):
	if work_page and draft.rows.size()+tiles.size()>240: return "加入后超过 240 个分组，请减少选择。"
	var issue = panel.WorldTiles.add_many(panel,tiles)
	if issue: return issue
	_catalog()
	if work_page:
		for tile in tiles: _add(panel.world_tiles[tile.id])
	return ""


func _add(tile,copy=null):
	if draft.rows.size()>=240:
		message.text = "最多 240 个分组"
		return
	var g = Plan.group(tile)
	if copy:
		g.merge(copy,true)
		g.id = Crypto.new().generate_random_bytes(8).hex_encode()
	var prefix = g.name.left(24)
	g.name = prefix
	var n = 2
	while draft.rows.any(func(other):return other.name==g.name):
		g.name = prefix.left(20)+" "+str(n)
		n+=1
	draft.rows.append(g)
	collapsed.erase(tile.id)
	_select(g)
	_catalog()
	var panel_scroll = table.get_parent()
	for row in table.get_children():
		if row.get_meta("group","")==g.id:
			_reveal.call_deferred(panel_scroll,row)
			break


func _reveal(scroll,row):
	if is_instance_valid(scroll) and is_instance_valid(row) and scroll.is_ancestor_of(row):
		scroll.ensure_control_visible(row)


func _balance(key):
	for g in draft.rows:
		if not g.enabled: continue
		g[key] = 0
		g["weight" if key=="mode" else "area_weight"] = 1
	_select(selected)


func _select(g):
	selected = g
	detail.get_parent().scroll_vertical = 0
	_detail()
	_update()


func _context_action(index):
	match index:
		0: _add(panel.world_tiles[selected.tile],selected)
		1:
			selected.enabled = not selected.enabled
			_select(selected)
		2:
			if draft.has("layout"): draft.layout.counts.erase(selected.id)
			draft.rows.erase(selected)
			_select(draft.rows.front() if draft.rows else null)
			_catalog()


func _menu(g):
	_select(g)
	context.set_item_text(1,"停用分组" if g.enabled else "启用分组")
	context.position = Vector2i(get_global_mouse_position())
	context.popup()


func _row_input(event,g):
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT: _menu(g)
		elif event.double_click:
			_select(g)
			field_controls.name.grab_focus()
			field_controls.name.select_all()


func _color(id):
	return Color(COLORS[panel.world_tiles.keys().find(id)%COLORS.size()])


func _update():
	result = Plan.resolve(draft,panel.world_tiles,seed_text,false)
	inspect_map.visible = stage!=3 and _groups_match()
	var types = {}
	for g in draft.rows:
		if g.enabled: types[g.tile] = true
	var invalid = result.has("error")
	allocation = {}
	if not invalid and draft.has("layout"):
		allocation = Plan.Zones.allocation(draft.layout,result,Plan.expand(draft,result,seed_text))
	var conflict = allocation.get("issue","")
	var rule_issue = Plan.Distribution.problem(draft,panel.world_tiles) if not invalid else ""
	message.text = result.error if invalid else "%d 种地块    /    %d 个启用分组    /    %d 块    ·    %.3f %s" % [types.size(),result.rows.size(),draft.total,draft.area,draft.unit]
	if conflict: message.text = "空间配置 · "+conflict
	elif rule_issue: message.text = "分布规律 · "+rule_issue
	elif allocation: message.text+="    /    %d 个区域" % draft.layout.zones.size()
	if not invalid and not conflict and not rule_issue and draft.has("drawing"):
		message.text+="    ·    "+("沿用现有分区" if Plan.Drawing.active(draft,seed_text) else "生成时将重新划界")
	message.add_theme_color_override("font_color",Color("efbd7d") if invalid or conflict or rule_issue else UI.TEXT)
	if not draft.rows:
		message.text = "从底图生成分组，或点地块旁的 ＋ 手动添加。"
		message.add_theme_color_override("font_color",UI.DIM)
	if not seed_text:
		message.text = "请在「生成地图」中填写种子或点击「换一个」"
	next.disabled = invalid or (stage>0 and not conflict.is_empty()) or (stage>=2 and not rule_issue.is_empty())
	quick.disabled = invalid or not seed_text or not conflict.is_empty() or not rule_issue.is_empty()
	if stage==3 and not seed_text: next.disabled = true
	if stage==0: _table()
	elif stage==1: zone_editor.refresh(allocation)
	elif stage==3:
		_review()
		var current = not quick.disabled and _groups_match()
		result_view.refresh(current,current and panel.generating.is_started())



func _table():
	_clear(table)
	_clear(summary)
	var totals = {}
	for g in draft.rows:
		var bucket = totals.get_or_add(g.tile,{"rows":[],"n":0,"area":0.0})
		bucket.rows.append(g)
		if not g.enabled: continue
		bucket.n+=result.get("counts",{}).get(g.id,int(g.count) if g.mode==1 else 0)
		bucket.area+=result.get("areas",{}).get(g.id,draft.area*g.share/100 if g.area_mode==1 else 0.0)
	if not totals:
		var intro = host._box(table,true,false,14)
		intro.custom_minimum_size.y = 285
		intro.alignment = BoxContainer.ALIGNMENT_CENTER
		_label(intro,"从底图或地块开始",23,UI.WHITE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint(intro,"左上角可按底图自动分组，也可以从左侧拖入地块。").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var row = host._box(intro,false,false,8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		if panel.world_tiles:
			_button(row,"＋  添加全部地块",_add_all,180)
		else:
			_button(row,"＋  新建地块",_new_tile,135)
			_button(row,"从工坊添加",_import_tiles,135)
	for id in totals:
		var tile = panel.world_tiles[id]
		var bucket = totals[id]
		var row = host._box(table,false,false,6)
		var b = _button(row,("＋  " if collapsed.has(id) else "－  ")+tile.name,_fold.bind(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_color_override("font_color",_color(id))
		for pair in [[str(bucket.n),85],["%.2f" % (bucket.area*100/maxf(draft.area,0.001)),106],["%d 组" % bucket.rows.size(),123]]:
			var label = _label(row,pair[0],16,_color(id))
			label.custom_minimum_size.x = pair[1]
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_button(row,"＋",_add.bind(tile),38)
		if not collapsed.has(id):
			for g in bucket.rows: _group_row(g)
	for k in ["n","area"]:
		var row = host._box(summary,false,false,10)
		_label(row,"数量构成" if k=="n" else "面积构成",16,UI.DIM)
		var bar = host._box(row,false,false,2)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		var full = 0.0
		for id in totals:
			var amount = totals[id][k]
			if amount<=0: continue
			full+=amount
			var strip = ColorRect.new()
			strip.color = _color(id)
			strip.size_flags_horizontal = SIZE_EXPAND_FILL
			strip.size_flags_stretch_ratio = amount
			strip.tooltip_text = panel.world_tiles[id].name+"   "+(str(int(amount))+" 块" if k=="n" else "%.3f %s" % [amount,draft.unit])
			bar.add_child(strip)
		_label(row,("%d 块" % full if k=="n" else "%.1f%%" % (100*full/draft.area)) if not result.has("error") else "—",16,UI.TEXT)


func _add_all():
	for tile in panel.world_tiles.values():
		if draft.rows.size()>=Gen.Types.MAX_TYPES: break
		draft.rows.append(Plan.group(tile))
	_select(draft.rows.front())
	_catalog()


func _fold(id):
	if collapsed.has(id): collapsed.erase(id)
	else: collapsed[id] = true
	_table()


func _group_row(g):
	var row = host._box(table,false,false,6)
	row.set_meta("group",g.id)
	row.gui_input.connect(_row_input.bind(g))
	var check = CheckBox.new()
	UI.check(check)
	row.add_child(check)
	check.button_pressed = g.enabled
	check.tooltip_text = "参与生成"
	check.toggled.connect(func(on):g.enabled = on; _select(g))
	var b = _button(row,g.name,_select.bind(g),0,16)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.tooltip_text = g.name+"  ·  双击改名，右键操作"
	b.gui_input.connect(_row_input.bind(g))
	if selected==g:
		b.add_theme_stylebox_override("normal",UI.surface(Color("164044"),7,7,UI.MINT))
		b.add_theme_color_override("font_color",UI.MINT)
	var n = result.get("counts",{}).get(g.id,g.count)
	var share = result.get("areas",{}).get(g.id,draft.area*g.share*0.01)*100/draft.area
	var count = _number(row,n,85,1,255,1,func(v):g.mode = 1; g.count = int(v); _select(g))
	var area = _number(row,share,106,0.001,100,0.001,func(v):g.area_mode = 1; g.share = v; _select(g))
	count.tooltip_text = Plan.COUNTS[g.mode]+" · 输入数字锁定数量"
	area.tooltip_text = Plan.AREAS[g.area_mode]+" · 输入百分比锁定面积"
	for pair in [[count,g.mode],[area,g.area_mode]]:
		pair[0].editable = g.enabled
		if pair[1]: pair[0].get_line_edit().add_theme_color_override("font_color",UI.MINT)
	_picker(row,Plan.SHAPES.keys(),Plan.SHAPES.keys().find(g.shape),123,func(i):_shape(g,i))
	_button(row,"⋯",_menu.bind(g),38,22)
	if not g.enabled: row.modulate.a = 0.55


func _shape(g,i):
	g.shape = Plan.SHAPES.keys()[i]
	if g.shape!="自定义":
		var preset = Plan.SHAPES[g.shape]
		g.ratio = preset[0]
		g.rough = preset[1]
		g.compact = preset[2]
	_select(g)


func _pair(label):
	var row = host._box(detail,false,false,7)
	_label(row,label,16,UI.DIM).size_flags_horizontal = SIZE_EXPAND_FILL
	return row


func _param(key,title,step=1):
	var g = selected
	var limits = Plan.LIMITS[key]
	var spin = _number(_pair(title),g[key],150,limits[0],limits[1],step,func(v):
		g[key] = v
		if key in ["ratio","rough","compact"]: g.shape = "自定义"
		_update())
	field_controls[key] = spin
	return spin


func _mode(key,choices,title):
	var g = selected
	var apply = func(i):
		if not result.has("error") and g.enabled:
			var n = result.counts[g.id]
			var a = result.areas[g.id]
			if key=="mode":
				g.count = n
				if i==2:
					g.low = maxi(1,n/2)
					g.high = mini(240,n*2)
			elif i==1: g.share = 100*a/draft.area
			elif i==2: g.amount = a
			elif i==3: g.amount = a/n
		g[key] = i
		_detail()
		_update()
	field_controls[key] = _picker(_pair(title),choices,g[key],158,apply)


func _detail():
	_clear(detail)
	var head = host._box(detail,false,false,4)
	_label(head,"分组详情",21,UI.MINT)
	head.add_spacer(false)
	if not selected:
		_hint(detail,"选择一个分组，设置它的数量、面积和轮廓。")
		UI.rule(detail)
		_label(detail,"自动分配",18)
		_hint(detail,"新分组默认平分剩余数量和面积。直接在表中输入数字即可锁定该项，切回权重模式可解除锁定。")
		return
	_button(head,"复制",_context_action.bind(0),52,16)
	_button(head,"删除",_context_action.bind(2),52,16)
	var g = selected
	var name_box = _line(detail,g.name,0)
	field_controls.name = name_box
	name_box.text_changed.connect(func(s):g.name = s.strip_edges(); _update())
	var ids = panel.world_tiles.keys()
	_picker(_pair("基础地块"),ids.map(func(id):return panel.world_tiles[id].name),ids.find(g.tile),180,func(i):
		g.tile = ids[i]
		collapsed.erase(g.tile)
		_catalog()
		_update())
	var note = _line(detail,g.note,0,120)
	note.placeholder_text = "分组说明（可选）"
	note.text_changed.connect(func(s):g.note = s)
	UI.rule(detail)
	_mode("mode",Plan.COUNTS,"生成数量")
	if g.mode==0: _param("weight","数量权重")
	elif g.mode==1: _param("count","固定数量")
	else:
		_param("low","最少")
		_param("high","最多")
	_mode("area_mode",Plan.AREAS,"面积分配")
	if g.area_mode==0: _param("area_weight","面积权重")
	elif g.area_mode==1: _param("share","占全图 %",0.001)
	else: _param("amount",draft.unit,0.001)
	_param("vary","大小差异 %")
	var limits = _button(detail,"单块面积限制   "+("－" if g.minimum or g.maximum else "＋"),_toggle_limits,0,16)
	field_controls.limits = limits
	var bounds = []
	for pair in [["minimum","最小面积"],["maximum","最大面积"]]:
		var field = _param(pair[0],pair[1],0.001)
		field.tooltip_text = "单位与世界面积一致，0 表示自动"
		field.get_parent().visible = g.minimum>0 or g.maximum>0
		bounds.append(field.get_parent())
	field_controls.bounds = bounds
	UI.rule(detail)
	var shape_box = _picker(_pair("形状偏好"),Plan.SHAPES.keys(),Plan.SHAPES.keys().find(g.shape),160,func(i):_shape(g,i))
	var sample = Sample.new()
	sample.row = g
	sample.custom_minimum_size.y = 90
	detail.add_child(sample)
	_button(detail,"换一组轮廓样例",func():sample.variation+=1; sample.queue_redraw(),0,16)
	_picker(_pair("方向偏好"),Plan.AXES,g.direction,150,func(i):g.direction=i; sample.queue_redraw())
	for pair in [["ratio","长宽比"],["rough","边缘曲折 %"],["compact","紧凑程度 %"]]:
		var field = _param(pair[0],pair[1],0.1 if pair[0]=="ratio" else 1)
		field.value_changed.connect(func(_v):
			shape_box.select(Plan.SHAPES.keys().find(g.shape))
			sample.queue_redraw())


func _toggle_limits():
	for item in field_controls.bounds: item.visible = not item.visible
	field_controls.limits.text = "单块面积限制   "+("－" if field_controls.bounds[0].visible else "＋")


func _settings():
	var left = _sheet(body,408)
	_label(left,STEPS[stage],23,UI.MINT)
	UI.rule(left)
	_label(left,"世界种子",18)
	var row = host._box(left,false,false,8)
	seed_field = _line(row,seed_text,0,64)
	seed_field.size_flags_horizontal = SIZE_EXPAND_FILL
	seed_field.text_changed.connect(func(s):seed_text=s.strip_edges(); _update())
	_button(row,"换一个",func():seed_text=panel._random_key(); seed_field.text=seed_text; _update())
	_remember()
	result_view = preload("generation_result.gd").new()
	result_view.build(self,left,_sheet(body))


func _review():
	_clear(summary)
	if result.has("error"):
		_hint(summary,result.error)
		return
	if allocation:
		_label(summary,"独立画布" if draft.layout.separate else "共用画布",17,UI.MINT)
		for i in draft.layout.zones.size():
			var z = draft.layout.zones[i]
			_label(summary,"%s    ·    %s    ·    %d 块    ·    %.3f %s" % [z.name,Plan.Zones.SHAPES[z.shape],allocation.totals[i],allocation.areas[i]*float(draft.area)/Plan.Geo.SIZE,draft.unit],16).clip_text = true
		UI.rule(summary)
	for i in result.rows.size():
		var g = result.rows[i]
		var line = host._box(summary,false,false,14)
		var tile = panel.world_tiles[g.tile]
		var icon = TextureRect.new()
		icon.texture = _icon(tile)
		line.add_child(icon)
		var col = host._box(line,true,true,4)
		var l = _label(col,g.name,18,_color(g.tile))
		l.clip_text = true
		var detail_line = _label(col,"%s  ·  %s  ·  %d 格" % [tile.name,g.shape,result.pixels[i]],15,UI.DIM)
		detail_line.clip_text = true
		_label(line,"%d 块     %.3f%%     %.3f %s" % [result.counts[g.id],100*result.areas[g.id]/draft.area,result.areas[g.id],draft.unit])
		var sample = Sample.new()
		sample.row = g
		sample.custom_minimum_size = Vector2(155,56)
		line.add_child(sample)
		UI.rule(summary)


func _generate(confirmed=false):
	_update()
	if result.has("error") or allocation.get("issue",""): return
	if not seed_text:
		message.text = "请填写种子或点击「换一个」"
		return
	var recipe = Plan.recipe(_plan_for_map(),panel.world_tiles)
	var issue = Gen.problem(recipe)
	if issue:
		message.text = issue
		return
	var plan = panel.frozen_draft()
	if work_page and not confirmed and has_preview() and (plan.get("generator")!=recipe or plan.key!=seed_text):
		reroll_dialog.popup_centered()
		return
	if work_page:
		plan.erase("fixed_map")
		if confirmed and plan.has("genesis"):
			for key in plan.genesis.objects.keys():
				if key.begins_with("tile/"): plan.genesis.objects.erase(key)
	plan.erase("map_pending")
	if plan.get("generator")!=recipe or plan.key!=seed_text:
		plan.erase("terrain_edits")
		plan.erase("attributes")
	plan.key = seed_text
	plan.generator = recipe
	plan.regions = int(draft.total)
	plan.relief = {"partition":{"grouped":1}}
	if stage!=3: _page(3)
	panel._fill(plan)
	_update()
