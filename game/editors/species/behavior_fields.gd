extends ScrollContainer
## 共用的地区行为特性面板。隐藏的能力不写入种族，不自动补上孕育或接触。
const Rules = preload("res://simulation/entities/behavior.gd")
const UI = preload("res://game/ui/observer_style.gd")
var fields = {}
var groups = {}
var switches = {}
var column = VBoxContainer.new()
var immune = {}
var immune_grid = GridContainer.new()
var extra_immune = []
var profile_ids = {}
var paired = {}
var library = OptionButton.new()
var entity_warning = preload("res://game/editors/countries/entity_warning.gd").new()
var current_index = 0
var entity_base = {}
var feedback = []
var baseline = {}


func _label(parent,title):
	var label = Label.new()
	label.text = title
	label.add_theme_color_override("font_color",UI.DIM)
	parent.add_child(label)
	return label


func _row(parent):
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	parent.add_child(row)
	return row


func _group(key,title):
	UI.rule(column)
	var toggle = CheckBox.new()
	toggle.text = title
	toggle.add_theme_color_override("font_color",UI.MINT)
	toggle.add_theme_font_size_override("font_size",19)
	toggle.toggled.connect(_sync)
	switches[key] = toggle
	column.add_child(toggle)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation",9)
	column.add_child(box)
	groups[key] = box
	return box


func _text(parent,key,title,limit=24):
	var row = _row(parent)
	_label(row,title).custom_minimum_size.x = 88
	var entry = LineEdit.new()
	entry.max_length = limit
	entry.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(entry)
	fields[key] = entry


func _num(parent,key,title,lo=0,hi=1000000):
	_label(parent,title)
	var entry = SpinBox.new()
	entry.min_value = lo
	entry.max_value = hi
	entry.update_on_text_changed = true
	entry.get_line_edit().expand_to_text_length = false
	entry.custom_minimum_size.x = 80 if hi <= 100 else 104
	entry.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(entry)
	fields[key] = entry


func _check(parent,key,title):
	var box = CheckBox.new()
	box.text = title
	parent.add_child(box)
	fields[key] = box


func build():
	add_child(entity_warning)
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	add_child(column)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",12)
	var special = _row(column)
	var special_title = _label(special,"特殊国家技能")
	special_title.add_theme_color_override("font_color",UI.MINT)
	special_title.add_theme_font_size_override("font_size",19)
	_check(special,"landless",Rules.library[Rules.LANDLESS].name)
	fields.landless.add_theme_font_size_override("font_size",19)
	_label(special,"只设起点，不建都、不占地")
	fields.landless.tooltip_text = Rules.library[Rules.LANDLESS].hint
	var style = _row(column)
	_label(style,"国家文风")
	for id in Rules.STYLES:
		_check(style,id,Rules.library[id].name)
		fields[id].tooltip_text = Rules.library[id].hint
	var deposit = _group("deposit","地区遗留物")
	_text(deposit,"deposit","名称")
	var amounts = _row(deposit)
	_num(amounts,"area","每份面积",1)
	_check(amounts,"population","每份计为 1 人口")
	_check(deposit,"crystal","独立遗留物使用黑晶笔触")
	_text(deposit,"feature","地表编号")
	fields.feature.placeholder_text = "留空使用独立遗留物"
	_text(deposit,"stock_field","存量属性",10)
	_text(deposit,"coverage","覆盖千分比",10)
	for k in Rules.TRANSPORT:
		_text(deposit,k,Rules.TRANSPORT[k],10)
		fields[k].placeholder_text = "地块属性 · 留空不绑定"
	UI.rule(column)
	var choice = _row(column)
	var heading = _label(choice,"国家特性　·　实体")
	heading.add_theme_color_override("font_color",UI.MINT)
	heading.add_theme_font_size_override("font_size",19)
	choice.add_child(library)
	library.size_flags_horizontal = SIZE_EXPAND_FILL
	library.add_item("不添加")
	for id in Rules.library:
		var item = Rules.library[id]
		if item.get("effect") == "entity":
			library.add_item(item.name)
			library.set_item_metadata(library.item_count-1,id)
	library.add_item("自定义活动")
	library.item_selected.connect(_preset)
	var body = VBoxContainer.new()
	column.add_child(body)
	groups.body = body
	_text(body,"body","名称")
	var movement = _row(body)
	_num(movement,"initial","初始强度",0,100)
	_num(movement,"days","持续天数",1)
	_check(movement,"wind","随风移动")
	var targets = _row(body)
	_num(targets,"visit","每日留下")
	_label(targets,"沿途摧毁")
	_check(targets,"settlement","聚落")
	_check(targets,"facility","设施")
	var growth = _group("birth","按密度孕育活动")
	var energy = _row(growth)
	_num(energy,"threshold","门槛 %",1,100)
	_num(energy,"cost","消耗",1)
	_num(energy,"daily","满密度日积累",1)
	_check(growth,"initial_threshold","首份遗留物覆盖面积达到孕育门槛")
	var contact = _group("contact","接触后转化居民")
	_text(contact,"contact","名称")
	var reach = _row(contact)
	_num(reach,"delay","延迟天数",1)
	_num(reach,"conversion","每人留下")
	_check(reach,"near","波及邻区")
	_check(contact,"affects_bodiless","也能转化无实体种族（如颜文字）")
	fields.affects_bodiless.tooltip_text = "默认只影响有身体的居民。勾选后，免疫名单仍然生效。"
	var exemptions = _row(contact)
	_label(exemptions,"免疫")
	var grid = immune_grid
	grid.columns = 3
	exemptions.add_child(grid)
	var species = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/species/species.json")).species
	for id in species:
		var box = CheckBox.new()
		grid.add_child(box)
		box.text = species[id].name
		immune[id] = box
		profile_ids[id] = Rules.Species.key(Rules.Species.builtin(id,box.text))
	_text(_group("archive","收纳转化者的记录"),"archive","名称")
	_label(column,"收纳保留来源和人数。在实体基底中配置内界生长、粮食与聚落规律。")
	read({})


