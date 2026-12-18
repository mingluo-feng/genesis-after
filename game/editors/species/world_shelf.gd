extends VBoxContainer
## 只列出本世界保存的种族。导入、复制、新建共用同一套编辑和删除操作。
const Catalog = preload("res://game/world/world_species.gd")
const Species = Catalog.Species
const UI = preload("res://game/ui/observer_style.gd")
const SHARE_HINT = "种族随世界保存。在「世界属性」中检查地块来源和已有引用。"
var editor
var menu
var list = ItemList.new()
var title
var subtitle
var detail
var notice
var new_button
var import_button
var edit_button
var controls
var selected = ""
var editing = ""
var source = ""
var choices = {}
var pending_pack = {}
var picker = FileDialog.new()
var edit_warning
var remove_dialog = ConfirmationDialog.new()
var remove_note
var replacement = OptionButton.new()
func build(parent):
	editor = parent
	menu = editor.menu
	var host = editor.host
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",20)
	var tools = host._box(self,false,false,36)
	import_button = menu.plain_button(tools,"导入种族",func(): _file(true),20)
	tools.add_spacer(false)
	new_button = menu.plain_button(tools,"＋ 新建种族",_new,22,menu.MINT)
	var body = host._box(self,false,true,32)
	body.add_child(list)
	list.custom_minimum_size.x = 380
	list.add_theme_font_size_override("font_size",21)
	list.add_theme_constant_override("v_separation",20)
	UI.index_list(list)
	list.item_selected.connect(_select)
	list.item_activated.connect(func(i):
		_select(i)
		_act())
	var page = host._box(UI.sheet(body,32),true,true,16)
	page.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	title = menu._text(page,"",32,menu.WHITE)
	subtitle = menu._text(page,"",17,menu.MINT)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.max_lines_visible = 2
	subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subtitle.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.rule(page)
	detail = RichTextLabel.new()
	page.add_child(detail)
	detail.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(detail,19)
	controls = host._box(page,false,false,29)
	edit_button = menu.plain_button(controls,"编辑",_act,21,menu.MINT)
	menu.plain_button(controls,"复制",_copy)
	menu.plain_button(controls,"导出文件",func(): _file(false))
	controls.add_spacer(false)
	menu.plain_button(controls,"删除",_ask_delete,19,"ffb8aa")
	notice = menu._text(self,"",18,menu.PAPER)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.y = 50
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.species ; 创世纪种族"])
	picker.file_selected.connect(_selected_file)
	add_child(remove_dialog)
	UI.dialog(remove_dialog,20)
	remove_dialog.title = "删除种族"
	remove_dialog.ok_button_text = "删除"
	remove_dialog.cancel_button_text = "取消"
	var deletion = host._box(remove_dialog,true,false,14)
	remove_note = menu._text(deletion,"",18,UI.WHITE)
	remove_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	remove_note.custom_minimum_size.x = 450
	remove_note.size.x = 450
	remove_note.max_lines_visible = 5
	remove_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	remove_note.mouse_filter = Control.MOUSE_FILTER_STOP
	deletion.add_child(replacement)
	UI.picker(replacement)
	replacement.item_selected.connect(func(i): remove_dialog.get_ok_button().disabled = i==0)
	remove_dialog.confirmed.connect(_delete)
	hide()


func open(id=""):
	pending_pack = {}
	editor._collect_species()
	editor.species_editor.hide()
	editor.species_editor.workshop_header.hide()
	var title_text = editor.world_draft.get("profile",{}).get("name","未命名世界")
	editor.heading.text = "种族 · "+title_text.left(12)
	editor.heading.tooltip_text = title_text
	editor.back.tooltip_text = "返回世界设定"
	choices = {}
	for key in editor.world_draft.get("world_species",{}):
		choices[key] = editor.world_draft.world_species[key].profile
	list.clear()
	for key in choices:
		var i = list.add_item(choices[key].name)
		list.set_item_metadata(i,key)
	show()
	_select(choices.keys().find(id) if id in choices else 0)


func _select(index):
	notice.text = "在「国家编辑器」中选择居民。"+editor.world_save_hint()+"\n"+SHARE_HINT
	controls.visible = not choices.is_empty()
	detail.clear()
	subtitle.tooltip_text = ""
	if not choices:
		selected = ""
		title.text = "这里还没有种族"
		subtitle.text = "新建种族，或导入种族文件。"
		return
	list.select(index)
	list.ensure_current_is_visible()
	selected = list.get_item_metadata(index)
	var profile = choices[selected]
	title.text = profile.name
	var row = editor.world_draft.world_species[selected]
	var names = Catalog.users(editor.world_draft,selected)
	subtitle.text = "版本 %d　·　%s" % [row.version,"尚未分配居民" if not names else "居民所在国　"+"、".join(names)]
	subtitle.tooltip_text = subtitle.text
	detail.add_text((profile.description if profile.description else "暂无种族设定")+"\n\n")
	var env = Species.effective(profile)
	var breath = Species.Habitat.BREATH[env.breath]
	detail.add_text("%s　·　%s\n\n" % [breath if env.breath=="none" else breath+"呼吸",Species.Habitat.band_text("heat",env.heat)])
	for id in profile.get("组合",{}).get("特性",{}):
		detail.add_text(id+("　·　已启用" if profile["组合"]["特性"][id] else "　·　已停用")+"\n")
	for key in Species.Composition.skills(profile):
		var item = Species.resolve(profile,key)
		detail.add_text(item.name+"　"+Species.describe(item)+"\n\n")


