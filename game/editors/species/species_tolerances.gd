extends HBoxContainer
## 生理条件单独判定。耐受按环境来源保存，未选择的属性不进入种族草稿。
const Habitat = preload("res://simulation/tiles/habitat/habitat.gd")
const UI = preload("res://game/ui/observer_style.gd")
const BODY = {"breath":"呼吸方式","deep":"深海适应","pressure_limit":"耐压上限"}
signal edited
signal edit_tiles
var rows = {}
var choices = {}
var catalog
var base
var search = LineEdit.new()
var reserve
var physiology = VBoxContainer.new()
var library
var bands


func build():
	add_theme_constant_override("separation",36)
	var left = _column(self,38)
	_label(left,"生理条件",22)
	left.add_child(physiology)
	physiology.add_theme_constant_override("separation",6)
	_label(left,"添加耐受",22)
	search.placeholder_text = "搜索本世界的属性或地块"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 42
	search.add_theme_font_size_override("font_size",18)
	search.add_theme_stylebox_override("normal",UI.surface(Color("081c27"),9,5))
	search.text_changed.connect(_filter)
	left.add_child(search)
	library = _scroll(left)
	reserve = UI.action(left,"",_reserve,0,17)
	UI.button(reserve,true)
	var right = _column(self,62)
	_label(right,"环境耐受区间",22)
	_label(right,"勾选改写区间，取消勾选恢复继承。超出区间会增加环境负担，缺少读数时跳过。")
	UI.rule(right)
	bands = _scroll(right)
	_label(right,"深海定居需要水中呼吸、两栖或免呼吸，还须开启深海适应并达到当地水压。")


func _column(parent,ratio):
	var box = VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = ratio
	box.add_theme_constant_override("separation",9)
	parent.add_child(box)
	return box


func _label(parent,caption,px=17):
	var label = Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",UI.WHITE if px>17 else UI.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _scroll(parent):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	UI.scroll(scroll.get_v_scroll_bar())
	parent.add_child(scroll)
	return _column(scroll,1)


func load_fields(source,values,defaults):
	catalog = source
	base = Habitat.presets["*"].merged(defaults,true)
	for box in [physiology,bands]:
		for node in box.get_children():
			box.remove_child(node)
			node.queue_free()
	rows.clear()
	search.clear()
	for key in BODY: _row(key,values)
	refresh_catalog(source)
	for key in base.merged(values):
		if key.begins_with(Habitat.TILE): _choice(key,"本世界缺少来源")
		if choices.has(key): _row(key,values)
	bands.get_parent().scroll_vertical = 0
	_filter()


func refresh_catalog(source):
	catalog = source
	search.placeholder_text = "搜索本世界的属性或地块"
	for button in library.get_children():
		library.remove_child(button)
		button.queue_free()
	choices.clear()
	for name_text in ["土壤水","地表水","地下水","年降雨"] + catalog.entries.keys():
		if catalog.entries.has(name_text):
			_choice(Habitat.TILE+name_text,"、".join(catalog.entries[name_text].sources))
	for key in Habitat.LABELS:
		if key!="medium": _choice(key,"环境指数")
	for key in rows:
		if key.begins_with(Habitat.TILE): _choice(key,"本世界缺少来源")
	_filter()


func _title(key):
	if key.begins_with(Habitat.TILE):
		var field = key.trim_prefix(Habitat.TILE)
		return "地块 · "+field if field in Habitat.LABELS.values() else field
	return BODY.get(key,Habitat.LABELS.get(key))


func _choice(key,origin):
	if choices.has(key): return
	var button = UI.action(library,"",_add.bind(key),0,18)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.focus_mode = FOCUS_ALL
	button.tooltip_text = origin
	choices[key] = button


func _filter(_text=""):
	var term = search.text.strip_edges()
	for key in choices:
		var button = choices[key]
		var exists = rows.has(key)
		button.visible = (not exists and not term) or (term and (term.to_lower() in _title(key).to_lower() or term.to_lower() in button.tooltip_text.to_lower()))
		button.text = ("查看　" if exists else "＋　")+_title(key)
		if key.begins_with(Habitat.TILE): button.text += "　·　"+button.tooltip_text.get_slice("、",0)
	library.get_parent().scroll_vertical = 0
	reserve.text = "编辑本世界基础地块"


func _reserve():
	edit_tiles.emit()


func _add(key):
	if not rows.has(key):
		_row(key,{key:_default_band(key)})
		bands.move_child(rows[key].box,0)
		edited.emit()
	search.clear()
	_filter()
	bands.get_parent().ensure_control_visible.call_deferred(rows[key].box)


