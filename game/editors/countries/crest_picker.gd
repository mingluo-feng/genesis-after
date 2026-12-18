extends ColorRect
## 在插画预览原位选取，选中后回到预览，不挤占正文空间。
signal chosen(key)
const Crests = preload("res://game/ui/crest_library.gd")
var buttons = {}
var hint
var tint = ""
var active_key = null


func build(menu):
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("061824ec")
	hide()
	var content = menu.host._box(self,true,false,6)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.offset_left = 14
	content.offset_right = -14
	content.offset_top = 6
	content.offset_bottom = -12
	var bar = menu.host._box(content,false,false,12)
	menu._text(bar,"选择国徽",20,menu.WHITE).add_theme_font_override("font",menu.serif)
	hint = menu.host._label(bar,"",15,"text_dim",true)
	var close = menu.plain_button(bar,"",hide)
	menu.set_icon(close,"close",20)
	close.tooltip_text = "收起  ·  Esc"
	content.add_spacer(false)
	var grid = GridContainer.new()
	grid.columns = 6
	grid.custom_minimum_size.y = 217
	grid.add_theme_constant_override("h_separation",4)
	grid.add_theme_constant_override("v_separation",5)
	content.add_child(grid)
	content.add_spacer(false)
	var labels = Crests.NAMES.duplicate()
	for id in menu.originals: labels[id] = menu.originals[id].name
	for key in labels:
		var button = menu.plain_button(grid,labels[key].left(4),_choose.bind(key),17)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.size_flags_vertical = SIZE_EXPAND_FILL
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width",66)
		button.add_theme_constant_override("h_separation",5)
		button.add_theme_color_override("icon_hover_color",Color.WHITE)
		button.add_theme_color_override("icon_focus_color",Color.WHITE)
		buttons[key] = button


func texture(key):
	return buttons[key].icon


func update_choices(color_value,selected,uploaded):
	if tint != color_value:
		tint = color_value
		for key in buttons:
			buttons[key].icon = preload("res://simulation/countries/civilizations.gd").crest(key,tint)
	hint.text = "选中后会替换已导入的国徽" if uploaded else "底色随疆域颜色变化"
	if active_key == selected:
		return
	active_key = selected
	for key in buttons:
		var b = buttons[key]
		var active = key == selected
		b.add_theme_color_override("font_color",Color("93e8cf") if active else Color("e1e9e9"))
		var mark = StyleBoxFlat.new()
		mark.bg_color = Color("93e8cf16") if active else Color.TRANSPARENT
		mark.border_color = Color("93e8cf")
		mark.border_width_bottom = 2 if active else 0
		mark.set_content_margin_all(3)
		b.add_theme_stylebox_override("normal",mark)
		var hover = mark.duplicate()
		hover.bg_color = Color("93e8cf24")
		b.add_theme_stylebox_override("hover",hover)
		b.add_theme_stylebox_override("focus",hover)


func _choose(key):
	hide()
	chosen.emit(key)
