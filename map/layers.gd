extends BoxContainer
## 开局预览和正式地图共享显示控件。视图选择不进入世界指纹。
const UI = preload("res://game/ui/observer_style.gd")
var mask_toggle
var strength = HSlider.new()
var percent
var atlas
const Views = preload("res://map/view_library.gd")
var picker = OptionButton.new()
var adjust
var editor
var owner_screen
var hud
var preview_data = Callable()
var entries = {}
var signatures = {}
var world_mode = false
var local_views = {}
var opening_view = {}
var before_subject = {}


func build(host,target,setup=false):
	atlas = target
	owner_screen = host
	vertical = true
	add_theme_constant_override("separation",9)
	var row = host._box(self)
	host._label(row,"视图",17).custom_minimum_size.x = 68
	row.add_child(picker)
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.get_popup().max_size.y = 420
	UI.picker(picker)
	picker.item_selected.connect(_select_view)
	picker.get_popup().about_to_popup.connect(reload_views)
	adjust = UI.action(row,"调整",edit_view,74,16)
	adjust.tooltip_text = "开关地图图层、调整强度、组合指标和保存视图"
	reload_views()
	row = host._box(self)
	mask_toggle = CheckButton.new() if setup else CheckBox.new()
	row.add_child(mask_toggle)
	mask_toggle.text = "国家疆域"
	mask_toggle.focus_mode = FOCUS_NONE
	mask_toggle.toggled.connect(func(_v): _apply())
	host._label(row,"着色" if setup else "填色",15,"text_dim")
	strength.custom_minimum_size.x = 92
	strength.size_flags_vertical = SIZE_SHRINK_CENTER
	strength.scrollable = false
	strength.focus_mode = FOCUS_NONE
	strength.tooltip_text = "调至零保留国界和首都，隐藏领土填色"
	strength.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(strength)
	if not setup:
		UI.check(mask_toggle)
		percent = host._label(row,"",15)
		percent.custom_minimum_size.x = 48
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		strength.add_theme_stylebox_override("slider",UI.surface(UI.LINE,2,2,Color.TRANSPARENT))
		for key in ["grabber_area","grabber_area_highlight"]:
			strength.add_theme_stylebox_override(key,UI.surface(UI.MINT,2,2,Color.TRANSPARENT))
		for key in ["grabber","grabber_highlight","grabber_disabled"]:
			strength.add_theme_icon_override(key,UI.Icons.icon("knob",7,"#56f6d2"))
	strength.value_changed.connect(func(_v): _apply())
	set_view(true,55)


func set_view(mask,tint):
	mask_toggle.set_pressed_no_signal(mask)
	strength.set_value_no_signal(tint)
	_apply()


func _apply():
	strength.editable = mask_toggle.button_pressed
	if percent: percent.text = "%d%%" % strength.value if strength.editable else "—"
	strength.modulate.a = 1.0 if strength.editable else 0.4
	atlas.political = mask_toggle.button_pressed
	atlas.strength = strength.value
	if not atlas.frame.is_empty():
		atlas.refresh_view()
	if hud: hud.sync_layers()
	sync_name()


func save_local(kind,title,data):
	if not world_mode: return "请在世界编辑中保存图层"
	if not title or title.length()>24: return "名称请填 1 至 24 字"
	var items = local_views.get_or_add(kind,{})
	if kind=="view" and not Views.valid(data): return "组合含有无效图层"
	if kind=="metric" and not Views.Metrics.valid(data): return "数据图层无效"
	if items.size()>=32: return "本类最多保存 32 项"
	if items.has(title) or (kind=="view" and Views.presets().has(title)): return "请换个名称，保留原稿"
	items[title] = data.duplicate(true)
	return ""

func reload_views():
	entries = Views.presets()
	entries.merge(local_views.get("view",{}))
	signatures.clear()
	picker.clear()
	for title in entries:
		signatures[Views.signature(entries[title])] = picker.item_count
		picker.add_item(title)
	if opening_view and not signatures.has(Views.signature(opening_view)):
		var title = "本世界初始视图"
		while entries.has(title): title += " ·"
		entries[title] = opening_view
		signatures[Views.signature(opening_view)] = picker.item_count
		picker.add_item(title)
	picker.add_item("自定义")
	picker.set_item_disabled(picker.item_count-1,true)
	sync_name()


func sync_name():
	if not mask_toggle: return
	picker.select(signatures.get(Views.signature(snapshot()),picker.item_count-1))
	picker.tooltip_text = picker.text