func _preset(index):
	library.select(current_index)
	if index == current_index: return
	if index == 0:
		_use_preset(index)
		return
	var skill = Rules.library.get(library.get_item_metadata(index),{})
	entity_warning.ask(skill,_use_preset.bind(index))


func _use_preset(index):
	current_index = index
	library.select(index)
	if index and library.get_item_metadata(index): _load_entity(Rules.library[library.get_item_metadata(index)])
	_sync()


func _load_entity(skill):
	var b = skill.get("entity",{})
	fields.body.text = skill.get("name","")
	fields.visit.value = b.get("per_visit",0)
	fields.initial.value = b.get("initial",0)
	fields.days.value = b.get("days",1)
	fields.wind.button_pressed = b.get("motion") == "wind"
	for key in ["settlement","facility"]: fields[key].button_pressed = key in b.get("destroy",[])


func _on(key):
	if key == "body": return current_index != 0
	return switches[key].button_pressed and not switches[key].disabled


func _sync(_value=false):
	switches.birth.disabled = not (_on("body") and _on("deposit"))
	switches.contact.disabled = not _on("deposit")
	switches.archive.disabled = not _on("contact")
	for key in groups: groups[key].visible = _on(key)
	var editable = current_index == library.item_count-1
	fields.body.editable = editable
	for key in ["visit","initial","days"]: fields[key].editable = editable
	for key in ["settlement","facility","wind"]: fields[key].disabled = not editable


# 同一内置族的旧编号和完整资料编号共用一项。自建族按本世界定义单独选择。
func set_residents(profiles):
	for id in immune.keys():
		if profile_ids.has(id): continue
		immune_grid.remove_child(immune[id])
		immune[id].queue_free()
		immune.erase(id)
	for id in profiles:
		if immune.has(id) or id in profile_ids.values(): continue
		var box = CheckBox.new()
		box.text = profiles[id].name
		box.tooltip_text = id
		immune_grid.add_child(box)
		immune[id] = box


