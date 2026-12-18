extends SceneTree

const Generator = preload("res://simulation/tiles/world_gen.gd")
const Model = preload("res://simulation/tiles/model.gd")
const WIDTH = 8
const HEIGHT = 5
const INK = Color("eef4e9")
const MUTED = Color("aec3bf")
const JADE = Color("98e1c4")

var catalog: Dictionary
var checks = {}
var counts = {}
var cells = []
var seed_edit: LineEdit
var submit: Button
var info: Label
var status: Label
var config = {}
var target: String


func _initialize():
	call_deferred("_open")


func _place(parent, item, x, y, w, h):
	parent.add_child(item)
	item.position = Vector2(x,y)
	item.size = Vector2(w,h)
	return item


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style


func _label(parent, title, x, y, w, h, px, color = INK):
	var label = Label.new()
	label.text = title
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return _place(parent, label, x, y, w, h)


func _open():
	var args = OS.get_cmdline_user_args()
	target = args[0]
	catalog = JSON.parse_string(FileAccess.get_file_as_string(Model.Land.TERRAIN_FILE))
	root.title = "创世纪 · 演化局    /    地块实验"
	root.content_scale_size = Vector2i(1040, 660)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.min_size = Vector2i(832,528)
	var page = ColorRect.new()
	page.color = Color("10232a")
	_place(root,page,0,0,1040,660)
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	page.theme = Theme.new()
	page.theme.default_font = font
	page.theme.default_font_size = 17
	_label(page,"创世纪  /  演化局    ·    地块实验",40,24,450,26,15,JADE)
	_label(page,"创建世界",40,56,420,54,34)
	_label(page,"地图种子",732,60,100,40,16,MUTED)
	seed_edit = _place(page,LineEdit.new(),820,58,176,42)
	seed_edit.text = "20261215"
	seed_edit.max_length = 9
	seed_edit.text_changed.connect(func(_s): _refresh())
	var left = _place(page,Panel.new(),40,132,294,404)
	left.add_theme_stylebox_override("panel",_box(Color("1c353d"),14))
	_label(left,"允许生成的地块",20,14,255,36,21)
	_label(left,"取消勾选后，地图会立即更新",20,53,260,26,15,MUTED)
	var list = _place(left,ScrollContainer.new(),14,95,270,294)
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var inner = _place(list,Control.new(),0,0,248,58 * catalog.size())
	inner.custom_minimum_size = inner.size
	var i = 0
	for id in catalog:
		var y = i * 58
		var check = _place(inner,CheckBox.new(),0,y,132,50)
		check.text = catalog[id].name
		check.button_pressed = true
		check.toggled.connect(func(_on): _refresh())
		checks[id] = check
		var mark = _place(inner,Panel.new(),142,y+18,14,14)
		mark.add_theme_stylebox_override("panel",_box(Color(catalog[id].color),4))
		counts[id] = _label(inner,"",160,y,76,50,16,MUTED)
		counts[id].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		i += 1
	info = _label(page,"",370,130,630,40,20)
	for y in HEIGHT:
		for x in WIDTH:
			var cell = _label(page,"",370+x*79,186+y*70,73,64,16,Color("10232a"))
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cells.append(cell)
	status = _label(page,"",40,560,724,62,16,MUTED)
	submit = _place(page,Button.new(),788,564,208,54)
	submit.text = "创建试验世界"
	submit.add_theme_stylebox_override("normal",_box(JADE,10))
	submit.add_theme_stylebox_override("hover",_box(JADE.lightened(0.18),10))
	submit.add_theme_stylebox_override("pressed",_box(JADE.darkened(0.16),10))
	for key in ["font_color","font_hover_color","font_pressed_color"]:
		submit.add_theme_color_override(key,Color("10232a"))
	submit.pressed.connect(_create_world)
	_refresh()
	if args.size() > 1:
		await _verify(args[1])


func _refresh():
	var enabled = []
	for id in checks:
		if checks[id].button_pressed:
			enabled.append(id)
	var plan = Generator.draft(catalog,enabled,seed_edit.text.to_int(),WIDTH,HEIGHT)
	var valid = seed_edit.text.is_valid_int() and plan.ok
	config = plan.config if valid else {}
	submit.disabled = not valid
	status.text = "每块地初始有 4 名居民。创建后会保存地图，并试算第一年。"
	if not valid:
		status.text = "请填写整数种子。" if not seed_edit.text.is_valid_int() else plan.error
	info.text = "地图预览     ·     %d 种地块     /     %d 块" % [enabled.size(), cells.size() if valid else 0]
	var totals = {}
	for i in cells.size():
		var tile = cells[i]
		tile.visible = valid
		if not valid:
			continue
		@warning_ignore("integer_division")
		var id = config.state.tiles["%d-%d" % [i % WIDTH,i / WIDTH]].land_template
		totals[id] = totals.get(id, 0) + 1
		tile.text = catalog[id].name
		tile.add_theme_stylebox_override("normal",_box(Color(catalog[id].color),7))
	for id in counts:
		counts[id].text = "%d 块" % totals.get(id, 0)


func _create_world():
	if submit.disabled:
		return
	var setup = Model.create(config)
	if not setup.ok:
		status.text = setup.error
		return
	var first = Model.run(setup.state,setup.options)
	var file = FileAccess.open(target,FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(config,"  ")):
		status.text = "无法保存地图。"
		return
	file.close()
	status.text = "已保存到 lab-tiles/%s\n首年收获 %d 粮，缺 %d 粮，结余 %d 粮。" % [
		target.get_file(),first.world.harvest,first.world.shortage,first.world.food_after]


func _verify(capture: String):
	for check in checks.values():
		check.button_pressed = false
	assert(submit.disabled and config.is_empty())
	for id in checks:
		checks[id].button_pressed = id != "ridge"
	assert(not submit.disabled and counts.ridge.text == "0 块")
	submit.pressed.emit()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(target))
	assert(saved.state.tiles.size() == 40 and not saved.land_templates.has("ridge"))
	for tile in saved.state.tiles.values():
		assert(tile.land_template != "ridge")
	if capture != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(capture) == OK)
	print("SETUP PASS 40 cells")
	quit()
