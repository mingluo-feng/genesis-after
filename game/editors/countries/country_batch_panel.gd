extends VBoxContainer
## 复用国家编辑器的页面和返回键。文件选择后先展示差异，确认时才保存。
const Batch = preload("res://game/editors/countries/country_batch.gd")
var editor
var actions
var load_button
var export_button
var picker
var batch
var accepted
var rejected
var accepted_title
var rejected_title
var hint
var confirm
var cancel_button


func build(parent,head):
	editor = parent
	var host = editor.host
	var menu = editor.menu
	head.add_spacer(false)
	actions = host._box(head,false,false,30)
	export_button = menu.plain_button(actions,"导出名单",_choose.bind(true))
	load_button = menu.plain_button(actions,"批量导入",_choose.bind(false),21,menu.MINT)
	load_button.tooltip_text = "可多选国家 JSON 文件，或选择一份导出的名单"
	picker = FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.json ; 国家或名单"])
	editor.add_child(picker)
	picker.files_selected.connect(preview)
	picker.file_selected.connect(_export)

	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",24)
	var columns = host._box(self,false,true,60)
	var left = editor._column(columns,1)
	var right = editor._column(columns,1)
	accepted_title = editor._caption(left,"",26)
	accepted_title.add_theme_color_override("font_color",menu.MINT)
	rejected_title = editor._caption(right,"",26)
	for col in [left,right]:
		editor._gap(col,16)
		editor._line(col)
	accepted = editor._reader(left)
	rejected = editor._reader(right)
	rejected.add_theme_font_size_override("font_size",18)
	var foot = host._box(self,false,false,36)
	hint = host._label(foot,"",17,"text_dim",true)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 58
	cancel_button = menu.plain_button(foot,"取消",cancel,20)
	confirm = editor._action(foot,"加入名单",_apply)
	hide()


func _choose(saving):
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILES
	picker.title = "导出"+editor.roster_label if saving else "批量导入国家（可多选 JSON 文件）"
	picker.current_file = editor.roster_label+".json" if saving else ""
	picker.popup_centered_ratio(0.75)


func _export(path):
	var error = Batch.export_roster(path,editor.roster,editor.world_draft)
	editor.notice.text = error if error else "已导出%s，共 %d 国。" % [editor.roster_label,editor.roster.size()]


func preview(paths):
	if not paths: return
	batch = Batch.new()
	batch.read_files(paths,editor.roster,editor.menu.defaults,editor.order)
	editor.country_body.hide()
	editor.country_foot.hide()
	actions.hide()
	editor.heading.text = "批量导入"
	editor.back.tooltip_text = "取消导入  ·  Esc"
	accepted_title.text = "待加入  ·  %d 国" % batch.additions.size()
	rejected_title.text = "已跳过  ·  %d 项" % batch.skipped.size()
	accepted.text = "\n".join(batch.lines) if batch.lines else "没有可加入的国家。"
	rejected.text = "\n".join(batch.skipped) if batch.skipped else "没有重复或无效的条目。"
	accepted.scroll_vertical = 0
	rejected.scroll_vertical = 0
	hint.text = "按预览顺序追加到左侧名单，已有国家保持不变。"
	if batch.has_entities:
		hint.text += "\n含实体特性，参演后可能破坏建筑或影响居民。请在世界设定中核对勾选。"
	confirm.disabled = batch.additions.is_empty()
	show()


func cancel():
	batch = null
	hide()
	actions.show()
	editor.country_body.show()
	editor.country_foot.show()
	editor.heading.text = "本世界的国家" if editor.world_draft else "国家编辑器"
	editor.back.tooltip_text = "返回世界设定  ·  Esc" if editor.world_draft else "返回工坊  ·  Esc"


func _apply():
	if not batch or confirm.disabled: return
	preload("res://game/ui/country_import_dialog.gd").request(self,editor.world_draft,batch.additions.values(),_commit)


func _commit(items):
	var error = batch.commit(editor,items)
	if error:
		hint.text = error
		return
	var message = "已加入 %d 国，跳过 %d 项。%s共 %d 国。" % [
		batch.additions.size(),batch.skipped.size(),editor.roster_label,editor.roster.size()]
	cancel()
	editor.open()
	editor.notice.text = message
