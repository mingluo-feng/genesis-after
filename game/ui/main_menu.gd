extends ColorRect
## 世界设定使用独立预览。确认开局后停在世界起始年。

const GOLD = "e5c68b"
const PAPER = "fff1cf"
const Packs = preload("res://simulation/countries/civilizations.gd")
var originals
var editor
var tile_studio
var worlds = preload("res://game/ui/world_browser.gd").new()
var display = preload("res://game/ui/display_options.gd").new()
var worlds_button
var quit_button
var gear
var workshop_button
var workshop
var contents = preload("res://game/ui/content_library.gd").new()
var tools = {}
var return_to = Callable()
var settings = preload("res://game/world/world_settings.gd").new()
const MenuStyle = preload("res://game/ui/menu_style.gd")
const Icons = MenuStyle.Icons
const MINT = MenuStyle.MINT
const WHITE = MenuStyle.WHITE
var serif = MenuStyle.title_font()
var art_shade
var entries = []
var continue_button
var recent_slot = ""
var shelf = preload("res://game/ui/work_shelf.gd").new()
var primary_entry
var hovered_entry
var host
var catalog
var defaults
var conversion_notice = ""
var races
var art
var home
var notice
var resume
var new_game
var load_game
var world_picture: Texture2D
var script_font = SystemFont.new()
var seals = {}
var pictures = {}


func build(parent):
	host = parent
	catalog = parent.sim.catalog
	originals = {}
	for cid in catalog.templates:
		originals[cid] = Packs.builtin(cid)
	defaults = Packs.initial_roster(catalog,originals)
	races = defaults.duplicate(true)
	color = Color("0b171e")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	script_font.font_names = PackedStringArray(["STXingkai","KaiTi","STKaiti","SimSun","Noto Serif CJK SC"])
	art = TextureRect.new()
	add_child(art)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	world_picture = ImageTexture.create_from_image(Image.load_from_file(Packs.Files.artwork("assets/world-river.png")))
	art_shade = _shade(false,[0.0,0.24,0.62],["03111d","03111ddd","03111d00"])
	_shade(true,[0.0,0.7,1.0],["040f1900","040f1900","040f1977"])
	for cid in originals:
		seals[cid] = Packs.pack_crest(originals[cid])
	_build_home()
	_build_workshop()
	add_child(settings)
	settings.build(self)
	conversion_notice = preload("res://game/world/world_install.gd").install(self)
	add_child(contents)
	contents.build(self)
	add_child(worlds)
	worlds.build(self)
	add_child(display)
	display.build(self)


func _shade(vertical,stops,tints):
	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array(stops)
	gradient.colors = PackedColorArray(tints.map(func(s): return Color(s)))
	var texture = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	var layer = TextureRect.new()
	layer.texture = texture
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(layer)
	layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return layer


# 画风只提供绘图参考。没有插画时，编辑器和图志共用同一张风景。
func default_picture(cid = ""):
	var key = cid if originals.has(cid) else ""
	if not pictures.has(key):
		var path = Packs.Files.artwork("data/races/"+key+"/illustration.jpg" if key else "assets/world-mist.png")
		var pic = Image.load_from_file(path) if FileAccess.file_exists(path) else null
		pictures[key] = ImageTexture.create_from_image(pic) if pic else (default_picture() if key else world_picture)
	return pictures[key]


func pack_crest(pack):
	if seals.has(pack.id) and pack.get("crest_id",pack.id)==pack.id and pack.color == originals[pack.id].color and not pack.get("artwork",{}).has("crest"):
		return seals[pack.id]
	return Packs.pack_crest(pack)


func illustration_id(pack):
	var key = pack.get("illustration_id","")
	return key if originals.has(key) else ""


func pack_picture(pack):
	var custom = Packs.Art.texture(pack,"illustration")
	return custom if custom else default_picture(illustration_id(pack))


func _text(parent,title,px,tint,brush=false):
	var l = host._label(parent,title,px)
	l.add_theme_color_override("font_color",Color(tint))
	if brush:
		l.add_theme_font_override("font",script_font)
	return l


func select_tab(tabs,pages,index):
	MenuStyle.select_tab(tabs,pages,index)


