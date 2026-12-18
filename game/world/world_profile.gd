extends ConfirmationDialog
## 世界资料只用于展示，与地图种子、执行规则和历史指纹分开。
const Art = preload("res://game/ui/civilization_art.gd")
const UI = preload("res://game/ui/observer_style.gd")
const Calendar = preload("res://game/history/world_calendar.gd")
var era = LineEdit.new()
var first = SpinBox.new()
var yuan = CheckBox.new()
var sample
var country = OptionButton.new()
var reign = LineEdit.new()
var names = {}
const MAX_NAME = 24
const MAX_TEXT = 240
var panel
var button
var data = {}
var name_field = LineEdit.new()
var description = TextEdit.new()
var counter
var preview = TextureRect.new()
var picker = FileDialog.new()
var clear_button
var adjust_button
var cropper = preload("res://game/ui/image_crop_dialog.gd").new()
var notice
var image_data = ""


static func problem(value):
	if not value is Dictionary or not value.has_all(["name","description"]) or value.size()!=2+int(value.has("cover"))+int(value.has("calendar")):
		return "世界资料格式无效"
	if not value.name is String or value.name.strip_edges().is_empty() or value.name.length()>MAX_NAME or value.name!=value.name.strip_edges().strip_escapes():
		return "请填写 1 至 24 字的世界名称"
	if not value.description is String or value.description.length()>MAX_TEXT or value.description.contains(String.chr(13)):
		return "世界简介最多 240 字"
	if value.has("calendar") and not Calendar.valid(value.calendar): return "纪年名称最多 8 字，起始年份须为 0 至 999999 的整数"
	if value.has("cover") and not Art.image(value.cover,"illustration"): return "世界封面损坏或尺寸超限"
	return ""


static func picture(value,fallback):
	if value is Dictionary and value.has("cover"):
		var image = Art.image(value.cover,"illustration")
		if image: return ImageTexture.create_from_image(image)
	return fallback


static func build_description(host,parent,field,dialog):
	var row = host._box(parent,false,false,10)
	host._label(row,"封面简介",19)
	row.add_spacer(false)
	var count = host._label(row,"",16,"text_dim")
	parent.add_child(field)
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size",18)
	field.placeholder_text = "写几句想让玩家在封面上读到的话。留空则不显示简介。"
	var refresh = func():
		var length = field.text.length()
		count.text = "%d / %d" % [length,MAX_TEXT]
		count.add_theme_color_override("font_color",Color("ffab90") if length>MAX_TEXT else UI.DIM)
		dialog.get_ok_button().disabled = length>MAX_TEXT
	field.text_changed.connect(refresh)
	field.text_set.connect(refresh)
	refresh.call()
	return count


func build(parent,col):
	panel = parent
	button = panel.menu.plain_button(col,"世界资料",edit,18,UI.MINT)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(self)
	title = "世界资料"
	ok_button_text = "应用到开局"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	UI.dialog(self,24)
	UI.button(get_cancel_button(),false)
	var host = panel.host
	var box = host._box(self,true,true,16)
	var body = host._box(box,false,true,26)
	var left = host._box(body,true,false,10)
	host._label(left,"世界封面",19)
	left.add_child(preview)
	preview.custom_minimum_size = Vector2(400,250)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	host._label(left,Art.REQUIREMENTS,15,"text_dim")
	host._label(left,"建议 "+Art.spec("illustration"),16,"text").add_theme_color_override("font_color",UI.MINT)
	host._label(left,"可裁剪、缩放和移动。封面展示时四周可能被裁切。",15,"text_dim")
	var buttons = host._box(left,false,false,14)
	UI.action(buttons,"选择图片",func(): picker.popup_centered_ratio(.78),110,17)
	adjust_button = UI.action(buttons,"调整",func(): cropper.adjust(image_data),80,17)
	clear_button = UI.action(buttons,"恢复默认",clear_cover,104,17)
	var right = host._box(body,true,true,10)
	right.custom_minimum_size.x = 380
	host._label(right,"世界名称",19)
	right.add_child(name_field)
	name_field.max_length = MAX_NAME
	name_field.placeholder_text = "最多 24 字"
	name_field.custom_minimum_size.y = 44
	name_field.add_theme_font_size_override("font_size",19)
	counter = build_description(host,right,description,self)
	var dates = host._box(right,false,false,8)
	host._label(dates,"世界纪年",18)
	dates.add_spacer(false)
	sample = host._label(dates,"",16)
	sample.add_theme_color_override("font_color",UI.MINT)
	var fields = host._box(right,false,false,8)
	fields.add_child(era)
	era.placeholder_text = "名称可留空"
	era.max_length = Calendar.MAX_NAME
	era.tooltip_text = "最多 8 字。留空时按第0年、第1年显示。"
	era.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host._label(fields,"起始年",16)
	fields.add_child(first)
	first.max_value = Calendar.MAX_START
	first.custom_minimum_size.x = 112
	fields.add_child(yuan)
	yuan.text = "用元年"
	yuan.tooltip_text = "有纪年名称时，将 1 年写作元年"
	era.text_changed.connect(_preview_date)
	first.value_changed.connect(_preview_date)
	yuan.toggled.connect(_preview_date)
	host._label(right,"国家纪年　·　各国建国当年为元年",17)
	var local = host._box(right,false,false,10)
	local.add_child(country)
	country.fit_to_longest_item = false
	country.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	country.item_selected.connect(_select_country)
	local.add_child(reign)
	reign.max_length = Calendar.MAX_NAME
	reign.tooltip_text = "最多 8 字。留空恢复该国的默认纪年。"
	reign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reign.text_changed.connect(_rename)
	notice = host._label(box,"",16,"text_dim")
	notice.clip_text = true
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = PackedStringArray([Art.FILTER])
	picker.title = "选择世界封面"
	picker.file_selected.connect(import_cover)
	cropper.build(self,"illustration","世界封面")
	cropper.applied.connect(_apply_cover)
	visibility_changed.connect(func():
		if not visible: cropper.forget())
	confirmed.connect(apply)