func _new():
	_draft(Species.blank(),"","")


func _draft(profile,id,origin):
	editing = id
	source = origin
	hide()
	editor.species_editor.workshop_header.show()
	var world_name = editor.world_draft.get("profile",{}).get("name","未命名世界")
	editor.heading.text = "种族 · "+world_name.left(7)+("…" if world_name.length()>7 else "")
	editor.back.tooltip_text = "返回种族列表"
	editor.species_editor.open(profile.duplicate(true),editor.species_profiles)
	editor.species_editor.confirm_button.text = "应用到世界"
	editor.species_editor.explanation.text = "修改会更新本世界中使用该种族的国家，已有存档保持原样。" if id else SHARE_HINT


func _act():
	if not selected: return
	_draft(choices[selected],selected,"")


func _insert(profile,origin):
	if not pending_pack: return Catalog.put(editor.world_draft,"",profile,origin)
	var draft = editor.world_draft.duplicate(true)
	var result = Catalog.put(draft,"",profile,origin)
	if result.has("error"): return result
	var p = pending_pack.duplicate(true)
	var owner = "species/"+Species.key(profile)
	var issue = Catalog.References.Pack.rename_holder(p,"species/"+origin,owner)
	if not issue: issue = Catalog.References.attach(draft,p,[owner])
	if not issue: issue = preload("res://game/world/works.gd").check_targets(draft,menu.settings)
	if issue: return {"error":issue}
	editor.world_draft.merge(draft,true)
	return result


func _add(profile,origin):
	var result = _insert(profile,origin)
	if result.has("error"):
		_draft(profile,"",origin)
		editor.species_editor.name_error(result.error)
	else:
		open(result.id)


func _copy():
	var copy = choices[selected].duplicate(true)
	copy.name = copy.name.left(Species.MAX_NAME-2)+"副本"
	_draft(copy,"",Species.key(choices[selected]))


func apply(profile):
	if editing and editor.world_draft.world_species.has(editing) and Species.key(editor.world_draft.world_species[editing].profile)!=Species.key(profile):
		var names = Catalog.users(editor.world_draft,editing)
		if names:
			var dialog = ConfirmationDialog.new()
			edit_warning = dialog
			editor.add_child(dialog)
			UI.dialog(dialog,18)
			dialog.title = "修改本世界共用种族"
			dialog.dialog_text = "将同步修改 %d 国的居民资料，保留各国比例。\n%s"%[names.size(),"、".join(names).left(140)]
			dialog.confirmed.connect(_apply_confirmed.bind(profile))
			dialog.visibility_changed.connect(func():
				if not dialog.visible: dialog.queue_free())
			dialog.popup_centered()
			return
	_apply_confirmed(profile)


func _apply_confirmed(profile):
	var result = _insert(profile,source) if pending_pack else Catalog.put(editor.world_draft,editing,profile,source)
	if result.has("error"):
		editor.species_editor.name_error(result.error)
		return
	open(result.id)


func _ask_delete():
	var names = Catalog.users(editor.world_draft,selected)
	if names and choices.size()==1:
		notice.text = "这是唯一的种族。请先添加替代种族，或移除使用它的国家。"
		return
	remove_note.text = "从本世界删除「%s」？已有存档会保留。" % choices[selected].name
	replacement.clear()
	replacement.visible = not names.is_empty()
	remove_dialog.get_ok_button().disabled = replacement.visible
	if names:
		var scope = "、".join(names.slice(0,4))+("等 %d 国" % names.size() if names.size()>4 else "")
		remove_note.text += "\n"+scope+"将用下方种族替换「"+choices[selected].name+"」。已有该族时合并比例，沿用该族身份。"
		replacement.add_item("选择替代种族")
		for id in choices:
			if id==selected: continue
			replacement.add_item(choices[id].name)
			replacement.set_item_metadata(replacement.item_count-1,id)
	remove_note.text += Catalog.References.note(editor.world_draft,["species/"+Species.key(choices[selected])])
	remove_note.tooltip_text = remove_note.text
	remove_dialog.popup_centered(Vector2i(500,280 if names else 204))


func _delete():
	var target = replacement.get_selected_metadata() if replacement.selected>0 else ""
	var issue = Catalog.remove(editor.world_draft,selected,target)
	if issue:
		notice.text = issue
		return
	open()


func _file(reading):
	picker.title = "导入种族" if reading else "导出种族"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE if reading else FileDialog.FILE_MODE_SAVE_FILE
	picker.current_file = "" if reading else choices[selected].name.validate_filename()+".species"
	picker.popup_centered_ratio(.75)


func _selected_file(path):
	if picker.file_mode==FileDialog.FILE_MODE_OPEN_FILE:
		var result = Catalog.read_profile(path)
		if result.has("error"): notice.text = result.error
		else:
			pending_pack = result.get("genesis",{})
			_add(result.profile,Species.key(result.profile))
	else:
		var issue = Catalog.write_profile(path,choices[selected],editor.world_draft.get("genesis",{}))
		notice.text = issue if issue else "已导出「%s」的种族文件。\n" % choices[selected].name + SHARE_HINT
