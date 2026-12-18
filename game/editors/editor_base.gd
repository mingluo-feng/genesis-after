extends Control
const UI = preload("res://game/ui/observer_style.gd")
const FILL = SIZE_EXPAND_FILL


func _init():
	hide()


func _box(parent,h=false,gap=8):
	var box = HBoxContainer.new() if h else VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box


func _label(parent,title,px=16,tint=UI.DIM):
	var l = Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	l.clip_text = true
	l.size_flags_horizontal = FILL
	parent.add_child(l)
	return l


func _action(parent,title,fn,icon=""):
	var button = UI.action(parent,title,fn,0,16,icon)
	button.focus_mode = FOCUS_ALL
	return button


func _column(body,ratio):
	var panel = UI.sheet(body,17)
	panel.size_flags_horizontal = FILL
	panel.size_flags_stretch_ratio = ratio
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.scroll(scroll.get_v_scroll_bar())
	panel.add_child(scroll)
	var col = _box(scroll,false,9)
	col.size_flags_horizontal = FILL
	col.size_flags_vertical = FILL
	return col


func _field(parent,control):
	control.size_flags_horizontal = FILL
	control.custom_minimum_size.y = 36
	if control is OptionButton:
		control.fit_to_longest_item = false
	else:
		control.add_theme_color_override("font_color",UI.WHITE)
	control.add_theme_stylebox_override("normal",UI.surface(Color("061d29"),7,7,UI.LINE))
	parent.add_child(control)


func _list(parent,control):
	UI.index_list(control)
	control.size_flags_vertical = FILL
	control.custom_minimum_size.y = 108
	control.add_theme_constant_override("v_separation",10)
	control.add_theme_font_size_override("font_size",16)
	parent.add_child(control)
