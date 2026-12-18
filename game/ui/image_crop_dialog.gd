extends ConfirmationDialog
## 每个图片栏保留本次编辑的原图和上次确认的取景。作品只接收裁好的 PNG。
const Art = preload("res://game/ui/civilization_art.gd")
const UI = preload("res://game/ui/observer_style.gd")
signal applied(data,texture)

var kind: String
var canvas = Control.new()
var slider = HSlider.new()
var percent = Label.new()
var dimensions = Label.new()
var source: Image
var preview: ImageTexture
var center: Vector2
var zoom = 1.0
var dragging = false
var saved = {}


func build(parent,slot,caption):
	kind = slot
	title = "裁剪"+caption
	ok_button_text = "应用裁剪"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	exclusive = true
	parent.add_child(self)
	UI.dialog(self,20)
	UI.button(get_cancel_button())
	var body = VBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	add_child(body)
	var header = HBoxContainer.new()
	body.add_child(header)
	_label(header,dimensions,"",UI.DIM)
	header.add_spacer(false)
	_label(header,Label.new(),"输出　"+Art.spec(kind),UI.MINT)
	body.add_child(canvas)
	canvas.custom_minimum_size = Vector2(480,220)
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
	canvas.draw.connect(_draw_preview)
	canvas.gui_input.connect(_input_preview)
	canvas.resized.connect(canvas.queue_redraw)
	var controls = HBoxContainer.new()
	controls.add_theme_constant_override("separation",10)
	body.add_child(controls)
	UI.action(controls,"−",_step.bind(-1),40,24).tooltip_text = "缩小"
	slider.min_value = 25 if kind=="crest" else 100
	slider.max_value = 600
	slider.step = 1
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.add_theme_stylebox_override("slider",UI.surface(Color("20434f"),3,3,Color.TRANSPARENT))
	for key in ["grabber_area","grabber_area_highlight"]:
		slider.add_theme_stylebox_override(key,UI.surface(UI.MINT,3,3,Color.TRANSPARENT))
	slider.value_changed.connect(func(value): _zoom(value/100.0))
	controls.add_child(slider)
	UI.action(controls,"＋",_step.bind(1),40,20).tooltip_text = "放大"
	_label(controls,percent,"",UI.WHITE)
	percent.custom_minimum_size.x = 60
	UI.rule(controls)
	UI.action(controls,"居中",_recenter,64,17)
	UI.action(controls,"重置",_reset,64,17)
	var hint = "国徽留白处透明，原图背景会保留。" if kind=="crest" else "只保留亮框内的画面。"
	_label(body,Label.new(),"拖动图片调整位置，滚轮或滑块缩放。"+hint,UI.DIM)
	confirmed.connect(_apply)
	visibility_changed.connect(_release_preview)


func _label(parent,label,text,color):
	label.text = text
	label.add_theme_color_override("font_color",color)
	label.add_theme_font_size_override("font_size",16)
	parent.add_child(label)


func open_file(path) -> String:
	var result = Art.read_file(path)
	if result.has("error"): return result.error
	_open(result.image,Vector2(result.image.get_size())/2,1.0)
	return ""


func adjust(data):
	if saved.get("data")==data:
		_open(saved.source,saved.center,saved.zoom)
	else:
		var image = Art.image(data,kind)
		if image: _open(image,Vector2(image.get_size())/2,1.0)


func forget():
	saved.clear()


func _open(image,point,factor):
	source = image
	center = point
	zoom = factor
	var pixels = source.get_size()
	dimensions.text = "原图　%d × %d 像素" % [pixels.x,pixels.y]
	var small = source
	var longest = maxi(pixels.x,pixels.y)
	if longest>2048:
		small = source.duplicate()
		var extent = Vector2i((Vector2(pixels)*(2048.0/longest)).round()).max(Vector2i.ONE)
		small.resize(extent.x,extent.y,Image.INTERPOLATE_BILINEAR)
	preview = ImageTexture.create_from_image(small)
	_update()
	popup_centered_clamped(Vector2i(780,650),.94)


