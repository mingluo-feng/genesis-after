extends "res://game/editors/editor_base.gd"
## 同类宿主之间交换独立特性。整个窗口只编辑副本，宿主检查通过才交回。
const T = preload("res://simulation/evolution/template_traits.gd")
const Species = preload("res://simulation/species/species_profile.gd")
var dialog = Window.new()
var file = FileDialog.new()
var tags = ItemList.new()
var available = ItemList.new()
var title = LineEdit.new()
var slot = LineEdit.new()
var hint
var detail
var toggle
var controls = []
var kind
var draft
var plan
var selected
var check
var apply


func mount(parent):
	dialog.visible = false
	dialog.transient = true
	dialog.exclusive = true
	dialog.close_requested.connect(dialog.hide)
	dialog.window_input.connect(func(event):
		if event.is_action_pressed("ui_cancel") and not file.visible: dialog.hide())
	dialog.add_child(self)
	parent.add_child(dialog)


func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for key in ["embedded_border","embedded_unfocused_border"]:
		var border = dialog.get_theme_stylebox(key,"Window").duplicate()
		if border is StyleBoxFlat:
			border.border_color = Color("204453")
			border.bg_color = Color("204453")
			dialog.add_theme_stylebox_override(key,border)
	var bg = PanelContainer.new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel",UI.surface(Color("061e29"),22,0,Color.TRANSPARENT))
	var page = _box(bg,false,14)
	var top = _box(page,true,14)
	_label(top,"特性组合",26,UI.WHITE)
	_action(top,"导入特性",_dialog.bind(false))
	controls.append(_action(top,"导出所选",_dialog.bind(true)))
	var body = _box(page,true,16)
	body.size_flags_vertical = FILL
	var left = _column(body,1)
	_label(left,"已装配",20,UI.MINT)
	_list(left,tags)
	tags.item_selected.connect(func(i): _select(tags.get_item_metadata(i)))
	detail = RichTextLabel.new()
	UI.reading(detail,16)
	detail.custom_minimum_size.y = 115
	left.add_child(detail)
	var exclusion = _box(left,true)
	slot.placeholder_text = "互斥组（可留空）"
	slot.tooltip_text = "同一互斥组只能装配一项，停用后仍占用。"
	slot.max_length = 80
	_field(exclusion,slot)
	controls.append(_action(exclusion,"设置互斥组",_set_slot))
	var row = _box(left,true,10)
	toggle = _action(row,"停用",_toggle)
	controls.append(toggle)
	controls.append(_action(row,"拆解",_remove.bind(false)))
	controls.append(_action(row,"卸载",_remove.bind(true)))
	var right = _column(body,1.2)
	_label(right,"未打包的属性与规律",20,UI.MINT)
	_label(right,"点选多项，可打包为新特性或并入左侧所选特性。")
	_list(right,available)
	available.select_mode = ItemList.SELECT_TOGGLE
	controls.append(_action(right,"并入所选特性",_package.bind(true)))
	var edit = _box(right,true)
	title.placeholder_text = "新特性名称"
	title.max_length = 24
	_field(edit,title)
	_action(edit,"打包",_package.bind(false))
	_label(page,"停用会保留属性和数值。拆解会保留全部内容。卸载会移除特性提供的属性与规律。",16)
	var foot = _box(page,true,12)
	hint = _label(foot,"",16,UI.MINT)
	_action(foot,"取消",dialog.hide)
	_action(foot,"应用到草稿",_apply,"forward")
	add_child(file)
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.filters = PackedStringArray(["*.json ; 演化特性"])
	file.file_selected.connect(_transfer)


func edit(host_type,data,validate,accept,pick=""):
	kind = host_type
	check = validate
	apply = accept
	draft = data.duplicate(true)
	dialog.title = T.KINDS[kind]+" · 特性组合"
	title.clear()
	show()
	_refresh(pick)
	_note("只填名称即可创建标记特性。")
	dialog.popup_centered_clamped(Vector2i(1040,660),.95)


func _note(msg,bad=false):
	hint.text = msg
	hint.tooltip_text = msg
	hint.add_theme_color_override("font_color",Color("ffb19b") if bad else UI.MINT)


func _label_for(k):
	var r = draft["规律"][k]
	if kind!="species": return k
	if r.has("技能"):
		var item = Species.library.get(r["技能"],r.get("自定",{}))
		return "技能 · "+item.get("name",k)
	return Species.Habitat.Responses.describe(r["响应"],draft["属性"])


func _field_name(k):
	return draft["属性"][k].get("name",k)