func read(pack):
	var traits = pack.get("country",{}).get("traits",[])
	fields.landless.set_pressed_no_signal(Rules.LANDLESS in traits)
	for id in Rules.STYLES: fields[id].set_pressed_no_signal(id in traits)
	for key in switches: switches[key].set_pressed_no_signal(pack.has(key))
	for key in ["deposit","contact"]: fields[key].text = pack.get(key,{}).get("name","")
	fields.archive.text = pack.get("archive","")
	var d = pack.get("deposit",{})
	fields.crystal.button_pressed = d.get("brush")=="crystal"
	var link = d.get("surface",{})
	fields.feature.text = link.get("feature","")
	fields.stock_field.text = link.get("field","")
	fields.coverage.text = link.get("coverage","")
	for k in Rules.TRANSPORT:
		fields[k].text = Rules.channel(link,k) if link else ""
	var skill = Rules.entity_trait(pack)
	library.select(library.item_count-1 if skill else 0)
	for i in range(1,library.item_count-1):
		if library.get_item_metadata(i) == skill.get("id"): library.select(i)
	current_index = library.selected
	_load_entity(skill)
	entity_base = pack.get("entity_base",{}).duplicate(true)
	feedback = pack.get("feedback",[]).duplicate(true)
	baseline = Rules.Base.standard(pack,skill.get("entity",{}))
	var g = pack.get("birth",{})
	var c = pack.get("contact",{})
	fields.area.value = d.get("area",1)
	fields.population.button_pressed = d.get("population",false)
	fields.initial_threshold.button_pressed = d.get("initial_threshold",false)
	fields.threshold.value = g.get("min_percent",30)
	fields.cost.value = g.get("cost",1000)
	fields.daily.value = g.get("daily_at_full",100)
	fields.delay.value = c.get("delay",3)
	fields.conversion.value = c.get("per_death",1)
	fields.near.button_pressed = bool(c.get("reach",0))
	fields.affects_bodiless.button_pressed = c.get("affects_bodiless",false)
	var ids = c.get("immune",[])
	paired = profile_ids.duplicate()
	for id in immune:
		immune[id].button_pressed = id in ids or paired.get(id,"") in ids
	extra_immune = ids.filter(func(id): return not immune.has(id) and id not in paired.values())
	_sync()
	scroll_vertical = 0


func draft():
	var pack = {"traits":[]}
	if _on("deposit"):
		pack.deposit = {"name":fields.deposit.text.strip_edges(),"area":int(fields.area.value)}
		if fields.feature.text.strip_edges():
			pack.deposit.surface = {"feature":fields.feature.text.strip_edges(),"field":fields.stock_field.text.strip_edges(),
				"coverage":fields.coverage.text.strip_edges()}
			for k in Rules.TRANSPORT:
				var name_text = fields[k].text.strip_edges()
				if name_text: pack.deposit.surface[k] = name_text
		if fields.crystal.button_pressed: pack.deposit.brush = "crystal"
		if fields.population.button_pressed: pack.deposit.population = true
		if _on("birth") and fields.initial_threshold.button_pressed: pack.deposit.initial_threshold = true
	if _on("body"):
		if library.get_item_metadata(library.selected):
			pack.traits.append(library.get_item_metadata(library.selected))
		else:
			var spec = {"name":fields.body.text.strip_edges(),"entity":{"initial":int(fields.initial.value),
				"days":int(fields.days.value),"motion":"wind" if fields.wind.button_pressed else "still",
				"per_visit":int(fields.visit.value),"destroy":["settlement","facility"].filter(func(id): return fields[id].button_pressed)}}
			pack.traits.append(Rules.activity(spec))
	if _on("birth"):
		pack.birth = {"min_percent":int(fields.threshold.value),"cost":int(fields.cost.value),"daily_at_full":int(fields.daily.value)}
	if _on("contact"):
		var ids = immune.keys().filter(func(id): return immune[id].button_pressed)
		for key in paired:
			if key in ids: ids.append(paired[key])
		pack.contact = {"name":fields.contact.text.strip_edges(),"reach":int(fields.near.button_pressed),
			"delay":int(fields.delay.value),"per_death":int(fields.conversion.value),"immune":ids+extra_immune}
		if fields.affects_bodiless.button_pressed: pack.contact.affects_bodiless = true
	if _on("archive"): pack.archive = fields.archive.text.strip_edges()
	if fields.landless.button_pressed: pack.traits.append(Rules.LANDLESS)
	for id in Rules.STYLES:
		if fields[id].button_pressed: pack.traits.append(id)
	if _on("body") or _on("deposit"):
		if feedback: pack.feedback = feedback.duplicate(true)
		var body = Rules.entity_trait({"country":pack}).get("entity",{})
		pack.entity_base = Rules.Base.standard(pack,body) if not entity_base or entity_base==baseline else entity_base.duplicate(true)
	return pack if pack.traits or pack.has("deposit") else {}