func _release_preview():
	if visible: return
	dragging = false
	source = null
	preview = null


func _apply():
	var image = Art.crop(source,_area(),kind)
	var data = Marshalls.raw_to_base64(image.save_png_to_buffer())
	saved = {"source":source,"center":center,"zoom":zoom,"data":data}
	hide()
	applied.emit(data,ImageTexture.create_from_image(image))


func _reset():
	zoom = 1.0
	_recenter()


func _recenter():
	center = Vector2(source.get_size())/2
	_update()


## 所有操作以原图像素为坐标，改变窗口大小不会改变裁剪结果。
func _area() -> Rect2:
	var target = Vector2(Art.SIZES[kind])
	var ratio = Vector2(source.get_size())/target
	var fit = maxf(ratio.x,ratio.y) if kind=="crest" else minf(ratio.x,ratio.y)
	var extent = target*fit/zoom
	return Rect2(center-extent/2,extent)


func _frame() -> Rect2:
	var target = Vector2(Art.SIZES[kind])
	var ratio = (canvas.size-Vector2(44,36))/target
	var extent = target*minf(ratio.x,ratio.y)
	return Rect2((canvas.size-extent)/2,extent)


func _update():
	var pixels = Vector2(source.get_size())
	var half = _area().size/2
	# 国徽允许偏移和留白，但不能把整张图拖出画框。
	var margin = -half+(half*2).min(pixels)*.1 if kind=="crest" else half.min(pixels/2)
	center = center.clamp(margin,pixels-margin)
	slider.set_value_no_signal(roundi(zoom*100))
	percent.text = "%d%%" % slider.value
	canvas.queue_redraw()


func _step(direction):
	_zoom(zoom*pow(1.12,direction))


func _zoom(factor,anchor=Vector2.ZERO):
	var before = _area().size
	zoom = clampf(roundf(factor*100),slider.min_value,slider.max_value)/100
	center += anchor*(before-_area().size)
	_update()


func _input_preview(event):
	var frame = _frame()
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			canvas.queue_redraw()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var anchor = (event.position-frame.get_center())/frame.size
			_zoom(zoom*(1.12 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.12),anchor)
		canvas.accept_event()
	elif event is InputEventMouseMotion and dragging:
		center -= event.relative*_area().size/frame.size
		_update()


func _draw_preview():
	if not preview: return
	var frame = _frame()
	var scale = frame.size/_area().size
	var dest = Rect2(frame.get_center()-center*scale,Vector2(source.get_size())*scale)
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Color("07131b"))
	canvas.draw_rect(frame,Color("344651"))
	for y in range(ceili(frame.size.y/14)):
		for x in range(y%2,ceili(frame.size.x/14),2):
			var cell = Rect2(frame.position+Vector2(x,y)*14,Vector2(14,14))
			canvas.draw_rect(cell.intersection(frame),Color("425560"))
	canvas.draw_texture_rect(preview,dest,false)
	var shade = Color("03131de0")
	for edge in [Rect2(0,0,canvas.size.x,frame.position.y),Rect2(0,frame.end.y,canvas.size.x,frame.position.y),
			Rect2(0,frame.position.y,frame.position.x,frame.size.y),Rect2(frame.end.x,frame.position.y,frame.position.x,frame.size.y)]:
		canvas.draw_rect(edge,shade)
	if dragging:
		for i in [1,2]:
			var point = frame.position+frame.size*i/3
			canvas.draw_line(Vector2(frame.position.x,point.y),Vector2(frame.end.x,point.y),Color("ffffff80"))
			canvas.draw_line(Vector2(point.x,frame.position.y),Vector2(point.x,frame.end.y),Color("ffffff80"))
	canvas.draw_rect(frame,UI.MINT,false,2)