func load_profile(value):
	data = value.duplicate()
	var fallback = "封面、名称、简介与纪年"
	if panel.entry in ["play","edit","export"]:
		fallback = panel.menu.worlds.selected if panel.world_id else "本次开局"
	button.text = data.get("name",fallback)
	button.tooltip_text = (button.text+"\n"+data.get("description","")).strip_edges()


func _settings():
	return {"name":era.text.strip_edges(),"start":int(first.value),"yuan":yuan.button_pressed,"countries":names}


func _preview_date(_value=null):
	var cal = Calendar.new(_settings())
	yuan.disabled = not cal.title or cal.start>1
	sample.text = cal.date(0)+" → "+cal.date(1)


func _select_country(i):
	var id = country.get_item_metadata(i)
	var report = panel.Simulation.Packs.reports(panel.candidates[id],panel.menu.originals.keys())
	reign.placeholder_text = "默认 · "+report.get("annals",{}).get("calendar","建国")
	reign.text = names.get(id,"")


func _rename(text):
	var id = country.get_selected_metadata()
	if text.strip_edges(): names[id] = text.strip_edges()
	else: names.erase(id)


func edit():
	name_field.text = data.get("name","")
	description.text = data.get("description","")
	var cal = Calendar.new(data.get("calendar"))
	era.text = cal.title
	first.set_value_no_signal(cal.start)
	yuan.set_pressed_no_signal(cal.yuan)
	names = cal.countries
	country.clear()
	for id in panel.candidates:
		country.add_item(panel.candidates[id].name)
		country.set_item_metadata(country.item_count-1,id)
	country.disabled = not country.item_count
	reign.editable = not country.disabled
	if country.item_count: _select_country(0)
	else:
		reign.text = ""
		reign.placeholder_text = "暂无候选国家"
	_preview_date()
	image_data = data.get("cover","")
	preview.texture = picture(data,panel.menu.world_picture)
	clear_button.disabled = not image_data
	adjust_button.disabled = not image_data
	notice.text = "图片随世界保存，可在凡世诸界查看。"
	popup_centered(Vector2i(930,560))
	name_field.grab_focus()


func import_cover(path):
	notice.text = cropper.open_file(path)


func _apply_cover(data_png,texture):
	preview.texture = texture
	image_data = data_png
	clear_button.disabled = false
	adjust_button.disabled = false
	notice.text = "裁剪结果将随世界保存。若以后还要重新取景，请保留原图。"


func clear_cover():
	cropper.forget()
	image_data = ""
	preview.texture = panel.menu.world_picture
	clear_button.disabled = true
	adjust_button.disabled = true
	notice.text = "使用默认山河全景。"


func apply():
	var value = {"name":name_field.text.strip_edges(),"description":description.text.strip_edges()}
	first.apply()
	var settings = _settings()
	if settings.name or settings.start or settings.countries: value.calendar = settings
	if image_data: value.cover = image_data
	var issue = problem(value)
	if issue:
		notice.text = issue
		return
	load_profile(value)
	hide()
	panel.presets.sync()
	panel.desk.refresh()
	panel.hint.text = "世界资料已应用，可保存为预设或导出世界包"
