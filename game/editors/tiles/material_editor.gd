extends VBoxContainer
## 预设写入草稿。局部样地和正式地图共用场、材质表和着色器。
const V = preload("res://map/visual_material.gd")
const UI = preload("res://game/ui/observer_style.gd")
const WIDTH = 228
const HEIGHT = 64
var controls = preload("res://game/editors/map/drawing_controls.gd").new()
var baker = preload("res://map/material_map.gd").new()
var visual = {}
var saved = {}
var studio
var form
var presets = {}
var sample = TextureRect.new()
var shader = ShaderMaterial.new()
var label
var hint
var advanced = false
var tile_image = null

func build(editor):
	studio = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",10)
	controls.update = studio._changed
	var bar = controls.row(self)
	controls.label(bar,"快速套用",17).modulate = UI.MINT
	for title in V.PRESETS:
		var b = UI.action(bar,title,choose.bind(title),60,16)
		var colors = V.create(V.PRESETS[title]).material.colors
		var icon = GradientTexture2D.new()
		icon.width = 18
		icon.height = 12
		icon.gradient = Gradient.new()
		icon.gradient.colors = PackedColorArray([Color(colors.front()),Color(colors.back())])
		b.icon = icon
		b.add_theme_constant_override("h_separation",6)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.tooltip_text = "套用"+title+"的颜色与起伏，保留地块参数和规律"
		presets[title] = b
	UI.action(bar,"仅纹理",choose.bind(""),76,16)
	UI.action(bar,"还原",restore,68,16)
	UI.rule(self)
	form = VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	add_child(form)
	var row = controls.row(self)
	label = controls.label(row,"",16)
	label.modulate = UI.MINT
	row.add_spacer(false)
	var check = CheckBox.new()
	check.text = "预览光影"
	check.button_pressed = true
	UI.check(check)
	check.toggled.connect(func(on):shader.set_shader_parameter("lighting",on))
	row.add_child(check)
	sample.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sample.size_flags_vertical = SIZE_EXPAND_FILL
	sample.custom_minimum_size.y = 118
	sample.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shader.shader = preload("res://map/paper.gdshader")
	sample.material = shader
	add_child(sample)
	hint = controls.label(self,"",15)
	hint.modulate = UI.DIM
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func load_visual(v):
	saved = v.duplicate(true)
	restore(false)

func restore(notify=true):
	visual = saved.duplicate(true)
	_rebuild()
	if notify: studio._changed()

func choose(title):
	visual = V.create(V.PRESETS[title]) if title else {}
	_rebuild()
	studio._changed()

func _more():
	advanced = not advanced
	_rebuild()

func _rebuild():
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	for title in presets: studio._highlight(presets[title],visual==V.create(V.PRESETS[title]))
	if not visual:
		controls.label(form,"选择上方任一画法，即可在样地中试色。",20)
		controls.label(form,"当前仅使用地块纹理。可在「基础绘图」中调整贴图与属性映射。").modulate = UI.DIM
		return
	var m = visual.material
	var f = visual.field
	var n = visual.noise
	var cover = m.pattern=="覆盖"
	var row = controls.row(form)
	controls.label(row,"材质",17)
	if cover:
		for i in 4: controls.color(row,m.colors,i,["底色","薄层","中层","厚层"][i])
	else:
		controls.pick(row,V.PATTERNS,m.pattern,func(value):m.pattern=value; studio._changed())
		controls.color(row,m.colors,0,"底色")
		controls.color(row,m.colors,1,"渐变色")
		controls.pick(row,["起伏","台地"],m.profile,func(value):m.profile=value; studio._changed())
	row.add_spacer(false)
	UI.action(row,"收起细调" if advanced else "更多细调",_more,104,16)
	row = controls.row(form)
	controls.label(row,"噪声",17)
	controls.pick(row,V.NOISE,n[0],func(value):n[0]=value; studio._changed())
	controls.number(row,n,1,"强度",0,1,.01)
	controls.number(row,n,2,"尺度",2,200)
	controls.number(row,visual,"diffusion","扩散性",0,1,.01)
	controls.number(row,visual,"permeability","通透性",0,1,.01)
	row = controls.row(form)
	controls.label(row,"分布场",17)
	if cover:
		controls.pick(row,{"表底差":"表面 − 底面","主势能":"表面 − 主势能"},f[0],func(value):f[0]=value; _rebuild(); studio._changed())
		controls.number(row,f,1,"表面",-1000,1000,.1)
		if f[0]=="表底差": controls.number(row,f,2,"底面",-1000,1000,.1)
		controls.number(row,m,"opaque","不透明厚度",.01,1000,.01)
		if advanced:
			row = controls.row(form)
			for i in 3: controls.number(row,m.ramp,i,["薄层起点","中层起点","厚层起点"][i],0,1000,.01)
			row = controls.row(form)
			controls.color(row,m,"glint","波光",V.COVER_INK.glint)
			controls.number(row,m,"waves","强度",0,1,.01,V.COVER_INK.waves)
			controls.color(row,m,"foam","浪花",V.COVER_INK.foam)
			controls.number(row,m,"froth","强度",0,1,.01,V.COVER_INK.froth)
			controls.number(row,m,"line_depth","出现厚度",0,1000,.01,V.COVER_INK.line_depth)
	else:
		controls.pick(row,{"主势能":"跟随主势能","无":"无起伏"},f[0],func(value):f[0]=value; _rebuild(); studio._changed())
		if f[0]!="无": controls.number(row,f,1,"起伏强度",0,2,.01)
		controls.label(row,"未指定世界属性时，按地图种子生成山脊。",15).modulate = UI.DIM
		if advanced:
			row = controls.row(form)
			controls.color(row,m,"edge","林缘")
			controls.color(row,m,"snow","雪色")
			controls.number(row,m,"frost","雪线",0,1.5,.001)
			controls.number(row,m,"imprint","贴图混合",0,1,.01)
			row = controls.row(form)
			controls.color(row,m,"pin","格纹高光",V.GRID_INK.pin)
			controls.color(row,m,"seam","格纹接缝",V.GRID_INK.seam)