func _refresh(pick):
	plan = T.compose(kind,draft,true)
	tags.clear()
	available.clear()
	for id in draft["特性"]:
		tags.add_item(id+("　· 已停用" if not draft["特性"][id] else ""))
		tags.set_item_metadata(tags.item_count-1,id)
	for k in draft["属性"]:
		if plan.owners[k] or draft["属性"][k].get("类型")=="核心": continue
		available.add_item("属性　"+_field_name(k))
		available.set_item_metadata(available.item_count-1,["属性",k])
	for k in draft["规律"]:
		if draft["规律"][k].get("特性",""): continue
		available.add_item(("规律　" if kind!="species" else "")+_label_for(k))
		available.set_item_metadata(available.item_count-1,["规律",k])
	_select(pick if plan.items.has(pick) else (tags.get_item_metadata(0) if tags.item_count else ""))


func _select(id):
	selected = id
	for button in controls: button.disabled = not id
	detail.clear()
	slot.editable = not id.is_empty()
	slot.text = draft.get("互斥",{}).get(id,"")
	if not id:
		detail.add_text("暂无特性。可从右侧打包，或从文件导入。")
		return
	tags.select(plan.items.keys().find(id))
	tags.ensure_current_is_visible.call_deferred()
	var f = plan.items[id]
	toggle.text = "停用" if f.enabled else "启用"
	var lines = []
	if f.attributes: lines.append("属性　"+"、".join(f.attributes.keys().map(_field_name)))
	if f.requires: lines.append("引用　"+"、".join(f.requires.map(_field_name)))
	for k in f.rules: lines.append(("" if kind=="species" else "规律　")+_label_for(k))
	detail.add_text("\n".join(lines) if lines else "纯标记，无关联属性或规律。")


func _accept(result,pick,msg):
	if not result.ok:
		_note(result.error,true)
		return false
	var issue = check.call(result.data)
	if issue:
		_note(issue,true)
		return false
	draft = result.data
	_refresh(pick)
	_note(msg)
	return true


func _package(merge):
	var id = selected if merge else title.text.strip_edges()
	var fields = []
	var rules = []
	for i in available.get_selected_items():
		var ref = available.get_item_metadata(i)
		if ref[0]=="属性": fields.append(ref[1])
		else: rules.append(ref[1])
	if merge and not fields and not rules:
		_note("请先点选要并入的属性或规律。",true)
		return
	if _accept(T.package(draft,id,fields,rules,merge),id,"已更新「"+id+"」。") and not merge: title.clear()


func _set_slot():
	var copy = draft.duplicate(true)
	var name = slot.text.strip_edges()
	if name: copy.get_or_add("互斥",{})[selected] = name
	else: copy.get("互斥",{}).erase(selected)
	if not _accept(T._result(copy),selected,"互斥组已更新。"):
		slot.text = draft.get("互斥",{}).get(selected,"")


func _toggle():
	var copy = draft.duplicate(true)
	copy["特性"][selected] = not copy["特性"][selected]
	_accept({"ok":true,"data":copy},selected,"特性开关已更新。")


func _remove(unload):
	_accept(T.remove(draft,selected,unload),"","已卸载。" if unload else "已拆解，内容保留在宿主上。")


func _apply():
	apply.call(draft.duplicate(true))
	dialog.hide()


func _dialog(save):
	file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	file.title = "导出特性" if save else "导入特性"
	file.current_file = "trait.json" if save else ""
	file.popup_centered_clamped(Vector2i(850,560),.92)


func _transfer(path):
	var save = file.file_mode==FileDialog.FILE_MODE_SAVE_FILE
	var payload = JSON.stringify(plan.items[selected],"",false,true).to_utf8_buffer() if save else PackedByteArray()
	if payload.size()>524288:
		_note("特性文件不能超过 512 KiB。",true)
		return
	var stream = FileAccess.open(path,FileAccess.WRITE if save else FileAccess.READ)
	if not stream:
		_note("无法打开文件。",true)
		return
	if save:
		var ok = stream.store_buffer(payload)
		stream.flush()
		ok = ok and stream.get_error()==OK
		stream.close()
		_note("已导出所选特性。" if ok else "写入失败。",not ok)
		return
	if stream.get_length()>524288:
		_note("特性文件不能超过 512 KiB。",true)
		return
	var json = JSON.new()
	if json.parse(stream.get_as_text())!=OK:
		_note("第 %d 行格式有误，已保留原稿。" % json.get_error_line(),true)
		return
	var item = json.data
	var result = T.attach(kind,draft,item)
	_accept(result,item.id if result.ok else "","已装配独立副本。")
