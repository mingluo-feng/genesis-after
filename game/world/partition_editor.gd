extends ColorRect
## 作品选择、分区公式和邻接都是本页草稿。只有应用才改变世界配置。
const UI = preload("res://game/ui/observer_style.gd")
const Map = preload("res://map/region_world.gd")
const P = Map.PartitionMap.P
const Gen = Map.Generator
const Types = Map.Types
const Library = preload("workshop_library.gd")
const WorldTiles = preload("world_tiles.gd")
const EMPTY = "空白方案"
var panel
var host
var menu
var preview = preload("partition_preview.gd").new()
var preset = OptionButton.new()
var count = OptionButton.new()
var program = preload("partition_step_editor.gd").new()
var style = OptionButton.new()
var key_field = LineEdit.new()
var name_field = LineEdit.new()
var pages = []
var tabs = []
var rows = {}
var swatches = {}
var items
var templates = {}
var source = {}
var edited = false
var overrides = {}
var timer = Timer.new()
var stats
var note
var status
var description
var details
var clear_button
var updating = false
var current = {}
var base
var base_spec = []
var applied_config = {}


func _picker(row,box,labels,width):
	row.add_child(box)
	box.custom_minimum_size = Vector2(width,40)
	box.fit_to_longest_item = false
	box.clip_text = true
	box.add_theme_font_size_override("font_size",17)
	UI.picker(box)
	for label in labels: box.add_item(str(label))


