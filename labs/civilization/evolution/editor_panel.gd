extends PanelContainer
## 固定首年对照。三条经济路径和两条迁移路径同时通过，才替换上次有效稿。
const Lab = preload("res://simulation/evolution/district.gd")
const PackIO = preload("res://simulation/evolution/pack_io.gd")
const UI = preload("res://game/ui/observer_style.gd")
const EXAMPLE = "res://labs/civilization/evolution/example.json"
const SAMPLE = "res://labs/civilization/case.json"
const GOLD = Color("efca89")
const LABELS = {"yield_percent":"产出率","need_percent":"本族需粮","deny_entry":"拒绝迁入",
	"work_percent":"劳动效率","food_capacity":"产粮上限"}
const PLACES = ["a","b","c"]
const MODES = ["全部关闭","当前草稿","A 地易主"]
const EXPAND = Control.SIZE_EXPAND_FILL
var state
var draft
var views = []
var admissions = []
var chosen = []
var place = "a"
var dirty = false
var editing = false
var groups
var picker
var hosts
var group_label
var port_label
var condition
var amount
var hints
var summary
var sources
var targets
var verdict
var status
var apply_button
var files = FileDialog.new()
var ask = ConfirmationDialog.new()
var raw_dialog = AcceptDialog.new()
var source = CodeEdit.new()
var source_error


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",UI.surface(Color("041a24"),20,0,Color.TRANSPARENT))
	state = JSON.parse_string(FileAccess.get_file_as_string(SAMPLE))
	var main = _box(self,false,12)
	var bar = _box(main,true,14)
	_label(bar,"共同演化",18,UI.MINT)
	_label(bar,"特性试验台",27,UI.WHITE).size_flags_horizontal = EXPAND
	_action(bar,"恢复示例",func(): _replace(_example),"restore")
	_action(bar,"JSON 原稿",_raw,"pencil")
	_action(bar,"导入",func(): _replace(_dialog.bind(false)),"book")
	_action(bar,"导出规则包",_dialog.bind(true),"upload")
	var body = _box(main,true,16)
	body.size_flags_vertical = EXPAND
	_controls(body)
	_results(body)
	status = _label(main,"",16)
	_clip(status)
	_dialogs()
	_example()


func _box(parent,horizontal=false,gap=8):
	var box = HBoxContainer.new() if horizontal else VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box


func _label(parent,text,px=16,color=UI.DIM):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label


func _clip(label):
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = label.text


func _action(parent,title,callback,icon=""):
	var button = UI.action(parent,title,callback,0,16,icon)
	button.focus_mode = Control.FOCUS_ALL
	return button


func _clear(parent):
	for node in parent.get_children():
		parent.remove_child(node)
		node.queue_free()


func _controls(body):
	var panel = UI.sheet(body,18)
	panel.custom_minimum_size.x = 366
	var col = _box(panel,false,10)
	_label(col,"规则群",20,UI.WHITE)
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size.y = 84
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.scroll(scroll.get_v_scroll_bar())
	col.add_child(scroll)
	groups = GridContainer.new()
	groups.columns = 2
	groups.size_flags_horizontal = EXPAND
	scroll.add_child(groups)
	UI.rule(col)
	var title = _box(col,true)
	_label(title,"特性与规律",20,UI.WHITE)
	group_label = _label(title,"",15,UI.MINT)
	group_label.size_flags_horizontal = EXPAND
	group_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	picker = OptionButton.new()
	picker.fit_to_longest_item = false
	picker.custom_minimum_size.y = 38
	picker.item_selected.connect(_pick)
	col.add_child(picker)
	_label(col,"挂载对象",16)
	hosts = GridContainer.new()
	col.add_child(hosts)
	port_label = _label(col,"")
	condition = _field(col,"条件公式  ·  大于零时生效")
	amount = _field(col,"作用量公式")
	hints = _label(col,"",15)
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var filler = Control.new()
	filler.size_flags_vertical = EXPAND
	col.add_child(filler)
	var actions = _box(col,true)
	_action(actions,"撤销编辑",func(): _fields(); _status("当前规律已还原"))
	apply_button = _action(actions,"应用并试算",_apply,"play")
	apply_button.size_flags_horizontal = EXPAND
	apply_button.add_theme_stylebox_override("normal",UI.surface(Color("125253"),8,8,Color("298175")))


