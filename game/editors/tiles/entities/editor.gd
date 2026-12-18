extends Window
## 草稿只在点击应用后交给下一局。调整单个定义时保留规则包中的其他条目。
signal applied(pack)
const Catalog = preload("res://simulation/tiles/entities/catalog.gd")
const LABELS = {"land":"用地","nature":"生态","settlement":"聚落","facility":"设施","route":"交通"}
var draft
var selected = 0
var list = ItemList.new()
var code = CodeEdit.new()
var title_field = LineEdit.new()
var enabled = CheckBox.new()
var toggle: Button
var note = Label.new()
var files = FileDialog.new()
var writing = false
var library_mode = false


func _init():
	visible = false
	transient = true
	exclusive = true
	title = "用地与设施 · 下一局"
	size = Vector2i(960,650)
	close_requested.connect(hide)


func _row(parent):
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	return row


func _button(parent,caption,fn):
	var b = Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(90,35)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


func _label(parent,caption):
	var label = Label.new()
	label.text = caption
	parent.add_child(label)
	return label


func _ready():
	var bg = ColorRect.new()
	bg.color = Color("0e222a")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col = VBoxContainer.new()
	bg.add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 22
	col.offset_right = -22
	col.offset_top = 18
	col.offset_bottom = -18
	col.add_theme_constant_override("separation",12)
	var top = _row(col)
	enabled.text = "启用用地与设施演化"
	enabled.visible = not library_mode
	top.add_child(enabled)
	title_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_field.placeholder_text = "规则包名称"
	top.add_child(title_field)
	_button(top,"导入 JSON",_file.bind(false))
	_button(top,"导出 JSON",_file.bind(true))
	_button(top,"内置预设",edit.bind(Catalog.defaults()))
	_label(col,"编辑用地或设施及其依赖，确认后返回作品草稿。" if library_mode else "启用后，用地和设施参与生产。规则随本局保存。")
	var body = _row(col)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left = VBoxContainer.new()
	body.add_child(left)
	list.custom_minimum_size.x = 245
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(list)
	list.item_selected.connect(_choose)
	toggle = _button(left,"停用此项",_toggle)
	var buttons = _row(left)
	_button(buttons,"复制为新条目",_copy)
	_button(buttons,"移除",_remove)
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.gutters_draw_line_numbers = true
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.add_theme_font_size_override("font_size",16)
	body.add_child(code)
	_label(col,"可修改右侧定义。when 设条件，effects 设效果，symbol 指定图符。复制后可改编号和名称。")
	col.add_child(note)
	note.clip_text = true
	note.custom_minimum_size.y = 25
	var bottom = _row(col)
	_button(bottom,"检查规则",_commit)
	bottom.add_spacer(false)
	_button(bottom,"取消",hide)
	_button(bottom,"带回作品" if library_mode else "应用到下一局",_apply)
	add_child(files)
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 用地与设施规则包"])
	files.file_selected.connect(_path)


func _status(message,ok=false):
	note.text = message
	note.tooltip_text = message
	note.modulate = Color("83e5ca" if ok else "ffb19b")


func edit(pack):
	draft = Catalog.defaults() if pack.is_empty() else pack.duplicate(true)
	enabled.button_pressed = not pack.is_empty()
	title_field.text = draft.name
	_show_item(0)
	_status("共 %d 项 · 切换条目时自动检查当前修改" % draft.definitions.size(),true)
	if not visible: popup_centered_clamped(Vector2i(960,650),.95)


func _show_item(i):
	list.clear()
	for d in draft.definitions:
		list.add_item(LABELS[d.kind]+"   "+d.name+("" if d.get("enabled",true) else "  · 已停用"))
	selected = i
	list.select(i)
	list.ensure_current_is_visible()
	toggle.text = "停用此项" if draft.definitions[i].get("enabled",true) else "启用此项"
	code.text = JSON.stringify(draft.definitions[i],"  ",false)
	code.clear_undo_history()


func _commit():
	var parser = JSON.new()
	if parser.parse(code.text) != OK:
		_status("第 %d 行 · %s" % [parser.get_error_line(),parser.get_error_message()])
		return false
	var next = draft.duplicate(true)
	next.name = title_field.text.strip_edges()
	var old_id = draft.definitions[selected].id
	# 改名时一并迁移其他条目的引用。非法编号交给统一校验，失败则保留原草稿。
	if parser.data is Dictionary and parser.data.get("id") is String and parser.data.id != old_id:
		for d in next.definitions:
			for ids in [d.get("overlap",[]),d.get("when",{}).get("requires",[]),
					d.get("when",{}).get("excludes",[]),d.get("when",{}).get("nearby",[])]:
				for i in ids.size():
					if ids[i] == old_id: ids[i] = parser.data.id
	next.definitions[selected] = parser.data
	var error = Catalog.problem(next)
	if error:
		_status(error)
		return false
	draft = next
	var d = draft.definitions[selected]
	list.set_item_text(selected,LABELS[d.kind]+"   "+d.name+("" if d.get("enabled",true) else "  · 已停用"))
	toggle.text = "停用此项" if d.get("enabled",true) else "启用此项"
	_status("规则检查通过 · %d 项" % draft.definitions.size(),true)
	return true


func _choose(i):
	if _commit(): _show_item(i)
	else: list.select(selected)


func _toggle():
	if not _commit(): return
	var d = draft.definitions[selected]
	d.enabled = not d.get("enabled",true)
	_show_item(selected)
	_status(d.name+(" 已启用" if d.enabled else " 已停用"),true)


func _copy():
	if not _commit(): return
	var copy = draft.definitions[selected].duplicate(true)
	var ids = draft.definitions.map(func(d):return d.id)
	var i = 1
	while "custom_"+str(i) in ids: i += 1
	copy.id = "custom_"+str(i)
	copy.name = copy.name.left(35)+" 副本"
	var next = draft.duplicate(true)
	next.definitions.append(copy)
	var error = Catalog.problem(next)
	if error:
		_status(error)
		return
	draft = next
	_show_item(draft.definitions.size()-1)


func _remove():
	var next = draft.duplicate(true)
	next.definitions.remove_at(selected)
	var error = Catalog.problem(next)
	if error:
		_status(error+"，也可以将 enabled 设为 false")
		return
	draft = next
	_show_item(mini(selected,draft.definitions.size()-1))
	_status("已从草稿移除",true)


func _apply():
	if enabled.button_pressed and not _commit(): return
	applied.emit(Catalog.unfreeze(draft) if enabled.button_pressed else {})
	hide()


func _file(save):
	if save and not _commit(): return
	writing = save
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	files.current_file = "tile-entities.json" if save else ""
	files.popup_centered_ratio(.83)


func _path(path):
	if path.get_extension().to_lower() != "json":
		_status("请选择 JSON 文件")
		return
	if writing:
		var file = FileAccess.open(path,FileAccess.WRITE)
		if not file:
			_status("无法写入文件")
			return
		file.store_string(JSON.stringify(draft,"  ",false))
		file.flush()
		var ok = file.get_error()==OK
		file.close()
		_status("已导出规则包" if ok else "写入失败",ok)
	else:
		var file = FileAccess.open(path,FileAccess.READ)
		if not file or file.get_length()>262144:
			_status("无法读取文件或文件超过 256 KiB")
			return
		var next = JSON.parse_string(file.get_as_text())
		var error = Catalog.problem(next)
		if error:
			_status(error)
			return
		edit(next)
		_status("已载入草稿，点击应用后用于下一局",true)
