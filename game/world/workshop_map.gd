extends VBoxContainer
## 地图保存可复用的分布规则和本图的局部初值。旧地图可继续读入主地形覆盖。
const P = preload("res://simulation/tiles/laws/presets.gd")
const Native = preload("res://simulation/tiles/laws/landscape.gd")
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const Generator = preload("res://map/tile_generator.gd")
var recipe = {}
var toolbar
var generator = preload("res://game/editors/tiles/tile_generation_editor.gd").new()
var reroll
var distribution
var generate_button
var partition_button
const PREFIX = "图_"
var panel
var region = ""
var edits = {}
var fields = {}
var place
var field = LineEdit.new()
var amount = SpinBox.new()
var values
var readings
var form
var borders = CheckBox.new()
var search = LineEdit.new()
var results = ItemList.new()
var dropdown
var matches_label
var locate
var clear_selection


func build(settings):
	panel = settings
	add_theme_constant_override("separation",6)
	var row = panel.host._box(self)
	place = panel.host._label(row,"点选地图上的地块",18,"text",true)
	locate = panel.UI.action(row,"",_locate,32,16,"pin")
	locate.tooltip_text = "放大并定位到所选地块"
	clear_selection = panel.UI.action(row,"",_clear_selection,32,16,"close")
	clear_selection.tooltip_text = "取消选择"

	readings = panel.host._label(self,"",15,"text_dim")
	readings.clip_text = true
	form = panel.host._box(self)
	form.add_child(field)
	field.placeholder_text = "属性，如魔力"
	field.max_length = 10
	field.text_changed.connect(func(key):
		if region: amount.value = all_fields().get(key.strip_edges(),{}).get(region,0))
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	form.add_child(amount)
	amount.max_value = 1000000
	amount.update_on_text_changed = true
	amount.custom_minimum_size.x = 94
	panel.menu.plain_button(form,"写入",_assign,16,panel.menu.MINT)
	panel.menu.plain_button(form,"移除",_remove,16)
	values = panel.host._label(self,"",15,"text_dim")
	values.clip_text = true
	choose("")
	var ui = panel.UI
	toolbar = ui.sheet(panel,8,ui.GLASS)
	toolbar.position = Vector2(426,25)
	var bar = panel.host._box(toolbar,false,false,6)
	_build_search(bar)
	bar.add_child(borders)
	borders.text = "区界"
	borders.button_pressed = true
	borders.tooltip_text = "显示所有地块的边界"
	borders.toggled.connect(func(on): panel.preview.chart.show_districts = on and toolbar.visible)
	ui.check(borders)
	ui.action(bar,"地块配置",panel.open_generation,92,17)
	partition_button = ui.action(bar,"分区公式",panel.partition_editor.open,92,17)
	generate_button = ui.action(bar,"地块分布",generator.open,92,17)
	generate_button.tooltip_text = "选择地块与生成规则"
	ui.button(generate_button,true)
	reroll = ui.action(bar,"重新分布",_reroll,92,17)
	reroll.tooltip_text = "只更换分布种子，保留陆地轮廓与地区边界。"
	ui.action(bar,"＋ 新建地块",panel.menu.edit_tile.bind("new"),112,17)
	distribution = panel.menu._text(bar,"自然生成",16,ui.DIM)
	distribution.custom_minimum_size.x = 142
	toolbar.hide()
	panel.add_child(generator)
	generator.build(panel)


func set_active(active):
	toolbar.visible = active
	panel.preview.chart.show_districts = active and borders.button_pressed
	panel.preview.chart.hovered_district = 0
	_close_search()
	if active: _describe(panel.active_counts if recipe==panel.active_recipe else {})
	else: choose("")


