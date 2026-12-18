extends RefCounted
## 勾选独立于当前预览。只有名单中的国家有复选框。
var editor
var checks = {}
var tools
var all_button
var clear_button
var remove_button
var checked
var unchecked


func build(parent,shelf):
	editor = parent
	var menu = editor.menu
	checked = menu.Icons.icon("participate",19,"#93e8cf")
	unchecked = menu.Icons.icon("exclude",19,"#94acb6")
	tools = editor.host._box(shelf,false,false,6)
	all_button = menu.plain_button(tools,"全选",_select.bind("all"),17,menu.MINT)
	tools.add_spacer(false)
	clear_button = menu.plain_button(tools,"取消选择",_select.bind("none"),17,menu.MINT)


func add_action(actions):
	remove_button = editor.menu.plain_button(actions,"批量移除",_ask,20,Color("f1ad9e"))
	remove_button.tooltip_text = "勾选名单左侧的复选框，再点此处移除"


func add_row(parent,pack):
	var line = editor.host._box(parent,false,false,6)
	var box = CheckBox.new()
	line.add_child(box)
	checks[pack.id] = box
	box.custom_minimum_size.x = 30
	box.tooltip_text = "选择「%s」" % pack.name
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.add_theme_icon_override("checked",checked)
	box.add_theme_icon_override("unchecked",unchecked)
	box.add_theme_constant_override("icon_max_width",19)
	for state in ["normal","hover","pressed","hover_pressed"]:
		box.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	box.toggled.connect(refresh.unbind(1))
	return line


func _select(mode):
	for cid in checks:
		checks[cid].set_pressed_no_signal(mode == "all")
	refresh()


func selected_ids():
	return checks.keys().filter(func(cid): return checks[cid].button_pressed)


func refresh():
	var count = selected_ids().size()
	tools.visible = not checks.is_empty()
	all_button.disabled = count == checks.size()
	clear_button.disabled = count == 0
	remove_button.disabled = count == 0
	remove_button.text = "批量移除（%d）" % count if count else "批量移除"
	editor.remove_button.visible = count == 0 and editor.roster.has(editor.selected_id)


func _ask():
	var ids = selected_ids()
	if ids: editor._ask_remove(ids)
