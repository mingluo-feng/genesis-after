extends RefCounted
## 地块材质与自定义图层共用同一份配置和控件。
const R = preload("res://map/real_view.gd")
const UI = preload("res://game/ui/observer_style.gd")
var defs = {}
var update = Callable()

func row(parent):
	var line = HBoxContainer.new()
	line.add_theme_constant_override("separation",8)
	parent.add_child(line)
	return line

func label(parent,title,px=16):
	var l = Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size",px)
	parent.add_child(l)
	return l

func pick(parent,items,current,callback,width=130):
	var box = OptionButton.new()
	parent.add_child(box)
	box.custom_minimum_size = Vector2(width,34)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.fit_to_longest_item = false
	box.clip_text = true
	UI.picker(box)
	for key in items:
		box.add_item(items[key] if items is Dictionary else key)
		box.set_item_metadata(box.item_count-1,key)
		box.get_popup().set_item_tooltip(box.item_count-1,str(key))
		if key==current: box.select(box.item_count-1)
	box.get_popup().max_size.y = 400
	box.item_selected.connect(func(i):callback.call(box.get_item_metadata(i)))
	return box

func attributes(first):
	var items = {"":first}
	for key in defs:
		if defs[key].type in R.F.A.NUMBER: items[key] = defs[key].name+" · "+key.left(8)
	return items

func number(parent,d,k,title,lo=-1000000.,hi=1000000.,step=1.,fallback=null):
	label(parent,title)
	var n = SpinBox.new()
	n.min_value = lo
	n.max_value = hi
	n.step = step
	n.value = d[k] if fallback==null else d.get(k,fallback)
	n.custom_minimum_size.x = 106
	n.value_changed.connect(func(v):d[k]=v; update.call())
	parent.add_child(n)

func color(parent,d,key,title,fallback=null):
	label(parent,title)
	var b = ColorPickerButton.new()
	b.custom_minimum_size = Vector2(64,32)
	b.edit_alpha = false
	b.color = Color(d[key] if fallback==null else d.get(key,fallback))
	b.color_changed.connect(func(v):d[key]=v.to_html(false); update.call())
	parent.add_child(b)

func toggle(parent,d,key,title):
	var b = CheckBox.new()
	b.text = title
	b.button_pressed = d.get(key,true)
	b.toggled.connect(func(v):d[key]=v; update.call())
	UI.check(b)
	parent.add_child(b)
	return b

func legend(parent,b):
	var line = row(parent)
	label(line,str(b.low),15)
	var strip = TextureRect.new()
	strip.texture = GradientTexture1D.new()
	strip.texture.gradient = Gradient.new()
	var a = Color(b.base)
	var z = Color(b.tint)
	if b.blend=="正片叠底": z *= a
	strip.texture.gradient.colors = PackedColorArray([a,a.lerp(z,b.mix)])
	if b.transition=="硬边": strip.texture.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.custom_minimum_size.y = 14
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(strip)
	label(line,str(b.high),15)

func band(parent,b,choose_source=true):
	var line = row(parent)
	color(line,b,"base","基础色")
	color(line,b,"tint","材质色")
	pick(line,R.TEXTURES if b.has("source") else R.TEXTURES.slice(0,4),b.texture,func(v):b.texture=v; update.call())
	if b.has("source") and choose_source:
		line = row(parent)
		label(line,"渐变依据")
		pick(line,attributes("当前主势能"),b.source,func(v):
			b.source = v
			b.defs = {v:defs[v].duplicate(true)} if v else {}
			update.call())
	line = row(parent)
	number(line,b,"low","从",-1000000.,1000000.,.01)
	number(line,b,"high","到",-1000000.,1000000.,.01)
	pick(line,["平滑","线性","硬边"],b.transition,func(v):b.transition=v; update.call(),90)
	line = row(parent)
	number(line,b,"mix","混合",0,1,.01)
	number(line,b,"opacity","不透明度",0,1,.01)
	pick(line,["覆盖","正片叠底"],b.blend,func(v):b.blend=v; update.call(),116)
