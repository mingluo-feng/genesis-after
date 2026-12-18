extends RefCounted
const Icons = preload("res://game/ui/ui_icons.gd")
const MINT = Color("93e8cf")
const WHITE = Color("f3f5f3")


static func title_font():
	var serif = SystemFont.new()
	serif.font_names = PackedStringArray(["SimSun","Songti SC","Noto Serif CJK SC","STSong"])
	return serif


static func select_tab(tabs,pages,index):
	for i in tabs.size():
		var active = i == index
		pages[i].visible = active
		tabs[i].add_theme_color_override("font_color",MINT if active else WHITE)
		var line = StyleBoxFlat.new()
		line.bg_color = Color.TRANSPARENT
		line.border_color = MINT
		line.border_width_bottom = 3 if active else 0
		line.content_margin_bottom = 0
		tabs[i].add_theme_stylebox_override("normal",line)
		tabs[i].add_theme_stylebox_override("hover",line)
		tabs[i].add_theme_stylebox_override("focus",line)


# 主页、世界设定和国家编辑器共用无底色的文字控件。
static func plain_button(parent,title,action,px=20,tint=WHITE):
	var b = Button.new()
	parent.add_child(b)
	b.text = title
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(40,42)
	b.add_theme_font_size_override("font_size",px)
	for state in ["normal","pressed","hover","disabled","focus"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		var key = "font_color" if state == "normal" else "font_"+state+"_color"
		var color = tint if state == "normal" else MINT
		b.add_theme_color_override(key,Color(WHITE,.45) if state == "disabled" else color)
	b.pressed.connect(action)
	return b


static func set_icon(button,key,px):
	button.icon = Icons.icon(key,px)
	button.add_theme_constant_override("icon_max_width",px)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_color_override("icon_hover_color",MINT)
	button.add_theme_color_override("icon_focus_color",MINT)
