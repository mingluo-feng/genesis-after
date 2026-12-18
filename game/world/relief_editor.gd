extends ColorRect
## 底图草稿独立预览，应用后才通知地图重新分区。
const Rules = preload("res://map/relief.gd")
const Geo = preload("res://map/geography.gd")
const Library = preload("res://game/world/workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
var panel
var menu
var host
var preset = OptionButton.new()
var mode = OptionButton.new()
var sliders = {}
var readings = {}
var picture = TextureRect.new()
var name_field = LineEdit.new()
var key_field = LineEdit.new()
var status
var caption
var timer = Timer.new()
var updating = false


func build(settings):
	panel = settings
	host = panel.host
	menu = panel.menu
	color = Color("081821")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = host._box(self,true,false,18)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.offset_left = 58
	page.offset_top = 42
	page.offset_right = -58
	page.offset_bottom = -38
	var head = host._box(page,false,false,20)
	menu.set_icon(menu.plain_button(head,"",hide),"back",34)
	menu._text(head,"底图生成",40,UI.WHITE).add_theme_font_override("font",menu.serif)
	head.add_spacer(false)
	menu._text(head,"底图方案",18,UI.DIM)
	_picker(head,preset)
	preset.item_selected.connect(_select)
	UI.rule(page)
	var body = host._box(page,false,true,32)
	var left = host._box(UI.sheet(body,22),true,false,9)
	left.custom_minimum_size.x = 532
	for key in Rules.PARAMS:
		if key in ["extent","rain"]:
			if key=="rain": UI.rule(left)
			menu._text(left,"大陆与山脉" if key=="extent" else "气候与水系",21,UI.MINT)
		var p = Rules.PARAMS[key]
		var row = host._box(left,false,false,15)
		row.custom_minimum_size.y = 40
		menu._text(row,p[0],18,UI.TEXT).custom_minimum_size.x = 115
		var bar = HSlider.new()
		bar.min_value = p[1]
		bar.max_value = p[2]
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.tooltip_text = p[4]
		bar.scrollable = false
		menu.style_slider(bar)
		row.add_child(bar)
		sliders[key] = bar
		readings[key] = menu._text(row,"",17,UI.MINT)
		readings[key].custom_minimum_size.x = 37
		bar.value_changed.connect(_changed)
	left.add_spacer(false)
	var row = host._box(left)
	row.add_child(name_field)
	name_field.max_length = 24
	name_field.size_flags_horizontal = SIZE_EXPAND_FILL
	name_field.placeholder_text = "新方案名称"
	UI.action(row,"另存方案",_save,120,18)
	var right = host._box(body,true,true,14)
	row = host._box(right)
	menu._text(row,"采样预览",22,UI.WHITE)
	row.add_spacer(false)
	_picker(row,mode)
	for label in ["地形","湿度","温度"]: mode.add_item(label)
	mode.item_selected.connect(_preview)
	right.add_child(picture)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	caption = menu._text(right,"",17,UI.DIM)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row = host._box(right,false,false,12)
	menu._text(row,"世界种子",18,UI.TEXT)
	row.add_child(key_field)
	key_field.max_length = 64
	key_field.size_flags_horizontal = SIZE_EXPAND_FILL
	key_field.text_changed.connect(func(_s): timer.start())
	UI.action(row,"换一个",func(): key_field.text = panel._random_key(); _preview(),94,17)
	var note = menu._text(right,"底图方案只保存左侧参数。海平面、山势和陆地区数沿用地图设置。应用后划分地区、计算河流，再按已有地块规则分布。",17,UI.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.rule(page)
	var foot = host._box(page,false,false,24)
	status = host._label(foot,"",17,"text",true)
	menu.plain_button(foot,"取消",hide,18)
	menu.plain_button(foot,"应用底图",_apply,26,menu.MINT)
	add_child(timer)
	timer.one_shot = true
	timer.wait_time = 0.11
	timer.timeout.connect(_preview)
	hide()


func _picker(parent,box):
	parent.add_child(box)
	box.fit_to_longest_item = false
	box.clip_text = true
	box.custom_minimum_size = Vector2(224,42)
	UI.picker(box)


func open():
	move_to_front()
	show()
	name_field.clear()
	key_field.text = panel.current_spec()[0]
	mode.select(0)
	_refresh()
	_select(0)


func _refresh():
	preset.clear()
	preset.add_item("本次配置")
	for label in Rules.PRESETS:
		preset.add_item(label)
		preset.set_item_metadata(preset.item_count-1,Rules.PRESETS[label])
	for label in Library.list_entries("relief"):
		preset.add_item(label)


func _select(index):
	var config = panel.relief if index==0 else preset.get_item_metadata(index)
	if index==0 and config.has("partition"): config = {}
	if config==null: config = Library.list_entries("relief").get(preset.get_item_text(index))
	var issue = Rules.problem(config)
	if issue:
		status.text = issue
		return
	updating = true
	for key in sliders:
		sliders[key].value = config.get(key,Rules.PARAMS[key][3])
	updating = false
	_changed()
	_preview()
	status.text = "更换底图会重置指定位置和单区覆盖，保留地块分布规则。"


func _changed(_value=null):
	if updating: return
	for key in readings: readings[key].text = str(int(sliders[key].value))
	timer.start()


func draft():
	var result = {}
	for key in sliders: result[key] = int(sliders[key].value)
	return Rules.normalize(result)


func _preview(_index=0):
	timer.stop()
	if not visible: return
	var geo = Geo.new()
	geo.key = key_field.text.strip_edges()
	if not geo.key:
		status.text = "请填写世界种子，或点「换一个」。"
		return
	for channel in ["elevation","rain","heat"]:
		var values = PackedFloat32Array()
		values.resize(Geo.SIZE)
		geo.set(channel,values)
	const STEP = 3
	geo._shape(int(panel.sea.value),int(panel.hills.value),draft(),STEP)
	var image = Image.create_empty(Geo.W/STEP,Geo.H/STEP,false,Image.FORMAT_RGB8)
	var land = 0
	for y in image.get_height():
		for x in image.get_width():
			var i = (y*Geo.W+x)*STEP
			var h = geo.elevation[i]
			var tint = Color("143348").lerp(Color("438899"),clampf(1+h*2.8,0,1))
			if h>0:
				land+=1
				if mode.selected==1: tint = Color("f1d58b").lerp(Color("118389"),geo.rain[i])
				elif mode.selected==2: tint = Color("c7eeff").lerp(Color("dc673e"),geo.heat[i])
				elif h>.45: tint = Color("948673").lerp(Color("f6f5ee"),(h-.45)*1.8)
				else: tint = Color("c9c37e").lerp(Color("297557"),geo.rain[i]).darkened(h*.35)
			image.set_pixel(x,y,tint)
	picture.texture = ImageTexture.create_from_image(image)
	caption.text = "陆地约 %.1f%%　·　" % (100.0*land/(image.get_width()*image.get_height()))+["青绿为低地，灰白为山地","淡黄干燥，青色湿润","浅蓝寒冷，橙红炎热"][mode.selected]


func _save():
	var label = name_field.text.strip_edges()
	var issue = "请换一个方案名称" if label in Rules.PRESETS or label=="本次配置" else Library.save("relief",label,draft())
	if issue:
		status.text = issue
		return
	_refresh()
	for i in preset.item_count:
		if preset.get_item_text(i)==label: preset.select(i)
	status.text = "已保存底图方案「"+label+"」。"


func _apply():
	var key = key_field.text.strip_edges()
	if not key:
		status.text = "请填写世界种子，或点「换一个」。"
		return
	hide()
	if not panel.map_pending and key==panel.current_spec()[0] and draft()==panel.relief: return
	panel._clear_local_edits()
	panel.relief = draft()
	panel.key_field.text = key
	panel.generate_map()
