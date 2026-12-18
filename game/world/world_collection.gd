extends ConfirmationDialog
## 存档和导入的世界包共用只读来源。每次提取一项，名称和编号只在副本上修改。
const Package = preload("res://game/world/world_package.gd")
const Library = Package.Library
const Packs = Package.Sim.Packs
const Types = preload("res://simulation/tiles/tile_types.gd")
const UI = preload("res://game/ui/observer_style.gd")
const LABELS = {"facility":"用地与设施","tile":"地块","space":"母图","complete":"完整地图","people":"种族","nation":"国家","world":"世界"}
var menu
var items = ItemList.new()
var name_field = LineEdit.new()
var summary
var notice
var entries = []
var source = {}
var package = {}
var export_button
var picker = FileDialog.new()


func build(owner_menu):
	menu = owner_menu
	var host = menu.host
	title = "提取世界与素材"
	ok_button_text = "保存副本"
	cancel_button_text = "关闭"
	dialog_hide_on_ok = false
	UI.dialog(self,20)
	UI.button(get_cancel_button(),false)
	export_button = add_button("导出开局世界包",true,"export")
	UI.button(export_button,false)
	export_button.tooltip_text = "导出这个存档的初始世界，不含后续进度"
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.filters = PackedStringArray(["*.world ; 创世纪世界包"])
	picker.title = "导出存档的初始世界"
	custom_action.connect(func(_action):
		picker.current_file = "初始世界.world"
		picker.popup_centered_ratio(0.75))
	picker.file_selected.connect(_export)
	var col = host._box(self,true,true,12)
	col.custom_minimum_size = Vector2(556,420)
	summary = host._label(col,"",17,"text")
	summary.clip_text = true
	col.add_child(items)
	items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items.add_theme_font_size_override("font_size",17)
	items.add_theme_constant_override("v_separation",12)
	UI.index_list(items)
	items.item_selected.connect(select)
	var row = host._box(col,false,false,16)
	host._label(row,"副本名称",18)
	row.add_child(name_field)
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_field.custom_minimum_size.y = 40
	name_field.add_theme_font_size_override("font_size",18)
	notice = host._label(col,"",16,"text_dim")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size = Vector2(540,48)
	notice.max_lines_visible = 2
	confirmed.connect(save_copy)


func from_save(save):
	# 旧存档只能取回实际封存过的项目，不用当前工坊内容补写旧版本。
	var setup = save.get("world_setup",{})
	var roster = save.civilizations.duplicate()
	for row in setup.get("entity_countries",[]):
		if row.has("template"): roster[row.template.id] = row.template
	var creation = save.get("creation",{}).duplicate()
	var data = creation.get("data",{}).duplicate(true)
	var profiles = creation.get("species",{})
	if data:
		# 参演国家从模拟快照复原，未参演的定义随创作资料保存。
		data.bundled = data.get("bundled",{}).duplicate()
		if creation.get("format")!=Package.FORMAT: return
		var ids = Library.Openings.default_roster(data)
		for id in ids:
			if not roster.has(id): return
			data.bundled[id] = roster[id]

	else:
		data = {}
		for field in Library.WORLD_FIELDS:
			if setup.has(field): data[field] = setup[field]
		data.bundled = roster
		data.key = save.key
		if setup.has("wonders"): data.wonders = setup.wonders
		data.variant = setup.get("variant","single")
		data.generator = {"types":setup.get("regions",{}).get("biomes",{}).get("types",{})}
		for p in roster.values(): profiles.merge(Packs.Residents.profiles(p))
	creation.data = data
	creation.species = profiles
	open_source(creation,"存档版")


func _export(path):
	if not package: return
	var issue = Package.write(path,package)
	notice.add_theme_color_override("font_color",Color("ffab90") if issue else UI.MINT)
	notice.text = issue if issue else "已导出初始世界 · "+path.get_file().left(24)


