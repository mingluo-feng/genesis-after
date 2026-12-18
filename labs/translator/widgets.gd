extends Control

const INK=Color("243b3a")
const MUTED=Color("576e6b")
const TEAL=Color("106958")
const PAPER=Color("fffefa")
const TINT=Color("e7f3ee")
const RED=Color("a14329")
const GROW=Control.SIZE_EXPAND_FILL

func skin(bg,pad=12,vertical=8):
	var s=StyleBoxFlat.new()
	s.bg_color=bg
	s.set_corner_radius_all(7)
	s.content_margin_left=pad
	s.content_margin_right=pad
	s.content_margin_top=vertical
	s.content_margin_bottom=vertical
	return s

func setup():
	theme=Theme.new()
	var f=SystemFont.new()
	f.font_names=["Segoe UI","Arial"]
	var chinese=SystemFont.new()
	chinese.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"]
	var symbols=SystemFont.new()
	symbols.font_names=["Segoe UI Symbol","Arial"]
	f.fallbacks=[chinese,symbols]
	theme.default_font=f
	theme.default_font_size=18
	var bg=ColorRect.new()
	bg.color=Color("eef0eb")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var margin=MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,32 if side in ["left","right"] else 22)
	return col(margin,16)

func clear(parent):
	for n in parent.get_children():
		parent.remove_child(n)
		n.queue_free()

func row(parent,gap=12):
	var n=HBoxContainer.new()
	parent.add_child(n)
	n.add_theme_constant_override("separation",gap)
	return n

func col(parent,gap=12):
	var n=VBoxContainer.new()
	parent.add_child(n)
	n.add_theme_constant_override("separation",gap)
	n.size_flags_horizontal=GROW
	return n

func panel(parent,bg=PAPER,pad=22,vertical=17):
	var n=PanelContainer.new()
	parent.add_child(n)
	n.add_theme_stylebox_override("panel",skin(bg,pad,vertical))
	n.size_flags_horizontal=GROW
	return col(n)

func grow(n):
	n.size_flags_horizontal=GROW
	return n

func tall(n):
	n.size_flags_vertical=GROW
	return n

func label(parent,s,size=18,color=INK,wrap=false):
	var l=Label.new()
	parent.add_child(l)
	l.text=s
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	l.add_theme_constant_override("line_spacing",6)
	if wrap:
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		grow(l)
	return l

func paint(b,active=false):
	b.add_theme_stylebox_override("normal",skin(TEAL if active else Color("dfeae5"),16,9))
	b.add_theme_stylebox_override("hover",skin(Color("217d6c") if active else Color("cbe1d9"),16,9))
	b.add_theme_stylebox_override("pressed",skin(TEAL,16,9))
	b.add_theme_color_override("font_color",Color.WHITE if active else INK)
	b.add_theme_color_override("font_hover_color",Color.WHITE if active else TEAL)
	b.add_theme_color_override("font_pressed_color",Color.WHITE)

func btn(parent,s,action,active=false):
	var b=Button.new()
	parent.add_child(b)
	b.text=s
	paint(b,active)
	b.pressed.connect(action)
	return b

func pick(parent,items,index,action,width=0):
	var b=OptionButton.new()
	parent.add_child(b)
	paint(b)
	b.add_theme_constant_override("modulate_arrow",1)
	b.fit_to_longest_item=false
	b.clip_text=true
	b.custom_minimum_size.x=width
	if not width: grow(b)
	for s in items: b.add_item(str(s))
	b.select(index)
	b.item_selected.connect(action)
	b.get_popup().max_size.y=540
	return b

func scroll(parent):
	var box=ScrollContainer.new()
	parent.add_child(box)
	box.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	box.follow_focus=true
	grow(tall(box))
	return col(box,14)

func field(parent,value,hint="",limit=80):
	var n=LineEdit.new()
	parent.add_child(n)
	n.placeholder_text=hint
	n.max_length=limit
	n.text=value
	grow(n)
	n.add_theme_stylebox_override("normal",skin(Color("edf1ed")))
	n.add_theme_color_override("font_color",INK)
	n.add_theme_color_override("font_placeholder_color",MUTED)
	n.add_theme_color_override("caret_color",TEAL)
	return n

func area(parent,value,height=100,readonly=false,size=19):
	var n=TextEdit.new()
	parent.add_child(n)
	n.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	n.editable=not readonly
	n.text=value
	n.custom_minimum_size.y=height
	grow(n)
	n.add_theme_font_size_override("font_size",size)
	n.add_theme_constant_override("line_spacing",6)
	for key in ["normal","read_only"]: n.add_theme_stylebox_override(key,skin(Color("edf1ed") if not readonly else Color.TRANSPARENT,10,8))
	for key in ["font_color","font_readonly_color"]: n.add_theme_color_override(key,INK)
	n.add_theme_color_override("caret_color",TEAL)
	return n

func dialog(title_text,action):
	var d=ConfirmationDialog.new()
	add_child(d)
	d.dialog_text=title_text
	d.ok_button_text="确认"
	d.cancel_button_text="取消"
	d.confirmed.connect(action)
	d.visibility_changed.connect(func():
		if not d.visible: d.queue_free())
	d.popup_centered()

func file_picker(save,action,filename=""):
	var d=FileDialog.new()
	add_child(d)
	d.access=FileDialog.ACCESS_FILESYSTEM
	d.file_mode=FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	d.filters=PackedStringArray(["*.json ; JSON"] if filename.ends_with(".json") else ["*.pen ; 译笔","*.txt ; 文本"])
	d.use_native_dialog=true
	d.current_file=filename
	d.file_selected.connect(func(path):
		action.call(path)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	d.popup_centered_ratio(0.75)
