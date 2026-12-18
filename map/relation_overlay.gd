extends Node2D
## 按图层逐次绘制。需要混合时，只在本层绘制前读取一次已绘制的画面。
var regions
var lines = []
var background = BackBufferCopy.new()
var mixed = ShaderMaterial.new()

func _init():
	background.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	background.show_behind_parent = true
	add_child(background)
	mixed.shader = preload("relation_mix.gdshader")

func present(world,segments,mode):
	regions = null
	lines.clear()
	for segment in segments:
		lines.append([world.regions[segment[0]].center,world.regions[segment[1]].center,segment[2]])
	background.visible = mode!="normal"
	mixed.set_shader_parameter("multiply",mode=="multiply")
	material = mixed if background.visible else null
	queue_redraw()

func tint(ids,palette,mode):
	lines.clear()
	regions = ids
	background.visible = mode!="normal"
	material = ShaderMaterial.new()
	material.shader = preload("metric_overlay.gdshader")
	material.set_shader_parameter("mode",["normal","multiply","screen"].find(mode))
	material.set_shader_parameter("palette",ImageTexture.create_from_image(palette))
	queue_redraw()

func field(source,layer):
	lines.clear()
	regions = source.get_shader_parameter("region_ids")
	background.visible = true
	var program = preload("potential_overlay.gdshader")
	if not material or material.shader!=program:
		material = ShaderMaterial.new()
		material.shader = program
	material.set_shader_parameter("overlay_slot",layer)
	for key in ["real_count","real_map","real_table","region_ids","tile_paint","biome_ids","biome_atlas","use_paint"]:
		material.set_shader_parameter(key,source.get_shader_parameter(key))
	queue_redraw()

func _draw():
	if regions:
		draw_texture(regions,Vector2.ZERO)
		return
	var k = global_scale.x
	if k<=0: return
	for row in lines:
		var a = row[0]
		var b = row[1]
		var ink = row[2]
		if a==b:
			draw_arc(b,8/k,0,TAU,28,ink,2/k,true)
		else:
			var dir = (b-a).normalized()
			var tip = a.lerp(b,0.72)
			draw_line(a,b,ink,2/k,true)
			for sign_value in [-1,1]:
				draw_line(tip,tip-dir.rotated(0.5*sign_value)*9/k,ink,2/k,true)