func style_slider(slider):
	for key in ["slider","grabber_area","grabber_area_highlight"]:
		var tint = Color("62787f") if key == "slider" else MINT
		slider.add_theme_stylebox_override(key,host._style(tint,tint,1.5,1))
	slider.add_theme_icon_override("grabber",Icons.icon("knob",7,"#e6eee8"))
	slider.add_theme_icon_override("grabber_highlight",Icons.icon("knob",8,"#93e8cf"))


func plain_button(parent,title,action,px=20,tint=WHITE):
	return MenuStyle.plain_button(parent,title,action,px,tint)


func set_icon(button,key,px):
	MenuStyle.set_icon(button,key,px)


# 整行可点。次级说明与按钮同属一个焦点，手柄、键盘、鼠标共享高亮。
func _entry(parent,title,action,icon,detail):
	var button = plain_button(parent,title,action,26)
	entries.append(button)
	button.custom_minimum_size = Vector2(420,76)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = Icons.icon(icon,26)
	button.add_theme_constant_override("icon_max_width",26)
	button.add_theme_constant_override("h_separation",19)
	button.add_theme_color_override("icon_normal_color",MINT)
	button.add_theme_color_override("icon_hover_color",MINT)
	var hint = _text(button,detail,17,"c0cfce")
	hint.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hint.name = "Detail"
	hint.offset_left = 180
	hint.offset_right = -12
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var underline = ColorRect.new()
	underline.name = "Underline"
	button.add_child(underline)
	underline.mouse_filter = MOUSE_FILTER_IGNORE
	underline.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	underline.offset_top = -1
	button.mouse_entered.connect(func(): hovered_entry = button; _highlight())
	button.mouse_exited.connect(func(): hovered_entry = null; _highlight())
	button.focus_entered.connect(_highlight)
	button.focus_exited.connect(_highlight)
	return button


func _highlight():
	var active = primary_entry
	for b in entries:
		if b.has_focus() and b.visible: active = b
	if hovered_entry: active = hovered_entry
	for b in entries:
		b.get_node("Underline").color = Color(MINT,.74 if b==active else .18)
		b.add_theme_color_override("font_color",MINT if b==active else WHITE)