func _default_band(key):
	return [0,100] if key.begins_with(Habitat.TILE) else Habitat.bounds(key)


func _row(key,values):
	var body = key in BODY
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	var parent = physiology if body else bands
	parent.add_child(box)
	var pin = CheckBox.new()
	UI.check(pin)
	pin.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pin.add_theme_font_size_override("font_size",18)
	pin.text = "水压舒适区间" if key=="water_pressure" else _title(key)
	pin.clip_text = true
	pin.size_flags_horizontal = SIZE_EXPAND_FILL
	pin.custom_minimum_size = Vector2(123,42)
	pin.tooltip_text = pin.text
	if choices.has(key): pin.tooltip_text += " · "+choices[key].tooltip_text
	box.add_child(pin)
	var line = HBoxContainer.new()
	box.add_child(line)
	if key in ["breath","deep"]:
		var choice = OptionButton.new()
		for title in (Habitat.BREATH.values() if key=="breath" else ["否","是"]):
			choice.add_item(title)
		UI.picker(choice)
		choice.custom_minimum_size.x = 138
		choice.add_theme_font_size_override("font_size",18)
		choice.item_selected.connect(func(_value): edited.emit())
		line.add_child(choice)
	else:
		var limits = Habitat.bounds(key)
		for i in (1 if body else 2):
			var number = SpinBox.new()
			number.min_value = limits[0]
			number.max_value = limits[1]
			number.update_on_text_changed = true
			number.get_line_edit().add_theme_font_size_override("font_size",18)
			number.custom_minimum_size.x = 138 if body else 128
			if i: number.prefix = "至"
			line.add_child(number)
			number.value_changed.connect(func(_value):
				_status(key)
				edited.emit())
	var status = Label.new()
	status.custom_minimum_size.x = 72
	box.add_child(status)
	var action = null if body else UI.action(box,"",_remove.bind(key),68,17)
	rows[key] = {"box":box,"pin":pin,"line":line,"status":status,"action":action,"ignored":false}
	_set_tolerance_row(key,values.has(key),values.get(key,base.get(key)))
	pin.toggled.connect(_toggle.bind(key))


func _set_tolerance_row(key,active,value):
	var row = rows[key]
	row.pin.set_pressed_no_signal(active)
	row.ignored = value is bool and key not in BODY
	if row.action:
		row.action.text = ("恢复" if row.ignored else "忽略") if base.has(key) else "移除"
		row.action.tooltip_text = "忽略后不再按此项计算负担" if row.action.text=="忽略" else "恢复基底设定"
	var controls = row.line.get_children()
	if key in ["breath","deep"]:
		controls[0].select(Habitat.BREATH.keys().find(value) if key=="breath" else int(value))
		controls[0].disabled = not active
	else:
		if row.ignored: value = _default_band(key)
		for i in controls.size():
			controls[i].editable = active and not row.ignored
			controls[i].set_value_no_signal(value if key=="pressure_limit" else value[i])
	row.line.visible = not row.ignored
	_status(key)


func _status(key):
	var row = rows[key]
	var invalid = _invalid(row)
	row.status.text = "下限过高" if invalid else ("忽略" if row.ignored else ("自定" if row.pin.button_pressed else "继承"))
	row.status.modulate = Color("ffb19b" if invalid else ("efd39a" if row.pin.button_pressed else "9eb6c0"))


func _invalid(row):
	return row.pin.button_pressed and not row.ignored and row.line.get_child_count()==2 and row.line.get_child(0).value>row.line.get_child(1).value


func _toggle(active,key):
	if not base.has(key):
		_remove(key)
		return
	_set_tolerance_row(key,active,_default_band(key) if active and base[key] is bool and key not in BODY else base[key])
	edited.emit()


func _remove(key):
	var row = rows[key]
	if not base.has(key):
		bands.remove_child(row.box)
		row.box.queue_free()
		rows.erase(key)
		_filter()
	elif row.ignored:
		_set_tolerance_row(key,false,base[key])
	else:
		_set_tolerance_row(key,true,false)
	edited.emit()


func draft():
	var out = {}
	for key in rows:
		var row = rows[key]
		if not row.pin.button_pressed: continue
		var controls = row.line.get_children()
		match key:
			"breath": out[key] = Habitat.BREATH.keys()[controls[0].selected]
			"deep": out[key] = bool(controls[0].selected)
			"pressure_limit": out[key] = controls[0].value
			_: out[key] = false if row.ignored else [controls[0].value,controls[1].value]
	return out


func problem():
	for row in rows.values():
		if _invalid(row):
			return {"text":row.pin.text+" 的下限不能高于上限。","control":row.line.get_child(0).get_line_edit()}
	return {}
