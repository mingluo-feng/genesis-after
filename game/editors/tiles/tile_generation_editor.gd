extends ColorRect
## 生成方案可以跨地图复用，种子只改变分布。已保存的方案内含模板副本。
const Generator = preload("res://map/tile_generator.gd")
const Types = Generator.Types
const WorldTiles = preload("res://game/world/world_tiles.gd")
const Library = preload("res://game/world/workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
var settings
var host
var menu
var items
var scroll = ScrollContainer.new()
var options = {}
var templates = {}
var selected = ""
var preset = OptionButton.new()
var seed = SpinBox.new()
var group = HSlider.new()
var strength
var title
var formula = TextEdit.new()
var preference = OptionButton.new()
var result
var status
var name_field = LineEdit.new()
var go
var save_button
var updating = false
var method = OptionButton.new()
var scope = OptionButton.new()
var legacy = false
var doubling
var limits_view
var scoring
var matching
var match_preview
var match_details
var switch_view
var controls = {}
var neighbors
var instruction
var search = LineEdit.new()
var checked_only = CheckBox.new()
var empty_list
var scoring_note
var trial = Timer.new()


func build(settings_panel):
	settings = settings_panel
	menu = settings.menu
	host = settings.host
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
	menu._text(head,"地块分布",40,UI.WHITE).add_theme_font_override("font",menu.serif)
	_picker(head,method,190)
	method.add_item("按固定数量分配")
	method.add_item("按概率抽取")
	method.add_item("按环境匹配")
	method.item_selected.connect(_method)
	head.add_spacer(false)
	menu._text(head,"已存方案",17,UI.DIM)
	_picker(head,preset,220)
	preset.item_selected.connect(_select_saved)
	UI.rule(page)
	var body = host._box(page,false,true,24)
	var left = host._box(UI.sheet(body,22),true,false,11)
	left.custom_minimum_size.x = 542
	var row = host._box(left)
	menu._text(row,"分布范围",20,UI.WHITE)
	_picker(row,scope,128)
	for zone in Generator.ZONES: scope.add_item(zone)
	scope.item_selected.connect(_scope)
	row.add_spacer(false)
	UI.action(row,"全选所列",_check.bind(true),82,16)
	UI.action(row,"清空所列",_check.bind(false),82,16)
	instruction = menu._text(left,"",16,UI.DIM)
	var headings = host._box(left,false,false,12)
	headings.add_child(search)
	search.custom_minimum_size = Vector2(166,38)
	search.placeholder_text = "搜索地块类型"
	search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size",16)
	search.add_theme_stylebox_override("normal",UI.surface(Color("103541"),8,8))
	search.text_changed.connect(_filter)
	headings.add_child(checked_only)
	checked_only.text = "仅已选"
	checked_only.custom_minimum_size.x = 104
	UI.check(checked_only)
	checked_only.toggled.connect(_filter)
	menu._text(headings,"权重",16,UI.DIM).custom_minimum_size.x = 102
	menu._text(headings,"分配数量",16,UI.DIM)
	UI.rule(left)
	empty_list = menu._text(left,"没有匹配项，请调整筛选条件。",16,UI.DIM)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	left.add_child(scroll)
	UI.scroll(scroll.get_v_scroll_bar())
	items = host._box(scroll,true,true,9)
	items.size_flags_vertical = SIZE_SHRINK_BEGIN
	UI.rule(left)
	result = menu._text(left,"",18,UI.MINT)
	row = host._box(left,false,false,10)
	menu._text(row,"分布种子",18,UI.TEXT)
	seed.max_value = 999999
	seed.update_on_text_changed = true
	seed.value_changed.connect(_count)
	seed.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(seed)
	UI.action(row,"换一个",func(): seed.value = _roll(),90,16)
	var right = host._box(body,true,true,13)
	row = host._box(right)
	title = menu._text(row,"",23,UI.MINT)
	title.clip_text = true
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	switch_view = UI.action(row,"出现条件与邻区 →",_switch,183,18)
	limits_view = host._box(right,true,true,5)
	_build_limits()
	matching = host._box(right,true,true,16)
	var card = host._box(UI.sheet(matching,18),false,false,30)
	match_preview = UI.seal(card,210)
	match_preview.stretch_mode = TextureRect.STRETCH_TILE
	match_details = menu._text(card,"",17,UI.TEXT)
	UI.rule(matching)
	_note(matching,"按作品设置的水陆、环境范围与优先级匹配。")
	_note(matching,"多个候选并列最高优先级时，按权重和分布种子抽取。")
	_note(matching,"在「地块参数 → 分布条件」里编辑条件。未匹配地区保留默认地块。")
	scoring = host._box(right,true,true,13)
	row = host._box(scoring,false,false,15)
	menu._text(row,"位置偏好",18,UI.TEXT)
	_picker(row,preference,185)
	for label in Generator.PRESETS: preference.add_item(label)
	preference.add_item("自定义公式")
	preference.item_selected.connect(_preference)
	row = host._box(scoring,false,false,18)
	menu._text(row,"聚集程度",18,UI.TEXT)
	group.size_flags_horizontal = SIZE_EXPAND_FILL
	group.size_flags_vertical = SIZE_SHRINK_CENTER
	group.max_value = 100
	group.scrollable = false
	menu.style_slider(group)
	row.add_child(group)
	strength = menu._text(row,"",17,UI.MINT)
	strength.custom_minimum_size.x = 40
	group.value_changed.connect(_cluster)
	_note(scoring,"每多一个同类邻区，就增加对应分数。设为 0 可关闭聚集加分。")
	UI.rule(scoring)
	menu._text(scoring,"地区评分公式",19,UI.WHITE)
	formula.custom_minimum_size.y = 88
	formula.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	formula.add_theme_font_size_override("font_size",18)
	scoring.add_child(formula)
	formula.text_changed.connect(_edit)
	scoring_note = _note(scoring,"")
	var keys = GridContainer.new()
	keys.columns = 4
	scoring.add_child(keys)
	for key in Generator.INPUTS:
		UI.action(keys,"A."+key,_insert.bind(key),119,16)
	_note(scoring,"各项为 0～100。水面是地区内水面占比，水深是深度指数。封闭湖泊、沿海、河流取 100，其余取 0。")
	scoring.add_spacer(false)
	row = host._box(right)
	row.add_child(name_field)
	name_field.size_flags_horizontal = SIZE_EXPAND_FILL
	name_field.max_length = 24
	name_field.placeholder_text = "保存方案时填写名称"
	save_button = UI.action(row,"收录方案",_save,132,17)
	UI.rule(page)
	var foot = host._box(page,false,false,26)
	status = host._label(foot,"",17,"text",true)
	menu.plain_button(foot,"恢复默认分布",_natural,18)
	menu.plain_button(foot,"取消",hide,18)
	go = menu.plain_button(foot,"生成地图",_apply,26,menu.MINT)
	add_child(trial)
	trial.wait_time = 0.16
	trial.one_shot = true
	trial.timeout.connect(_trial)
	hide()


func _note(parent,words):
	var label = menu._text(parent,words,16,UI.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _picker(parent,box,width):
	parent.add_child(box)
	box.fit_to_longest_item = false
	box.clip_text = true
	box.custom_minimum_size = Vector2(width,42)
	UI.picker(box)


func _roll():
	return Crypto.new().generate_random_bytes(4).hex_encode().hex_to_int()%1000000


func open(new_tile={}):
	move_to_front()
	show()
	save_button.text = "收录到本世界"
	save_button.tooltip_text = "分布方案和选中的地块随世界保存"
	name_field.clear()
	_refresh_presets()
	_load(settings.tile_editor.recipe,new_tile)


func _refresh_presets():
	preset.clear()
	preset.add_item("本次配置")
	for label in settings.collection.get("generator",{}):
		preset.add_item(label)


func _select_saved(index):
	if not index:
		_load(settings.tile_editor.recipe)
		return
	var payload = settings.collection.get("generator",{}).get(preset.get_item_text(index))
	var issue = Generator.problem(payload)
	if not issue and WorldTiles.scoped(settings): issue = WorldTiles.conflict(settings.world_tiles,payload)
	if issue:
		status.text = issue
		return
	_load(payload)


func _load(recipe,new_tile={}):
	updating = true
	trial.stop()
	search.clear()
	checked_only.set_pressed_no_signal(false)
	recipe = Generator.upgrade(recipe)
	legacy = not recipe.is_empty() and not recipe.has("scope")
	scope.select(Generator.ZONES.find(recipe.get("scope","陆地" if legacy else "全图")))
	if not recipe and new_tile:
		var surface = Types.independent(new_tile).params.surface
		scope.select(Generator.ZONES.find(surface) if surface!="不限" else 0)
	method.select(int(recipe.get("version",1))-1)
	if method.selected==2 and new_tile and not Generator.matches_terrain(new_tile): method.select(0)
	doubling.value = recipe.get("doubling",50)
	limits_view.hide()
	switch_view.text = "出现条件与邻区 →"
	scoring.show()
	for row in items.get_children():
		items.remove_child(row)
		row.queue_free()
	templates = recipe.get("types",{}).duplicate(true)
	var available = settings.world_tiles if WorldTiles.scoped(settings) else Library.list_entries("tile")
	for d in available.values():
		if not Types.problem(d) and not templates.has(d.id): templates[d.id] = d.duplicate(true)
	if new_tile: templates[new_tile.id] = new_tile
	options.clear()
	seed.value = recipe.get("seed",0)
	for id in [Generator.NATURAL]+templates.keys():
		var d = templates.get(id,{})
		var selected_before = recipe.get("choices",{}).has(id) if recipe else id==Generator.NATURAL
		var defaults = Generator.defaults(d)
		var config = recipe.get("choices",{}).get(id,defaults)
		var row = host._box(items,false,false,10)
		var check = CheckBox.new()
		UI.check(check)
		check.custom_minimum_size = Vector2(40,42)
		check.tooltip_text = "加入或移出分布方案"
		check.button_pressed = selected_before or id==new_tile.get("id")
		check.toggled.connect(_toggle.bind(id))
		row.add_child(check)
		var pick = UI.action(row,d.get("name",id),_pick.bind(id),200,18)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text = true
		pick.size_flags_horizontal = SIZE_EXPAND_FILL
		if d:
			var img = Types.Art.image(d.image,"tile")
			img.resize(36,36)
			pick.icon = ImageTexture.create_from_image(img)
			pick.tooltip_text = "%d 项属性，%d 条规律，%d 项世界作用" % [d.attributes.size(),d.rules.size(),d.get("impacts",[]).size()]
			pick.tooltip_text += "\n"+Types.Profile.describe(Types.independent(d).params)
		var weight = SpinBox.new()
		weight.min_value = 1
		weight.max_value = 999
		weight.value = config.weight
		weight.custom_minimum_size.x = 94
		weight.update_on_text_changed = true
		weight.value_changed.connect(_count)
		row.add_child(weight)
		var count = menu._text(row,"",16,UI.DIM)
		count.custom_minimum_size.x = 132
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		options[id] = {"pick":pick,"check":check,"weight":weight,"count":count,"formula":config.get("formula",defaults.formula),"cluster":config.get("cluster",defaults.cluster),
			"limits":config.get("limits",{}).duplicate(true),"neighbors":config.get("neighbors",{}).duplicate()}
	_focus(new_tile.get("id",recipe.choices.keys().front() if recipe and recipe.choices else Generator.NATURAL))
	_scroll_to_type.call_deferred()
	updating = false
	_method(method.selected)
	if method.selected!=2: status.text = "范围外保留默认地块。固定数量和概率模式使用当前分布方案。"


func _scope(_index):
	legacy = false
	_count()


func _scroll_to_type():
	if visible and options[selected].pick.is_visible_in_tree(): scroll.ensure_control_visible(options[selected].pick)


func _pick(id):
	if options[id].check.button_pressed: _focus(id)
	else: options[id].check.button_pressed = true


func _eligible(id):
	return method.selected!=2 or Generator.matches_terrain(templates.get(id,{}))


# 搜索和“仅已选”只筛列表，隐藏的地块依旧参加试算和保存。
func _filter(_value=null):
	var query = search.text.strip_edges()
	var any = false
	for id in options:
		var row = options[id]
		var shown = _eligible(id) and (not checked_only.button_pressed or row.check.button_pressed)
		if query and row.pick.text.findn(query)<0: shown = false
		row.pick.get_parent().visible = shown
		any = any or shown
	empty_list.visible = not any
	scroll.scroll_vertical = 0


func _toggle(on,id):
	if on: _focus(id)
	elif limits_view.visible: _show_limits()
	if checked_only.button_pressed: _filter()
	_count()


func _focus(id):
	selected = id
	for k in options: UI.button(options[k].pick,k==id)
	_describe_selected()
	if limits_view.visible: _show_limits()
	group.set_value_no_signal(options[id].cluster)
	strength.text = str(int(group.value))
	formula.text = options[id].formula
	_edit()


func _describe_selected():
	var d = templates.get(selected,{})
	if method.selected==2 and Generator.matches_terrain(d):
		title.text = d.name+"　·　匹配环境"
		match_preview.texture = ImageTexture.create_from_image(Types.Art.image(d.image,"tile"))
		match_details.text = Types.Profile.describe(Types.independent(d).params)
	else:
		title.text = d.get("name",selected)+"　·　"+("出现条件" if limits_view.visible else "位置评分")


func _cluster(v):
	options[selected].cluster = int(v)
	strength.text = str(int(v))
	_count()


func _preference(index):
	if index<Generator.PRESETS.size():
		formula.text = Generator.PRESETS.values()[index]
		_edit()
	else: formula.grab_focus()


func _edit():
	options[selected].formula = formula.text.strip_edges()
	var i = Generator.PRESETS.values().find(options[selected].formula)
	preference.select(i if i>=0 else Generator.PRESETS.size())
	if method.selected: _count()


func _insert(key):
	formula.grab_focus()
	formula.insert_text_at_caret("A."+key)


func _check(value):
	for row in options.values():
		if row.pick.get_parent().visible: row.check.set_pressed_no_signal(value)
	if checked_only.button_pressed: _filter()
	if limits_view.visible: _show_limits()
	_count()


func draft():
	var recipe = {"version":1,"seed":int(seed.value),"choices":{},"types":{}}
	if not legacy: recipe.scope = scope.text
	for id in options:
		var row = options[id]
		if not row.check.button_pressed or not _eligible(id): continue
		recipe.choices[id] = {"weight":int(row.weight.value),"formula":row.formula,"cluster":int(row.cluster)}
		if templates.has(id): recipe.types[id] = templates[id]
	if method.selected==2:
		recipe.version = 3
		for id in recipe.choices: recipe.choices[id] = {"weight":recipe.choices[id].weight}
	elif method.selected==1:
		recipe.version = 2
		recipe.doubling = int(doubling.value)
		for id in recipe.choices:
			recipe.choices[id].limits = options[id].limits.duplicate(true)
			var bonuses = {}
			for other in options[id].neighbors:
				if recipe.choices.has(other): bonuses[other] = options[id].neighbors[other]
			recipe.choices[id].neighbors = bonuses
	return recipe


func _count(_value=null):
	if updating: return
	var recipe = draft()
	var n = Generator.targets(settings.base_sample,scope.text).size() if settings.base_sample else 0
	var counts = Generator.quotas(recipe.choices,n)
	if method.selected and counts and not settings.map_pending: trial.start()
	for id in options:
		var row = options[id]
		row.weight.editable = row.check.button_pressed
		row.count.text = "%d 区  %.1f%%" % [counts[id],counts[id]*100.0/maxi(1,n)] if counts.has(id) else "—"
		if method.selected and counts.has(id): row.count.text = "试算中…"
		if settings.map_pending: row.count.text = "—"
	result.text = "已选 %d 种　·　%s %d 区" % [counts.size(),scope.text,n]
	go.disabled = counts.is_empty()
	if go.disabled:
		result.text = "至少选择一种地块"
	elif settings.map_pending:
		result.text = "已选 %d 种，生成地图后显示分布" % counts.size()
	elif not settings.base_sample or settings.sample_spec!=settings.current_spec():
		result.text = "等待底图生成…"
	elif not n:
		result.text = "当前底图没有符合范围的地块 · "+scope.text
		go.disabled = true


func _trial():
	if not visible or not method.selected or settings.map_pending: return
	var recipe = draft()
	if not recipe.choices: return
	if not settings.base_sample or settings.sample_spec!=settings.current_spec():
		result.text = "等待底图生成…"
		trial.start()
		return
	var generated = Generator.generate(settings.base_sample,recipe)
	if generated.has("error"):
		result.text = "当前规则无法分配"
		status.text = generated.error
		for row in options.values(): row.count.text = "—"
		return
	var n = Generator.targets(settings.base_sample,scope.text).size()
	for id in generated.counts:
		var count = generated.counts[id]
		options[id].count.text = "%d 区  %.1f%%" % [count,count*100.0/n]
	result.text = "本次试算　·　%d 种，%s %d 区" % [generated.counts.size(),scope.text,n]
	status.text = "试算使用当前底图和种子。换种子后，各类数量可以浮动。"
	if method.selected==2: status.text = "匹配 %d 区，其余 %d 区保留默认地块。" % [generated.terrain.size(),n-generated.terrain.size()]


func _problem(recipe):
	var issue = Generator.problem(recipe)
	if issue or settings.map_pending: return issue
	if not settings.base_sample or settings.sample_spec!=settings.current_spec():
		return "请等待底图生成后再试。"
	return Generator.generate(settings.base_sample,recipe).get("error","")


func _save():
	var recipe = draft()
	var issue = _problem(recipe)
	if name_field.text.strip_edges()=="本次配置": issue = "请换一个方案名称"
	if not issue: issue = Library.store_local(settings.collection,"generator",name_field.text.strip_edges(),recipe)
	if issue:
		status.text = issue
		return
	if method.selected:
		trial.stop()
		_trial()
	_refresh_presets()
	for i in preset.item_count:
		if preset.get_item_text(i)==name_field.text.strip_edges(): preset.select(i)
	status.text = "生成方案已另存。"


func _apply():
	var recipe = draft()
	var issue = _problem(recipe)
	if not issue and WorldTiles.scoped(settings):
		issue = WorldTiles.collect(settings.world_tiles,recipe)
		if not issue: settings.refresh_tile_count()
	if issue:
		status.text = issue
		return
	hide()
	settings.tile_editor.generate(recipe)


func _natural():
	hide()
	settings.tile_editor.generate({})


func _method(index):
	switch_view.visible = index==1
	if index!=1 and limits_view.visible: _switch()
	matching.visible = index==2
	scoring.visible = index!=2 and not limits_view.visible
	if index==2: legacy = false
	_filter()
	if not _eligible(selected):
		var first = options.keys().filter(_eligible)
		if first: _focus(first.front())
	_describe_selected()
	if index==2:
		instruction.text = "点击图或名称选用。优先级相同时按权重抽取。"
		status.text = "按环境匹配，未匹配的地区保留默认地块。"
		_count()
		return
	instruction.text = "点击图或名称选用并设置，点勾取消。筛选保留已选项。"
	var intro = "每多 %d 分，抽取权重翻倍。可在「出现条件与邻区」调整。" % doubling.value if index else "高分地区优先分配。地理偏好只影响位置，不改变数量。"
	scoring_note.text = intro+"支持加减乘除、括号、min、max、abs、floor、round。"
	status.text = "切回固定数量时，仅使用位置评分和同类聚集。" if index else "固定数量模式只保存权重、位置评分和同类聚集。"
	_count()


func _switch():
	limits_view.visible = not limits_view.visible
	scoring.visible = not limits_view.visible
	switch_view.text = "← 返回位置评分" if limits_view.visible else "出现条件与邻区 →"
	_focus(selected)


func _spin(parent,low,high,callback):
	var spin = SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.update_on_text_changed = true
	spin.custom_minimum_size.x = 102
	parent.add_child(spin)
	spin.value_changed.connect(callback)
	return spin


func _build_limits():
	_note(limits_view,"所有条件须同时满足。建议保留一种不限条件的地块，避免部分地区无地块可选。")
	for key in Generator.CONDITIONS:
		var row = host._box(limits_view,false,false,12)
		menu._text(row,key,17,UI.TEXT).custom_minimum_size.x = 80
		if key in ["沿海","河流","封闭"]:
			var pick = OptionButton.new()
			_picker(row,pick,238)
			pick.custom_minimum_size.y = 32
			for item in ["不限","必须有","必须没有"]: pick.add_item(item)
			pick.item_selected.connect(_limit.bind(key))
			controls[key] = pick
		else:
			var low = _spin(row,0,100,_limit.bind(key))
			menu._text(row,"至",16,UI.DIM)
			var high = _spin(row,0,100,_limit.bind(key))
			controls[key] = [low,high]
			menu._text(row,{"海拔":"平均高度","湿度":"平均湿度","温度":"平均温度","山地":"原始山地占比","森林":"原始森林占比","水面":"水面占比","水深":"深度指数"}[key],16,UI.DIM)
		if key=="海拔":
			row.add_spacer(false)
			UI.action(row,"清除条件",_clear_limits,104,16)
	UI.rule(limits_view)
	var tuning = host._box(limits_view,false,false,10)
	menu._text(tuning,"全图每增加",17,UI.TEXT)
	doubling = _spin(tuning,5,200,func(_v):
		if not updating: _method(method.selected))
	menu._text(tuning,"分，抽取权重翻倍",17,UI.TEXT)
	_note(limits_view,"按种子打乱分配顺序。下方每个已生成的邻区给当前类型加分或扣分。负数使它们更少相邻。")
	var list = ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = SIZE_EXPAND_FILL
	limits_view.add_child(list)
	UI.scroll(list.get_v_scroll_bar())
	neighbors = host._box(list,true,true,6)


func _show_limits():
	var option = options[selected]
	for key in controls:
		var bounds = option.limits.get(key,[0,100])
		if controls[key] is Array:
			controls[key][0].set_value_no_signal(bounds[0])
			controls[key][1].set_value_no_signal(bounds[1])
		else:
			controls[key].select(1 if bounds[0]>0 else (2 if bounds[1]<100 else 0))
	for child in neighbors.get_children():
		neighbors.remove_child(child)
		child.queue_free()
	var row
	var count = 0
	for other in options:
		if other==selected or not options[other].check.button_pressed: continue
		if count%2==0: row = host._box(neighbors,false,false,12)
		var label = menu._text(row,templates.get(other,{}).get("name",other),17,UI.TEXT)
		label.custom_minimum_size.x = 150
		label.tooltip_text = label.text
		label.clip_text = true
		var spin = _spin(row,-200,200,_bonus.bind(other))
		spin.set_value_no_signal(option.neighbors.get(other,0))
		count+=1
	if not count: _note(neighbors,"再选一种地块即可设置相邻偏好。")


func _bonus(value,other):
	if value: options[selected].neighbors[other] = int(value)
	else: options[selected].neighbors.erase(other)
	_count()


func _clear_limits():
	options[selected].limits.clear()
	_show_limits()
	_count()


func _limit(_value,key):
	var box = controls[key]
	var bounds = [int(box[0].value),int(box[1].value)] if box is Array else [[0,100],[100,100],[0,0]][box.selected]
	if bounds==[0,100]: options[selected].limits.erase(key)
	else: options[selected].limits[key] = bounds
	_count()
