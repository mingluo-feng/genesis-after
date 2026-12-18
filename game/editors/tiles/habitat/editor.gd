extends Window
const Habitat = preload("res://simulation/tiles/habitat/habitat.gd")
signal applied(pack)
var enabled = CheckBox.new()
var code = CodeEdit.new()
var fields = preload("res://game/editors/species/species_fields.gd").new()
var world_draft = {}
var profiles = {}
var choices = OptionButton.new()
var detail = Label.new()
var advanced = CheckBox.new()
var selected_profile = "*"
var message = Label.new()


func _init():
	visible = false
	transient = true
	exclusive = true
	title = "环境适应"
	close_requested.connect(hide)


func _button(row,caption,fn):
	var b = Button.new()
	b.text = caption
	preload("res://game/ui/observer_style.gd").button(b)
	b.custom_minimum_size = Vector2(100,36)
	b.pressed.connect(fn)
	row.add_child(b)


func _ready():
	var bg = ColorRect.new()
	bg.color = Color("0e222a")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col = VBoxContainer.new()
	bg.add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 20
	col.offset_right = -20
	col.offset_top = 15
	col.offset_bottom = -15
	col.add_theme_constant_override("separation",10)
	enabled.text = "启用环境适应　·　影响各族劳动、生育、死亡、迁居及海上行动和建设"
	col.add_child(enabled)
	add_child(fields)
	fields.applied.connect(_store_profile)
	var bar = HBoxContainer.new()
	col.add_child(bar)
	bar.add_theme_constant_override("separation",12)
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(choices)
	choices.item_selected.connect(func(_i): _describe())
	_button(bar,"编辑适应与响应",_edit_fields)
	var intro = Label.new()
	intro.text = "公共设置适用于所有居民。种族自己的设定优先，同一项还可在本世界单独覆盖。\n种族自带的响应列表会替换公共列表。"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(intro)
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.clip_text = true
	col.add_child(detail)
	advanced.text = "高级编辑 · 查看配置"
	col.add_child(advanced)
	advanced.toggled.connect(func(on):
		code.visible = on
		detail.visible = not on
		if not on:
			var current = _parse()
			if current:
				profiles = current.profiles
				_describe()
			else: advanced.button_pressed = true)
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.gutters_draw_line_numbers = true
	col.add_child(code)
	message.clip_text = true
	message.custom_minimum_size.y = 24
	col.add_child(message)
	var row = HBoxContainer.new()
	col.add_child(row)
	_button(row,"内置预设",edit.bind(Habitat.defaults()))
	_button(row,"检查规则",_parse)
	row.add_spacer(false)
	_button(row,"取消",hide)
	_button(row,"应用到下一局",_apply)


func edit(pack,plan={}):
	if not visible: world_draft = plan
	enabled.button_pressed = not pack.is_empty()
	profiles = (Habitat.defaults().profiles if not pack else pack.profiles).duplicate(true)
	choices.clear()
	var names = {"*":"公共设置"}
	var species = preload("res://simulation/species/species_profile.gd")
	for row in world_draft.get("world_species",{}).values():
		names[species.key(row.profile)] = row.profile.name
	for sid in profiles:
		if not names.has(sid): names[sid] = sid
	for sid in names:
		choices.add_item(names[sid])
		choices.set_item_metadata(choices.item_count-1,sid)
	choices.select(0)
	advanced.set_pressed_no_signal(false)
	code.hide()
	detail.show()
	_write_profiles()
	if not visible: popup_centered_clamped(Vector2i(1240,790),.95)


func _describe():
	selected_profile = choices.get_selected_metadata()
	var current = profiles.get(selected_profile,{})
	var lines = ["本项设置", "响应规律　%d 条　　生存需求　%d 项" % [current.get("responses",[]).size(),
		current.get("minimums",{}).merged(current.get("consumption",{})).size()]]
	for rule in current.get("responses",[]):
		var tests = []
		for c in Habitat.Responses.conditions(rule): tests.append(c.field+" "+c.sign+" "+str(c.threshold))
		lines.append("　"+" 且 ".join(tests))
	if not current: lines.append("沿用种族与公共设置。")
	detail.text = "\n".join(lines)


func _edit_fields():
	var current = _parse()
	if not current: return
	profiles = current.profiles
	fields.world_draft = world_draft.duplicate()
	fields.world_draft.habitat = {"profiles":{"*":{} if selected_profile=="*" else profiles["*"]}}
	fields.title = "环境适应 · "+choices.get_item_text(choices.selected)
	fields.edit(profiles.get(selected_profile,{}))


func _store_profile(value):
	if not value and selected_profile!="*": profiles.erase(selected_profile)
	else: profiles[selected_profile] = value
	enabled.button_pressed = true
	_write_profiles()


func _write_profiles():
	code.text = JSON.stringify(profiles,"  ",false,true)
	code.clear_undo_history()
	message.text = ""
	_describe()


func _parse():
	var parser = JSON.new()
	var error = ""
	var pack = {"format":Habitat.FORMAT}
	if parser.parse(code.text)!=OK:
		error = "第 %d 行 · %s" % [parser.get_error_line(),parser.get_error_message()]
	else:
		pack.profiles = parser.data
		error = Habitat.problem(pack)
	message.text = error if error else "规则检查通过"
	message.modulate = Color("ffb19b" if error else "83e5ca")
	return {} if error else pack


func _apply():
	var pack = _parse() if enabled.button_pressed else {}
	if enabled.button_pressed and not pack: return
	applied.emit(pack)
	hide()
