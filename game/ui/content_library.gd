extends MarginContainer
## 通用素材汇集内置样例与工坊作品。世界内容库只读正在编辑的草稿，保留未保存的修改。
const Samples = preload("res://game/world/material_samples.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Works = preload("res://game/world/works.gd")
const UI = preload("res://game/ui/observer_style.gd")
const SHARED = {"tile":"基础地块","surface_feature":"地块特性","base":"母图生成样例"}
const WORLD = {"tile":"基础地块","attribute":"世界属性","map":"地图","wonder":"实体","species":"种族","country":"国家"}
const TOOL = {"tile":"基础地块","attribute":"世界属性","map":"地图生成","wonder":"实体","species":"种族","country":"国家"}
var menu
var return_shelf
var panel
var filter = LineEdit.new()
var sections = {}
var kind
var list = ItemList.new()
var entries = []
var heading
var title
var detail
var action
var create
var new_tile
var tile_tools
var duplicate_tile
var export_tile
var delete_tile
var transfer = preload("work_transfer.gd").new()
var confirm_delete = ConfirmationDialog.new()
var pending_delete = {}
var collect
var note
var tabs
var programs
var samples_only = CheckBox.new()
var texture = TextureRect.new()
var map_preview = preload("work_map_preview.gd").new()


func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("071923"))