func _build_home():
	home = Control.new()
	add_child(home)
	home.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var col = host._box(home,true,false,0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	col.anchor_left = .083
	col.anchor_right = .083
	col.offset_top = -272
	col.offset_bottom = 194
	col.offset_right = 420
	var title = _text(col,ProjectSettings.get_setting("application/config/name").replace("-"," · "),65,WHITE)
	title.add_theme_font_override("font",serif)
	var tagline = _text(col,"你创造了他们，然后，他们创造了历史",21,PAPER)
	tagline.add_theme_font_override("font",serif)
	tagline.custom_minimum_size.y = 48
	tagline.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var gap = Control.new()
	gap.custom_minimum_size.y = 62
	col.add_child(gap)
	continue_button = _entry(col,"继续演化",_continue,"play","")
	worlds_button = _entry(col,"开始演化",worlds.open,"atlas","选择世界，设置开局")
	workshop_button = _entry(col,"创始工坊",open_workshop,"pencil","创建世界，管理素材")
	var utilities = host._box(home,false,false,26)
	utilities.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	utilities.anchor_left = .083
	utilities.anchor_right = .083
	utilities.offset_top = -105
	utilities.offset_bottom = -53
	utilities.offset_right = 360
	gear = plain_button(utilities,"显示设置",display.open,18,Color("cfdddb"))
	gear.icon = Icons.icon("gear",19)
	gear.add_theme_constant_override("icon_max_width",19)
	gear.add_theme_constant_override("h_separation",10)
	quit_button = plain_button(utilities,"退出游戏",get_tree().quit,18,Color("cfdddb"))
	notice = _text(home,"",17,MINT)
	notice.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	notice.anchor_left = .083
	notice.offset_top = -168
	notice.offset_right = 650
	notice.offset_bottom = -109
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _progress():
	# 正在玩的局优先于磁盘进度。只查存档文件名和编号，点击继续时才重演。
	recent_slot = ""
	var id = host.sim.world_id
	var year = host.sim.turn-1
	if host.frame.is_empty():
		var slots = host.Records.slots()
		if slots.is_empty():
			continue_button.hide()
			return
		recent_slot = slots.front()
		id = host.Records.slot_world(recent_slot)
	var title = worlds.ids.find_key(id)
	if title==null: title = "最近存档" if recent_slot else "当前对局"
	var when = host.Records.slot_date(recent_slot) if recent_slot else host.calendar.date(year)
	if not recent_slot and host.sim.hand: when = host.calendar.date(host.sim.turn)+" · 行动中"
	var short_title = title.left(7)+"…" if title.length()>8 else title
	continue_button.get_node("Detail").text = short_title+"  ·  "+when
	continue_button.tooltip_text = title+"  ·  "+when
	continue_button.show()


func _continue():
	if host.frame: host._resume()
	elif recent_slot: host._ask(host._restore.bind(recent_slot))


func _build_workshop():
	workshop = Control.new()
	add_child(workshop)
	workshop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var col = host._box(workshop,true,false,24)
	col.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	col.anchor_left = .075
	col.anchor_right = .075
	col.offset_top = -214
	col.offset_bottom = 214
	col.offset_right = 1114
	var head = host._box(col,false,false,20)
	set_icon(plain_button(head,"",open),"back",32)
	_text(head,"创始工坊",48,WHITE).add_theme_font_override("font",serif)
	var grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",14)
	grid.add_theme_constant_override("v_separation",14)
	col.add_child(grid)
	for item in [["世界库","浏览与编辑世界","book",shelf.open.bind("世界库")],
			["基础地块库","地貌、命名与特性","layers",shelf.open.bind("基础地块库")],
			["地图库","母图、生成与填充","atlas",shelf.open.bind("地图库")],
			["种族库","居民与生存需求","grain",shelf.open.bind("种族库")],
			["国家库","国家与参演阵容","industry",shelf.open.bind("国家库")],
			["通用实体库","实体定义与实例","mountain",shelf.open.bind("通用实体库")],
			["通用特性库","属性、规律与组合动作","moon",shelf.open.bind("通用特性库")],
			["文风库","引语、题记与叙事","pencil",shelf.open.bind("文风库")]]:
		var b = plain_button(grid,"",item[3])
		tools[item[0]] = b
		b.custom_minimum_size = Vector2(268,128)
		b.add_theme_stylebox_override("normal",preload("res://game/ui/observer_style.gd").surface(Color("0a2633eb"),12,8,Color("315563")))
		b.add_theme_stylebox_override("hover",preload("res://game/ui/observer_style.gd").surface(Color("13404b"),12,8,Color(MINT)))
		var body = host._box(b,true,false,9)
		body.mouse_filter = MOUSE_FILTER_IGNORE
		body.position = Vector2(23,25)
		var line = host._box(body,false,false,14)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		var icon = TextureRect.new()
		icon.texture = Icons.icon(item[2],14,"#93e8cf")
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		line.add_child(icon)
		_text(line,item[0],24,WHITE).mouse_filter = MOUSE_FILTER_IGNORE
		_text(body,item[1],17,"a9c6cb").mouse_filter = MOUSE_FILTER_IGNORE
	var quick = host._box(col,false,false,25)
	tools["创造世界"] = plain_button(quick,"＋ 空白世界",worlds._create,20,MINT)
	tools["世界模板"] = plain_button(quick,"从模板创建",worlds.choose_template)
	tools["地图制作"] = plain_button(quick,"地图制作",worlds.make_map)
	tools["我的世界"] = plain_button(quick,"选择世界",worlds.choose_world)
	tools["基础地块"] = plain_button(quick,"新建地块",edit_tile)
	workshop.hide()
	add_child(shelf)
	shelf.build(self)


func edit_feature(data={}):
	edit_tile()
	tile_studio._load(0)
	tile_studio._page(tile_studio.features)
	if data: tile_studio.features._insert(data)
	else: tile_studio.features._ask_save(true)


func edit_tile(entry="tiles",callback=Callable(),sample_data={}):
	if not tile_studio:
		tile_studio = preload("res://game/editors/tiles/tile_editor.gd").new()
		add_child(tile_studio)
		tile_studio.build(self)
	tile_studio.move_to_front()
	tile_studio.open(callback if callback.is_valid() else _tile_finished,entry,sample_data)


func _species_tiles():
	var draft = editor.world_draft
	var fields = editor.species_editor.adaptation
	var popup = fields.visible
	if popup: fields.hide()
	# 进入嵌套地块编辑前同步种族与国家编辑器中的最新挂载。
	settings.genesis_pack = draft.get("genesis",{}).duplicate(true)
	settings.collection = draft.get("collection",{}).duplicate(true)
	var resume = func(_data):
		draft.world_tiles = settings.world_tiles.duplicate(true)
		if settings.tile_editor.recipe: draft.generator = settings.tile_editor.recipe.duplicate(true)
		else: draft.erase("generator")
		if settings.genesis_pack: draft.genesis = settings.genesis_pack.duplicate(true)
		if settings.collection: draft.collection = settings.collection.duplicate(true)
		fields.refresh_catalog()
		if popup: fields.popup_centered_clamped(Vector2i(1210,740),.94)
	edit_tile("tiles",resume)


func _tile_finished(data):
	if not data: return
	if not settings.visible:
		contents.open("tile")
		return
	if settings.tile_editor.recipe.has("groups"):
		settings.group_editor.open()
		settings.group_editor._add(data)
	else: settings.tile_editor.generator.open(data)


func open_workshop():
	worlds.from_workshop = true
	contents.hide()
	worlds.hide()
	home.hide()
	art.texture = world_picture
	art_shade.modulate.a = .95
	workshop.show()


func prepare_editor():
	if not editor:
		editor = preload("res://game/editors/countries/race_editor.gd").new()
		add_child(editor)
		editor.build(self)
		var fields = editor.species_editor.adaptation
		for page in [fields.needs,fields.reactions,fields.tolerances]:
			page.edit_tiles.connect(_species_tiles)
		editor.hide()


func _edit(species_only,done,world_draft):
	return_to = done if done.is_valid() else (open_workshop if workshop.visible else open)
	prepare_editor()
	home.hide()
	worlds.hide()
	workshop.hide()
	var issue = settings.WorldSpecies.collect(world_draft,world_draft.bundled)
	if issue:
		return_to.call()
		settings.hint.text = issue
		return
	editor.world_draft = world_draft
	editor.species_editor.adaptation.world_draft = world_draft
	editor.open()
	if species_only: editor.open_library()


func finish_edit():
	editor.world_draft = {}
	editor.species_editor.adaptation.world_draft = {}
	var done = return_to
	return_to = Callable()
	if done.is_valid(): done.call()
	else: open()


func open():
	contents.hide()
	workshop.hide()
	worlds.hide()
	show()
	home.show()
	art.texture = world_picture
	art_shade.modulate.a = .72
	_progress()
	shelf.hide()
	notice.text = "当前对局尚未保存，退出游戏将丢失进度。" if host.dirty else conversion_notice
	worlds_button.get_node("Detail").text = "选择世界或读取存档" if continue_button.visible else "选择世界，设置开局"
	primary_entry = continue_button if continue_button.visible else worlds_button
	hovered_entry = null
	_highlight()


var pick_stack = []


func pick_work(kind,verb,accept,create=false,already=[]):
	var picker = shelf.get_script().new()
	add_child(picker)
	pick_stack.append(picker)
	picker.build(self)
	picker.pick(kind,verb,accept,create,already)
	return picker


func back():
	if pick_stack:
		pick_stack.back().back()
	elif shelf.visible or shelf.standalone:
		shelf.back()
	elif editor and editor.visible and editor.work_page:
		editor.leave()
	elif contents.visible:
		contents.close()
	elif tile_studio and tile_studio.visible:
		tile_studio.leave()
	elif settings.visible:
		settings.cancel()
	elif editor and editor.visible:
		editor.leave()
	elif workshop.visible or worlds.visible:
		open()
	elif not host.frame.is_empty():
		host._resume()
