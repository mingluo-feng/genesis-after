extends ConfirmationDialog
## 仅浏览已装入世界的副本。选中时预览，确认时才替换本局设定。
const UI = preload("res://game/ui/observer_style.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Plans = preload("res://game/world/opening_plans.gd")
const TITLES = {"map":"地图","opening":"开局方案"}
var page
var panel
var search = LineEdit.new()
var list
var detail
var notice
var actions
var rebind = ConfirmationDialog.new()
var remove_dialog = ConfirmationDialog.new()
var items = {}
var buttons = {}
var selected = ""
var category
var managing
var thumbnails = {}
var loading = Thread.new()
var job = {}


func build(controller):
	page = controller
	panel = page.panel
	panel.add_child(self)
	UI.dialog(self,22)
	UI.button(get_cancel_button())
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	confirmed.connect(_accept)
	var col = panel.host._box(self,true,true,14)
	col.add_child(search)
	search.placeholder_text = "搜索本世界收录的名称"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 42
	search.text_changed.connect(_filter)
	var row = panel.host._box(col,false,true,24)
	list = GridContainer.new()
	list.add_theme_constant_override("h_separation",10)
	list.add_theme_constant_override("v_separation",10)
	var scroll = panel._scroll(row)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side = panel._scroll(row)
	side.custom_minimum_size.x = 308
	detail = panel.menu._text(side,"",17,UI.TEXT)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_constant_override("line_spacing",6)
	actions = panel.host._box(col,false,false,14)
	UI.action(actions,"新建方案",_begin.bind(true),120,17,"plus")
	UI.action(actions,"设为默认",_default,115,17)
	UI.action(actions,"删除",_remove,90,17)
	notice = panel.menu._text(col,"",16,UI.MINT)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size = Vector2(480,42)
	notice.max_lines_visible = 2
	panel.add_child(rebind)
	UI.dialog(rebind,18)
	rebind.title = "更换方案地图"
	rebind.ok_button_text = "在当前地图重新选址"
	rebind.cancel_button_text = "取消"
	rebind.confirmed.connect(func(): page.begin_edit(selected,true))
	add_child(remove_dialog)
	UI.dialog(remove_dialog,18)
	remove_dialog.title = "删除开局方案"
	remove_dialog.ok_button_text = "删除"
	remove_dialog.cancel_button_text = "取消"
	remove_dialog.confirmed.connect(_delete)
	set_process(false)
	visibility_changed.connect(func(): set_process(visible and category=="map" or loading.is_started()))


func open(kind,manage=false):
	if not TITLES.has(kind) or (manage and kind!="opening"): return
	category = kind
	managing = manage
	items = panel.collection.get("opening",{}) if manage else page.catalog[kind]
	actions.visible = manage
	title = "管理开局方案" if manage else "选择"+TITLES[kind]
	ok_button_text = "编辑方案" if manage else "采用"+TITLES[kind]
	search.clear()
	list.columns = 2 if kind=="map" else 1
	buttons.clear()
	thumbnails.clear()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for key in items:
		var btn = UI.action(list,"",_select.bind(key),0,18)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.tooltip_text = key
		btn.custom_minimum_size.y = 54
		if kind=="map":
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			btn.custom_minimum_size.y = 156
			if key==page.chosen.map and panel.map_ready and panel.sample.terrain_image:
				btn.icon = ImageTexture.create_from_image(_render(panel.sample.terrain_image))
			else:
				btn.icon = UI.Icons.icon("atlas",68,"#467178")
				thumbnails[key] = btn
		buttons[key] = btn
	_select(Plans.primary(items) if manage else page.chosen[kind])
	popup_centered_clamped(Vector2i(904,550),.92)
	list.get_parent().scroll_vertical = 0
	_scroll_to_selection.call_deferred()
	search.grab_focus()


func _scroll_to_selection():
	if visible and buttons.has(selected): list.get_parent().ensure_control_visible(buttons[selected])


func _filter(text):
	for key in buttons: buttons[key].visible = text.is_empty() or key.findn(text)>=0
	if not selected or not buttons[selected].visible:
		var visible_keys = buttons.keys().filter(func(k):return buttons[k].visible)
		_select(visible_keys.front() if visible_keys else "")
	list.get_parent().scroll_vertical = 0


func _select(key):
	selected = key
	get_ok_button().disabled = not key
	for button in actions.get_children().slice(1): button.disabled = not key
	if managing: actions.get_child(2).disabled = items.size()<=1 or not key
	for name_key in buttons:
		var active = items[name_key].default if category=="opening" else name_key==page.chosen[category]
		var tag = "默认" if category=="opening" else "当前"
		buttons[name_key].text = (tag+"  ·  " if active else "")+name_key
		UI.button(buttons[name_key],name_key==key)
		if category=="map":
			for state in ["normal","hover","pressed"]: buttons[name_key].add_theme_color_override("icon_"+state+"_color",Color.WHITE)
		if name_key==key: buttons[name_key].add_theme_stylebox_override("normal",UI.surface(Color("103b40"),6,8,Color("44857c")))
	detail.get_parent().scroll_vertical = 0
	detail.text = "暂无开局方案，点击「新建方案」从当前布局开始。" if not items else "没有匹配的名称"
	notice.text = "保存世界后生效。新建方案会复制当前布局与物资。" if managing else "仅显示本世界收录的"+TITLES[category]
	if not key: return
	var data = items[key]
	detail.text = key+"\n\n"
	if category=="opening":
		var names = data.roster.map(func(cid):return panel.candidates.get(cid,{}).get("name","已移除"))
		var rights = []
		for flag in Plans.RIGHTS:
			if data[flag]: rights.append(Plans.RIGHTS[flag])
		var supplies = []
		for id in panel.basis_pack.stores:
			var row = panel.basis_pack.stores[id]
			var fallback = Plans.amount({"basis":panel.basis_pack,"stock":panel.stock},id) if managing else page.world_amounts[id]
			supplies.append(row.name+" "+str(mini(data.stores.get(id,fallback),Plans.limit(id,row)))+(" / 人" if Plans.unit(id)=="每人" else ""))
		detail.text += (data.description+"\n\n" if data.description else "")+"参演 %d 国   ·   已选址 %d 国\n"%[names.size(),data.capitals.size()+data.origins.size()]
		detail.text += "、".join(names)+"\n\n"+("允许"+"、".join(rights) if rights else "名单与出发地固定")
		detail.text += "\n\n首都间距 %d 步\n"%data.spacing+"　".join(supplies)
		if not managing: notice.text = "采用方案将重设名单、出发地、间距和物资。倍速与暂停年份保留。"
		if not managing and not page._matches(data,panel._draft()):
			if data.allow_sites: notice.text = "出发地属于另一幅地图，采用后将自动选址。"
			else:
				var target = page.linked_map(data,page.catalog.map)
				notice.text = "采用后将一并切换到「%s」。"%target if target else "对应地图已移除，请在编辑世界中重新指定出发地。"
				get_ok_button().disabled = not target
		return
	var issue = Library.problem(category,data,panel)
	if issue:
		get_ok_button().disabled = true
		notice.text = issue
		return
	detail.text += "地区数　%d\n地图种子　%s\n\n地块属性　%d 项"%[data.regions,data.key,data.get("attributes",{}).size()]
	if not page._matches(page.active,data):
		notice.text = "更换地图后出发地将改为自动分配。" if page.can_place() else "当前方案固定了出发地，请先更换开局方案。"
		get_ok_button().disabled = not page.can_place()


func _accept():
	if not selected or get_ok_button().disabled: return
	if managing:
		_begin(false)
		return
	var issue = page.choose(category,selected)
	if issue: notice.text = issue
	else: hide()


func _begin(create):
	hide()
	page.begin_edit("" if create else selected)


func ask_rebind(key,issue):
	selected = key
	rebind.dialog_text = issue+"\n继续编辑将清除原出发地，保存方案后生效。"
	rebind.popup_centered()


func _default():
	for key in items: items[key].default = key==selected
	page.update_default()
	items = panel.collection.opening
	_select(selected)


func _remove():
	remove_dialog.dialog_text = "确定从本世界移除「%s」？"%selected
	remove_dialog.popup_centered()


func _delete():
	if items.size()<=1: return
	items.erase(selected)
	items[Plans.primary(items)].default = true
	page.update_default()
	open("opening",true)


# 只生成滚动窗口中可见的缩略图。后台制图不接触当前预览和模拟。
func _process(_delta):
	if loading.is_started():
		if loading.is_alive(): return
		var image = loading.wait_to_finish()
		if image and is_instance_valid(job.button) and buttons.get(job.key)==job.button:
			job.button.icon = ImageTexture.create_from_image(image)
		job = {}
	if not visible or category!="map":
		set_process(false)
		return
	var pending = thumbnails.keys()
	if selected in thumbnails: pending.push_front(selected)
	for key in pending:
		var btn = thumbnails[key]
		if not btn.visible or not list.get_parent().get_global_rect().intersects(btn.get_global_rect()): continue
		thumbnails.erase(key)
		var data = items[key]
		if Library.problem("map",data,panel): return
		job = {"key":key,"button":btn}
		loading.start(_thumbnail.bind(panel._spec(data,data.key),data.get("terrain_edits",{})))
		return


func _thumbnail(spec,edits):
	var map = panel._build_data(spec,edits)
	if map.shape_error or not map.terrain_image: return null
	return _render(map.terrain_image)


func _render(terrain):
	var img = terrain.duplicate()
	img.resize(168,106,Image.INTERPOLATE_NEAREST)
	for y in img.get_height():
		for x in img.get_width():
			var c = img.get_pixel(x,y)
			var color = Color("123949").lerp(Color("246274"),c.r*1.9)
			if c.r>=.5: color = Color("c3b47a").lerp(Color("54865e"),c.g).lerp(Color("d9d3bb"),maxf(0,c.r-.65)*2)
			img.set_pixel(x,y,color)
	return img


func _exit_tree():
	if loading.is_started(): loading.wait_to_finish()