func _field(parent,title):
	_label(parent,title,15)
	var entry = LineEdit.new()
	entry.custom_minimum_size.y = 36
	entry.add_theme_color_override("font_color",UI.WHITE)
	entry.add_theme_stylebox_override("normal",UI.surface(Color("061d29"),7,7,UI.LINE))
	entry.text_changed.connect(func(_value): _pending())
	entry.text_submitted.connect(func(_value): _apply())
	parent.add_child(entry)
	return entry


func _results(body):
	var panel = UI.sheet(body,18)
	panel.size_flags_horizontal = EXPAND
	var col = _box(panel,false,10)
	var head = _box(col,true,16)
	_label(head,"首年对照",21,UI.WHITE).size_flags_horizontal = EXPAND
	_label(head,"收成",16,UI.MINT)
	_label(head,"需粮",16,GOLD)
	_label(col,"三组从同一初值起算。易主组将 A 地从托码头交给利维坦联合众国。",15)
	summary = GridContainer.new()
	summary.columns = 4
	summary.add_theme_constant_override("h_separation",14)
	summary.add_theme_constant_override("v_separation",9)
	col.add_child(summary)
	UI.rule(col)
	var tabs = _box(col,true,6)
	_label(tabs,"修正来源",19,UI.WHITE).size_flags_horizontal = EXPAND
	targets = {}
	for id in PLACES:
		targets[id] = UI.action(tabs,id.to_upper()+" 地",_focus_place.bind(id),58,16)
	sources = RichTextLabel.new()
	sources.custom_minimum_size.y = 92
	sources.size_flags_vertical = EXPAND
	UI.reading(sources,16)
	col.add_child(sources)
	_label(col,"来源按当前组与易主组对比。各项修正合并后，按整地计算收成和需粮。",15)
	UI.rule(col)
	_label(col,"跨境迁入    ·    试验族甲从 B 地到 C 地",17,UI.WHITE)
	verdict = _box(col,true,14)


func _dialogs():
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 特性规则包"])
	files.file_selected.connect(_path)
	add_child(files)
	ask.title = "替换草稿"
	ask.dialog_text = "继续将替换尚未导出的编辑。确认继续？"
	add_child(ask)
	raw_dialog.title = "JSON 原稿  ·  应用时检查三地首年对照"
	UI.dialog(raw_dialog,14)
	raw_dialog.dialog_hide_on_ok = false
	raw_dialog.ok_button_text = "检查并应用"
	raw_dialog.add_cancel_button("取消")
	var box = _box(raw_dialog)
	source.size_flags_vertical = EXPAND
	source.gutters_draw_line_numbers = true
	source.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	source.text_changed.connect(func(): source_error.text = "")
	source.add_theme_color_override("background_color",Color("061d29"))
	box.add_child(source)
	source_error = _label(box,"",16,GOLD)
	source_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	raw_dialog.confirmed.connect(_accept_source)
	add_child(raw_dialog)


func _status(text,ok=true):
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color",UI.MINT if ok else GOLD)


func _replace(callback):
	if not dirty and not editing:
		callback.call()
		return
	for connection in ask.confirmed.get_connections():
		ask.confirmed.disconnect(connection.callable)
	ask.confirmed.connect(callback,CONNECT_ONE_SHOT)
	ask.popup_centered()


func _example():
	load_text(FileAccess.get_file_as_string(EXAMPLE),"已载入示例")


func _raw():
	if editing:
		_status("请先应用或撤销当前规律的编辑",false)
		return
	source.text = JSON.stringify(draft,"  ",false)
	source.clear_undo_history()
	source_error.text = ""
	raw_dialog.popup_centered_ratio(0.86)


func _accept_source():
	if load_text(source.text,"原稿已通过首年对照",true):
		raw_dialog.hide()
	else:
		source_error.text = status.text


func _dialog(save):
	if save and editing:
		_status("导出前请先应用或撤销当前规律的编辑",false)
		return
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	files.current_file = "特性试验.json" if save else ""
	files.title = "导出规则包" if save else "导入规则包"
	files.popup_centered_ratio(0.78)


func _path(path):
	if path.get_extension().to_lower() != "json":
		_status("请选择 JSON 文件",false)
		return
	if files.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		if editing or draft == null: return
		var data = JSON.stringify(draft,"  ",false)
		var parsed = PackIO.parse(data)
		if not parsed.ok:
			_status(parsed.error,false)
			return
		var output = FileAccess.open(path,FileAccess.WRITE)
		if not output:
			_status("无法写入所选位置",false)
			return
		output.store_string(data)
		output.flush()
		var ok = output.get_error() == OK
		output.close()
		if ok: dirty = false
		_status("已导出 · "+path if ok else "写入失败",ok)
	else:
		var parsed = PackIO.load_pack(path)
		if not parsed.ok:
			_status(parsed.error,false)
			return
		_try(parsed.pack,"已导入 · "+path,false)


