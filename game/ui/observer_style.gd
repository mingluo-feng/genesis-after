extends RefCounted
## 地图浮层和史书共用同一套对比度、交互色和细分隔线。
const Icons = preload("res://game/ui/ui_icons.gd")
const MINT = Color("56f6d2")
const WHITE = Color("f5fafb")
const TEXT = Color("e0edef")
const DIM = Color("a2bfc6")
const MARGIN_NOTE = Color("edcc93")
const LINE = Color("aedee433")
const GLASS = Color("061f2bf5")


static func sheet(parent,padding,fill=Color("092632")):
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel",surface(fill,padding,14,Color("a0ccda1a")))
	parent.add_child(panel)
	return panel


static func window_frame(window):
	# 沿用引擎标题栏的尺寸和关闭热区，只替换嵌入窗口的底色与边框。
	for key in ["embedded_border","embedded_unfocused_border"]:
		var border = window.get_theme_stylebox(key,"Window").duplicate()
		if border is StyleBoxFlat:
			border.bg_color = Color("10323e")
			border.border_color = Color("42616a")
			border.set_border_width_all(1)
			border.set_corner_radius_all(12)
			window.add_theme_stylebox_override(key,border)
	window.add_theme_color_override("title_color",WHITE)


static func dialog(window,padding):
	window_frame(window)
	window.add_theme_stylebox_override("panel",surface(Color("041b25"),padding,12))
	button(window.get_ok_button(),true)


static func surface(fill=GLASS,padding=20,radius=16,edge=LINE):
	var box = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	box.border_color = edge
	box.set_border_width_all(1 if edge.a > 0 else 0)
	return box


static func rule(parent):
	var line = ColorRect.new()
	line.color = LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2.ONE
	parent.add_child(line)
	return line


static func seal(parent,px):
	var badge = TextureRect.new()
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	badge.custom_minimum_size = Vector2(px,px)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(badge)
	return badge


static func button(b,active=false,tab=false):
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","disabled","focus"]:
		var hot = state in ["hover","pressed","focus"]
		var tint = MINT if active or hot else TEXT
		if state == "disabled":
			tint = Color(DIM,.42)
		var suffix = "_color" if state == "normal" else "_"+state+"_color"
		b.add_theme_color_override("font"+suffix,tint)
		b.add_theme_color_override("icon"+suffix,tint)
		var box = surface(Color("70ebdc14") if hot else Color.TRANSPARENT,6,8,Color.TRANSPARENT)
		if tab:
			box.set_corner_radius_all(0)
			box.border_color = MINT if active else LINE
			box.border_width_bottom = 3 if active else 1
		b.add_theme_stylebox_override(state,box)


static func action(parent,title,callback,width=0,px=18,key=""):
	var b = Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(width,40)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",px)
	if key:
		b.icon = Icons.icon(key,px+2)
		b.add_theme_constant_override("icon_max_width",px+2)
		b.add_theme_constant_override("h_separation",10)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if title else HORIZONTAL_ALIGNMENT_CENTER
	button(b)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


static func picker(b):
	button(b)
	for state in ["normal","hover","pressed","focus"]:
		b.add_theme_stylebox_override(state,surface(Color("103541"),8,8,LINE if state=="normal" else MINT))
	b.get_popup().add_theme_stylebox_override("panel",surface(Color("092632"),8,10))
	b.get_popup().add_theme_constant_override("v_separation",12)


static func check(b):
	button(b)
	b.add_theme_icon_override("checked",Icons.icon("participate",9,"#56f6d2"))
	b.add_theme_icon_override("unchecked",Icons.icon("exclude",9,"#a2bfc6"))
	b.add_theme_constant_override("h_separation",7)
	b.add_theme_color_override("font_hover_pressed_color",MINT)


static func scroll(bar):
	bar.add_theme_stylebox_override("scroll",surface(Color("b3d9e415"),3,3,Color.TRANSPARENT))
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		var tint = Color("a3d9d47a") if state == "grabber" else MINT
		bar.add_theme_stylebox_override(state,surface(tint,3,3,Color.TRANSPARENT))


static func reading(label,px):
	label.add_theme_color_override("default_color",TEXT)
	label.add_theme_font_size_override("normal_font_size",px)
	label.add_theme_constant_override("line_separation",8)
	var inset = StyleBoxEmpty.new()
	inset.content_margin_right = 12
	label.add_theme_stylebox_override("normal",inset)
	label.selection_enabled = true
	scroll(label.get_v_scroll_bar())


static func index_list(node):
	node.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	node.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	node.add_theme_stylebox_override("hovered",surface(Color("92ecd50d"),6,6,Color.TRANSPARENT))
	for state in ["selected","selected_focus","hovered_selected","hovered_selected_focus"]:
		node.add_theme_stylebox_override(state,surface(Color("59ebcf1c"),6,6,Color.TRANSPARENT))
	node.add_theme_color_override("font_color",Color("c1d7db"))
	node.add_theme_color_override("font_selected_color",MINT)
	node.add_theme_color_override("font_hovered_color",WHITE)
	scroll(node.get_v_scroll_bar())


# 模糊下层地图和文字，窗口变动时仍保留当前世界的轮廓。
static func backdrop(rect,strength):
	var shader = Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D scene : hint_screen_texture, filter_linear_mipmap;
uniform float strength;
void fragment() {
	vec3 world = textureLod(scene,SCREEN_UV,3.0).rgb;
	float shade = smoothstep(.0,1.0,UV.y);
	vec3 ink = mix(vec3(.016,.13,.173),vec3(.006,.055,.095),shade);
	COLOR = vec4(mix(world,ink,strength),1.);
}"""
	rect.material = ShaderMaterial.new()
	rect.material.shader = shader
	rect.material.set_shader_parameter("strength",strength)


static func banner(parent,height):
	var art = TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.custom_minimum_size.y = height
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	var fade = GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("041d2900"),Color("041d29f5")])
	fade.fill_from = Vector2(0,.61)
	fade.fill_to = Vector2.DOWN
	var shade = TextureRect.new()
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.texture = fade
	art.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return art


static func scroll_fraction(text):
	var bar = text.get_v_scroll_bar()
	return bar.value/maxf(1,bar.max_value-bar.page)


static func restore_scroll(text,fraction):
	var bar = text.get_v_scroll_bar()
	bar.value = fraction*maxf(0,bar.max_value-bar.page)
