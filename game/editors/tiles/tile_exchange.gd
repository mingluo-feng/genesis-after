extends ConfirmationDialog
## 在世界与工坊间复制地块。改名仅改变副本，同名时保留原作品。
const WorldTiles = preload("res://game/world/world_tiles.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Types = WorldTiles.Types
var editor
var picker = OptionButton.new()
var name_field = LineEdit.new()
var message
var tile = {}


func build(owner_editor):
	editor = owner_editor
	editor.UI.dialog(self,20)
	dialog_hide_on_ok = false
	cancel_button_text = "取消"
	var col = editor.host._box(self,true,true,15)
	col.custom_minimum_size.x = 490
	editor._picker(col,picker,450)
	picker.item_selected.connect(_select)
	editor.menu._text(col,"副本名称",18,editor.menu.WHITE)
	col.add_child(name_field)
	name_field.custom_minimum_size.y = 44
	name_field.max_length = 12
	name_field.add_theme_font_size_override("font_size",20)
	message = editor.menu._text(col,"",17,editor.menu.PAPER)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(490,52)
	message.size.x = 490
	message.max_lines_visible = 2
	confirmed.connect(_accept)
	register_text_enter(name_field)


func browse():
	title = "从工坊添加地块"
	ok_button_text = "添加到世界"
	picker.show()
	picker.clear()
	var tiles = Library.list_entries("tile")
	var names = tiles.keys()
	names.sort()
	for label in names:
		var d = tiles[label]
		if Types.problem(d): continue
		picker.add_item(d.name)
		picker.set_item_metadata(picker.item_count-1,d)
	if not picker.item_count:
		editor._select_shelf("地块库")
		editor._set_hint("工坊还没有地块。可以在本世界直接新建地块。")
		return
	_select(0)
	popup_centered(Vector2i(550,305))


func _select(index):
	tile = picker.get_item_metadata(index)
	name_field.text = tile.name
	message.text = "添加副本后可在「地图制作」里配置分组。"
	if editor.menu.settings.world_tiles.has(tile.id):
		message.text = "本世界已有同名地块，请为副本换个名称。"


func publish(data):
	title = "导出到创始工坊的素材库"
	ok_button_text = "导出"
	picker.hide()
	tile = data
	name_field.text = tile.name
	message.text = "纹理、属性与规律随副本保存，后续修改互不影响。"
	popup_centered(Vector2i(550,250))
	name_field.select_all()
	name_field.grab_focus()


func _accept():
	var copy = tile.duplicate(true)
	copy.name = name_field.text.strip_edges()
	WorldTiles.rekey(copy,Types.identity(copy.name))
	var issue = Types.problem(copy)
	if not issue:
		if picker.visible: issue = WorldTiles.put(editor.menu.settings,copy)
		else: issue = Library.save("tile",copy.name,copy)
	if issue:
		message.text = issue
		return
	hide()
	if picker.visible:
		editor.open(editor.done)
		editor._set_hint("已添加「%s」。在「地图制作」里配置分组。" % copy.name)
	else:
		editor.notice.text = "已将「%s」导出到素材库。其他世界可通过「从工坊添加」使用。" % copy.name
