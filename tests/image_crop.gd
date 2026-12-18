extends SceneTree
const Crop = preload("res://game/ui/image_crop_dialog.gd")
const Art = preload("res://game/ui/civilization_art.gd")
var output = ""


func _initialize():
	_run.call_deferred()


func _button(point,index,pressed=true):
	var event = InputEventMouseButton.new()
	event.position = point
	event.button_index = index
	event.pressed = pressed
	root.push_input(event,true)


func _click(window,button):
	var point = button.get_global_rect().get_center()+Vector2(window.position)
	var motion = InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion,true)
	_button(point,MOUSE_BUTTON_LEFT)
	_button(point,MOUSE_BUTTON_LEFT,false)


func _run():
	var src = Image.create_empty(384,128,false,Image.FORMAT_RGBA8)
	for i in 3:
		src.fill_rect(Rect2i(i*128,0,128,128),[Color.RED,Color.GREEN,Color.BLUE][i])
	var path = "user://crop.png"
	assert(src.save_png(path)==OK)
	var dialog = Crop.new()
	dialog.build(root,"tile","地块纹理")
	dialog.applied.connect(func(data,_texture): output = data)
	assert(dialog.open_file(path)=="")
	await process_frame
	await process_frame
	var point = dialog.canvas.get_global_rect().get_center()+Vector2(dialog.position)
	var frame = dialog._frame()
	assert(dialog._area()==Rect2(128,0,128,128))
	_button(point+Vector2(frame.size.x/4,0),MOUSE_BUTTON_WHEEL_UP)
	_button(point+Vector2(frame.size.x/4,0),MOUSE_BUTTON_WHEEL_UP,false)
	assert(dialog.zoom>1 and dialog.center.x>192)
	dialog._reset()
	point.x += frame.size.x/2
	_button(point,MOUSE_BUTTON_LEFT)
	var motion = InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(-frame.size.x,0)
	motion.position = point+motion.relative
	root.push_input(motion,true)
	_button(motion.position,MOUSE_BUTTON_LEFT,false)
	assert(not dialog.dragging and dialog._area()==Rect2(256,0,128,128))
	await process_frame
	_click(dialog,dialog.get_ok_button())
	await process_frame
	assert(not dialog.visible and not output.is_empty())
	var tile = Art.image(output,"tile")
	assert(tile and tile.get_size()==Vector2i(128,128))
	assert(tile.get_pixel(0,0)==Color.BLUE and tile.get_pixel(127,127)==Color.BLUE)
	var previous = output
	assert(dialog.open_file("bad.txt").contains("PNG") and not dialog.visible)
	dialog.adjust(output)
	await process_frame
	assert(dialog._area()==Rect2(256,0,128,128))
	dialog.slider.value = 200
	dialog._recenter()
	assert(dialog._area()==Rect2(160,32,64,64))
	_click(dialog,dialog.get_cancel_button())
	await process_frame
	assert(output==previous and not dialog.visible and not dialog.source)
	dialog.forget()
	dialog.adjust(output)
	assert(dialog._area()==Rect2(0,0,128,128))
	dialog.hide()
	var crest = Art.crop(src,Rect2(0,-128,384,384),"crest")
	assert(crest.get_pixel(128,0).a==0 and crest.get_pixel(128,128)==Color.GREEN)
	var tiny = Art.crop(src,Rect2(30.2,30.2,.4,.25),"illustration")
	assert(tiny.get_size()==Vector2i(1280,800) and tiny.get_pixel(0,0)==Color.RED)
	print("IMAGE CROP PASS")
	quit()