func build(parent):
	menu = parent
	var host = menu.host
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left","top","right","bottom"]:
		add_theme_constant_override("margin_"+edge,56)
	var column = host._box(self,true,true,22)
	var head = host._box(column,false,false,24)
	menu.set_icon(menu.plain_button(head,"",close),"back",34)
	title = menu._text(head,"",37,menu.WHITE)
	title.add_theme_font_override("font",menu.serif)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	new_tile = menu.plain_button(head,"＋ 新建地块",_new_tile,20,menu.MINT)
	programs = menu.plain_button(head,"属性与规律",func():
		hide()
		menu.shelf.open("基础地块库"),18,menu.MINT)
	head.add_child(samples_only)
	samples_only.text = "只看样例"
	UI.check(samples_only)
	samples_only.toggled.connect(func(_on): _search(filter.text))
	head.add_child(filter)
	filter.placeholder_text = "按名称查找"
	filter.custom_minimum_size = Vector2(300,44)
	filter.add_theme_font_size_override("font_size",19)
	filter.clear_button_enabled = true
	filter.text_changed.connect(_search)
	tabs = host._box(column,false,false,28)
	var row = host._box(column,false,true,30)
	var sidebar = host._box(row,true,false,12)
	sidebar.add_child(list)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.custom_minimum_size.x = 375
	list.add_theme_font_size_override("font_size",20)
	list.add_theme_constant_override("v_separation",16)
	UI.index_list(list)
	list.item_selected.connect(_describe)
	list.item_activated.connect(_open)
	tile_tools = host._box(sidebar,false,false,18)
	duplicate_tile = menu.plain_button(tile_tools,"另存副本",_copy_tile,18)
	menu.plain_button(tile_tools,"导入",func(): transfer.choose("tile"),18)
	export_tile = menu.plain_button(tile_tools,"导出",_export_tile,18)
	delete_tile = menu.plain_button(tile_tools,"删除",_ask_delete,18)
	add_child(transfer)
	transfer.build(menu.settings)
	transfer.finished.connect(func(message,imported):
		if imported: _show_tile(imported)
		note.text = message)
	add_child(confirm_delete)
	UI.dialog(confirm_delete,18)
	confirm_delete.title = "删除地块"
	confirm_delete.ok_button_text = "删除"
	confirm_delete.confirmed.connect(_delete_tile)
	var page = host._box(UI.sheet(row,32),true,true,20)
	page.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	heading = menu._text(page,"",30,menu.WHITE)
	heading.clip_text = true
	UI.rule(page)
	page.add_child(texture)
	texture.custom_minimum_size.y = 134
	texture.stretch_mode = TextureRect.STRETCH_TILE
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	page.add_child(map_preview)
	map_preview.size_flags_stretch_ratio = 3.5
	detail = RichTextLabel.new()
	page.add_child(detail)
	detail.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(detail,20)
	var buttons = host._box(page,false,false,32)
	action = menu.plain_button(buttons,"打开作品",_selected,21,menu.MINT)
	collect = menu.plain_button(buttons,"收录三块样例",_collect,20)
	collect.tooltip_text = "将湿林、草原、裸地保存到工坊，跳过同名作品。"
	create = menu.plain_button(buttons,"",_editor,20)
	note = menu._text(column,"",18,menu.PAPER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hide()


func open(category="tile",world=null):
	return_shelf = null
	menu.workshop.hide()
	panel = world
	samples_only.visible = not panel
	samples_only.set_pressed_no_signal(false)
	var titles = {"tile":"基础地块库","surface_feature":"通用特性库","base":"地图库"}
	title.text = "世界内容库　/　"+panel.profile.data.get("name","未命名世界") if panel else titles[category]
	var labels = WORLD if panel else SHARED
	for child in tabs.get_children():
		tabs.remove_child(child)
		child.queue_free()
	sections.clear()
	for id in labels:
		if not panel and titles[id]!=titles[category]: continue
		sections[id] = menu.plain_button(tabs,labels[id],select.bind(id),20)
	show()
	move_to_front()
	select(category)


func close():
	hide()
	if is_instance_valid(return_shelf):
		return_shelf._refresh()
		if return_shelf.selected_name:
			if return_shelf.works.has(return_shelf.selected_name): return_shelf._locate(return_shelf.selected_name)
			else: return_shelf._new()
		return_shelf.show()
		return_shelf.move_to_front()
		return_shelf = null
		return
	if not panel:
		if kind=="tile": menu.open_workshop()
		else: menu.shelf.open({"base":"地图库","surface_feature":"通用特性库"}[kind])


func select(id):
	kind = id
	new_tile.visible = not panel and kind=="tile"
	tile_tools.visible = new_tile.visible
	programs.visible = new_tile.visible
	for key in sections:
		sections[key].add_theme_color_override("font_color",Color(menu.MINT if key==id else menu.WHITE))
	entries.clear()
	filter.text = ""
	if panel: _world()
	else: _shared()
	_search("")


func _world():
	var plan = panel.frozen_draft()
	var catalog = panel.Catalog.new(plan)
	create.text = "进入"+TOOL[kind]
	match kind:
		"tile":
			for key in panel.world_tiles:
				var tile = panel.world_tiles[key]
				var state = "已加入地图分布" if panel.tile_editor.recipe.get("types",{}).has(key) else "尚未分布"
				_add(tile.name,key,state+"\n"+_tile(tile))
		"attribute":
			for key in catalog.entries:
				var item = catalog.entries[key]
				_add(key,key,("可消耗" if item.stock else "只读")+"\n\n来源\n"+"\n".join(item.sources)+"\n\n使用者\n"+"\n".join(catalog.uses.get(key,["暂无种族引用"])))
			for key in catalog.uses:
				if not catalog.entries.has(key): _add(key,key,"缺少来源\n"+"\n".join(catalog.uses[key]))
		"species":
			for key in panel.world_species:
				var profile = panel.world_species[key].profile
				var users = Library.WorldSpecies.users(plan,key)
				var skills = Library.WorldSpecies.Species.Composition.skills(profile)
				var groups = profile.get("组合",{}).get("特性",{})
				var env = profile.get("habitat",{})
				var needs = env.get("minimums",{}).merged(env.get("consumption",{}))
				var summary = "启用技能　%d 项　·　组合　%d 项　·　环境需求　%d 项\n\n" % [skills.size(),groups.size(),needs.size()]
				_add(profile.name,key,summary+profile.description.strip_edges()+"\n居民所属国家　"+("、".join(users) if users else "尚未加入国家")+"\n"+"\n".join(catalog.issues_by_species.get(profile.name,[])))
		"country":
			for key in panel.candidates:
				var nation = panel.candidates[key]
				_add(nation.name,key,("已参演" if key in plan.roster else "未参演")+"\n\n"+nation.get("story",""))
		"wonder":
			for key in panel.wonder_pack.get("definitions",{}):
				var item = panel.wonder_pack.definitions[key]
				_add(item.name,key,"已加入世界　·　%d 条规律" % item["规律"].size())
			for label in panel.collection.get(kind,{}):
				var data = panel.collection[kind][label]
				if not Library.Simulation.Wonders.problem(data) and data.definitions.size()==1:
					_add(label,label,"已收录的实体基底，打开后可添加到本世界。","stored")
		"map":
			if not panel.map_pending:
				_add("当前地图","","地区设置　%d　　已选地块　%d 种" % [plan.regions,plan.get("generator",{}).get("types",{}).size()])
			for part in ["map","groups","distribution"]:
				for label in panel.collection.get(part,{}):
					_add(label,label,{"map":"地图方案","groups":"地块配置","distribution":"分布规律","generator":"地块分布","partition":"地图分区"}[part]+"　·　本世界保存的配置",part)


func _tile(tile):
	var data = preload("res://simulation/tiles/tile_program.gd").summary(tile)
	var text = "属性　"+("、".join(data.fields) if data.fields else "无")+"\n变化规律　%d 条" % data.rules
	if data.traits: text+="\n地块特性　"+"、".join(data.traits)
	return text


func _shared():
	create.text = "制作"+SHARED[kind]
	match kind:
		"tile":
			for tile in Samples.tiles():
				var values = Samples.Features.initial(tile)
				var description = Samples.seed_text(values)+"\n\n"+Samples.VEGETATION[tile.name].tip
				description += "\n\n收录后，在世界里添加湿林、草原和裸地。生成地图，选择「林草演替」推进一年。"
				_add(tile.name,tile,description,"sample",tile.image)
		"surface_feature":
			for feature in Samples.features():
				_add(feature.name,feature,_feature(feature,true),"sample")
		"base":
			var settings = menu.settings
			for i in settings.maps.regional.presets.size():
				var data = settings._preset_plan(i)
				var hint = Samples.BASE_HINTS.get(data.key,"可更换种子和地形参数。")
				_add(data.key,i,hint+"\n"+_base(data),"sample",data)
	var saved = Library.list_entries("space" if kind=="base" else kind)
	for label in saved:
		var data = saved[label]
		match kind:
			"tile":
				if not Samples.Types.problem(data):
					_add(label,data.id,_tile(data),"",data.image)
					entries.back().work = data
			"surface_feature":
				if not Samples.Features.portable(data).error: _add(label,data,_feature(data))
			"base":
				if data.has_all(["key","sea","hills","regions","fixed_map"]): _add(label,label,_base(data),"",data)


func _base(data):
	return "海平面　%d　　山势　%d" % [data.sea,data.hills]


func _feature(data,example=false):
	var lines = []
	if data.attributes.has_all(["初始林冠","初始草被"]):
		lines.append(Samples.seed_text(data.attributes))
		lines.append("\n装配到一块陆地上，使用「林草演替」试算。相同的初值属性只需提供一次。")
	else:
		for key in data.attributes: lines.append("%s　%s" % [key,data.attributes[key]])
	for rule in data.rules:
		lines.append("\n%s　·　每 %d %s更新%s" % [rule.name,rule.every,rule.unit,rule.target])
	if example and data.id=="moss": lines.append("\n试着切换湿润和干燥的样地，比较十年后的苔被。")
	if data.has("spawn"): lines.append("\n孕育 %s　每次消耗 %s %d，条件 %s" % [data.spawn.entity,data.spawn.field,data.spawn.cost,data.spawn.when])
	if data.get("requires",[]): lines.append("\n需要属性　"+"、".join(data.requires))
	return "\n".join(lines)


func _add(label,id,description,part="",preview=null):
	entries.append({"title":label,"id":id,"description":description,"part":part,"preview":preview})


func _search(text):
	list.clear()
	var query = text.strip_edges()
	for item in entries:
		if query and item.title.findn(query)<0: continue
		var example = item.part=="sample"
		if samples_only.button_pressed and not example: continue
		var index = list.add_item(("样例　" if example else "")+item.title)
		if example: list.set_item_custom_fg_color(index,UI.MINT)
		list.set_item_metadata(index,item)
	if list.item_count: list.select(0)
	_describe(0)


func _describe(index):
	collect.hide()
	var saved_tile = list.item_count>0 and list.get_item_metadata(index).has("work")
	for button in [duplicate_tile,export_tile,delete_tile]: button.disabled = not saved_tile
	action.visible = list.item_count>0
	detail.clear()
	map_preview.clear()
	texture.texture = null
	texture.hide()
	note.text = "这里只显示当前世界的草稿。返回总览并保存世界后，修改才会保留。" if panel else "加入世界后保留独立副本。"
	var key = TOOL.get(kind,"")
	create.disabled = panel!=null and panel.desk.buttons[key].disabled
	if not list.item_count:
		heading.text = "没有匹配的作品" if entries else "暂无"+(WORLD if panel else SHARED)[kind]
		detail.add_text("换个名称查找。" if entries else "可以从下方进入编辑器。")
		return
	var item = list.get_item_metadata(index)
	heading.text = item.title
	detail.add_text(item.description)
	if kind=="base":
		var issue = "" if item.part=="sample" else Works.issue("space",item.preview,menu.settings)
		if issue: detail.add_text("\n无法预览　"+issue)
		else: map_preview.present(menu.settings,"space",item.preview)
	elif kind=="map" and item.part in ["","map"]:
		if item.part=="map":
			var plan = panel.collection.map[item.id]
			var issue = Library.problem("map",plan,panel)
			if issue: detail.add_text("\n无法预览　"+issue)
			else: map_preview.present(panel,"complete",plan)
		elif panel.map_ready:
			map_preview.present(panel,"complete",Works.complete_map(panel.frozen_draft(),panel.sample))
	elif item.preview is String:
		texture.texture = ImageTexture.create_from_image(Samples.Types.Art.image(item.preview,"tile"))
		texture.show()
	action.text = "预览方案" if item.part else "打开"
	if item.part=="sample":
		action.text = {"tile":"用样例新建地块","surface_feature":"打开特性副本","base":"预览母图"}[kind]
		note.text = "样例可反复使用。打开后修改副本，保存时请使用未被占用的名称。"
		if kind=="tile":
			collect.show()
			note.text = "可以单独修改副本，也可一次收录湿林、草原和裸地。收录时会跳过同名作品。"
	if item.part=="distribution": action.text = "加入分布规律"
	action.disabled = false
	if panel:
		action.disabled = panel.desk.buttons[key].disabled
		if action.disabled: detail.add_text("\n\n"+panel.hint.text)


func _collect():
	var saved = Library.list_entries("tile")
	var added = []
	var skipped = []
	var errors = []
	for tile in Samples.tiles():
		if saved.has(tile.name):
			skipped.append(tile.name)
			continue
		var issue = Samples.Types.problem(tile)
		if not issue: issue = Library.save("tile",tile.name,tile)
		if issue: errors.append(tile.name+"："+issue)
		else: added.append(tile.name)
	var result = []
	if added:
		entries.clear()
		_shared()
		_search(filter.text)
		result.append("已收录「"+"、".join(added)+"」。")
	if skipped: result.append("已保留同名作品「"+"、".join(skipped)+"」。")
	note.text = "".join(result+errors)


func _new_tile():
	hide()
	menu.edit_tile("new",_tile_created)


func _tile_created(tile):
	if not tile:
		show()
		return
	_show_tile(tile.name)


func _show_tile(label):
	open("tile")
	for i in list.item_count:
		var item = list.get_item_metadata(i)
		if item.has("work") and item.title==label:
			list.select(i)
			list.ensure_current_is_visible.call_deferred()
			_describe(i)
			break


func _saved_tile():
	return list.get_item_metadata(list.get_selected_items()[0])


func _copy_tile():
	var copy = _saved_tile().work.duplicate(true)
	copy.name = copy.name.left(21)+" 副本"
	hide()
	menu.edit_tile("new",_tile_created,copy)
	menu.tile_studio._page(menu.tile_studio.parameter_editor)
	menu.tile_studio.notice.text = "修改名称后保存为新地块，原作会保留。"


func _export_tile():
	var item = _saved_tile()
	transfer.choose("tile",{item.title:item.work})


func _ask_delete():
	pending_delete = _saved_tile()
	confirm_delete.dialog_text = "删除「%s」？已加入世界的副本会保留。"%pending_delete.title
	confirm_delete.popup_centered()


func _delete_tile():
	var issue = Library.delete_work("tile",pending_delete.title,pending_delete.work)
	pending_delete = {}
	if not issue: open("tile")
	note.text = issue if issue else "已删除地块。"


func _editor():
	hide()
	if not panel: menu.open_workshop()
	if panel: panel.desk.buttons[TOOL[kind]].pressed.emit()
	else:
		match kind:
			"tile": menu.edit_tile()
			"surface_feature": menu.edit_feature()
			"base": menu.settings.open("base")


func _selected():
	if list.is_anything_selected(): _open(list.get_selected_items()[0])


func _open(index):
	if action.disabled: return
	var item = list.get_item_metadata(index)
	hide()
	if not panel: menu.open_workshop()
	if panel:
		match kind:
			"species":
				panel._edit_roster(true)
				menu.editor.world_shelf.open(item.id)
			"country":
				panel._edit_roster(false)
				menu.editor.rows[item.id].pressed.emit()
			"attribute": panel._show_attributes()
			"wonder":
				panel.desk.open_wonders()
				var editor = menu.tile_studio.wonder_studio
				if item.part:
					var defs = panel.collection.wonder[item.id].definitions
					editor._insert(defs.keys()[0],defs.values()[0])
				else: editor._pick(item.id)
			"tile": _tile_editor(item.id)
			"map":
				if item.part=="distribution":
					panel.group_editor.open(2)
					panel.group_editor.distribution_editor._import(panel.collection.distribution[item.id])
					return
				if item.part=="groups":
					panel.group_editor.open()
					_choose(panel.group_editor.presets,item.title)
					return
				if item.part=="map": panel.group_editor.open_result(item.id)
				elif panel.tile_editor.recipe.has("groups"): panel.group_editor.open_result()
				else: panel.open_generation()
		return
	match kind:
		"tile":
			if item.part=="sample":
				menu.edit_tile("new",func(_data): open("tile"),item.id)
			else: _tile_editor(item.id)
		"surface_feature": menu.edit_feature(item.id.duplicate(true))
		"base":
			menu.settings.open("base")
			if item.part=="sample": menu.settings.presets._choose(item.id)
			else: _choose(menu.settings.preset,"母图 · "+item.title)


func _choose(choice,label):
	for i in choice.item_count:
		if choice.get_item_text(i)==label:
			choice.select(i)
			choice.item_selected.emit(i)
			return


func _tile_editor(id):
	menu.edit_tile()
	var tiles = menu.tile_studio
	for i in range(1,tiles.source.item_count):
		if tiles.source.get_item_metadata(i).id==id:
			tiles._load(i)
			return
