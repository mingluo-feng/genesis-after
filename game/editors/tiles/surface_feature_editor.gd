extends VBoxContainer
## 编辑地块自身的公式和装配的演化特性。所有结构性操作先校验候选副本。
const Features = preload("res://simulation/tiles/surface_features.gd")
const UI = preload("res://game/ui/observer_style.gd")
var studio
var items = []
var selected = 0
var picker = OptionButton.new()
var tabs
var list
var hint
var advanced = ConfirmationDialog.new()
var json = CodeEdit.new()
var issue = Label.new()
var files = FileDialog.new()
const Library = preload("res://game/world/workshop_library.gd")
var save_dialog = ConfirmationDialog.new()
var save_name = LineEdit.new()
var save_info = Label.new()
var saving = false
var creating = false
var local_mode = false
var new_field
var package = ConfirmationDialog.new()
var package_title = LineEdit.new()
var package_fields = ItemList.new()
var package_hint = Label.new()


func build(editor):
	studio = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",10)
	var bar = studio.host._box(self,false,false,10)
	_label(bar,"地块特性",22,UI.WHITE)
	studio._picker(bar,picker,164)
	_refresh_library()
	UI.action(bar,"＋ 装配",_add,96)
	bar.add_spacer(false)
	UI.action(bar,"新建",_ask_save.bind(true),64,17)
	UI.action(bar,"另存预设",_ask_save,100,17)
	UI.action(bar,"导入预设",_file.bind(false),104,17)
	UI.action(bar,"导出预设",_file.bind(true),104,17)
	tabs = studio.host._box(self,false,false,8)
	UI.rule(self)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(scroll)
	UI.scroll(scroll.get_v_scroll_bar())
	list = studio.host._box(scroll,true,true,10)
	list.size_flags_vertical = SIZE_SHRINK_BEGIN
	hint = _label(self,"",16,UI.MINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(save_dialog)
	UI.dialog(save_dialog,18)
	save_dialog.title = "另存到我的地块特性"
	save_dialog.ok_button_text = "另存"
	save_dialog.cancel_button_text = "取消"
	save_dialog.dialog_hide_on_ok = false
	var form = VBoxContainer.new()
	save_dialog.add_child(form)
	form.custom_minimum_size.x = 490
	form.add_child(save_name)
	save_name.max_length = 12
	save_name.placeholder_text = "预设名称"
	form.add_child(save_info)
	save_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_dialog.confirmed.connect(_save_preset)
	add_child(files)
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 地块特性预设"])
	files.file_selected.connect(_path)
	add_child(advanced)
	UI.dialog(advanced,18)
	advanced.title = "编辑预设 · 可增删属性、规律和孕育请求"
	advanced.ok_button_text = "检查并应用"
	advanced.cancel_button_text = "取消"
	advanced.dialog_hide_on_ok = false
	var body = VBoxContainer.new()
	advanced.add_child(body)
	body.add_child(json)
	json.size_flags_vertical = SIZE_EXPAND_FILL
	json.gutters_draw_line_numbers = true
	body.add_child(issue)
	issue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	advanced.confirmed.connect(_apply)
	_package_dialog()



func _label(parent,value,px=16,color=UI.DIM):
	return studio.menu._text(parent,value,px,color)


func _clear(box):
	for node in box.get_children():
		box.remove_child(node)
		node.queue_free()


func load_items(rows):
	items = rows.duplicate(true)
	_show(0)


func _show(index):
	selected = index
	_clear(tabs)
	_clear(list)
	hint.text = "启停只控制本组规律和孕育。前移、后移调整纹样顺序。"
	if not items:
		_label(list,"选择特性并点「装配」，或在「属性与规律」打包地块已有内容。",18,UI.WHITE)
		_label(list,"孕育需要在本世界的「实体」中添加对应基底，再填入它的编号。")
		_label(list,"雨苔　随当地湿度生长或退去。")
		_label(list,"湿林、草原、裸地初值　任选一组装配，配合「林草演替」试算。")
		return
	var choice = studio._picker(tabs,OptionButton.new(),192)
	for item in items:
		var origin = "自身" if item.format==Features.LOCAL else ("特性" if item.get("enabled",true) else "停用")
		choice.add_item(origin+" · "+item.name)
	choice.select(index)
	choice.item_selected.connect(_show)
	var f = items[index]
	var own = f.format==Features.LOCAL
	var enabled = CheckBox.new()
	tabs.add_child(enabled)
	enabled.text = "启用"
	enabled.button_pressed = f.get("enabled",true)
	enabled.visible = not own
	UI.check(enabled)
	enabled.toggled.connect(_toggle)
	tabs.add_spacer(false)
	UI.action(tabs,"前移",_move.bind(-1),56,16).disabled = index==0
	UI.action(tabs,"后移",_move.bind(1),56,16).disabled = index==items.size()-1
	UI.action(tabs,"高级编辑",_advanced,94,16)
	UI.action(tabs,"打包" if own else "拆解",_convert,66,16).disabled = not enabled.button_pressed
	UI.action(tabs,"删除" if own else "卸载",_remove,62,16)
	var row = studio.host._box(list,false,false,8)
	_label(row,"地块自身" if own else "地块特性",16,UI.MINT)
	_label(row,f.name+"　·　"+f.id,16)
	row.add_spacer(false)
	new_field = LineEdit.new()
	new_field.placeholder_text = "属性名"
	new_field.custom_minimum_size.x = 126
	new_field.max_length = 10
	row.add_child(new_field)
	UI.action(row,"＋ 存量",_new_field.bind(false),78,16)
	UI.action(row,"＋ 派生",_new_field.bind(true),78,16)
	UI.action(row,"＋ 规律",_new_rule,78,16)
	var external = f.get("requires",[])
	var available = studio._keys()
	var readonly = []
	for other in items:
		if other.id==f.id: continue
		readonly.append_array(other.derived.keys())
		available.append_array(other.attributes.keys()+other.derived.keys())
	var writable = f.attributes.keys()+external.filter(func(k):return k not in readonly)
	if available or external:
		row = studio.host._box(list,false,false,10)
		_label(row,"外部属性",16,UI.MINT)
		var options = available.filter(func(k):return k not in external and k!="")
		if options:
			var pick = studio._choice(row,options,options.front(),136)
			UI.action(row,"引用",func(): _dependency(pick.text),68,16)
		if external:
			var used = studio._choice(row,external,external.front(),136)
			UI.action(row,"解除引用",func(): _dependency(used.text),90,16)
			_label(row,"已引用　"+"、".join(external),15).tooltip_text = "可在公式中填写 A.属性名"

	row = studio.host._box(list,false,false,10)
	_label(row,"初始存量",18,UI.WHITE)
	if not f.attributes: _label(row,"无")
	for key in f.attributes:
		_label(row,key)
		var spin = studio._number(row,f.attributes[key])
		spin.value_changed.connect(_number_changed.bind(f.attributes,key))
		if row.get_child_count()>=6 and key!=f.attributes.keys().back(): row = studio.host._box(list,false,false,10)
	for key in f.derived:
		row = studio.host._box(list,false,false,10)
		_label(row,"派生　"+key,16,UI.MINT)
		_expression(row,f.derived,key)
	for r in f.get("annual",[]):
		row = studio.host._box(list,false,false,8)
		var run = CheckBox.new()
		run.text = "年度规律"
		run.button_pressed = r.enabled
		row.add_child(run)
		UI.check(run)
		run.toggled.connect(_write.bind(r,"enabled"))
		_label(row,"每")
		studio._number(row,r.every,1,999).value_changed.connect(_number_changed.bind(r,"every"))
		_label(row,"年")
		if r.when: _label(row,r.when+r.sign+str(int(r.threshold))+" 时")
		_choice(row,f.attributes.keys(),r,"target",120)
		_choice(row,["增加","减少"],r,"op",88)
		studio._number(row,r.amount,1).value_changed.connect(_number_changed.bind(r,"amount"))
	for rule in f.rules:
		UI.rule(list)
		row = studio.host._box(list,false,false,8)
		var rule_toggle = CheckBox.new()
		row.add_child(rule_toggle)
		rule_toggle.text = "启用"
		rule_toggle.button_pressed = rule.enabled
		UI.check(rule_toggle)
		rule_toggle.toggled.connect(_write.bind(rule,"enabled"))
		_expression(row,rule,"name")
		row.get_child(-1).placeholder_text = "规律名称"
		_label(row,"每")
		studio._number(row,rule.every,1,999).value_changed.connect(_number_changed.bind(rule,"every"))
		_choice(row,["日","月","年"],rule,"unit",72)
		_label(row,"阶段")
		studio._number(row,rule.get("phase",1),1,99).value_changed.connect(_number_changed.bind(rule,"phase"))
		var op = studio._choice(row,["增减","消耗","转化"],rule.get("op","增减"),88)
		op.item_selected.connect(_operation.bind(f.rules.find(rule),writable))
		_choice(row,writable,rule,"target",128)
		UI.action(row,"移除",_drop_rule.bind(rule),62,16)
		if rule.get("op")=="转化":
			row = studio.host._box(list,false,false,10)
			_label(row,"消耗来源")
			_choice(row,writable,rule,"source",155)
			_label(row,"转化倍率")
			studio._number(row,rule.get("ratio",1),1,10000).value_changed.connect(_number_changed.bind(rule,"ratio"))
		row = studio.host._box(list,false,false,10)
		_label(row,"条件 > 0")
		_expression(row,rule,"when")
		_label(row,"数量")
		_expression(row,rule,"amount")
	UI.rule(list)
	row = studio.host._box(list,false,false,10)
	UI.action(row,"移除孕育" if f.has("spawn") else "＋ 孕育实体",_spawn,114,16).disabled = not f.attributes
	UI.action(row,"移除纹样" if f.has("layer") else "＋ 推荐纹样",_pattern,114,16)
	_label(row,"A 读存量和派生量，B 读环境。增减可填负数，消耗和转化填正数。",15)
	if f.has("spawn"):
		row = studio.host._box(list,false,false,10)
		_label(row,"年末孕育",17,UI.WHITE)
		var entities = studio.menu.settings.wonder_pack.get("definitions",{}) if studio.world_mode else {}
		if entities:
			var ids = entities.keys()
			if f.spawn.entity not in ids: ids.push_front(f.spawn.entity)
			var picker = studio._picker(row,OptionButton.new(),170)
			for id in ids:
				picker.add_item(entities.get(id,{}).get("name",id if id else "请选择实体"))
				picker.get_popup().set_item_tooltip(picker.item_count-1,id)
			picker.select(ids.find(f.spawn.entity))
			picker.item_selected.connect(func(i): _write(ids[i],f.spawn,"entity"))
		else:
			_expression(row,f.spawn,"entity")
			row.get_child(-1).placeholder_text = "实体基底编号"
		_label(row,"每次消耗")
		studio._number(row,f.spawn.cost,1).value_changed.connect(_number_changed.bind(f.spawn,"cost"))
		_choice(row,f.attributes.keys(),f.spawn,"field",140)
		row = studio.host._box(list,false,false,10)
		_label(row,"孕育条件 > 0")
		_expression(row,f.spawn,"when")
	if not f.has("layer"): return
	row = studio.host._box(list,false,false,8)
	_label(row,"叠绘",18,UI.WHITE)
	_choice(row,Features.PATTERNS,f.layer,"pattern",105)
	var tint = ColorPickerButton.new()
	tint.edit_alpha = false
	tint.color = Color(f.layer.color)
	tint.custom_minimum_size = Vector2(55,38)
	row.add_child(tint)
	tint.color_changed.connect(func(c): _write(c.to_html(false),f.layer,"color"))
	_label(row,"覆盖")
	_expression(row,f.layer,"density")
	_label(row,"发光")
	_expression(row,f.layer,"glow")
	_label(list,"覆盖和发光取 0～1。点「纹理与绘图」查看叠加效果。",15)


func _number_changed(value,record,key):
	_write(int(value),record,key)


func _write(value,record,key):
	if items[selected].format==Features.FORMAT:
		items[selected].format = Features.TRAIT
		items[selected].kind = "tile"
	record[key] = value
	studio._changed()
	hint.text = "点「试算十年」核对初值、公式和绘制。"


func _expression(row,record,key):
	var input = LineEdit.new()
	input.text = record[key]
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	input.custom_minimum_size = Vector2(100,38)
	row.add_child(input)
	input.text_changed.connect(_write.bind(record,key))


func _choice(row,options,record,key,width):
	var box = studio._choice(row,options,record[key],width)
	box.item_selected.connect(func(i): _write(options[i],record,key))


func _refresh_library():
	picker.clear()
	for f in preload("res://game/world/material_samples.gd").features():
		picker.add_item(f.name)
		picker.set_item_metadata(picker.item_count-1,f)
	var library = Library.list_entries("surface_feature")
	for title in library:
		var f = library[title]
		if Features.portable(f).error: continue
		picker.add_item("我的 · "+title)
		picker.set_item_metadata(picker.item_count-1,f)


func _ask_save(create=false,own=false):
	local_mode = own
	creating = create
	if not creating and items and items[selected].format==Features.LOCAL:
		hint.text = "这是地块自身的内容，请先打包。"
		return
	if not items and not creating:
		hint.text = "请先装配一项特性。"
		return
	save_dialog.title = "新建地块特性" if creating else "另存到我的地块特性"
	save_dialog.ok_button_text = "新建" if creating else "另存"
	save_name.text = "" if creating else items[selected].name
	save_info.text = "输入特性名，例如「流沙」。自动建立覆盖存量、增长规律和纹理。" if creating else "保存当前特性的副本，沿用特性编号。已装配的地块不会随预设改变。"
	if own:
		save_dialog.title = "新建地块自身规律"
		save_info.text = "名称也是首个存量的名称。可继续添加派生量、周期规律和孕育条件。"
	save_dialog.popup_centered()
	save_name.grab_focus()
	save_name.select_all()


func _save_preset():
	if creating:
		var title = save_name.text.strip_edges()
		if not Features._valid_id(title) or title.length()>8:
			save_info.text = "名称限 1～8 个汉字、字母、数字或下划线，首字不能是数字。"
			return
		var key = title+"覆盖"
		var f = {"format":Features.FORMAT,"id":"f_"+title.sha256_text().left(20),"name":title,
			"attributes":{key:10},"derived":{},
			"rules":[{"name":"增长","enabled":true,"every":1,"unit":"年","when":"100-A."+key,"target":key,"amount":"min(5,100-A."+key+")"}],
			"layer":{"pattern":"砂纹","color":"d7ae70","density":"A."+key+"/100","glow":"0"}}
		if local_mode:
			f = Features.local(title)
			f.attributes[title] = 0
		if _insert(f,local_mode):
			save_dialog.hide()
			studio._page(self)
		else: save_info.text = hint.text
		return
	var data = Features.upgraded(items[selected])
	data.name = save_name.text.strip_edges()
	var error = Features.portable(data).error
	if not error: error = Library.save("surface_feature",data.name,data)
	if error:
		save_info.text = error
		return
	save_dialog.hide()
	_refresh_library()
	for i in picker.item_count:
		if picker.get_item_text(i)=="我的 · "+data.name: picker.select(i)
	hint.text = "已另存「"+data.name+"」，可在其他地块装配。"


func _add():
	_insert(picker.get_selected_metadata())


func _insert(f,own=false):
	if not own:
		var issue_text = Features.portable(f).error
		if issue_text:
			hint.text = issue_text
			return false
		f = Features.upgraded(f)
	var test = Features.prepare(items+[f],studio._keys())
	if test.error:
		hint.text = test.error
		return false
	items.append(f.duplicate(true))
	_show(items.size()-1)
	studio._changed()
	return true


func _remove():
	var copy = items.duplicate(true)
	copy.remove_at(selected)
	_commit(copy,maxi(0,selected-1))


func _move(delta):
	var index = selected+delta
	var f = items.pop_at(selected)
	items.insert(index,f)
	_show(index)
	studio._changed()


func _advanced():
	json.text = JSON.stringify(Features.upgraded(items[selected]),"  ",false)
	issue.text = "requires 填外部属性名数组，可用 A.属性、B.面积、B.湿度、T.日、T.年。phase 指定阶段。"
	advanced.popup_centered_ratio(.78)


func _apply():
	var parser = JSON.new()
	if parser.parse(json.text)!=OK:
		issue.text = "第 %d 行 · %s" % [parser.get_error_line(),parser.get_error_message()]
		return
	var copy = items.duplicate(true)
	copy[selected] = parser.data
	var check = Features.prepare(copy,studio._keys())
	if check.error:
		issue.text = check.error
		return
	items = copy
	advanced.hide()
	_show(selected)
	studio._changed()


func _file(exporting):
	saving = exporting
	if saving:
		if not items:
			hint.text = "请先装配要导出的要素。"
			return
		var test = Features.portable(items[selected])
		if test.error:
			hint.text = test.error
			return
		files.current_file = items[selected].name.validate_filename()+".json"
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	files.title = "导出当前特性" if saving else "装配地块特性"
	files.popup_centered_ratio(.78)


func _path(path):
	if path.get_extension().to_lower()!="json":
		hint.text = "请选择 JSON 文件。"
		return
	var stream = FileAccess.open(path,FileAccess.WRITE if saving else FileAccess.READ)
	if not stream:
		hint.text = "文件无法打开。"
		return
	if saving:
		stream.store_string(JSON.stringify(Features.upgraded(items[selected]),"  ",false))
		stream.flush()
		hint.text = "已导出 "+items[selected].name if stream.get_error()==OK else "写入失败。"
	elif stream.get_length()>65536:
		hint.text = "预设不能超过 64 KiB。"
	else:
		var parser = JSON.new()
		if parser.parse(stream.get_as_text())!=OK: hint.text = "JSON 格式无效，原稿已保留。"
		else: _insert(parser.data)
	stream.close()


func _commit(copy,index):
	var check = Features.prepare(copy,studio._keys())
	if check.error:
		hint.text = check.error
		return false
	items = copy
	_show(index)
	studio._changed()
	return true


func _replace(f):
	var copy = items.duplicate(true)
	copy[selected] = f
	return _commit(copy,selected)


func _toggle(on):
	var f = Features.upgraded(items[selected])
	f.enabled = on
	_replace(f)


func _convert():
	var f = items[selected]
	if not f.get("enabled",true):
		hint.text = "请先启用特性再拆解。"
		return
	var copy = Features.switch_kind(f)
	if _replace(copy):
		hint.text = "已拆解为地块自身规律，保留外部接收编号。" if copy.format==Features.LOCAL else "已打包，可另存到素材库。"


func _new_field(derived):
	var f = Features.upgraded(items[selected])
	var key = new_field.text.strip_edges()
	if not Features._valid_id(key) or key in f.attributes or key in f.derived:
		hint.text = "请填写未使用的属性名。"
		return
	if derived: f.derived[key] = "0"
	else: f.attributes[key] = 0
	_replace(f)


func _dependency(key):
	var f = Features.upgraded(items[selected])
	var needs = f.get_or_add("requires",[])
	if key in needs: needs.erase(key)
	else: needs.append(key)
	_replace(f)


func _operation(index,which,fields):
	var f = Features.upgraded(items[selected])
	var r = f.rules[which]
	r.op = ["增减","消耗","转化"][index]
	r.erase("source")
	r.erase("ratio")
	if r.op=="转化":
		var sources = fields.filter(func(k):return k!=r.target)
		if not sources:
			_show(selected)
			hint.text = "转化需要两个存量，请先添加或引用另一个存量。"
			return
		r.source = sources.front()
		r.ratio = 1
	if not _replace(f):
		var problem = hint.text
		_show(selected)
		hint.text = problem


func _new_rule():
	var f = Features.upgraded(items[selected])
	var fields = f.attributes.keys()
	for k in f.get("requires",[]):
		if not items.any(func(item):return k in item.derived): fields.append(k)
	if not fields:
		hint.text = "请先添加存量或声明引用的存量。"
		return
	var number = 1
	while f.rules.any(func(r):return r.name=="规律"+str(number)): number+=1
	f.rules.append({"name":"规律"+str(number),"unit":"年","every":1,"enabled":true,
		"target":fields.front(),"when":"1","amount":"1"})
	_replace(f)


func _drop_rule(rule):
	var f = Features.upgraded(items[selected])
	f.rules.erase(rule)
	_replace(f)


func _spawn():
	var f = Features.upgraded(items[selected])
	if f.has("spawn"): f.erase("spawn")
	elif f.attributes: f.spawn = {"entity":"","field":f.attributes.keys().front(),"cost":1,"when":"1"}
	_replace(f)


func _pattern():
	var f = Features.upgraded(items[selected])
	if f.has("layer"): f.erase("layer")
	else: f.layer = {"pattern":"苔斑","color":"6bac60","density":"0.5","glow":"0"}
	_replace(f)


func _package_dialog():
	add_child(package)
	UI.dialog(package,18)
	package.title = "打包已有属性与年度规律"
	package.ok_button_text = "打包为特性"
	package.cancel_button_text = "取消"
	package.dialog_hide_on_ok = false
	var box = VBoxContainer.new()
	package.add_child(box)
	box.add_theme_constant_override("separation",12)
	box.custom_minimum_size.x = 550
	box.add_child(package_title)
	package_title.max_length = 12
	package_title.placeholder_text = "特性名称"
	_label(box,"选择属性，自动带上直接关联的年度规律。按 Ctrl 可多选。")
	box.add_child(package_fields)
	package_fields.select_mode = ItemList.SELECT_MULTI
	package_fields.custom_minimum_size.y = 214
	UI.index_list(package_fields)
	box.add_child(package_hint)
	package_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	package.confirmed.connect(_package)


func ask_package():
	package_fields.clear()
	for k in studio._keys(): package_fields.add_item(k)
	package_title.clear()
	package_hint.text = "同一条规律引用的属性需要一起选择。"
	package.popup_centered()


func _package():
	var label = package_title.text.strip_edges()
	var indices = package_fields.get_selected_items()
	if not label or indices.is_empty():
		package_hint.text = "请填写名称并选择属性。"
		return
	var d = studio.draft()
	var f = Features.local(label)
	f.format = Features.TRAIT
	f.id = "t_"+label.sha256_text().left(20)
	f.annual = []
	if d.attributes.size()!=studio.fields.size():
		package_hint.text = "请先处理重名属性。"
		return
	for i in indices:
		var k = studio._keys()[i]
		if studio.naming.uses(k) or studio.impacts.uses(i) or studio.drawing.uses(i):
			package_hint.text = k+" 仍被命名、世界作用或绘图引用，请先解除引用。"
			return
		f.attributes[k] = d.attributes[k]
		d.attributes.erase(k)
	for r in d.rules.duplicate():
		if r.target not in f.attributes and r.when not in f.attributes: continue
		f.annual.append(r)
		d.rules.erase(r)
	var issue_text = Features.prepare(items+[f],d.attributes.keys()).error
	if issue_text:
		package_hint.text = issue_text
		return
	studio.replace_basic(d.attributes,d.rules)
	items.append(f)
	_show(items.size()-1)
	package.hide()
	studio._page(self)
	studio._changed()
