extends RefCounted
## 世界包从世界列表导入，确认名称后才写入本地库。
const Package = preload("res://game/world/world_package.gd")
var panel
var export_button
var picker = FileDialog.new()
var confirm = ConfirmationDialog.new()
var cover = TextureRect.new()
var details
var introduction
var headline
var pending = {}
var mode = ""


func build(parent):
	panel = parent
	panel.add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_selected.connect(selected)
	panel.add_child(confirm)
	panel.host.ObserverStyle.dialog(confirm,22)
	panel.host.ObserverStyle.button(confirm.get_cancel_button(),false)
	confirm.title = "导入世界包"
	confirm.ok_button_text = "加入凡世诸界"
	confirm.cancel_button_text = "取消"
	var body = panel.host._box(confirm,true,true,14)
	var header = panel.host._box(body,false,false,18)
	header.add_child(cover)
	cover.custom_minimum_size = Vector2(208,130)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var text = panel.host._box(header,true,true,8)
	text.custom_minimum_size.x = 390
	headline = panel.host._label(text,"",24)
	headline.clip_text = true
	introduction = panel.host._label(text,"",17,"text_dim")
	introduction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	introduction.max_lines_visible = 4
	introduction.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	introduction.mouse_filter = Control.MOUSE_FILTER_STOP
	details = panel.host._label(body,"",17)
	details.add_theme_constant_override("line_spacing",5)
	confirm.confirmed.connect(apply)
	confirm.canceled.connect(func(): pending = {})


func choose(action):
	mode = action
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE if mode=="export" else FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = PackedStringArray(["*.world ; 创世纪世界包"])
	picker.title = "导出世界包" if mode=="export" else "导入世界包"
	picker.current_file = panel.profile.data.get("name","我的世界").validate_filename()+".world" if mode=="export" else ""
	picker.popup_centered_ratio(0.75)


func selected(path):
	pending = {}
	if mode=="export":
		var error = Package.export_world(path,panel)
		_message(error if error else "已导出世界包 · "+path.get_file().left(24),not error.is_empty())
		return
	var result = Package.read(path,panel)
	if not result or result.has("error"):
		_message(result.error if result else "无法读取世界包",true)
		return
	# 只接受通过新格式及开局校验的世界副本。
	pending = result.data.duplicate(true)
	var issue = Package.Library.WorldSpecies.collect(pending,pending.get("bundled",{}))
	if issue:
		pending = {}
		_message(issue,true)
		return
	var profile = pending.get("profile",{})
	cover.texture = Package.Library.Profile.picture(profile,panel.menu.world_picture)
	headline.text = profile.get("name",path.get_file().get_basename())
	headline.tooltip_text = headline.text
	introduction.text = profile.get("description","")
	introduction.tooltip_text = introduction.text
	var names = []
	var entities = []
	var tiles = pending.get("world_tiles",{}).merged(pending.get("generator",{}).get("types",{}))
	var roster = Package.Library.Openings.default_roster(pending)
	for cid in roster:
		var country = pending.bundled[cid]
		names.append(country.name)
		if panel.Packs.has_entities(country): entities.append(country.name)
	var lines = ["种子　%s　　地块 %d 块" % [pending.key.left(20),pending.regions],
		"参演 %d 国　%s" % [names.size(),"、".join(names.slice(0,5))+("…" if names.size()>5 else "")] if names else "尚未选择参演国家",
		"国家库 %d 国　·　世界种族 %d 种　·　世界地块 %d 种" % [pending.bundled.size(),pending.get("world_species",{}).size(),tiles.size()],
		"地块法则　%s　·　%d 个规则群" % [pending.tile_laws.name.left(18),pending.tile_laws.groups.size()] if pending.has("tile_laws") else "地块法则　沿用原生地表",
		"种族与国家法则　"+pending.get("civil_laws",{}).get("name","沿用原规则").left(20)]
	if pending.has("wonders"): lines.append("实体基底 %d 种　·　开局实体 %d 个" % [pending.wonders.definitions.size(),pending.wonders.seeds.size()])
	if entities: lines.append("含实体国家，可能改变地块或影响其他国家。")
	if pending.get("map_pending",false): lines[0] = "空白世界，尚未制图。"
	elif names and roster==pending.roster and not result.get("ready",true): lines.append("世界草稿，需先调整参演名单再开局。")
	lines.append("\n只导入世界。包内素材留在该世界，可在世界库点「提取素材」另存。")
	details.text = "\n".join(lines)
	confirm.popup_centered(Vector2i(710,475))


func _message(words,failed):
	if mode=="workshop":
		panel.menu.shelf.note.text = words
		return
	if mode=="library":
		panel.menu.worlds.notice.text = words
		return
	panel.hint.add_theme_color_override("font_color",Color(panel.host.colors.red if failed else panel.host.colors.text_dim))
	panel.hint.text = words


func apply():
	if not pending: return
	panel.menu.worlds.ask_name(pending,headline.text,true)
	pending = {}