func _build_search(bar):
	bar.add_child(search)
	search.placeholder_text = "查找地名或地块类型"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(202,40)
	search.add_theme_font_size_override("font_size",17)
	search.add_theme_stylebox_override("normal",panel.UI.surface(Color("103541"),8,8))
	search.focus_entered.connect(_find_tiles)
	search.text_changed.connect(_find_tiles)
	search.text_submitted.connect(func(_s):
		if results.item_count: _select_result(0))
	dropdown = panel.UI.sheet(panel,12,panel.UI.GLASS)
	dropdown.position = toolbar.position+Vector2(0,62)
	var column = panel.host._box(dropdown,true)
	matches_label = panel.menu._text(column,"",16,panel.UI.MINT)
	column.add_child(results)
	results.custom_minimum_size = Vector2(322,274)
	results.add_theme_font_size_override("font_size",17)
	results.add_theme_constant_override("v_separation",10)
	panel.UI.index_list(results)
	results.item_selected.connect(_select_result)
	dropdown.hide()
	set_process_input(false)


func _find_tiles(_query=""):
	if not search.editable: return
	results.clear()
	var map = panel.sample
	var ready = map and panel.preview.chart.world == map and not panel.generating.is_started() and panel.sample_spec == panel.current_spec()
	if ready:
		var query = search.text.strip_edges()
		for t in map.index:
			var label = map.place_name(t)+"　·　"+Types.label(map,t)
			if query and (label+" "+t+" "+Types.terrain(map,t)+" "+map.land[t]).findn(query)<0: continue
			var i = results.add_item(label)
			results.set_item_metadata(i,t)
			results.set_item_tooltip(i,label+"　"+t)
	results.visible = results.item_count>0
	matches_label.text = "找到 %d 块　·　点击定位，回车选第一块" % results.item_count if results.visible else "没有匹配的地块"
	if not ready: matches_label.text = "请等待地图生成完成"
	dropdown.reset_size()
	dropdown.show()
	set_process_input(true)


func _input(event):
	if event is InputEventMouseButton and event.pressed:
		if not search.get_global_rect().has_point(event.position) and not dropdown.get_global_rect().has_point(event.position):
			_close_search()


func _close_search():
	dropdown.hide()
	search.release_focus()
	set_process_input(false)


func _select_result(i):
	var t = results.get_item_metadata(i)
	_close_search()
	panel._capital_chosen(t)
	if region==t: _locate()


func _locate():
	var chart = panel.preview.chart
	if not region or not chart.world or not chart.world.index.has(region): return
	if chart.zoom<2.4: chart.zoom_at(chart.size*.5,2.4/chart.zoom)
	panel.preview.center(region)
	panel._describe("")


func _clear_selection():
	choose("")
	panel._update_identity()


func _describe(actual={}):
	var grouped = recipe.has("groups")
	partition_button.visible = not grouped
	generate_button.visible = not grouped
	reroll.visible = not grouped
	if grouped:
		distribution.text = "%d 组 · %d 块" % [recipe.groups.rows.filter(func(g):return g.enabled).size(),recipe.groups.total]
		distribution.tooltip_text = "世界面积 %s %s" % [recipe.groups.area,recipe.groups.unit]
		return
	reroll.disabled = not recipe
	distribution.text = "%d 种 · 种子 %d" % [recipe.choices.size(),int(recipe.seed)] if recipe else "默认分布"
	var lines = []
	if recipe:
		var counts = actual if actual else Generator.quotas(recipe.choices,Generator.targets(panel.base_sample,recipe.get("scope","陆地")).size() if panel.base_sample else 0)
		for id in recipe.choices: lines.append("%s %d 区" % [Generator.title(recipe,id),counts[id]])
	distribution.mouse_filter = MOUSE_FILTER_STOP
	distribution.tooltip_text = "\n".join(lines)


func generate(config):
	_close_search()
	recipe = config
	edits.clear()
	choose("")
	_describe()
	panel.generate_map()


func _reroll():
	var config = recipe.duplicate(true)
	config.seed = (int(config.seed)+1)%1000000
	generate(config)


func all_fields():
	var biomes = panel.sample.frozen.get("biomes",{}) if panel.sample else {}
	return Types.initial_fields(biomes,fields)


func load_plan(plan):
	_close_search()
	search.clear()
	recipe = plan.get("generator",{}).duplicate(true)
	edits = plan.get("terrain_edits",{}).duplicate(true)
	fields = plan.get("attributes",{}).duplicate(true)
	choose("")
	_describe()