func _info(col,text):
	var l = menu._text(col,text,16,UI.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _line(row,box,hint,limit):
	row.add_child(box)
	box.max_length = limit
	box.placeholder_text = hint
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 40
	box.add_theme_font_size_override("font_size",17)
	box.add_theme_stylebox_override("normal",UI.surface(Color("103541"),8,7))
	box.add_theme_stylebox_override("focus",UI.surface(Color("103541"),8,7,UI.MINT))


func build(settings):
	panel = settings
	host = panel.host
	menu = panel.menu
	color = Color("081821")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = host._box(self,true,false,16)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.offset_left = 46
	page.offset_top = 32
	page.offset_right = -46
	page.offset_bottom = -26
	var row = host._box(page,false,false,16)
	menu.set_icon(menu.plain_button(row,"",hide),"back",32)
	menu._text(row,"分区公式",38,UI.WHITE).add_theme_font_override("font",menu.serif)
	row.add_spacer(false)
	menu._text(row,"生成方案",17,UI.DIM)
	_picker(row,preset,[],220)
	preset.allow_reselect = true
	preset.item_selected.connect(_select)
	menu._text(row,"地块总数",17,UI.DIM)
	_picker(row,count,panel.maps.regional.counts.map(func(n):return int(n)),102)
	count.item_selected.connect(_resize_plan)
	UI.action(row,"旧版地理",_legacy,106,17)
	UI.rule(page)
	var body = host._box(page,false,true,26)
	var left = host._box(UI.sheet(body,20),true,false,12)
	left.custom_minimum_size.x = 554
	row = host._box(left,false,false,14)
	for tab in ["生成步骤","地块与形状"]:
		tabs.append(UI.action(row,tab,_tab.bind(tabs.size()),138,20))
	for i in 2: pages.append(host._box(left,true,true,11))
	pages[0].add_child(program)
	program.build(self)
	var col = pages[1]
	note = _info(col,"")
	row = host._box(col)
	host._label(row,"参与分布的作品",16,"text_dim",true)
	for label in ["数量权重","面积 %","长宽比 %"]:
		menu._text(row,label,15,UI.DIM).custom_minimum_size.x = 87
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(scroll)
	UI.scroll(scroll.get_v_scroll_bar())
	items = host._box(scroll,true,false,5)
	items.size_flags_horizontal = SIZE_EXPAND_FILL
	_info(col,"100% 为基准。面积越大越容易占据空间，长宽比越大越偏向横向延伸。实际大小受相邻地块竞争影响。")
	UI.rule(left)
	row = host._box(left)
	_line(row,name_field,"新方案名称",24)
	UI.action(row,"收录方案",_save,114,18)
	var right = host._box(body,true,true,12)
	row = host._box(right)
	stats = host._label(row,"分区预览",19,"text",true)
	_picker(row,style,["分区边界","地块类型"],148)
	style.item_selected.connect(func(i):
		if preview.world: preview.install(preview.world,i==1))
	right.add_child(preview)
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	description = host._label(right,"",17,"text",true)
	preview.describe.connect(func(text):description.text = text)
	preview.toggle_pair.connect(_toggle_pair)
	row = host._box(right)
	details = host._label(row,"",16,"text_dim",true)
	clear_button = UI.action(row,"清除手动调整",_clear,140,16)
	UI.rule(right)
	row = host._box(right)
	menu._text(row,"世界种子",17,UI.DIM)
	_line(row,key_field,"填写种子",64)
	key_field.text_changed.connect(_queue)
	UI.action(row,"换一个",func():key_field.text = panel._random_key(); _preview(),86,17)
	UI.rule(page)
	row = host._box(page,false,false,20)
	status = host._label(row,"",17,"text",true)
	menu.plain_button(row,"取消",hide,18)
	menu.plain_button(row,"应用地图",_apply,25,menu.MINT)
	timer.one_shot = true
	timer.wait_time = 0.36
	timer.timeout.connect(_preview)
	add_child(timer)
	visibility_changed.connect(func():
		if not visible:
			timer.stop()
			base = null
			preview.world = null
			preview.texture = null
			current = {})
	hide()


func _tab(index):
	for i in pages.size():
		pages[i].visible = i==index
		UI.button(tabs[i],i==index,true)
	style.select(index)
	if preview.world: preview.install(preview.world,index==1)


func _legacy():
	hide()
	panel.relief_editor.open()


func open():
	move_to_front()
	show()
	name_field.clear()
	key_field.text = panel.current_spec()[0]
	var config = panel.relief.get("partition",P.preset("自然分区"))
	applied_config = {"partition":config.duplicate(true),"regions":int(panel.region_count.value),"generator":panel.tile_editor.recipe.duplicate(true)}
	_refresh()
	_tab(0)
	_select(0)


func _refresh():
	preset.clear()
	preset.add_item("本次配置")
	for label in P.PRESETS: preset.add_item(label)
	preset.add_item(EMPTY)
	for label in panel.collection.get("partition",{}): preset.add_item(label)


func _select(index):
	var label = preset.get_item_text(index)
	var config = applied_config
	if label==EMPTY:
		timer.stop()
		current = {}
		overrides = {}
		program.load_steps([])
		preview.world = null
		preview.texture = null
		preview.queue_redraw()
		_tab(0)
		for id in rows:
			rows[id][0].text = templates[id].name
			swatches[id].color = UI.LINE
		description.text = ""
		details.text = ""
		clear_button.disabled = true
		stats.text = "等待划界"
		status.text = "保留已选地块和形状。先添加分散布点或设置两个坐标，再添加划界步骤。"
		return
	if label in P.PRESETS:
		var rules = P.preset(label)
		rules.overrides = overrides.duplicate()
		_load_rules(rules)
		_preview()
		return
	if index:
		config = panel.collection.get("partition",{}).get(label)
		var issue = _check(config)
		if not issue: issue = _evaluate(config).get("error","")
		if issue:
			status.text = issue
			return
	updating = true
	count.select(panel.maps.regional.counts.map(func(n):return int(n)).find(int(config.regions)))
	_tiles(config)
	_load_rules(config.partition)
	updating = false
	_preview()


func _load_rules(rules):
	overrides = rules.overrides.duplicate()
	program.load_steps(P.Steps.upgrade(rules).steps)


func _tiles(config):
	for child in items.get_children():
		items.remove_child(child)
		child.queue_free()
	rows.clear()
	swatches.clear()
	source = Gen.upgrade(config.generator).duplicate(true)
	templates = source.get("types",{}).duplicate(true)
	var available = panel.world_tiles if WorldTiles.scoped(panel) else Library.list_entries("tile")
	for d in available.values():
		if not Types.problem(d) and not templates.has(d.id): templates[d.id] = d
	program.attributes.clear()
	for d in templates.values():
		for key in d.attributes:
			if key not in program.attributes: program.attributes.append(key)
	var defaults = Gen.partition_defaults(key_field.text,100)
	for id in templates:
		var row = host._box(items,false,false,8)
		var d = templates[id]
		var swatch = ColorRect.new()
		swatch.custom_minimum_size = Vector2(12,12)
		swatch.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(swatch)
		swatches[id] = swatch
		var check = CheckBox.new()
		UI.check(check)
		check.text = d.name
		check.clip_text = true
		check.size_flags_horizontal = SIZE_EXPAND_FILL
		check.tooltip_text = d.name+"　·　"+Types.independent(d).params.surface
		check.button_pressed = source.choices.has(id) if source else defaults.types.has(id)
		row.add_child(check)
		check.toggled.connect(_edit_weights)
		var weight = source.get("choices",{}).get(id,{}).get("weight",defaults.sites.values().count(id))
		var pair = config.partition.shapes.get(id,[100,100])
		var controls = [check]
		for i in 3:
			var spin = SpinBox.new()
			spin.min_value = 1 if i==0 else 25
			spin.max_value = 999 if i==0 else 400
			spin.custom_minimum_size = Vector2(87,38)
			spin.value = maxi(1,weight) if i==0 else pair[i-1]
			spin.value_changed.connect(_edit_weights if i==0 else _queue)
			row.add_child(spin)
			controls.append(spin)
		rows[id] = controls
	edited = false
	note.text = "沿用当前地块分布。修改勾选或权重会切换到全图按数量分配，原作品不会被修改。" if source else "默认使用四种作品。勾选地块，按权重分配数量。色块与右侧预览对应。"


func _edit_weights(_value):
	if updating: return
	edited = true
	note.text = "按权重分配全图地块数量。可在应用后打开「地块分布」设置聚集、评分或出现条件。"
	_queue()


func _shapes():
	var shapes = {}
	for id in rows:
		var row = rows[id]
		if row[0].button_pressed and (row[2].value!=100 or row[3].value!=100):
			shapes[id] = [int(row[2].value),int(row[3].value)]
	return shapes


func draft():
	var rules = {"steps":program.steps.duplicate(true),"overrides":overrides.duplicate(),"shapes":_shapes()}
	var recipe = source
	if edited:
		recipe = {"version":1,"scope":"全图","seed":int(source.get("seed",0)),"types":{},"choices":{}}
		for id in rows:
			if not rows[id][0].button_pressed: continue
			recipe.types[id] = templates[id]
			recipe.choices[id] = {"weight":int(rows[id][1].value),"cluster":0,"formula":"A.随机"}
	return {"partition":rules,"regions":int(panel.maps.regional.counts[count.selected]),"generator":recipe}


func _resize_plan(_index):
	var n = int(panel.maps.regional.counts[count.selected])
	for key in overrides.keys():
		if int(key.get_slice("-",1))>n: overrides.erase(key)
	_queue()


func _queue(_value=null):
	if updating: return
	timer.start()
	status.text = "正在试算…"


func _check(config):
	if not config is Dictionary or not config.has_all(["partition","regions","generator"]) or not config.generator is Dictionary:
		return "生成方案格式或数量无效"
	if not Types.whole(config.regions,1,240) or not panel.maps.regional.counts.any(func(n):return n==config.regions):
		return "地块数量无效"
	var issue = P.compile(config.partition).get("error","")
	if not issue and config.generator: issue = Gen.problem(config.generator)
	if not issue and WorldTiles.scoped(panel): issue = WorldTiles.conflict(panel.world_tiles,config.generator)
	return issue


func _evaluate(config):
	var key = key_field.text.strip_edges()
	if not key: return {"error":"请填写世界种子"}
	var spec = [key,config.regions,config.partition]
	if Gen.can_preselect(config.generator): spec.append(config.generator)
	if base==null or base_spec!=spec:
		var candidate = Map.new()
		Map.PartitionMap.prepare(candidate,key,int(config.regions),config.partition,config.generator)
		if candidate.shape_error: return {"error":candidate.shape_error}
		base = candidate
		base_spec = spec.duplicate(true)
	var map = base
	if config.generator:
		var layout = Gen.generate(base,config.generator)
		if layout.has("error"): return layout
		map = base.with_distribution(layout)
		if map.shape_error: return {"error":map.shape_error}
	return {"map":map}


func _preview():
	timer.stop()
	if not visible: return false
	var config = draft()
	if current==config and base!=null and preview.world and preview.world.key==key_field.text.strip_edges():
		_stats()
		status.text = "仅预览草稿。更换地图会清除指定位置和单区修改，原地块作品保留。"
		return true
	var issue = _check(config)
	var result = {} if issue else _evaluate(config)
	if not issue: issue = result.get("error","")
	if issue:
		current = {}
		status.text = issue
		program.results({})
		stats.text = "试算失败，请调整规则"
		preview.modulate.a = 0.32
		preview.mouse_filter = MOUSE_FILTER_IGNORE
		return false
	current = config
	preview.modulate.a = 1
	preview.mouse_filter = MOUSE_FILTER_STOP
	preview.install(result.map,style.selected==1)
	_stats()
	status.text = "仅预览草稿。更换地图会清除指定位置和单区修改，原地块作品保留。"
	return true


func _stats():
	var map = preview.world
	program.results(map.partition_space.trace)
	var counts = {}
	for id in map.frozen.biomes.sites.values(): counts[id] = counts.get(id,0)+1
	for id in swatches:
		swatches[id].color = preview.colors.get(id,UI.LINE)
		rows[id][0].text = templates[id].name+("  ·  %d" % counts[id] if counts.has(id) else "")
	stats.text = "%d 块　·　%d 对相邻　·　%d 种地块" % [map.index.size(),map.partition_space.edges,map.frozen.biomes.types.size()]
	details.text = "金色为选中地块，青色为邻居　·　手动调整 %d 对" % overrides.size()
	clear_button.disabled = overrides.is_empty()


func _toggle_pair(a,b):
	if not timer.is_stopped() or not current: return
	var key = P.pair_key(a,b)
	var graph = preview.world.partition_space
	var enable = b not in graph.near[a]
	if graph.rule_edges.has(mini(a,b)*256+maxi(a,b))==enable: overrides.erase(key)
	else: overrides[key] = enable
	current.partition.overrides = overrides.duplicate()
	P.apply_overrides(graph,overrides)
	base = null
	_stats()
	status.text = "已%s %03d 和 %03d 的逻辑相邻关系。" % ["建立" if b in graph.near[a] else "断开",a,b]


func _clear():
	overrides.clear()
	_preview()


func _save():
	var label = name_field.text.strip_edges()
	if label in ["本次配置",EMPTY] or label in P.PRESETS:
		status.text = "请使用不同于预设的名称"
		return
	if not _preview(): return
	var issue = Library.store_local(panel.collection,"partition",label,current)
	if issue:
		status.text = issue
		return
	_refresh()
	for i in preset.item_count:
		if preset.get_item_text(i)==label: preset.select(i)
	status.text = "已另存「"+label+"」，种子沿用地图设置。"


func _apply():
	if not _preview(): return
	if WorldTiles.scoped(panel):
		var issue = WorldTiles.collect(panel.world_tiles,current.generator)
		if issue:
			status.text = issue
			return
		panel.refresh_tile_count()
	var config = current
	var key = key_field.text.strip_edges()
	hide()
	if not panel.map_pending and P.Steps.upgrade(panel.relief.get("partition"))==config.partition and panel.current_spec()[0]==key and panel.region_count.value==config.regions and panel.tile_editor.recipe==config.generator: return
	panel._clear_local_edits()
	panel.relief = {"partition":config.partition.duplicate(true)}
	panel.tile_editor.load_plan({"generator":config.generator})
	panel.updating = true
	panel.region_count.value = config.regions
	panel.updating = false
	panel.key_field.text = key
	panel.generate_map()
