extends ConfirmationDialog
## 只调整本机窗口，游戏内的视图和世界设置保持独立。
const PATH = "user://display.cfg"
const SIZES = [Vector2i(1024,640),Vector2i(1280,720),Vector2i(1280,800),Vector2i(1366,768),
	Vector2i(1440,900),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
var resolution = OptionButton.new()
var mode_choice = OptionButton.new()
var window_size = Vector2i(1280,800)


func build(menu):
	title = "显示设置"
	ok_button_text = "应用"
	cancel_button_text = "取消"
	menu.host.ObserverStyle.dialog(self,20)
	menu.host.ObserverStyle.button(get_cancel_button(),false)
	var col = menu.host._box(self,true,true,12)
	for row in [["显示模式",mode_choice],["窗口分辨率",resolution]]:
		var line = menu.host._box(col,false,false,24)
		menu.host._label(line,row[0],18,"text",true)
		line.add_child(row[1])
		row[1].custom_minimum_size = Vector2(208,44)
		row[1].add_theme_font_size_override("font_size",18)
	mode_choice.add_item("窗口")
	mode_choice.add_item("全屏")
	mode_choice.item_selected.connect(func(i): resolution.disabled = i==1)
	confirmed.connect(_save)
	var config = ConfigFile.new()
	if config.load(PATH)==OK:
		var saved = config.get_value("display","size")
		if saved is Vector2i and saved.x>=980 and saved.y>=640:
			window_size = saved
			_apply(config.get_value("display","fullscreen",false)==true)


func open():
	var win = get_tree().root
	var full = win.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]
	if not full: window_size = win.size
	mode_choice.select(int(full))
	resolution.disabled = full
	resolution.clear()
	var choices = SIZES.duplicate()
	if window_size not in choices: choices.append(window_size)
	var bounds = DisplayServer.screen_get_usable_rect(win.current_screen).size
	for value in choices:
		var i = resolution.item_count
		resolution.add_item("%d × %d" % [value.x,value.y])
		resolution.set_item_metadata(i,value)
		resolution.set_item_disabled(i,value.x>bounds.x or value.y>bounds.y)
		if value==window_size: resolution.select(i)
	resolution.tooltip_text = "全屏时使用屏幕原生分辨率"
	popup_centered(Vector2i(390,208))


func _save():
	window_size = resolution.get_selected_metadata()
	var full = mode_choice.selected==1
	_apply(full)
	var config = ConfigFile.new()
	config.set_value("display","size",window_size)
	config.set_value("display","fullscreen",full)
	if config.save(PATH)!=OK: push_warning("无法保存显示设置")


func _apply(full):
	var win = get_tree().root
	if full:
		win.mode = Window.MODE_FULLSCREEN
	else:
		var bounds = DisplayServer.screen_get_usable_rect(win.current_screen)
		win.mode = Window.MODE_WINDOWED
		win.size = window_size.min(bounds.size)
		win.position = bounds.get_center()-win.size/2