func choose(t):
	region = t
	form.visible = not t.is_empty()
	locate.visible = form.visible
	clear_selection.visible = form.visible
	values.visible = form.visible
	readings.visible = form.visible
	place.text = panel.sample.place_name(t)+" · "+Types.label(panel.sample,t) if t else "单击选地块　·　滚轮缩放　·　拖动平移"
	place.add_theme_color_override("font_color",Color("ffcf68") if t else panel.UI.TEXT)
	place.tooltip_text = ""
	if not t: return
	var map = panel.sample
	if map.cells.has(t):
		var cell = map.cells[t]
		var info = [Types.terrain(map,t)+"　%d 格　%d 个邻区" % [cell.area,cell.near.size()]]
		if map.independent(): info.append(Types.Profile.describe(map.parameters(t)))
		elif Types.Bases.foundation(map,t): info.append(Types.Bases.describe(Types.Bases.foundation(map,t)))
		for key in cell.environment: info.append("%s　%.1f" % [key,cell.environment[key]])
		var site = panel.preview.frame.get("surface",{}).get(t,{})
		if site.has("basin"):
			var b = site.basin
			info.append("洼地底高 %d 毫米　初始水深 %.1f 毫米" % [b.bottom,b.depth])
			info.append("容量 %d 毫米·格　溢流深度 %d 毫米" % [b.capacity,b.sill])
		if site.has("trees"):
			var surface = panel.preview.frame.surface
			for key in ["canopy","grass_cover"]:
				var role = "树量" if key=="canopy" else "草量"
				var name = panel.law_pack.get("outputs",{}).get(role,"")
				var source = ""
				for f in panel.law_pack.get("fields",[]):
					if f.name==name: source = f.get("seed","")
				var origin = "地区覆盖" if fields.get(source,{}).has(t) else "模板或法则初值"
				var seed = map.near[t].any(func(other):return surface.get(other,{}).get(key,0)>0)
				if not surface[t][key]: origin = "邻地有种源" if seed else "等待种源"
				var rate = "图_树耗水率" if key=="canopy" else "图_草耗水率"
				var obj = panel.preview.frame.get("tile_laws",{}).get("state",{}).get(t,{})
				if obj.get(rate,1)==0: origin = "耗水率为零，过程停用"
				info.append("%s %.1f%%　%s" % [source if source else role,surface[t][key]*.1,origin])
		place.tooltip_text = "\n".join(info)
		var env = cell.environment
		readings.text = "%s　温度 %.0f　水面 %.0f%%　水深 %.1f" % [Types.terrain(map,t),env["温度"],env["水面"],env["水深"]]
		readings.mouse_filter = MOUSE_FILTER_STOP
		readings.tooltip_text = place.tooltip_text
		place.mouse_filter = MOUSE_FILTER_STOP
		place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if cell.has("world_area"):
			var measure = "%s　%.3f %s" % [cell.group_name,cell.world_area,cell.area_unit]
			place.text = map.place_name(t)+" · "+measure
			place.tooltip_text = measure+"\n"+place.tooltip_text
			if cell.has("zone_name"): place.tooltip_text = cell.zone_name+"\n"+place.tooltip_text
		else: place.text+="　%d 格" % cell.area
	var labels = []
	var merged = all_fields()
	for key in merged:
		if merged[key].has(t): labels.append("%s %d" % [key,merged[key][t]])
	values.text = "法则可用 A.图_属性名 读取" if not labels else "　".join(labels)
	values.tooltip_text = values.text+"\n在地块法则中用 A.图_属性名 读取，例如 A.图_魔力。"
	amount.value = all_fields().get(field.text.strip_edges(),{}).get(t,0)


func _assign():
	var key = field.text.strip_edges()
	if not region or not RegEx.create_from_string("^"+Formula.IDENT+"$").search(key):
		values.text = "属性名可用汉字、字母、下划线和非首位数字"
		return
	if fields.size()>=16 and not fields.has(key):
		values.text = "一张地图可添加 16 项属性"
		return
	fields.get_or_add(key,{})[region] = int(amount.value)
	panel._refresh()
	choose(region)


func _remove():
	var key = field.text.strip_edges()
	if not fields.has(key): return
	fields[key].erase(region)
	if not fields[key]: fields.erase(key)
	panel._refresh()
	choose(region)