func open_source(snapshot,label):
	package = snapshot if snapshot.get("opening","") else {}
	export_button.visible = not package.is_empty()
	source = snapshot.data.duplicate()
	if package and Library.Openings.unpack(source): return
	entries.clear()
	items.clear()
	var world_name = source.get("profile",{}).get("name",source.key)
	summary.text = label+"　·　"+world_name.left(20)+"　　只保存选中项，原世界保留"
	summary.tooltip_text = source.get("profile",{}).get("description","")
	var tiles = source.get("world_tiles",{}).merged(source.get("generator",{}).get("types",{}))
	for tile in tiles.values(): _add("tile",tile.name,_owned(tile,"type/"+tile.id))
	if source.get("entities",{}) and not Library.Simulation.EntityCatalog.problem(source.entities):
		for pack in preload("works.gd").facilities(source.entities): _add("facility",pack.name,pack)
	var profiles = snapshot.get("species",{}).duplicate()
	for row in source.get("world_species",{}).values(): profiles[Library.Species.key(row.profile)] = row.profile
	for key in profiles: _add("people",profiles[key].name,_owned(profiles[key],"species/"+key))
	for country in source.get("bundled",{}).values(): _add("nation",country.name,_owned(country,"country/"+country.id))
	if source.has_all(["key","regions","sea","hills"]):
		if not source.get("map_pending",false):
			var panel = menu.settings
			var shape = panel._build_data(panel._spec(source,source.key),source.get("terrain_edits",{}))
			if not shape.shape_error:
				var space = {"fixed_map":shape.space_copy()}
				for key in ["key","regions","sea","hills"]: space[key] = source[key]
				_add("space",source.key,space)
				if source.has("generator"):
					var layout = panel.tile_editor.Generator.generate(shape,source.generator)
					if layout.has("error"): shape = null
					else: shape = shape.with_distribution(layout,source.get("attributes",{}))
				if shape and not shape.shape_error:
					_add("complete",source.key,preload("works.gd").complete_map(source,shape))
		if package: _add("world",world_name,source)
	if not entries: return
	select(0)
	popup_centered(Vector2i(620,608))


func _owned(value,key):
	return preload("works.gd").owned(value,key,source.get("genesis",{}),source)


func _add(kind,label,value):
	var index = items.add_item(LABELS[kind]+"　　 "+label)
	entries.append({"kind":kind,"label":label,"value":value})


func select(index):
	items.select(index)
	var entry = entries[index]
	var limit = {"tile":12}.get(entry.kind,24)
	name_field.max_length = limit
	var label = entry.label.left(limit)
	if _taken(entry.kind,label):
		for i in range(1,1000):
			var suffix = "副本"+(str(i) if i>1 else "")
			label = entry.label.left(limit-suffix.length())+suffix
			if not _taken(entry.kind,label): break
	name_field.text = label
	notice.add_theme_color_override("font_color",UI.DIM)
	notice.text = "保存到创始工坊的对应库，可在其他世界选用。已有作品会保留。"
	if entry.kind=="world": notice.text = "作为独立世界加入凡世诸界，不带走对局进度。"


func _taken(kind,label):
	return FileAccess.file_exists(Library.ROOT+kind+"/"+label.sha256_text()+".json")


func save_copy():
	var entry = entries[items.get_selected_items()[0]]
	var label = name_field.text.strip_edges()
	var error = _store(entry.kind,label,entry.value.duplicate(true))
	notice.add_theme_color_override("font_color",Color("ffab90") if error else UI.MINT)
	notice.text = error if error else "已保存副本 · "+LABELS[entry.kind]+"「"+label+"」"
	if not error and menu.settings.visible:
		menu.settings.presets.refresh()
		menu.settings.presets.sync()
	if not error and entry.kind=="world":
		if menu.worlds.visible: menu.worlds.open()


func _store(kind,label,copy):
	if not label or label!=label.strip_escapes(): return "请填写本地名称"
	if _taken(kind,label): return "本地已有同名内容，请换个名称"
	match kind:
		"tile":
			copy.name = label
			preload("world_tiles.gd").rekey(copy,Types.identity(label))
			var issue = Types.problem(copy)
			if issue: return issue
		"people","nation","space","complete","facility":
			var issue = preload("works.gd").issue(kind,copy,menu.settings)
			if issue: return issue
		"world":
			var map = null
			if copy.get("tile_laws",{}).get("native_layout",false):
				var panel = menu.settings
				map = panel._build_data(panel._spec(source,source.key),source.get("terrain_edits",{}))
			if kind=="world": copy.get_or_add("profile",{"description":""}).name = label
			var issue = Library.problem(kind,copy,menu.settings,map)
			if issue!="": return str(issue)
	return Library.save(kind,label,copy,"","",{"tags":"提取 "+source.get("profile",{}).get("name","")})