func load_text(text,message,modified=false):
	var parsed = PackIO.parse(text)
	if not parsed.ok:
		_status(parsed.error,false)
		return false
	return _try(parsed.pack,message,modified)


func _try(candidate,message,modified=true):
	var plan = Lab.prepare(state,candidate)
	if not plan.ok:
		_status(plan.error,false)
		return false
	var off = candidate.duplicate(true)
	for group in off.groups: off.groups[group] = false
	var change = {"kind":"ownership","tile":"a","from":"tuomatou","to":"leviathan"}
	var changed = Lab.Population.run(state,{"changes":[change]})
	if not changed.ok:
		_status(changed.error,false)
		return false
	var next = [Lab.economy(state,Lab.prepare(state,off)),Lab.economy(state,plan),Lab.economy(changed.state,plan)]
	for result in next:
		if not result.ok:
			_status(result.error,false)
			return false
	var moves = []
	for n in [1,2]:
		var result = Lab.move(state,plan,{"from":"b","to":"c","species":"group_a","count":n})
		if not result.ok and not result.requests:
			_status(result.error,false)
			return false
		moves.append(result)
	draft = candidate
	views = next
	admissions = moves
	dirty = modified
	_rebuild()
	_status(message+"    ·    首年试算完成")
	return true

func _rebuild():
	_clear(groups)
	for group in draft.groups:
		var check = CheckBox.new()
		check.text = group
		check.tooltip_text = group
		check.clip_text = true
		check.custom_minimum_size = Vector2(145,34)
		check.size_flags_horizontal = EXPAND
		check.button_pressed = draft.groups[group]
		check.toggled.connect(_toggle.bind(group,check))
		groups.add_child(check)
	picker.clear()
	var selected = 0
	for tid in draft.traits:
		for rid in draft.traits[tid].rules:
			if chosen == [tid,rid]: selected = picker.item_count
			picker.add_item(tid+"    /    "+rid)
			picker.set_item_metadata(picker.item_count-1,[tid,rid])
	picker.select(selected if picker.item_count else -1)
	_pick(picker.selected)
	_render()


func _toggle(enabled,group,check):
	if editing:
		_status("切换规则群前请先应用或撤销当前规律",false)
		check.set_pressed_no_signal(not enabled)
		return
	var copy = draft.duplicate(true)
	copy.groups[group] = enabled
	if not _try(copy,("已启用" if enabled else "已关闭")+"「"+group+"」"):
		check.set_pressed_no_signal(not enabled)


func _pick(index):
	chosen = picker.get_item_metadata(index) if index >= 0 else []
	_fields()


func _fields():
	editing = false
	picker.disabled = not chosen
	condition.editable = not chosen.is_empty()
	amount.editable = not chosen.is_empty()
	apply_button.disabled = not chosen
	_clear(hosts)
	if not chosen:
		hints.text = ""
		condition.text = ""
		amount.text = ""
		port_label.text = "打开 JSON 原稿添加特性"
		group_label.text = ""
		return
	var item = draft.traits[chosen[0]]
	var rule = item.rules[chosen[1]]
	group_label.text = item.group + (" · 启用" if draft.groups[item.group] else " · 停用")
	_clip(group_label)
	condition.text = rule.get("when","1")
	amount.text = rule.amount
	var label = LABELS.get(rule.port,rule.port)
	var port = Lab.PORTS[rule.port]
	port_label.text = label + ("  ·  命中时填 1" if rule.port == "deny_entry" else "  ·  整数 %d 至 %d" % [port.low,port.high])
	hints.text = "公式可读    "+"  ".join(port.fields)
	if rule.port in ["work_percent","food_capacity"]:
		hints.text += "\n三地按固定收成试算，此项需在农地试验。"
	var hosts_by_kind = {"tile":state.tiles,"country":state.countries,"species":state.species}
	hosts.columns = 3 if item.kind in ["cohort","tile"] else 2
	if item.kind == "cohort":
		hosts_by_kind.cohort = {}
		for place_id in PLACES:
			for sid in state.species:
				hosts_by_kind.cohort[Lab.cohort_id(place_id,sid)] = true
	for id in hosts_by_kind[item.kind]:
		var check = CheckBox.new()
		check.text = _host(item.kind,id)
		check.set_meta("id",id)
		var bound = draft.bindings.filter(func(b): return b.trait_id == chosen[0] and b.id == id)
		check.button_pressed = not bound.is_empty()
		if bound.any(func(b): return b.has("start") or b.has("until")):
			check.disabled = true
			check.tooltip_text = "含期限的挂载请在 JSON 原稿中编辑"
		check.toggled.connect(func(_on): _pending())
		hosts.add_child(check)


