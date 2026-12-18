extends ConfirmationDialog
## 选择只保留在本次对话框中，确认时一次收录到世界草稿。
const WorldTiles = preload("res://game/world/world_tiles.gd")
const UI = preload("res://game/ui/observer_style.gd")
var editor
var on_added = Callable()
var grid = GridContainer.new()
var scroll = ScrollContainer.new()
var message
var select_all
var clear_all


func build(studio):
	editor = studio
	UI.dialog(self,20)
	title = "批量添加基础地块"
	dialog_hide_on_ok = false
	cancel_button_text = "取消"
	var col = editor.host._box(self,true,true,12)
	var bar = editor.host._box(col,false,false,10)
	editor.menu._text(bar,"工坊地块",20,UI.WHITE)
	bar.add_spacer(false)
	select_all = UI.action(bar,"全选",_check.bind(true))
	clear_all = UI.action(bar,"清空选择",_check.bind(false))
	col.add_child(scroll)
	scroll.custom_minimum_size = Vector2(700,340)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.scroll(scroll.get_v_scroll_bar())
	scroll.add_child(grid)
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation",14)
	message = editor.menu._text(col,"",17,UI.DIM)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(700,48)
	message.size.x = 700
	message.max_lines_visible = 2
	confirmed.connect(_accept)


func browse():
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var saved = editor.Library.list_entries("tile")
	var names = saved.keys()
	names.sort()
	for key in names:
		if not editor.Types.problem(saved[key]): _row(saved[key])
	scroll.scroll_vertical = 0
	_update()
	popup_centered(Vector2i(754,600))


func _row(tile):
	var check = CheckBox.new()
	grid.add_child(check)
	UI.check(check)
	check.set_meta("tile",tile)
	check.disabled = editor.menu.settings.world_tiles.has(tile.id)
	check.custom_minimum_size.y = 50
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.clip_text = true
	check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	check.add_theme_font_size_override("font_size",18)
	check.text = tile.name+("（已有）" if check.disabled else "")
	check.tooltip_text = check.text
	check.icon = ImageTexture.create_from_image(editor.Types.Art.image(tile.image,"tile"))
	check.add_theme_constant_override("icon_max_width",34)
	check.toggled.connect(_update)


func _check(on):
	for check in grid.get_children():
		if not check.disabled: check.set_pressed_no_signal(on)
	_update()


func _selected():
	var tiles = []
	for check in grid.get_children():
		if check.button_pressed: tiles.append(check.get_meta("tile"))
	return tiles


func _update(_on=false):
	var count = _selected().size()
	var available = grid.get_children().filter(func(check): return not check.disabled).size()
	get_ok_button().disabled = count==0
	ok_button_text = "添加到世界（%d）" % count
	select_all.disabled = count==available
	clear_all.disabled = count==0
	message.text = "只加入本世界地块库，保留当前地图分布。已有同名地块会跳过。"
	if not grid.get_child_count(): message.text = "工坊还没有地块。可以在本世界直接新建地块。"
	elif not available: message.text = "这些地块都已收录。若需另一份副本，请单独添加并改名。"


func _accept():
	var tiles = _selected()
	if not tiles: return
	var issue = WorldTiles.add_many(editor.menu.settings,tiles)
	if issue:
		message.text = issue
		return
	hide()
	if on_added.is_valid():
		on_added.call()
		return
	editor.open(editor.done)
	editor._set_hint("已添加 %d 种地块。可在「地图制作」里配置分组。" % tiles.size())