func _texture_preview(show_texture):
	shader.set_shader_parameter("use_biomes",show_texture)
	if not show_texture: return
	if tile_image!=studio.portrait.texture:
		tile_image = studio.portrait.texture
		var img = tile_image.get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(128,128,Image.INTERPOLATE_LANCZOS)
		var sheet = Image.create_empty(512,768,false,Image.FORMAT_RGBA8)
		sheet.blit_rect(img,Rect2i(0,0,128,128),Vector2i.ZERO)
		var info = Image.create_empty(256,1,false,Image.FORMAT_RGBA8)
		info.set_pixel(2,0,Color(1./255.,0,0))
		shader.set_shader_parameter("biome_ids",ImageTexture.create_from_image(info))
		shader.set_shader_parameter("biome_atlas",ImageTexture.create_from_image(sheet))
	var table = Image.create_empty(256,2,false,Image.FORMAT_RGBAF)
	var d = studio.drawing.draft()
	table.set_pixel(2,1,Color(-1,-d.scale if d.get("upright",false) else d.scale,d.strength*.01,0))
	shader.set_shader_parameter("tile_paint",ImageTexture.create_from_image(table))
	shader.set_shader_parameter("use_paint",true)

func preview():
	if not is_visible_in_tree(): return
	sample.visible = V.valid(visual)
	if not sample.visible:
		label.text = "请检查范围，薄层、中层、厚层起点须依次增大。"
		hint.text = ""
		return
	if not visual:
		label.text = "地块原纹理"
		hint.text = "套用画法只影响显示。选择「还原」可找回打开地块时的地貌。"
		sample.material = null
		sample.texture = studio.portrait.texture
		sample.stretch_mode = TextureRect.STRETCH_TILE
		return
	sample.material = shader
	sample.stretch_mode = TextureRect.STRETCH_SCALE
	var coat = visual.material.pattern=="覆盖"
	var target = visual.duplicate(true)
	if coat: target.field[0] = "表底差"
	var biomes = {"sites":{1:"left",2:"center",3:"right"},"types":{}}
	var left = "森林" if not coat and visual.material.pattern=="草甸" else "草甸"
	for entry in [["left",V.create(V.PRESETS[left])],["center",target],["right",V.create(V.PRESETS["山脊"])]]:
		biomes.types[entry[0]] = {"drawing":{"visual":entry[1]}}
	var m = {"W":WIDTH,"H":HEIGHT,"key":"云海","index":{1:1,2:2,3:3},"frozen":{"biomes":biomes}}
	var ids = PackedByteArray()
	ids.resize(WIDTH*HEIGHT)
	var terrain = Image.create_empty(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8)
	for i in ids.size():
		var x = i%WIDTH
		var y = i/WIDTH
		var id = 1 if x<43+10*sin(y*.11) else (3 if x>183+9*cos(y*.125) else 2)
		ids[i] = id
		terrain.set_pixel(x,y,Color(.56,.5,.5,.4 if coat and id==2 else 0.))
	sample.texture = ImageTexture.create_from_image(terrain)
	shader.set_shader_parameter("region_ids",ImageTexture.create_from_image(Image.create_from_data(WIDTH,HEIGHT,false,Image.FORMAT_R8,ids)))
	_texture_preview(not coat and target.material.imprint>0.)
	baker.install(m,ids,shader)
	label.text = "交界预览　　%s　｜　当前地块　｜　山脊"%left
	if coat:
		hint.text = "厚度越大，底色越难透出。只改变画面，水陆归属仍由地块参数决定。"
		if visual.field[0]=="主势能": hint.text = "试画用示例底面。正式地图只在持有主势能的位置覆盖。"
	else:
		hint.text = "扩散性决定向邻地延伸多远，通透性决定接受多少邻地颜色。设为 0 可阻断过渡。"