func _layers():
	var ground = atlas.chart.ground
	var data = {"labels":atlas.labels,"places":atlas.show_places,
		"landmarks":atlas.chart.show_landmarks,"entities":atlas.chart.display.entities,
		"original":ground.mode==1,"rows":ground.rows().duplicate(true)}
	var draws = atlas.chart.reality.options.get("layers",[])
	if draws: data.draws = draws.duplicate(true)
	var overrides = atlas.chart.display.overrides
	if overrides: data.visibility = overrides.duplicate()
	if atlas.chart.display.relations: data.relations = atlas.chart.display.relations.duplicate(true)
	var display = atlas.chart.display
	if Views.Settings.matches(display.stack,data.rows.size(),display.relations.size(),draws.size()): data.stack = display.stack
	if display.water: data.water = display.water.duplicate()
	if display.lettering: data.lettering = display.lettering.duplicate()
	if atlas.chart.display.subject: data.subject = atlas.chart.display.subject.duplicate()
	return data


func snapshot():
	return _layers().merged({"mask":mask_toggle.button_pressed,"strength":strength.value})


func save_plan(plan):
	if local_views: plan.local_views = local_views.duplicate(true)
	var data = _layers()
	var layer = atlas.chart.subject_layer
	if data.has("subject") and layer.choices.has(layer.target): data.subject.target = layer.target
	if data!=Views.defaults(): plan.view_layers = data
	else: plan.erase("view_layers")


func load_plan(plan):
	local_views = plan.get("local_views",{}).duplicate(true)
	opening_view = {}
	reload_views()
	before_subject = {}
	# 导入后只改预览。重建地图前不能用上一个世界的参演名单试算功能图层。
	var data = plan.get("view_layers",Views.defaults())
	apply_view(data.merged({"mask":plan.mask,"strength":plan.strength}),false)


func begin_session(data,items={}):
	local_views = items.duplicate(true) if Views.valid_local(items) else {}
	before_subject = {}
	opening_view = data.duplicate(true)
	reload_views()
	apply_view(opening_view)


func restore_plan(plan):
	# 存档只读取开局快照，不继承上个世界的临时显示选择。
	if plan is Dictionary and Views.Settings.valid(plan.get("view_layers",Views.defaults())):
		var data = plan.get("view_layers",Views.defaults()).merged({"mask":plan.get("mask"),"strength":plan.get("strength")})
		if Views.valid(data):
			begin_session(data,plan.get("local_views",{}))
			return
	begin_session(Views.defaults().merged({"mask":true,"strength":55.}))


func _select_view(index):
	if index<0 or index>=entries.size(): return
	var view = entries.values()[index]
	if view.has("subject") and not atlas.chart.display.subject: before_subject = snapshot()
	apply_view(view)


func toggle_subject():
	if atlas.chart.display.subject:
		apply_view(before_subject if before_subject else Views.presets()["自然景观"])
	else:
		before_subject = snapshot()
		var data = Views.presets()["实体分布"]
		data.rows = before_subject.rows.duplicate(true)
		apply_view(data)


func choose_subject(subject):
	var data = snapshot()
	data.subject = subject
	apply_view(data)


func apply_view(data,preview=true):
	var ground = atlas.chart.ground
	atlas.chart.reality.set_layers(data.get("draws",[]))
	ground.set_layers(data.rows,data.original)
	atlas.chart.display.configure(data)
	atlas.labels = data.labels
	atlas.show_places = data.places
	atlas.chart.show_landmarks = data.landmarks
	if preview and preview_data.is_valid(): preview_data.call()
	if hud:
		owner_screen.legend.set_pressed_no_signal(data.labels)
		hud.place_button.set_pressed_no_signal(data.places)
		hud.landmark_button.set_pressed_no_signal(data.landmarks)
		hud.entities.set_pressed_no_signal(data.entities)
		if hud.ground_mode.item_count>ground.MODES.size(): hud.ground_mode.remove_item(ground.CUSTOM)
		if ground.mode==ground.CUSTOM: hud.ground_mode.add_item("自定义组合")
		hud.ground_mode.select(ground.mode)
	if data.has_all(["mask","strength"]):
		set_view(data.mask,data.strength)
	else:
		_apply()


func edit_view():
	if not editor:
		editor = preload("res://game/editors/map/view_editor.gd").new()
		add_child(editor)
		editor.build(self,owner_screen)
	editor.open()
