extends SceneTree
## 用地图原有画笔烘焙八张工坊纹理。运行 godot --path . --script tools/tile_atlas.gd 更新。

class Swatch extends "res://map/ink.gd":
	var kind
	const COLORS = ["529693","215774","74b4ac","bfbd7a","85a564","dfcc8c","baa686","92ac89"]

	func _draw():
		pen.seed = 712+kind
		var noise = FastNoiseLite.new()
		noise.seed = 81+kind
		noise.frequency = .055
		var img = noise.get_seamless_image(128,128)
		img.convert(Image.FORMAT_RGBA8)
		var c = Color(COLORS[kind])
		for y in 128:
			for x in 128:
				var n = img.get_pixel(x,y).r
				img.set_pixel(x,y,c.darkened(.24).lerp(c.lightened(.24),n))
		var tex = ImageTexture.create_from_image(img)
		set_meta("paper",tex)
		draw_texture_rect(tex,Rect2(0,0,32,32),false)
		if kind in [3,7]:
			for j in (2 if kind==7 else 1):
				var path = PackedVector2Array()
				for i in range(-1,66):
					path.append(Vector2(16+6*sin(i*TAU/64.)+2*sin(i*TAU/32.)+j*9,i*.5))
				draw_polyline(path,CREAM,5.-j*2,true)
				draw_polyline(path,Color("418b9a"),4.-j*2,true)
				draw_polyline(path,Color("83c6c1"),2.-j,true)
		for i in (52 if kind==4 else 28):
			var p = Vector2(pen.randf_range(0,32),i*32./(52 if kind==4 else 28))
			var s = pen.randf_range(1.4,2.4)
			var shade = pen.randf()
			var pine = pen.randf()<.42
			for x in [-32,0,32]:
				for y in [-32,0,32]:
					var q = p+Vector2(x,y)
					match kind:
						0,1,2:
							if i%3==0: _wave(q)
							else: draw_line(q,q+Vector2(s*1.4,.1),Color(CREAM,.23),.18,true)
						4: _tree(q,s,pine,shade)
						6:
							if i%2==0: _mountain(q,s*3.2,s>1.9,shade,1.-shade)
						_:
							if kind!=5 and absf(p.x-16)<9: continue
							if kind==3 and i%3==0: _tree(q,s,false,shade)
							else: _grass(q)


func _initialize():
	_render.call_deferred()


func _render():
	var atlas = Image.create_empty(512,256,false,Image.FORMAT_RGBA8)
	var view = SubViewport.new()
	view.size = Vector2i(512,512)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	for i in 8:
		var swatch = Swatch.new()
		swatch.kind = i
		swatch.scale = Vector2(16,16)
		view.add_child(swatch)
		await RenderingServer.frame_post_draw
		var image = view.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(128,128,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(image,Rect2i(0,0,128,128),Vector2i(i%4,i/4)*128)
		swatch.free()
	quit(atlas.save_png("res://data/tile-atlas.png"))