func _host(kind,id):
	match kind:
		"country": return state.countries[id].name
		"species": return state.species[id].name
		"cohort": return id[0].to_upper()+" 地 · "+state.species[id.split("/")[1]].name.right(1)
	return id.to_upper()+" 地"


func _pending():
	editing = true
	picker.disabled = true
	_status("编辑尚未应用。右侧保留上一次试算。",false)


func _apply():
	if not chosen: return
	var copy = draft.duplicate(true)
	var item = copy.traits[chosen[0]]
	var rule = item.rules[chosen[1]]
	rule.amount = amount.text.strip_edges()
	rule.when = condition.text.strip_edges()
	for check in hosts.get_children():
		var id = check.get_meta("id")
		var existing = copy.bindings.filter(func(b): return b.trait_id == chosen[0] and b.id == id)
		if check.button_pressed and not existing:
			copy.bindings.append({"kind":item.kind,"id":id,"trait_id":chosen[0]})
		elif not check.button_pressed:
			for entry in existing: copy.bindings.erase(entry)
	_try(copy,"已应用「"+chosen[0]+"」")


func _render():
	_clear(summary)
	_label(summary,"地区",15)
	for i in MODES.size():
		var label = _label(summary,MODES[i],16,UI.MINT if i == 1 else UI.TEXT)
		label.size_flags_horizontal = EXPAND
	var peak = 1
	for id in PLACES:
		for v in views:
			peak = maxi(peak,maxi(v.tiles[id].harvest,v.tiles[id].need))
	for id in PLACES:
		var info = _box(summary,false,0)
		_label(info,id.to_upper()+" 地",18,UI.WHITE)
		var people = state.tiles[id].people
		_label(info,"甲 %d · 乙 %d" % [people.group_a,people.group_b],14)
		for v in views:
			var tile = v.tiles[id]
			var col = _box(summary,false,3)
			_bar(col,tile.harvest,peak,UI.MINT)
			_bar(col,tile.need,peak,GOLD)
	_focus_place(place)
	_clear(verdict)
	for i in admissions.size():
		var result = admissions[i]
		var label = "%d 人   %s" % [i+1,"准许" if result.ok else "拒绝"]
		if result.requests: label += "   ·   "+result.requests[0].trait_id
		var tag = _label(verdict,label,17,UI.MINT if result.ok else GOLD)
		tag.size_flags_horizontal = EXPAND
		_clip(tag)


func _bar(col,n,peak,color):
	var row = _box(col,true,6)
	_label(row,str(int(n)),16,color).custom_minimum_size.x = 35
	var meter = ProgressBar.new()
	meter.show_percentage = false
	meter.size_flags_horizontal = EXPAND
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter.custom_minimum_size.y = 7
	meter.max_value = peak
	meter.value = n
	meter.add_theme_stylebox_override("background",UI.surface(Color("173744"),0,3,Color.TRANSPARENT))
	meter.add_theme_stylebox_override("fill",UI.surface(color,0,3,Color.TRANSPARENT))
	row.add_child(meter)


func _focus_place(id):
	place = id
	for name_id in targets:
		UI.button(targets[name_id],name_id == id,true)
	sources.clear()
	var lines = []
	for i in [1,2]:
		var v = views[i]
		for request in v.requests:
			if request.target[0] != id: continue
			var common = views[3-i].requests.has(request)
			if common and i==2: continue
			var scope = "两组共有" if common else ("仅当前组" if i==1 else "仅易主组")
			var title = LABELS.get(request.port,request.port)
			lines.append("%s    %s · %s / %s    %s %+d 个百分点" % [scope,_host(request.host[0],request.host[1]),
				request.trait_id,request.rule,title,request.requested])
	sources.text = "\n".join(lines) if lines else "该地未收到特性修正。"
	sources.scroll_to_line(0)