# 地图属性只初始化与该地区一一对应的地块。规则包保存公式和字段定义，不携带上张图的读数。
static func bind_fields(source,map,attributes):
	var pack = expand(source,map)
	if not attributes and not map.frozen.has("biomes"): return pack
	pack = pack.duplicate(true) if pack else Native.build(map)
	Types.bind_initial(pack,attributes)
	for field in pack.fields:
		if not field.has("seed") or not attributes.has(field.seed): continue
		var values = attributes[field.seed]
		for o in pack.objects:
			if o.kind not in ["地块","水域"] or not o.get("scope","").begins_with("@"): continue
			var t = o.scope.substr(1)
			if not map.index.has(t) or not values.has(t): continue
			o.values[field.name] = P.seed_value(field,values[t],map.regions[map.index[t]].area)
	return pack


static func expand(source,map):
	if not source.get("native_layout",false): return source
	var pack = source.duplicate(true)
	pack.erase("native_layout")
	var legacy = not pack.has("substrate")
	pack.erase("substrate")
	var generated = Native.build(map,pack.get("outputs",{}).has("树量"),pack.get("outputs",{}).has("洼地底高"),pack.fields)
	for key in ["objects","links","space"]: pack[key] = generated[key]
	# 旧版可换图法则靠对象类别限定土壤作用。只在展开旧包时还原它的选择范围。
	if legacy and map.cells:
		for obj in pack.objects:
			if obj.kind=="地块" and map.land[obj.name]=="水域": obj.kind = "水域"
	return pack


static func unbind_fields(source,map,attributes,previous={}):
	var pack = source.duplicate(true)
	if not pack: return pack
	var plants = pack.get("outputs",{}).has("树量")
	var generated = Native.build(map,plants,pack.get("outputs",{}).has("洼地底高"),pack.fields) if pack.space else {}
	# 地区覆盖值只用于本图。若编辑后仍与地图注入的初值一致，换图时重新生成。
	var defaults = {}
	if generated:
		for obj in generated.objects:
			if obj.kind=="地块": defaults[obj.name]=obj.values
	for obj in pack.objects:
		if obj.kind not in ["地块","水域"]: continue
		for key in attributes:
			if attributes[key].has(obj.get("scope","").substr(1)):
				obj.values.erase(PREFIX+key)
				var initial = defaults.get(obj.name,{})
				if initial.has(PREFIX+key): obj.values[PREFIX+key] = initial[PREFIX+key]
				var t = obj.scope.substr(1)
				if not map.index.has(t): continue
				for field in pack.fields:
					if field.get("seed")!=key: continue
					var value = P.seed_value(field,attributes[key][t],map.regions[map.index[t]].area)
					if obj.values.get(field.name)!=value: continue
					if initial.has(field.name): obj.values[field.name] = initial[field.name]
					elif previous.has("objects"):
						obj.values.erase(field.name)
						for prior in previous.objects:
							if prior.name==obj.name and prior.values.has(field.name):
								obj.values[field.name] = prior.values[field.name]
	# 只清理本次由地图注入、且没有被法则使用的默认字段。否则换图后仍会把这种资源视为零存量。
	if attributes:
		var body = pack.duplicate()
		body.erase("fields")
		var references = JSON.stringify(body)
		for key in attributes:
			var name = PREFIX+key
			if name in references or previous.get("fields",[]).any(func(f): return f.name==name): continue
			pack.fields.erase(P.field(name))
	# 未改过地理对象的全图法则可以换地图。手工改过对象或关系的包仍由原有边界校验保护。
	if generated:
		if pack.objects==generated.objects and pack.links==generated.links and pack.space==generated.space:
			for key in ["objects","links","space"]: pack.erase(key)
			pack.native_layout = true
			if map.cells: pack.substrate = map.frozen.substrate
	return pack


func inactive_count(pack):
	var missing = 0
	var sites = {}
	for obj in pack.get("objects",[]):
		if obj.kind in ["地块","水域"] and obj.get("scope","").begins_with("@"):
			sites[obj.scope.substr(1)] = true
	for key in fields:
		for t in fields[key]:
			if not sites.has(t): missing+=1
	return missing
